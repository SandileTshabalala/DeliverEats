"""
Sentry error reports: off without a DSN, and nothing personal ever leaves the server.
"""
from app.core import monitoring


def test_off_without_a_dsn(monkeypatch):
    monkeypatch.setattr(monitoring.settings, "SENTRY_DSN", None)
    monkeypatch.setattr(monitoring, "_started", False)
    assert monitoring.start("api") is False


def test_reports_carry_no_personal_details():
    event = {
        "request": {
            "url": "https://order.example.co.za/api/v1/orders/",
            "data": {"password": "hunter22", "address": "12 Vilakazi St"},
            "cookies": {"refresh_token": "abc"},
            "headers": {"Authorization": "Bearer eyJhbGci", "User-Agent": "Android", "Cookie": "refresh_token=abc"},
            "query_string": "email=thandi@example.com&phone=0721234567",
        },
        "user": {"id": "user-1", "email": "thandi@example.com", "ip_address": "1.2.3.4"},
        "extra": {"customer_phone": "0721234567", "note": "call +27721234567 or mail sipho@example.com", "count": 3},
        "breadcrumbs": {"values": [{"message": "sent SMS to 0821234567", "data": {"token": "xyz", "status": 200}}]},
        "exception": {"values": [{"type": "ValueError", "value": "bad email thandi@example.com"}]},
        "logentry": {"message": "Order for 0731234567 failed"},
    }
    clean = monitoring._before_send(event, None)
    text = repr(clean)
    for secret in ("hunter22", "Vilakazi", "eyJhbGci", "refresh_token=abc", "thandi@example.com",
                   "0721234567", "+27721234567", "sipho@example.com", "0821234567", "xyz", "0731234567", "1.2.3.4"):
        assert secret not in text, secret
    assert clean["user"] == {"id": "user-1"}                      # enough to find the order, nothing more
    assert clean["request"]["headers"]["User-Agent"] == "Android"  # harmless context is kept
    assert clean["extra"]["count"] == 3
    assert clean["breadcrumbs"]["values"][0]["data"]["status"] == 200
