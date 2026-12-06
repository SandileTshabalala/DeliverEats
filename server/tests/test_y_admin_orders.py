"""
Admin > Orders: the platform owner finds any order to handle a complaint.
  * search by order number, customer name / phone / email, restaurant
  * filter by status and "refund due"
  * full details: contacts, items with picks, every payment attempt
  * cancel with a reason (a paid order is flagged for a refund), print the invoice
  * nobody else can use it
"""
import pytest

from app.models.payment import Payment
from app.models.payment_provider import PaymentProvider
from app.services import order_service, payment_service
from app.utils.PaymentStatus import PaymentStatus

world = {}


@pytest.fixture(scope="module", autouse=True)
def setup(client, admin, login):
    restaurant_id = admin.post("/admin/restaurants", json={
        "name": "Complaint Kitchen", "address": "1 Help Rd", "admin_email": "complaint.owner@example.com",
        "admin_password": "password123", "admin_name": "Mpho", "admin_sur_name": "K", "admin_contact_number": "0896660001",
    }).json()["id"]
    plan_id = admin.post("/admin/billing/plans", json={"name": "Complaint plan", "price": "150.00"}).json()["id"]
    admin.post(f"/admin/billing/restaurants/{restaurant_id}/payments", json={"plan_id": plan_id})
    owner = login("complaint.owner@example.com")
    item = owner.post(f"/menus/restaurant/{restaurant_id}/items", json={"name": "Mogodu", "price": "70.00"}).json()["id"]
    client.post("/api/v1/auth/register", json={"email": "angry.customer@example.com", "password": "password123",
                                               "name": "Nomsa", "sur_name": "Dlamini", "contact_number": "072 666 0002"})
    customer = login("angry.customer@example.com")
    first = customer.post("/orders/", json={"restaurant_id": restaurant_id, "items": [{"menu_item_id": item, "quantity": 2}]}).json()["id"]
    second = customer.post("/orders/", json={"restaurant_id": restaurant_id, "items": [{"menu_item_id": item, "quantity": 1}]}).json()["id"]
    world.update(restaurant=restaurant_id, owner=owner, customer=customer, first=first, second=second)


@pytest.fixture
def quiet(monkeypatch):
    for module in (payment_service, order_service):
        monkeypatch.setattr(module, "send_notification", lambda *a, **k: None)
    monkeypatch.setattr(payment_service, "notify_restaurant_of_new_order", lambda order: None)


def ids(response):
    assert response.status_code == 200, response.text
    return [o["id"] for o in response.json()["orders"]]


def test_find_by_order_number_customer_phone_email_and_restaurant(admin):
    ref = "#" + world["first"][:8].upper()
    assert ids(admin.get("/admin/orders", params={"q": ref})) == [world["first"]]
    for q in ("Nomsa Dlamini", "angry.customer@", "0726660002", "072 666 0002", "complaint kitchen"):
        found = ids(admin.get("/admin/orders", params={"q": q}))
        assert world["first"] in found and world["second"] in found, q
    assert ids(admin.get("/admin/orders", params={"q": "nobody-like-this"})) == []


def test_details_show_contacts_lines_and_payments(admin, db, quiet):
    provider = db.query(PaymentProvider).filter(PaymentProvider.provider_name == "payfast").one()
    payment = Payment(order_id=world["first"], provider_id=provider.id, amount=140, status=PaymentStatus.PENDING, reference="pf-admin")
    db.add(payment); db.commit()
    payment_service.mark_payment_completed(db, payment, reference="pf-admin")

    detail = admin.get(f"/admin/orders/{world['first']}").json()
    assert detail["customer"]["phone"] == "072 666 0002" and detail["customer"]["email"] == "angry.customer@example.com"
    assert detail["restaurant"]["name"] == "Complaint Kitchen" and detail["restaurant"]["phone"] == "0896660001"
    assert detail["lines"][0]["name"] == "Mogodu" and detail["lines"][0]["quantity"] == 2
    assert detail["payments"][0]["reference"] == "pf-admin" and detail["payments"][0]["status"] == "completed"
    assert detail["payment_status"] == "completed"


def test_cancel_with_reason_flags_the_refund(admin, quiet):
    assert admin.post(f"/admin/orders/{world['first']}/cancel", json={"reason": ""}).status_code == 422
    cancelled = admin.post(f"/admin/orders/{world['first']}/cancel", json={"reason": "Customer waited 2 hours"})
    assert cancelled.status_code == 200, cancelled.text
    body = cancelled.json()
    assert body["status"] == "cancelled" and body["refund_due"] is True
    assert body["payments"][0]["needs_refund"] is True

    assert world["first"] in ids(admin.get("/admin/orders", params={"refund_due": True}))
    assert world["second"] not in ids(admin.get("/admin/orders", params={"refund_due": True}))
    assert world["first"] in ids(admin.get("/admin/orders", params={"status": "cancelled", "q": "Nomsa"}))
    assert world["second"] not in ids(admin.get("/admin/orders", params={"status": "cancelled", "q": "Nomsa"}))


def test_invoice_and_paging(admin):
    invoice = admin.get(f"/admin/orders/{world['second']}/invoice.pdf")
    assert invoice.status_code == 200 and invoice.content.startswith(b"%PDF")
    page = admin.get("/admin/orders", params={"limit": 1}).json()
    assert len(page["orders"]) == 1 and page["total"] >= 2


def test_only_the_platform_admin(admin):
    assert world["owner"].get("/admin/orders").status_code == 403
    assert world["customer"].get(f"/admin/orders/{world['second']}").status_code == 403
    assert world["customer"].post(f"/admin/orders/{world['second']}/cancel", json={"reason": "please"}).status_code == 403
    assert admin.get("/admin/orders/not-an-order").status_code == 404
