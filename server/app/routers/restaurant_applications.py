from typing import List

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.dependencies import get_db, require_role
from app.core.roles import Role
from app.models.restaurant_application import RestaurantApplication
from app.models.user import User
from app.models.subscription import utcnow
from app.schemas.restaurant_application import (
    RestaurantApplicationCreate,
    RestaurantApplicationRead,
    RestaurantApplicationUpdate,
)
from app.services.notification_service import notify_many

router = APIRouter(tags=["Restaurant applications"])
admin_only = require_role(Role.SUPER_ADMIN)


@router.post("/restaurant-applications", response_model=RestaurantApplicationRead, status_code=201)
def submit_restaurant_application(
    payload: RestaurantApplicationCreate,
    db: Session = Depends(get_db),
):
    """Submit a request for review; this does not create a restaurant or login."""
    application = RestaurantApplication(**payload.model_dump())
    db.add(application)
    db.commit()
    db.refresh(application)

    admins = [row[0] for row in db.query(User.id).filter(
        User.role == Role.SUPER_ADMIN, User.is_active == True  # noqa: E712
    ).all()]
    notify_many(
        admins,
        "New restaurant application",
        f"{application.restaurant_name} applied to join Deliver Eats. Review the application and contact "
        f"{application.owner_name} at {application.owner_email}.",
        sms=False,
        email=True,
        button_label="Review application",
        button_url=f"{settings.FRONTEND_URL.rstrip('/')}/admin/applications",
    )
    return application


@router.get("/admin/restaurant-applications", response_model=List[RestaurantApplicationRead])
def list_restaurant_applications(
    db: Session = Depends(get_db),
    admin=Depends(admin_only),
):
    return db.query(RestaurantApplication).order_by(
        RestaurantApplication.submitted_at.desc()
    ).limit(500).all()


@router.patch("/admin/restaurant-applications/{application_id}", response_model=RestaurantApplicationRead)
def update_restaurant_application(
    application_id: str,
    payload: RestaurantApplicationUpdate,
    db: Session = Depends(get_db),
    admin=Depends(admin_only),
):
    application = db.query(RestaurantApplication).filter(
        RestaurantApplication.id == application_id
    ).first()
    if not application:
        raise HTTPException(status_code=404, detail="Restaurant application not found")

    changes = payload.model_dump(exclude_unset=True)
    if "status" in changes:
        application.status = changes["status"]
        application.reviewed_at = utcnow() if changes["status"] in ("approved", "declined") else None
    if "internal_notes" in changes:
        application.internal_notes = changes["internal_notes"]
    db.commit()
    db.refresh(application)
    return application
