"""
Restaurant deals: "10% off", "R20 off orders over R150", "free delivery",
either for everyone automatically or with a code (KASI20).

The restaurant receives the order money, so the restaurant creates and pays
for its own deals. The server always works out the discount itself: a
customer can only send a code, never an amount.
"""
import re
from datetime import datetime, timezone
from decimal import ROUND_HALF_UP, Decimal
from typing import Dict, List, Optional, Tuple

from fastapi import HTTPException
from sqlalchemy import func
from sqlalchemy.orm import Session

from app.models.order import Order
from app.models.promotion import Promotion
from app.utils.OrderStatus import OrderStatus

KINDS = ("percent", "amount", "free_delivery")
CENT = Decimal("0.01")


def _now() -> datetime:
    return datetime.now(timezone.utc).replace(tzinfo=None)


def clean_code(code: Optional[str]) -> Optional[str]:
    """'  kasi 20 ' -> 'KASI20'; empty -> None."""
    text = re.sub(r"[\s-]", "", code or "").upper()
    return text or None


def uses(db: Session, promotion_ids: List[str]) -> Dict[str, int]:
    """Orders that used each deal (cancelled ones give the use back)."""
    if not promotion_ids:
        return {}
    rows = (
        db.query(Order.promotion_id, func.count(Order.id))
        .filter(Order.promotion_id.in_(promotion_ids), Order.status != OrderStatus.CANCELLED)
        .group_by(Order.promotion_id)
        .all()
    )
    return {pid: count for pid, count in rows}


def describe(promotion: Promotion) -> str:
    """'10% off', 'R20 off', 'Free delivery' (+ ' on orders over R150')."""
    value = Decimal(str(promotion.value or 0))
    if promotion.kind == "percent":
        text = f"{value.normalize():f}% off"
    elif promotion.kind == "amount":
        text = f"R{value:.0f} off" if value == value.to_integral() else f"R{value:.2f} off"
    else:
        text = "Free delivery"
    if promotion.min_order:
        text += f" on orders over R{Decimal(str(promotion.min_order)):.0f}"
    return text


def is_running(promotion: Promotion, now: Optional[datetime] = None) -> bool:
    now = now or _now()
    if not promotion.is_active:
        return False
    if promotion.starts_at and now < promotion.starts_at:
        return False
    if promotion.ends_at and now >= promotion.ends_at:
        return False
    return True


def _why_not(db: Session, promotion: Promotion, subtotal: Decimal, customer_id: Optional[str]) -> Optional[str]:
    """None if the deal can be used on this basket, else the reason in plain words."""
    now = _now()
    if not promotion.is_active or (promotion.ends_at and now >= promotion.ends_at):
        return "This promo code has ended."
    if promotion.starts_at and now < promotion.starts_at:
        return "This promo code has not started yet."
    if promotion.min_order and subtotal < Decimal(str(promotion.min_order)):
        return f"This promo code is for orders over R{Decimal(str(promotion.min_order)):.2f}."
    # "you already used it" first: it is the more useful answer for that customer
    if promotion.once_per_customer and customer_id:
        used = db.query(Order.id).filter(
            Order.promotion_id == promotion.id, Order.customer_id == customer_id, Order.status != OrderStatus.CANCELLED
        ).first()
        if used:
            return "You have already used this promo code."
    if promotion.max_uses is not None and uses(db, [promotion.id]).get(promotion.id, 0) >= promotion.max_uses:
        return "This promo code has been used up."
    return None


def _apply(promotion: Promotion, subtotal: Decimal, delivery_fee: Decimal) -> Tuple[Decimal, Decimal]:
    """(discount on the food, delivery fee after the deal)"""
    if promotion.kind == "free_delivery":
        return Decimal("0"), Decimal("0")
    value = Decimal(str(promotion.value or 0))
    if promotion.kind == "percent":
        discount = (subtotal * value / 100).quantize(CENT, rounding=ROUND_HALF_UP)
    else:
        discount = value
    return min(discount, subtotal).quantize(CENT), delivery_fee


def apply_best(
    db: Session, restaurant_id: str, subtotal: Decimal, delivery_fee: Decimal,
    customer_id: Optional[str], code: Optional[str],
) -> dict:
    """
    The deal for this basket:
      * a typed code must be valid for this restaurant (else a 400 with the reason)
      * without a code, the automatic deal that saves the customer the most
    Returns {"promotion", "discount", "delivery_fee"}; promotion None = no deal.
    """
    code = clean_code(code)
    none = {"promotion": None, "discount": Decimal("0"), "delivery_fee": delivery_fee}

    if code:
        promotion = db.query(Promotion).filter(Promotion.restaurant_id == restaurant_id, Promotion.code == code).first()
        if not promotion:
            raise HTTPException(status_code=400, detail="That promo code is not valid at this restaurant.")
        reason = _why_not(db, promotion, subtotal, customer_id)
        if reason:
            raise HTTPException(status_code=400, detail=reason)
        discount, fee = _apply(promotion, subtotal, delivery_fee)
        return {"promotion": promotion, "discount": discount, "delivery_fee": fee}

    best = none
    best_saving = Decimal("0")
    automatic = db.query(Promotion).filter(
        Promotion.restaurant_id == restaurant_id, Promotion.code.is_(None), Promotion.is_active == True  # noqa: E712
    ).all()
    for promotion in automatic:
        if _why_not(db, promotion, subtotal, customer_id):
            continue
        discount, fee = _apply(promotion, subtotal, delivery_fee)
        saving = discount + (delivery_fee - fee)
        if saving > best_saving:
            best, best_saving = {"promotion": promotion, "discount": discount, "delivery_fee": fee}, saving
    return best


def next_deal(
    db: Session, restaurant_id: str, subtotal: Decimal, delivery_fee: Decimal,
    customer_id: Optional[str], current_saving: Decimal,
) -> Optional[dict]:
    """
    "Add R30 more for free delivery": the closest automatic deal the basket
    would get by spending more, when that saves more than the deal it has now.
    Only the minimum order may be in the way (not dates, limits or a code).
    """
    best = None
    automatic = db.query(Promotion).filter(
        Promotion.restaurant_id == restaurant_id, Promotion.code.is_(None), Promotion.is_active == True,  # noqa: E712
        Promotion.min_order.isnot(None),
    ).all()
    for promotion in automatic:
        minimum = Decimal(str(promotion.min_order))
        if subtotal >= minimum:
            continue  # already reached: apply_best took care of it
        if _why_not(db, promotion, minimum, customer_id):
            continue  # something other than the amount stops it
        discount, fee = _apply(promotion, minimum, delivery_fee)
        if discount + (delivery_fee - fee) <= current_saving:
            continue  # would not be better than what they get now
        gap = (minimum - subtotal).quantize(CENT)
        if best is None or gap < best["add"]:
            best = {"add": gap, "title": promotion.title, "summary": describe(promotion), "kind": promotion.kind}
    return best


def lock_and_recheck(db: Session, promotion: Promotion, subtotal: Decimal, customer_id: str) -> None:
    """
    Right before saving an order: lock the deal so two customers cannot both
    take the last use of a "first 50 orders" deal.
    """
    db.query(Promotion).filter(Promotion.id == promotion.id).with_for_update().first()
    reason = _why_not(db, promotion, subtotal, customer_id)
    if reason:
        raise HTTPException(status_code=409, detail=reason)


def deals_by_restaurant(db: Session, restaurant_ids: Optional[List[str]] = None) -> Dict[str, List[dict]]:
    """Running automatic deals per restaurant, for the restaurant cards and menu (codes stay secret)."""
    query = db.query(Promotion).filter(Promotion.code.is_(None), Promotion.is_active == True)  # noqa: E712
    if restaurant_ids is not None:
        query = query.filter(Promotion.restaurant_id.in_(restaurant_ids))
    now = _now()
    deals: Dict[str, List[dict]] = {}
    running = [p for p in query.all() if is_running(p, now)]
    counts = uses(db, [p.id for p in running if p.max_uses is not None])
    for promotion in running:
        if promotion.max_uses is not None and counts.get(promotion.id, 0) >= promotion.max_uses:
            continue
        deals.setdefault(promotion.restaurant_id, []).append({
            "title": promotion.title,
            "summary": describe(promotion),
            "ends_at": promotion.ends_at,
        })
    return deals


def owner_view(promotion: Promotion, used: int) -> dict:
    return {
        "id": promotion.id,
        "title": promotion.title,
        "kind": promotion.kind,
        "value": promotion.value,
        "code": promotion.code,
        "min_order": promotion.min_order,
        "starts_at": promotion.starts_at,
        "ends_at": promotion.ends_at,
        "max_uses": promotion.max_uses,
        "once_per_customer": bool(promotion.once_per_customer),
        "is_active": bool(promotion.is_active),
        "is_running": is_running(promotion),
        "summary": describe(promotion),
        "uses": used,
    }
