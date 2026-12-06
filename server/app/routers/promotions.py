"""
A restaurant's own deals (Restaurant > Promotions). Only the owner manages
them: the discount comes out of the restaurant's money.
"""
import re
from datetime import date, datetime, timedelta
from decimal import Decimal
from typing import List, Literal, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field, field_validator, model_validator
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.dependencies import get_db
from app.core.tenancy import get_current_restaurant
from app.models.order import Order
from app.models.promotion import Promotion
from app.models.restaurant import Restaurant
from app.routers.manage import _refresh_public_listing, owner_only, restaurant_user
from app.services import promotions

router = APIRouter(prefix="/manage/promotions", tags=["Restaurant promotions"])

_OFFSET = timedelta(hours=settings.LOCAL_UTC_OFFSET_HOURS)


def _start_utc(day: Optional[date]) -> Optional[datetime]:
    """The deal starts at 00:00 local time on that day."""
    return datetime.combine(day, datetime.min.time()) - _OFFSET if day else None


def _end_utc(day: Optional[date]) -> Optional[datetime]:
    """The deal runs to the END of that day, local time."""
    return datetime.combine(day + timedelta(days=1), datetime.min.time()) - _OFFSET if day else None


class PromotionIn(BaseModel):
    title: str = Field(min_length=2, max_length=80)
    kind: Literal["percent", "amount", "free_delivery"]
    value: Decimal = Field(default=Decimal("0"), ge=0, le=10000)
    # empty = applies by itself to every order that qualifies
    code: Optional[str] = Field(default=None, max_length=30)
    min_order: Optional[Decimal] = Field(default=None, ge=0, le=100000)
    starts_on: Optional[date] = None
    ends_on: Optional[date] = None
    max_uses: Optional[int] = Field(default=None, ge=1, le=1_000_000)
    once_per_customer: bool = False
    is_active: bool = True

    @field_validator("title")
    @classmethod
    def tidy_title(cls, value: str) -> str:
        return " ".join(value.split())

    @field_validator("code")
    @classmethod
    def tidy_code(cls, value: Optional[str]) -> Optional[str]:
        code = promotions.clean_code(value)
        if code and not re.fullmatch(r"[A-Z0-9]{3,20}", code):
            raise ValueError("A promo code is 3 to 20 letters and numbers, e.g. KASI20")
        return code

    @model_validator(mode="after")
    def sensible(self):
        if self.kind == "percent" and not (1 <= self.value <= 90):
            raise ValueError("A percentage discount must be between 1% and 90%")
        if self.kind == "amount" and self.value <= 0:
            raise ValueError("Enter how many rands off")
        if self.kind == "free_delivery":
            self.value = Decimal("0")
        if self.starts_on and self.ends_on and self.ends_on < self.starts_on:
            raise ValueError("The end date is before the start date")
        return self


def _view(promotion: Promotion, used: int) -> dict:
    data = promotions.owner_view(promotion, used)
    data["starts_on"] = (promotion.starts_at + _OFFSET).date() if promotion.starts_at else None
    data["ends_on"] = (promotion.ends_at + _OFFSET - timedelta(days=1)).date() if promotion.ends_at else None
    return data


def _mine(db: Session, restaurant: Restaurant, promotion_id: str) -> Promotion:
    promotion = db.query(Promotion).filter(Promotion.id == promotion_id, Promotion.restaurant_id == restaurant.id).first()
    if not promotion:
        raise HTTPException(status_code=404, detail="Promotion not found")
    return promotion


def _code_free(db: Session, restaurant: Restaurant, code: Optional[str], other_than: Optional[str] = None) -> None:
    if not code:
        return
    query = db.query(Promotion.id).filter(Promotion.restaurant_id == restaurant.id, Promotion.code == code)
    if other_than:
        query = query.filter(Promotion.id != other_than)
    if query.first():
        raise HTTPException(status_code=409, detail=f"You already have a promotion with the code {code}")


def _fill(promotion: Promotion, data: PromotionIn) -> None:
    promotion.title = data.title
    promotion.kind = data.kind
    promotion.value = data.value
    promotion.code = data.code
    promotion.min_order = data.min_order or None
    promotion.starts_at = _start_utc(data.starts_on)
    promotion.ends_at = _end_utc(data.ends_on)
    promotion.max_uses = data.max_uses
    promotion.once_per_customer = data.once_per_customer
    promotion.is_active = data.is_active


@router.get("")
def list_promotions(db: Session = Depends(get_db), restaurant: Restaurant = Depends(get_current_restaurant),
                    user=Depends(restaurant_user)) -> List[dict]:
    rows = db.query(Promotion).filter(Promotion.restaurant_id == restaurant.id).order_by(Promotion.created_at.desc()).all()
    counts = promotions.uses(db, [p.id for p in rows])
    return [_view(p, counts.get(p.id, 0)) for p in rows]


@router.post("", status_code=201)
def create_promotion(payload: PromotionIn, db: Session = Depends(get_db),
                     restaurant: Restaurant = Depends(get_current_restaurant), user=Depends(restaurant_user)) -> dict:
    owner_only(restaurant, user)
    _code_free(db, restaurant, payload.code)
    promotion = Promotion(restaurant_id=restaurant.id)
    _fill(promotion, payload)
    db.add(promotion)
    db.commit()
    db.refresh(promotion)
    _refresh_public_listing(restaurant.id)
    return _view(promotion, 0)


@router.put("/{promotion_id}")
def update_promotion(promotion_id: str, payload: PromotionIn, db: Session = Depends(get_db),
                     restaurant: Restaurant = Depends(get_current_restaurant), user=Depends(restaurant_user)) -> dict:
    owner_only(restaurant, user)
    promotion = _mine(db, restaurant, promotion_id)
    _code_free(db, restaurant, payload.code, other_than=promotion.id)
    _fill(promotion, payload)
    db.commit()
    db.refresh(promotion)
    _refresh_public_listing(restaurant.id)
    return _view(promotion, promotions.uses(db, [promotion.id]).get(promotion.id, 0))


@router.delete("/{promotion_id}")
def delete_promotion(promotion_id: str, db: Session = Depends(get_db),
                     restaurant: Restaurant = Depends(get_current_restaurant), user=Depends(restaurant_user)) -> dict:
    """A deal that was used stays on record (orders point at it): it is switched off instead."""
    owner_only(restaurant, user)
    promotion = _mine(db, restaurant, promotion_id)
    used = db.query(Order.id).filter(Order.promotion_id == promotion.id).first() is not None
    if used:
        promotion.is_active = False
        message = "This promotion was used on orders, so it was switched off instead of deleted."
    else:
        db.delete(promotion)
        message = "Promotion deleted"
    db.commit()
    _refresh_public_listing(restaurant.id)
    return {"message": message, "deleted": not used}
