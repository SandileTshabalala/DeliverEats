"""
Restaurant deals:
  * the owner creates them; staff and other restaurants cannot
  * percent off, rands off, free delivery; automatic or with a code
  * minimum order, dates, a use limit and once per customer are all enforced
  * the server works out the discount; the order, invoice and quote agree
  * the best automatic deal wins; a typed code beats automatic deals
  * a cancelled order gives the use back
"""
from datetime import date, timedelta
from decimal import Decimal

import pytest

world = {}


@pytest.fixture(scope="module", autouse=True)
def setup(client, admin, login):
    restaurant_id = admin.post("/admin/restaurants", json={
        "name": "Deals Kitchen", "address": "1 Promo Rd", "admin_email": "deals.owner@example.com",
        "admin_password": "password123", "admin_name": "Thandi", "admin_sur_name": "D", "admin_contact_number": "0897770001",
    }).json()["id"]
    plan_id = admin.post("/admin/billing/plans", json={"name": "Deals plan", "price": "150.00"}).json()["id"]
    admin.post(f"/admin/billing/restaurants/{restaurant_id}/payments", json={"plan_id": plan_id})
    owner = login("deals.owner@example.com")
    item = owner.post(f"/menus/restaurant/{restaurant_id}/items", json={"name": "Platter", "price": "100.00"}).json()["id"]
    for n in (1, 2):
        client.post("/api/v1/auth/register", json={"email": f"deals.customer{n}@example.com", "password": "password123",
                                                   "name": f"Buyer{n}", "sur_name": "C", "contact_number": f"089777000{n + 1}"})
    world.update(restaurant=restaurant_id, owner=owner, item=item,
                 c1=login("deals.customer1@example.com"), c2=login("deals.customer2@example.com"))


def basket(quantity=1, code=None):
    body = {"restaurant_id": world["restaurant"], "items": [{"menu_item_id": world["item"], "quantity": quantity}]}
    if code is not None:
        body["promo_code"] = code
    return body


def quote(customer, quantity=1, code=None):
    return customer.post("/orders/quote", json=basket(quantity, code))


def create(**fields):
    response = world["owner"].post("/manage/promotions", json=fields)
    assert response.status_code == 201, response.text
    return response.json()


def switch_off(promotion):
    world["owner"].put(f"/manage/promotions/{promotion['id']}", json={**_editable(promotion), "is_active": False})


def _editable(p):
    return {k: p[k] for k in ("title", "kind", "value", "code", "min_order", "starts_on", "ends_on", "max_uses", "once_per_customer", "is_active")}


def test_only_the_owner_manages_deals(client, login, admin):
    assert world["c1"].post("/manage/promotions", json={"title": "Hack", "kind": "percent", "value": 90}).status_code == 403
    assert world["c1"].get("/manage/promotions").status_code == 403
    bad = world["owner"].post("/manage/promotions", json={"title": "Too much", "kind": "percent", "value": 95})
    assert bad.status_code == 422
    bad_code = world["owner"].post("/manage/promotions", json={"title": "Code", "kind": "amount", "value": 5, "code": "no!"})
    assert bad_code.status_code == 422


def test_automatic_percent_deal_and_it_shows_on_the_card(client):
    deal = create(title="Weekend special", kind="percent", value=10)
    assert deal["summary"] == "10% off" and deal["is_running"] is True and deal["code"] is None

    q = quote(world["c1"], 2).json()
    assert Decimal(str(q["subtotal"])) == Decimal("200.00")
    assert Decimal(str(q["discount"])) == Decimal("20.00")
    assert q["promotion_title"] == "Weekend special"
    assert Decimal(str(q["total"])) == Decimal("180.00") + Decimal(str(q["delivery_fee"]))

    card = next(r for r in client.get("/api/v1/restaurant/").json() if r["id"] == world["restaurant"])
    assert card["deals"] == [{"title": "Weekend special", "summary": "10% off", "ends_at": None}]
    switch_off(deal)
    card = next(r for r in client.get("/api/v1/restaurant/").json() if r["id"] == world["restaurant"])
    assert card["deals"] == []


def test_code_minimum_order_and_the_order_keeps_the_deal():
    create(title="R30 off big orders", kind="amount", value=30, code="kasi 30", min_order=150)

    assert quote(world["c1"], 1, "NOPE").json()["detail"] == "That promo code is not valid at this restaurant."
    too_small = quote(world["c1"], 1, "KASI30")
    assert too_small.status_code == 400 and "over R150" in too_small.json()["detail"]

    q = quote(world["c1"], 2, "kasi30").json()          # typed in lowercase: still found
    assert Decimal(str(q["discount"])) == Decimal("30.00") and q["promo_code"] == "KASI30"

    order = world["c1"].post("/orders/", json=basket(2, "KASI30")).json()
    assert Decimal(str(order["discount_amount"])) == Decimal("30.00")
    assert order["promo_code"] == "KASI30" and order["promotion_title"] == "R30 off big orders"
    assert Decimal(str(order["total_amount"])) == Decimal(str(q["total"]))
    world["kasi_order"] = order["id"]

    invoice = world["owner"].get(f"/manage/orders/{order['id']}/invoice.pdf")
    assert invoice.status_code == 200 and invoice.content.startswith(b"%PDF")


def test_free_delivery_and_the_best_automatic_deal_wins():
    assert world["owner"].put("/manage/delivery-settings", json={"base_fee": "25.00"}).status_code == 200
    small = create(title="R5 off", kind="amount", value=5)
    free = create(title="Free delivery", kind="free_delivery", value=0)

    q = quote(world["c2"], 1).json()
    assert q["promotion_title"] == "Free delivery"                     # saves R25, more than R5
    assert Decimal(str(q["delivery_fee"])) == 0 and Decimal(str(q["discount"])) == 0
    assert Decimal(str(q["total"])) == Decimal("100.00")

    big = create(title="R40 off", kind="amount", value=40)
    assert quote(world["c2"], 1).json()["promotion_title"] == "R40 off"  # now R40 beats R25
    for deal in (small, free, big):
        switch_off(deal)
    assert world["owner"].put("/manage/delivery-settings", json={"base_fee": "0"}).status_code == 200


def test_basket_says_how_much_more_for_a_deal():
    assert world["owner"].put("/manage/delivery-settings", json={"base_fee": "25.00"}).status_code == 200
    free_over = create(title="Big order treat", kind="free_delivery", value=0, min_order=250)

    q = quote(world["c1"], 2).json()                                 # R200 of food
    assert Decimal(str(q["next_deal"]["add"])) == Decimal("50.00")
    assert q["next_deal"]["kind"] == "free_delivery" and q["next_deal"]["title"] == "Big order treat"
    assert Decimal(str(q["delivery_fee"])) == Decimal("25.00")       # not reached yet: still pays delivery

    reached = quote(world["c1"], 3).json()                           # R300: reached, no more nudge
    assert reached["next_deal"] is None and reached["promotion_title"] == "Big order treat"
    assert Decimal(str(reached["delivery_fee"])) == 0

    # a better deal the basket already has: no nudge towards a smaller one
    better = create(title="R40 off", kind="amount", value=40)
    assert quote(world["c1"], 2).json()["next_deal"] is None
    # a typed code decides the deal: no nudge either
    switch_off(better)
    create(title="Coded", kind="amount", value=5, code="SMALL5")
    assert quote(world["c1"], 2, "SMALL5").json()["next_deal"] is None
    switch_off(free_over)
    assert world["owner"].put("/manage/delivery-settings", json={"base_fee": "0"}).status_code == 200


def test_use_limit_once_per_customer_and_cancelling_gives_it_back():
    deal = create(title="First order", kind="amount", value=10, code="FIRST", once_per_customer=True, max_uses=1)

    first = world["c2"].post("/orders/", json=basket(1, "FIRST"))
    assert first.status_code == 200, first.text
    again = quote(world["c2"], 1, "FIRST")
    assert again.status_code == 400 and "already used" in again.json()["detail"]
    used_up = quote(world["c1"], 1, "FIRST")
    assert used_up.status_code == 400 and "used up" in used_up.json()["detail"]

    listed = {p["id"]: p for p in world["owner"].get("/manage/promotions").json()}
    assert listed[deal["id"]]["uses"] == 1

    # the restaurant cancels that order: the use comes back
    assert world["owner"].post(f"/orders/{first.json()['id']}/status", params={"status": "cancelled"}).status_code == 200
    assert quote(world["c1"], 1, "FIRST").status_code == 200


def test_dates_are_respected():
    tomorrow = date.today() + timedelta(days=2)
    create(title="Next week", kind="percent", value=15, code="SOON", starts_on=str(tomorrow))
    assert "not started" in quote(world["c1"], 1, "SOON").json()["detail"]
    old = create(title="Last month", kind="percent", value=15, code="GONE", ends_on=str(date.today() - timedelta(days=3)))
    assert old["is_running"] is False
    assert "ended" in quote(world["c1"], 1, "GONE").json()["detail"]


def test_discount_never_goes_below_zero_and_codes_are_unique():
    create(title="Huge", kind="amount", value=500, code="HUGE")
    q = quote(world["c1"], 1, "HUGE").json()
    assert Decimal(str(q["discount"])) == Decimal("100.00")          # not more than the food
    duplicate = world["owner"].post("/manage/promotions", json={"title": "Again", "kind": "amount", "value": 5, "code": "huge"})
    assert duplicate.status_code == 409


def test_a_used_deal_is_switched_off_not_deleted():
    used = next(p for p in world["owner"].get("/manage/promotions").json() if p["code"] == "KASI30")
    response = world["owner"].delete(f"/manage/promotions/{used['id']}").json()
    assert response["deleted"] is False
    unused = create(title="Never used", kind="percent", value=5, code="UNUSED")
    assert world["owner"].delete(f"/manage/promotions/{unused['id']}").json()["deleted"] is True
    # the order still shows its deal after the deal was switched off
    order = next(o for o in world["c1"].get("/orders/my").json() if o["id"] == world["kasi_order"])
    assert order["promo_code"] == "KASI30"
