"""
Orders for the platform owner: find any order (to handle a customer's
complaint), see everything about it, cancel it, print its invoice.
"""
import re
from datetime import date, datetime, timedelta
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field
from sqlalchemy import String, cast, func, or_
from sqlalchemy.orm import Session, aliased

from app.core.config import settings
from app.core.dependencies import get_db, require_role
from app.core.locger import logger
from app.core.roles import Role
from app.models.order import Order
from app.models.restaurant import Restaurant
from app.models.user import User
from app.services import documents
from app.services.order_service import ORDER_LOAD_OPTIONS, broadcast_order, get_order, update_order_status
from app.utils.OrderStatus import OrderStatus

router = APIRouter(tags=["Admin orders"])
admin_only = require_role(Role.SUPER_ADMIN)


def _value(status) -> str:
    return getattr(status, "value", str(status))


def _person(user) -> Optional[dict]:
    if not user:
        return None
    return {"id": user.id, "name": " ".join(filter(None, [user.name, user.sur_name])), "email": user.email,
            "phone": user.contact_number}


def _payments(order: Order) -> list:
    rows = []
    for payment in sorted(order.payments or [], key=lambda p: p.created_at or datetime.min):
        meta = payment.provider_metadata or {}
        rows.append({
            "id": payment.id,
            "method": payment.provider.display_name if payment.provider else None,
            "provider": payment.provider.provider_name if payment.provider else None,
            "status": _value(payment.status),
            "amount": payment.amount,
            "reference": payment.reference,
            "created_at": payment.created_at,
            "needs_refund": bool(meta.get("needs_refund")),
            "refund_reason": meta.get("refund_reason") or ("paid_twice" if meta.get("duplicate_of") else None),
            "sandbox": bool(meta.get("sandbox")),
        })
    return rows


def _summary(order: Order) -> dict:
    driver_user = order.driver.user if order.driver else None
    return {
        "id": order.id,
        "ref": documents.short_ref(order.id),
        "created_at": order.created_at,
        "status": _value(order.status),
        "total": order.total_amount,
        "delivery_fee": order.delivery_fee,
        "payment_status": order.payment_status,
        "payment_method": order.payment_method,
        "refund_due": order.refund_due,
        "items": sum(item.quantity for item in order.items or []),
        "restaurant": {"id": order.restaurant.id, "name": order.restaurant.name, "phone": order.restaurant.contact_phone} if order.restaurant else None,
        "customer": _person(order.customer),
        "driver": _person(driver_user),
    }


def _detail(order: Order) -> dict:
    review = order.review
    return {
        **_summary(order),
        "delivery_address": order.delivery_address,
        "discount": order.discount_amount or 0,
        "promotion_title": order.promotion_title,
        "promo_code": order.promo_code,
        "delivery_lat": order.delivery_lat,
        "delivery_lng": order.delivery_lng,
        "lines": [
            {"name": item.name, "quantity": item.quantity, "price": item.price, "options": item.options or []}
            for item in order.items or []
        ],
        "payments": _payments(order),
        "review": {"rating": review.rating, "comment": review.comment, "created_at": review.created_at} if review else None,
    }


@router.get("/admin/orders")
def admin_orders(
    q: Optional[str] = Query(None, max_length=100, description="order number, customer name / phone / email, or restaurant"),
    status: Optional[OrderStatus] = None,
    restaurant_id: Optional[str] = None,
    refund_due: bool = False,
    start: Optional[date] = Query(None, alias="from"),
    end: Optional[date] = Query(None, alias="to"),
    limit: int = Query(50, ge=1, le=100),
    offset: int = Query(0, ge=0),
    db: Session = Depends(get_db),
    admin=Depends(admin_only),
) -> dict:
    customer = aliased(User)
    query = db.query(Order).outerjoin(customer, Order.customer_id == customer.id).outerjoin(Restaurant, Order.restaurant_id == Restaurant.id)

    if q and q.strip():
        text = q.strip().lstrip("#")
        like = f"%{text.lower()}%"
        digits = re.sub(r"\D", "", text)
        conditions = [
            func.lower(cast(Order.id, String)).like(f"{text.lower()}%"),  # "#250A6D95" -> the order
            func.lower(customer.email).like(like),
            func.lower(func.concat(customer.name, " ", customer.sur_name)).like(like),
            func.lower(Restaurant.name).like(like),
        ]
        if len(digits) >= 5:  # a phone number, typed with or without spaces
            conditions.append(func.replace(customer.contact_number, " ", "").like(f"%{digits[-9:]}%"))
        query = query.filter(or_(*conditions))
    if status:
        query = query.filter(Order.status == status)
    if restaurant_id:
        query = query.filter(Order.restaurant_id == restaurant_id)
    if start or end:
        begin, until = documents.day_range_utc(start or date(2000, 1, 1), end or (datetime.utcnow() + timedelta(hours=settings.LOCAL_UTC_OFFSET_HOURS)).date())
        query = query.filter(Order.created_at >= begin, Order.created_at < until)

    if refund_due:
        # flagged in the payments' JSON: fetch the candidates, keep the flagged ones
        rows = [o for o in query.options(*ORDER_LOAD_OPTIONS).order_by(Order.created_at.desc()).limit(500).all() if o.refund_due]
        return {"total": len(rows), "orders": [_summary(o) for o in rows[offset:offset + limit]]}

    total = query.order_by(None).count()
    rows = query.options(*ORDER_LOAD_OPTIONS).order_by(Order.created_at.desc()).offset(offset).limit(limit).all()
    return {"total": total, "orders": [_summary(o) for o in rows]}


@router.get("/admin/orders/{order_id}")
def admin_order(order_id: str, db: Session = Depends(get_db), admin=Depends(admin_only)) -> dict:
    order = get_order(db, order_id)
    if not order:
        raise HTTPException(status_code=404, detail="Order not found")
    return _detail(order)


class AdminCancel(BaseModel):
    reason: str = Field(min_length=3, max_length=300)


@router.post("/admin/orders/{order_id}/cancel")
def admin_cancel_order(order_id: str, payload: AdminCancel, db: Session = Depends(get_db), admin=Depends(admin_only)) -> dict:
    """Cancel on the customer's or restaurant's behalf. A paid order is flagged for a refund automatically."""
    order = get_order(db, order_id)
    if not order:
        raise HTTPException(status_code=404, detail="Order not found")
    logger.warning(f"Admin {admin.email} cancelled order {order.id}: {payload.reason.strip()}")
    update_order_status(db, order.id, OrderStatus.CANCELLED, order=order)
    db.expire_all()
    order = get_order(db, order_id)
    broadcast_order(order)
    return _detail(order)


@router.get("/admin/orders/{order_id}/invoice.pdf")
def admin_order_invoice(order_id: str, db: Session = Depends(get_db), admin=Depends(admin_only)):
    from app.routers.reports import pdf
    order = get_order(db, order_id)
    if not order:
        raise HTTPException(status_code=404, detail="Order not found")
    return pdf(documents.order_invoice_pdf(order, order.restaurant), f"invoice-{documents.short_ref(order.id)}.pdf")
