import uuid

from sqlalchemy import Boolean, Column, DateTime, ForeignKey, Index, Integer, Numeric, String

from app.db.base import Base
from app.models.subscription import utcnow


class Promotion(Base):
    """
    A deal a restaurant offers on its own food (the restaurant receives the
    order money, so it decides its discounts).

    kind:  "percent"        value = 1..90 (% off the food)
           "amount"         value = rands off the food
           "free_delivery"  value unused
    code:  None = applies by itself to everyone; "KASI20" = only when typed in
    """
    __tablename__ = "promotions"

    id = Column(String, primary_key=True, default=lambda: str(uuid.uuid4()))
    restaurant_id = Column(String, ForeignKey("restaurants.id", ondelete="CASCADE"), nullable=False, index=True)
    title = Column(String(80), nullable=False)
    kind = Column(String(20), nullable=False)
    value = Column(Numeric(10, 2), nullable=False, default=0)
    code = Column(String(20), nullable=True)
    min_order = Column(Numeric(10, 2), nullable=True)
    starts_at = Column(DateTime, nullable=True)   # UTC
    ends_at = Column(DateTime, nullable=True)     # UTC
    max_uses = Column(Integer, nullable=True)
    once_per_customer = Column(Boolean, nullable=False, default=False)
    is_active = Column(Boolean, nullable=False, default=True)
    created_at = Column(DateTime, default=utcnow)

    __table_args__ = (
        Index("ix_promotions_restaurant_code", "restaurant_id", "code"),
    )
