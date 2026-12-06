"""
Restaurant subscriptions: the platform's only income.

Order money goes straight to each restaurant. Restaurants pay the platform a
subscription for one of the plans the owner creates in the admin panel, either
through PayFast recurring billing (on the PLATFORM's PayFast account) or by
EFT / cash that the admin records by hand.

Nothing is enforced until the platform owner switches it on (Admin > Subscriptions;
SUBSCRIPTIONS_ENFORCED is only the starting value), so existing restaurants
keep working while plans are being set up.
"""
import calendar
from datetime import datetime, timedelta
from decimal import Decimal
from typing import List, Optional, Tuple

from fastapi import HTTPException
from sqlalchemy import func
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.config import settings
from app.core.locger import logger
from app.models.order import Order
from app.models.restaurant import Restaurant
from app.models.user import User
from app.core.roles import Role
from app.models.subscription import (
    RestaurantSubscription,
    SubscriptionPayment,
    SubscriptionPlan,
    utcnow,
)
from app.services import payfast
from app.services.notification_service import send_notification, notify_many
from app.utils.OrderStatus import OrderStatus

# Effective statuses in which a restaurant is open for business
LIVE_STATUSES = ("trialing", "active", "past_due")

# plan.interval_months -> PayFast "frequency" code
PAYFAST_FREQUENCY = {1: 3, 3: 4, 6: 5, 12: 6}


def add_months(moment: datetime, months: int) -> datetime:
    month_index = moment.month - 1 + months
    year = moment.year + month_index // 12
    month = month_index % 12 + 1
    day = min(moment.day, calendar.monthrange(year, month)[1])
    return moment.replace(year=year, month=month, day=day)


# --------------------------------------------------------------------------
# Reading state
# --------------------------------------------------------------------------
def get_subscription(db: Session, restaurant_id: str) -> Optional[RestaurantSubscription]:
    return db.query(RestaurantSubscription).filter(
        RestaurantSubscription.restaurant_id == restaurant_id
    ).first()


def effective_status(subscription: Optional[RestaurantSubscription], now: Optional[datetime] = None) -> str:
    """
    none | trialing | active | past_due | expired | suspended | cancelled

    past_due = the period has ended but the grace days have not: still open.
    expired  = grace is over as well: closed until a payment arrives.
    """
    if subscription is None:
        return "none"
    if subscription.status in ("suspended", "cancelled"):
        return subscription.status
    now = now or utcnow()
    if now <= subscription.current_period_end:
        return subscription.status
    if now <= subscription.current_period_end + timedelta(days=settings.SUBSCRIPTION_GRACE_DAYS):
        return "past_due"
    return "expired"


def orders_this_month(db: Session, restaurant_id: str) -> int:
    start = utcnow().replace(day=1, hour=0, minute=0, second=0, microsecond=0)
    return db.query(Order).filter(
        Order.restaurant_id == restaurant_id,
        Order.created_at >= start,
        Order.status != OrderStatus.CANCELLED,
    ).count()


# ---------------------------------------------------------------- the on/off switch
# The platform owner turns enforcement on and off in Admin > Subscriptions. The
# SUBSCRIPTIONS_ENFORCED setting is only the starting value until they do.
ENFORCED_KEY = "subscriptions_enforced"
_ENFORCED_TTL = 10.0  # seconds a process trusts its copy (the restaurant list asks per restaurant)
_enforced_cache: dict = {}


def enforced(db: Session) -> bool:
    """Are unpaid restaurants hidden and blocked from taking orders?"""
    import time
    cached = _enforced_cache.get("value")
    if cached is not None and time.monotonic() - cached[1] < _ENFORCED_TTL:
        return cached[0]
    from app.models.platform_setting import PlatformSetting
    row = db.query(PlatformSetting).filter(PlatformSetting.key == ENFORCED_KEY).first()
    value = (row.value == "true") if row and row.value in ("true", "false") else bool(settings.SUBSCRIPTIONS_ENFORCED)
    _enforced_cache["value"] = (value, time.monotonic())
    return value


def set_enforced(db: Session, value: bool) -> bool:
    from app.models.platform_setting import PlatformSetting
    row = db.query(PlatformSetting).filter(PlatformSetting.key == ENFORCED_KEY).first()
    if row:
        row.value = "true" if value else "false"
    else:
        db.add(PlatformSetting(key=ENFORCED_KEY, value="true" if value else "false"))
    db.commit()
    _enforced_cache.clear()
    _invalidate_restaurant_list()  # customers see the change at once
    logger.info(f"Subscriptions enforcement turned {'ON' if value else 'OFF'}")
    return value


def would_close(db: Session) -> List[str]:
    """Restaurants that would disappear for customers if enforcement were on now."""
    names = []
    for restaurant in db.query(Restaurant).filter(Restaurant.is_active == True).order_by(Restaurant.name).all():  # noqa: E712
        if effective_status(get_subscription(db, restaurant.id)) not in LIVE_STATUSES:
            names.append(restaurant.name)
    return names


def is_restaurant_live(db: Session, restaurant: Restaurant) -> bool:
    """Should customers be able to see and order from this restaurant?"""
    if not restaurant.is_active:
        return False
    if not enforced(db):
        return True
    return effective_status(get_subscription(db, restaurant.id)) in LIVE_STATUSES


def ensure_can_take_orders(db: Session, restaurant: Restaurant) -> None:
    """Raise if the restaurant may not receive a new order right now."""
    if not enforced(db):
        return
    subscription = get_subscription(db, restaurant.id)
    if effective_status(subscription) not in LIVE_STATUSES:
        raise HTTPException(status_code=409, detail="This restaurant is not taking orders at the moment")
    limit = subscription.plan.max_orders_per_month if subscription.plan else None
    if limit is not None and orders_this_month(db, restaurant.id) >= limit:
        # Deliberately vague for customers; the restaurant sees the real reason on its dashboard
        raise HTTPException(status_code=409, detail="This restaurant is not taking more orders at the moment")


def describe(db: Session, restaurant: Restaurant) -> dict:
    """Everything the restaurant's billing screen and the admin list need."""
    subscription = get_subscription(db, restaurant.id)
    status = effective_status(subscription)
    plan = subscription.plan if subscription else None
    used = orders_this_month(db, restaurant.id)
    limit = plan.max_orders_per_month if plan else None
    return {
        "restaurant_id": restaurant.id,
        "restaurant_name": restaurant.name,
        "status": status,
        "is_live": is_restaurant_live(db, restaurant),
        "enforced": enforced(db),
        "grace_days": settings.SUBSCRIPTION_GRACE_DAYS,
        "plan": plan,
        "pending_plan": subscription.pending_plan if subscription else None,
        "pending_plan_effective_at": subscription.pending_plan_effective_at if subscription else None,
        "cancel_at_period_end": bool(subscription and subscription.cancel_at_period_end),
        "current_period_end": subscription.current_period_end if subscription else None,
        "auto_renews": bool(subscription and subscription.payfast_token and subscription.status == "active"),
        # A PayFast debit order is running: starting another checkout would charge twice every month
        "recurring_active": bool(subscription and subscription.payfast_token),
        "orders_this_month": used,
        "orders_limit": limit,
        "limit_reached": limit is not None and used >= limit,
        "note": subscription.note if subscription else None,
    }


# --------------------------------------------------------------------------
# Plans (admin)
# --------------------------------------------------------------------------
def list_plans(db: Session, include_inactive: bool = False) -> List[SubscriptionPlan]:
    query = db.query(SubscriptionPlan)
    if not include_inactive:
        query = query.filter(SubscriptionPlan.is_active == True)
    return query.order_by(SubscriptionPlan.sort_order.asc(), SubscriptionPlan.price.asc()).all()


def get_plan(db: Session, plan_id: str) -> SubscriptionPlan:
    plan = db.query(SubscriptionPlan).filter(SubscriptionPlan.id == plan_id).first()
    if not plan:
        raise HTTPException(status_code=404, detail="Plan not found")
    return plan


def create_plan(db: Session, data: dict) -> SubscriptionPlan:
    if db.query(SubscriptionPlan).filter(SubscriptionPlan.name == data["name"]).first():
        raise HTTPException(status_code=400, detail="A plan with that name already exists")
    plan = SubscriptionPlan(**data)
    db.add(plan)
    db.commit()
    db.refresh(plan)
    return plan


def update_plan(db: Session, plan_id: str, data: dict) -> SubscriptionPlan:
    plan = get_plan(db, plan_id)
    if "name" in data and data["name"] != plan.name:
        if db.query(SubscriptionPlan).filter(SubscriptionPlan.name == data["name"]).first():
            raise HTTPException(status_code=400, detail="A plan with that name already exists")
    for key, value in data.items():
        setattr(plan, key, value)
    db.commit()
    db.refresh(plan)
    return plan


def delete_plan(db: Session, plan_id: str) -> str:
    """Delete an unused plan; a plan somebody is (or was) on is only retired."""
    plan = get_plan(db, plan_id)
    in_use = (
        db.query(RestaurantSubscription).filter(RestaurantSubscription.plan_id == plan_id).first()
        or db.query(SubscriptionPayment).filter(SubscriptionPayment.plan_id == plan_id).first()
    )
    if in_use:
        plan.is_active = False
        db.commit()
        return "retired"
    db.delete(plan)
    db.commit()
    return "deleted"


# --------------------------------------------------------------------------
# Changing a restaurant's subscription
# --------------------------------------------------------------------------
def _invalidate_restaurant_list() -> None:
    try:
        from app.core.redis import redis_client
        redis_client.delete("lvovo:restaurants:list")
    except Exception:
        pass


def _notify_platform_admins(db: Session, title: str, message: str) -> None:
    """Put subscription activity in every active platform owner's in-app inbox."""
    admin_ids = [row[0] for row in db.query(User.id).filter(
        User.role == Role.SUPER_ADMIN, User.is_active == True  # noqa: E712
    ).all()]
    notify_many(
        admin_ids, title, message, sms=False, email=False,
        button_label="View subscriptions",
        button_url=f"{settings.FRONTEND_URL.rstrip('/')}/admin/billing",
    )


def extend_subscription(db: Session, restaurant_id: str, plan: SubscriptionPlan, token: Optional[str] = None) -> RestaurantSubscription:
    """A payment arrived: move the paid-until date forward by one billing cycle."""
    now = utcnow()
    subscription = get_subscription(db, restaurant_id)
    if subscription is None:
        subscription = RestaurantSubscription(restaurant_id=restaurant_id, plan_id=plan.id, current_period_end=now)
        db.add(subscription)

    # Paying early (or during a trial) adds to the time already paid for
    start = subscription.current_period_end if subscription.current_period_end and subscription.current_period_end > now else now
    subscription.current_period_end = add_months(start, plan.interval_months)
    subscription.plan_id = plan.id
    subscription.status = "active"
    subscription.pending_plan_id = None
    subscription.pending_plan_effective_at = None
    subscription.cancel_at_period_end = False
    if token:
        subscription.payfast_token = token
    db.commit()
    db.refresh(subscription)
    _invalidate_restaurant_list()

    restaurant = db.query(Restaurant).filter(Restaurant.id == restaurant_id).first()
    if restaurant:
        send_notification(
            restaurant.admin_id, "Subscription payment received",
            f"Thank you. {restaurant.name} is on the {plan.name} plan, paid until "
            f"{subscription.current_period_end:%d %B %Y}.",
            sms=False, email=True,
        )
    return subscription


def send_subscription_reminders(db: Session) -> int:
    """
    Run a few times a day by the scheduler. Each restaurant is told once per
    billing period for each stage: ending soon, overdue (grace days), closed.
    Restaurants on automatic PayFast renewal are not nagged before the due date.
    """
    from app.core.redis import redis_client

    now = utcnow()
    sent = 0
    for subscription in db.query(RestaurantSubscription).all():
        restaurant = subscription.restaurant
        if not restaurant or not restaurant.admin_id or not restaurant.is_active:
            continue
        status = effective_status(subscription, now)
        end = subscription.current_period_end
        days_left = (end - now).days

        stage = text = None
        if status in ("trialing", "active") and 0 <= days_left <= 3 and not subscription.payfast_token:
            what = "free trial" if status == "trialing" else "plan"
            stage, text = "ending", f"Your {what} for {restaurant.name} ends on {end:%d %b}. Pay in Settings to stay open."
        elif status == "past_due":
            stage, text = "overdue", (
                f"Payment for {restaurant.name} is overdue. You will be hidden from customers on "
                f"{end + timedelta(days=settings.SUBSCRIPTION_GRACE_DAYS):%d %b} unless you pay in Settings."
            )
        elif status == "expired":
            stage, text = "closed", f"{restaurant.name} is now hidden from customers because the plan was not paid. Pay in Settings to reopen."
        if not stage:
            continue

        key = f"lvovo:subscription_reminder:{subscription.id}:{end:%Y%m%d}:{stage}"
        try:
            if not redis_client.set(key, "1", nx=True, ex=60 * 60 * 24 * 45):
                continue  # already told about this stage
        except Exception:
            continue  # without Redis we cannot dedupe: better silent than spamming
        send_notification(
            restaurant.admin_id, "Subscription", text, sms=True, email=True,
            button_label="Open settings", button_url=f"{settings.FRONTEND_URL.rstrip('/')}/restaurant/settings",
        )
        sent += 1
    return sent


def ensure_invoice_number(db: Session, payment: SubscriptionPayment) -> None:
    """
    Give a completed payment the next invoice number, once. Numbers follow the
    order payments were completed in, never change and are never reused.
    """
    if payment.status != "completed" or payment.invoice_number:
        return
    from sqlalchemy.exc import IntegrityError
    for _ in range(5):  # two payments completing at the same moment: retry with the next number
        payment.invoice_number = (db.query(func.max(SubscriptionPayment.invoice_number)).scalar() or 0) + 1
        try:
            db.commit()
            return
        except IntegrityError:
            db.rollback()
    raise RuntimeError("Could not assign an invoice number")


def record_manual_payment(db: Session, restaurant: Restaurant, plan_id: str, amount: Optional[Decimal], note: Optional[str]) -> RestaurantSubscription:
    """Admin received an EFT / cash payment outside PayFast."""
    plan = get_plan(db, plan_id)
    payment = SubscriptionPayment(
        restaurant_id=restaurant.id,
        plan_id=plan.id,
        amount=amount if amount is not None else plan.price,
        status="completed",
        method="manual",
        reference=(note or "Recorded by admin")[:250],
    )
    db.add(payment)
    subscription = extend_subscription(db, restaurant.id, plan)
    ensure_invoice_number(db, payment)
    return subscription


def admin_set_subscription(db: Session, restaurant: Restaurant, data: dict) -> RestaurantSubscription:
    """Admin override: put a restaurant on a plan, change status or the paid-until date."""
    subscription = get_subscription(db, restaurant.id)
    plan_id = data.get("plan_id") or (subscription.plan_id if subscription else None)
    if not plan_id:
        raise HTTPException(status_code=400, detail="Choose a plan for this restaurant")
    plan = get_plan(db, plan_id)

    if subscription is None:
        subscription = RestaurantSubscription(
            restaurant_id=restaurant.id,
            plan_id=plan.id,
            status="trialing" if plan.trial_days else "active",
            current_period_end=utcnow() + timedelta(days=plan.trial_days) if plan.trial_days else add_months(utcnow(), plan.interval_months),
        )
        db.add(subscription)

    subscription.plan_id = plan.id
    if "plan_id" in data:
        subscription.pending_plan_id = None
        subscription.pending_plan_effective_at = None
        subscription.cancel_at_period_end = False
    if data.get("stop_recurring"):
        subscription.cancel_at_period_end = True
        subscription.pending_plan_id = None
        subscription.pending_plan_effective_at = None
    if data.get("stop_recurring"):
        # The admin cancelled the debit order on PayFast: the restaurant may now check out again
        subscription.payfast_token = None
    if data.get("status"):
        subscription.status = data["status"]
    if data.get("current_period_end"):
        subscription.current_period_end = data["current_period_end"].replace(tzinfo=None)
    if "note" in data:
        subscription.note = data["note"]
    db.commit()
    db.refresh(subscription)
    _invalidate_restaurant_list()
    return subscription


# --------------------------------------------------------------------------
# Restaurant self-service
# --------------------------------------------------------------------------
def platform_payfast_credentials() -> Optional[payfast.PayFastCredentials]:
    """The PLATFORM's own PayFast account (from the environment): subscriptions are paid into it."""
    if not (settings.PAYFAST_MERCHANT_ID and settings.PAYFAST_MERCHANT_KEY):
        return None
    return payfast.PayFastCredentials(
        merchant_id=settings.PAYFAST_MERCHANT_ID.strip(),
        merchant_key=settings.PAYFAST_MERCHANT_KEY.strip(),
        passphrase=(settings.PAYFAST_PASSPHRASE or "").strip() or None,
        sandbox=settings.PAYFAST_SANDBOX,
    )


def subscribe(db: Session, restaurant: Restaurant, plan_id: str, user) -> dict:
    """
    Restaurant picks a plan.
    - First ever subscription on a plan with trial days: the trial starts, nothing to pay yet.
    - Otherwise: returns a signed PayFast recurring-billing form to post.
    """
    plan = get_plan(db, plan_id)
    if not plan.is_active:
        raise HTTPException(status_code=400, detail="That plan is no longer offered")

    subscription = get_subscription(db, restaurant.id)
    if subscription is not None and subscription.payfast_token:
        raise HTTPException(
            status_code=409,
            detail="Your plan is already paid automatically by PayFast every month. To change plan, contact us "
                   "first so we stop the current debit order and you are not charged twice.",
        )
    if subscription is None and plan.trial_days > 0:
        subscription = RestaurantSubscription(
            restaurant_id=restaurant.id,
            plan_id=plan.id,
            status="trialing",
            current_period_end=utcnow() + timedelta(days=plan.trial_days),
        )
        db.add(subscription)
        db.commit()
        _invalidate_restaurant_list()
        return {"action": "trial_started", "checkout_url": None, "checkout_fields": None}

    if Decimal(plan.price) <= 0:
        extend_subscription(db, restaurant.id, plan)
        _notify_platform_admins(
            db, "Restaurant subscription renewed",
            f"{restaurant.name} renewed on the {plan.name} plan. No payment was due.",
        )
        return {"action": "activated", "checkout_url": None, "checkout_fields": None}

    creds = platform_payfast_credentials()
    frequency = PAYFAST_FREQUENCY.get(plan.interval_months)
    if not creds or not frequency:
        raise HTTPException(
            status_code=503,
            detail="Online subscription payment is not available yet. Please contact us to pay by EFT."
        )

    payment = SubscriptionPayment(
        restaurant_id=restaurant.id, plan_id=plan.id, amount=plan.price, status="pending", method="payfast"
    )
    db.add(payment)
    db.commit()
    db.refresh(payment)

    frontend = settings.FRONTEND_URL.rstrip("/")
    api = settings.PUBLIC_API_URL.rstrip("/")
    url, fields = payfast.build_checkout(
        creds,
        payment_id=payment.id,
        amount=plan.price,
        item_name=f"{plan.name} plan - {restaurant.name}",
        item_description=f"Subscription billed every {plan.interval_months} month(s)",
        return_url=f"{frontend}/restaurant/payment?status=success",
        cancel_url=f"{frontend}/restaurant/payment?status=cancelled",
        notify_url=f"{api}{settings.API_V1_STR}/billing/payfast/notify",
        name_first=user.name,
        name_last=user.sur_name,
        email_address=user.email,
        order_id=restaurant.id,
        extra_fields={
            "subscription_type": "1",  # recurring
            "recurring_amount": payfast.format_amount(plan.price),
            "frequency": str(frequency),
            "cycles": "0",  # until cancelled
        },
    )
    return {"action": "checkout", "checkout_url": url, "checkout_fields": fields}


def change_plan(db: Session, restaurant: Restaurant, plan_id: str) -> dict:
    """Schedule plan changes for the next paid-through date; update PayFast when recurring."""
    subscription = get_subscription(db, restaurant.id)
    if not subscription:
        raise HTTPException(status_code=400, detail="Start a plan before scheduling a plan change")
    if subscription.cancel_at_period_end:
        raise HTTPException(status_code=409, detail="Renewal is cancelled. Choose a plan again after this paid period ends.")
    if subscription.current_period_end <= utcnow():
        raise HTTPException(status_code=409, detail="Your current period has ended. Choose a plan to renew your subscription.")
    if effective_status(subscription) not in ("trialing", "active", "past_due"):
        raise HTTPException(status_code=409, detail="Your current plan has ended. Choose a plan to restart your subscription.")

    plan = get_plan(db, plan_id)
    if not plan.is_active:
        raise HTTPException(status_code=400, detail="That plan is no longer offered")
    effective_at = subscription.current_period_end

    if subscription.payfast_token:
        if Decimal(plan.price) <= 0:
            raise HTTPException(status_code=400, detail="Cancel your paid renewal first. You can choose a no-cost plan when the current period ends.")
        creds = platform_payfast_credentials()
        frequency = PAYFAST_FREQUENCY.get(plan.interval_months)
        if not creds or not frequency:
            raise HTTPException(status_code=503, detail="PayFast subscription changes are not available right now")
        try:
            payfast.update_recurring_subscription(
                creds,
                subscription.payfast_token,
                amount_cents=int((Decimal(plan.price) * 100).quantize(Decimal("1"))),
                frequency=frequency,
                run_date=effective_at.date().isoformat(),
            )
        except payfast.PayFastApiError as exc:
            logger.warning(f"Could not schedule PayFast plan change for {restaurant.id}: {exc}")
            raise HTTPException(status_code=502, detail="PayFast could not schedule this plan change. Please try again or contact support.")

    if plan.id == subscription.plan_id:
        subscription.pending_plan_id = None
        subscription.pending_plan_effective_at = None
    else:
        subscription.pending_plan_id = plan.id
        subscription.pending_plan_effective_at = effective_at
    db.commit()
    db.refresh(subscription)
    if plan.id != subscription.plan_id:
        _notify_platform_admins(
            db, "Restaurant plan change scheduled",
            f"{restaurant.name} scheduled a change from {subscription.plan.name} to {plan.name}, "
            f"effective {effective_at:%d %b %Y}.",
        )
    return describe(db, restaurant)


def cancel_renewal(db: Session, restaurant: Restaurant) -> dict:
    """Stop PayFast renewal now while honoring access through the paid-through date."""
    subscription = get_subscription(db, restaurant.id)
    if not subscription:
        raise HTTPException(status_code=400, detail="There is no active plan to cancel")
    if subscription.cancel_at_period_end:
        return describe(db, restaurant)
    if effective_status(subscription) not in ("trialing", "active", "past_due"):
        raise HTTPException(status_code=409, detail="Your current plan has already ended")

    if subscription.payfast_token:
        creds = platform_payfast_credentials()
        if not creds:
            raise HTTPException(status_code=503, detail="PayFast subscription management is not available right now")
        try:
            payfast.cancel_recurring_subscription(creds, subscription.payfast_token)
        except payfast.PayFastApiError as exc:
            logger.warning(f"Could not cancel PayFast renewal for {restaurant.id}: {exc}")
            raise HTTPException(status_code=502, detail="PayFast could not cancel renewal. Please try again or contact support.")

    subscription.payfast_token = None
    subscription.pending_plan_id = None
    subscription.pending_plan_effective_at = None
    subscription.cancel_at_period_end = True
    db.commit()
    db.refresh(subscription)
    _notify_platform_admins(
        db, "Restaurant renewal cancelled",
        f"{restaurant.name} cancelled renewal for its {subscription.plan.name} plan. "
        f"Access remains active through {subscription.current_period_end:%d %b %Y}.",
    )
    return describe(db, restaurant)


def handle_subscription_itn(db: Session, pairs: List[Tuple[str, str]], remote_ip: Optional[str]) -> None:
    """
    PayFast notification for a subscription charge: the first payment and every
    automatic renewal after it (renewals reuse the first payment's m_payment_id).
    """
    data = dict(pairs)
    first = db.query(SubscriptionPayment).filter(SubscriptionPayment.id == data.get("m_payment_id")).first()
    if not first:
        logger.warning(f"Subscription ITN for unknown payment {data.get('m_payment_id')!r}")
        return

    creds = platform_payfast_credentials()
    if not creds:
        logger.error("Subscription ITN received but the platform PayFast account is not configured")
        return

    subscription = get_subscription(db, first.restaurant_id)
    renewal = bool(
        first.status == "completed" and subscription and subscription.payfast_token
        and subscription.payfast_token == data.get("token")
    )
    charged_plan = subscription.pending_plan if renewal and subscription.pending_plan else first.plan
    expected_amount = charged_plan.price if renewal else first.amount
    ok, reason = payfast.validate_itn(
        creds, pairs, expected_amount=expected_amount, remote_ip=remote_ip, check_source_ip=not creds.sandbox
    )
    if not ok:
        logger.warning(f"Subscription ITN rejected for payment {first.id}: {reason}")
        return

    status = (data.get("payment_status") or "").upper()
    pf_payment_id = data.get("pf_payment_id")

    if status == "COMPLETE":
        # Two notifications for the same charge can arrive at the same moment: handle them one at a time
        first = db.query(SubscriptionPayment).filter(SubscriptionPayment.id == first.id).with_for_update().one()
        # PayFast repeats notifications: each real charge has its own pf_payment_id
        if pf_payment_id and db.query(SubscriptionPayment).filter(
            SubscriptionPayment.reference == pf_payment_id, SubscriptionPayment.status == "completed"
        ).first():
            return
        previous_plan_name = subscription.plan.name if subscription and subscription.plan else None
        previous_plan_id = subscription.plan_id if subscription else None
        previous_plan_price = Decimal(subscription.plan.price) if subscription and subscription.plan else None
        restaurant = db.query(Restaurant).filter(Restaurant.id == first.restaurant_id).first()
        if first.status == "pending":
            first.status = "completed"
            first.reference = pf_payment_id
            charged = first
        else:
            charged = SubscriptionPayment(
                restaurant_id=first.restaurant_id, plan_id=charged_plan.id,
                amount=Decimal(data.get("amount_gross") or charged_plan.price),
                status="completed", method="payfast", parent_id=first.id, reference=pf_payment_id,
            )
            db.add(charged)
        try:
            db.commit()
        except IntegrityError:
            # the database already holds this pf_payment_id (unique): a repeat, nothing more to do
            db.rollback()
            return
        ensure_invoice_number(db, charged)
        extend_subscription(db, first.restaurant_id, charged_plan, token=data.get("token"))
        if restaurant:
            if previous_plan_id and previous_plan_id != charged_plan.id:
                title = "Restaurant plan upgraded" if previous_plan_price is not None and Decimal(charged_plan.price) > previous_plan_price else "Restaurant plan changed"
                message = f"{restaurant.name} changed from {previous_plan_name} to {charged_plan.name}. Payment of R{charged.amount} was received."
            elif previous_plan_id:
                title = "Restaurant subscription renewed"
                message = f"{restaurant.name} renewed its {charged_plan.name} plan. Payment of R{charged.amount} was received."
            else:
                title = "Restaurant subscription started"
                message = f"{restaurant.name} started the {charged_plan.name} plan. Payment of R{charged.amount} was received."
            _notify_platform_admins(db, title, message)
    elif status in ("FAILED", "CANCELLED"):
        if first.status == "pending":
            first.status = "failed"
            db.commit()
        if status == "CANCELLED":
            # Recurring billing was cancelled at PayFast: stays open until the paid period ends
            subscription = get_subscription(db, first.restaurant_id)
            if subscription and subscription.payfast_token == data.get("token"):
                subscription.payfast_token = None
                subscription.cancel_at_period_end = True
                subscription.pending_plan_id = None
                subscription.pending_plan_effective_at = None
                db.commit()
                restaurant = db.query(Restaurant).filter(Restaurant.id == first.restaurant_id).first()
                if restaurant:
                    _notify_platform_admins(
                        db, "Restaurant renewal cancelled",
                        f"PayFast cancelled {restaurant.name}'s renewal. Access remains active through "
                        f"{subscription.current_period_end:%d %b %Y}.",
                    )
