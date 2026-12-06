from datetime import datetime
from typing import Literal, Optional

from pydantic import BaseModel, EmailStr, Field, field_validator


ApplicationStatus = Literal["new", "in_review", "need_info", "approved", "declined"]
MenuSize = Literal["under_10", "10_30", "over_30"]


class RestaurantApplicationCreate(BaseModel):
    restaurant_name: str = Field(min_length=2, max_length=120)
    owner_name: str = Field(min_length=2, max_length=120)
    owner_email: EmailStr
    owner_phone: str = Field(min_length=7, max_length=30)
    address: str = Field(min_length=5, max_length=300)
    cuisine_type: str = Field(min_length=2, max_length=80)
    menu_size: MenuSize
    has_delivery_drivers: bool
    description: Optional[str] = Field(default=None, max_length=1000)

    @field_validator("restaurant_name", "owner_name", "owner_phone", "address", "cuisine_type", mode="before")
    @classmethod
    def trim_required_text(cls, value):
        return value.strip() if isinstance(value, str) else value

    @field_validator("description", mode="before")
    @classmethod
    def normalize_description(cls, value):
        return value.strip() or None if isinstance(value, str) else value


class RestaurantApplicationUpdate(BaseModel):
    status: Optional[ApplicationStatus] = None
    internal_notes: Optional[str] = Field(default=None, max_length=5000)

    @field_validator("internal_notes", mode="before")
    @classmethod
    def trim_notes(cls, value):
        return value.strip() or None if isinstance(value, str) else value

    class Config:
        extra = "forbid"


class RestaurantApplicationRead(BaseModel):
    id: str
    restaurant_name: str
    owner_name: str
    owner_email: EmailStr
    owner_phone: str
    address: str
    cuisine_type: str
    menu_size: MenuSize
    has_delivery_drivers: bool
    description: Optional[str]
    status: ApplicationStatus
    internal_notes: Optional[str]
    submitted_at: datetime
    updated_at: datetime
    reviewed_at: Optional[datetime]

    class Config:
        from_attributes = True
