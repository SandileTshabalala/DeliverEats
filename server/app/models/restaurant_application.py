import uuid

from sqlalchemy import Boolean, Column, DateTime, Index, String, Text

from app.db.base import Base
from app.models.subscription import utcnow


class RestaurantApplication(Base):
    """A restaurant's request to join; it never creates an account by itself."""
    __tablename__ = "restaurant_applications"

    id = Column(String, primary_key=True, default=lambda: str(uuid.uuid4()))
    restaurant_name = Column(String(120), nullable=False)
    owner_name = Column(String(120), nullable=False)
    owner_email = Column(String(254), nullable=False, index=True)
    owner_phone = Column(String(30), nullable=False)
    address = Column(String(300), nullable=False)
    cuisine_type = Column(String(80), nullable=False)
    menu_size = Column(String(20), nullable=False)
    has_delivery_drivers = Column(Boolean, nullable=False, default=False)
    description = Column(Text, nullable=True)
    status = Column(String(20), nullable=False, default="new", index=True)
    internal_notes = Column(Text, nullable=True)
    submitted_at = Column(DateTime, nullable=False, default=utcnow)
    updated_at = Column(DateTime, nullable=False, default=utcnow, onupdate=utcnow)
    reviewed_at = Column(DateTime, nullable=True)

    __table_args__ = (Index("ix_restaurant_applications_submitted_at", "submitted_at"),)
