"""
Error reports to Sentry (https://sentry.io): when the live site breaks, you get
an email with what went wrong instead of finding out from a customer.

Off until SENTRY_DSN is set. Nothing personal is sent: no passwords, tokens,
cookies, request bodies, or customers' names / emails / phone numbers.
"""
import re
from typing import Optional

from app.core.config import settings
from app.core.locger import logger

_started = False

# Anything that looks like a secret or a person's details is blanked out
_SENSITIVE_KEYS = re.compile(r"pass|token|secret|authorization|cookie|key|signature|email|phone|contact|name|address", re.I)
_EMAIL = re.compile(r"[\w.+-]+@[\w-]+\.[\w.-]+")
_PHONE = re.compile(r"(?<!\d)(?:\+27|0)\d{9}(?!\d)")


def _scrub(value):
    if isinstance(value, dict):
        return {k: ("[removed]" if _SENSITIVE_KEYS.search(str(k)) else _scrub(v)) for k, v in value.items()}
    if isinstance(value, list):
        return [_scrub(v) for v in value]
    if isinstance(value, str):
        return _PHONE.sub("[phone]", _EMAIL.sub("[email]", value))
    return value


def _before_send(event: dict, hint) -> Optional[dict]:
    request = event.get("request") or {}
    request.pop("data", None)          # request bodies can hold passwords and addresses
    request.pop("cookies", None)
    if "headers" in request:
        request["headers"] = _scrub(request["headers"])
    if "query_string" in request:
        request["query_string"] = _PHONE.sub("[phone]", _EMAIL.sub("[email]", str(request["query_string"])))
    event["request"] = request
    # who it happened to: the account id only (to find the order), never their details
    user = event.get("user") or {}
    event["user"] = {"id": user["id"]} if user.get("id") else {}
    for key in ("extra", "contexts"):
        if key in event:
            event[key] = _scrub(event[key])
    for crumb in (event.get("breadcrumbs") or {}).get("values", []):
        if "message" in crumb and crumb["message"]:
            crumb["message"] = _scrub(crumb["message"])
        if "data" in crumb:
            crumb["data"] = _scrub(crumb["data"])
    if "logentry" in event and event["logentry"].get("message"):
        event["logentry"]["message"] = _scrub(event["logentry"]["message"])
    for exception in (event.get("exception") or {}).get("values", []):
        if exception.get("value"):
            exception["value"] = _scrub(exception["value"])
    return event


def start(component: str) -> bool:
    """Call once at start-up (component: "api" or "worker"). Returns True when reports are on."""
    global _started
    if _started or not settings.SENTRY_DSN:
        return _started
    try:
        import sentry_sdk
        sentry_sdk.init(
            dsn=settings.SENTRY_DSN,
            environment=settings.ENV,
            release=settings.APP_VERSION,
            server_name=component,
            send_default_pii=False,                       # no IP addresses, cookies or user details
            # never send the values inside the failing function: they can be a
            # customer's address, phone number or an order (only the code lines go)
            include_local_variables=False,
            traces_sample_rate=settings.SENTRY_TRACES_SAMPLE_RATE,
            before_send=_before_send,
            # FastAPI's own Sentry support reports 500 errors only: "wrong password",
            # "not found" and other 4xx answers are normal and are not sent
        )
        sentry_sdk.set_tag("component", component)
        _started = True
        logger.info(f"Sentry error reports are on ({component}, {settings.ENV})")
    except Exception as error:  # a reporting problem must never stop the app
        logger.error(f"Sentry could not start: {error}")
    return _started
