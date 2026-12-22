"""Endpoints and data the Flutter app relies on."""
import pytest
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine


async def _product(client, headers, sku="APP-1", stock=10):
    resp = await client.post("/products", json={
        "sku": sku, "name": f"P {sku}", "price_cents": 5000,
        "cost_cents": 2000, "stock_quantity": stock, "low_stock_threshold": 2,
    }, headers=headers)
    assert resp.status_code == 201, resp.text
    return resp.json()["data"]


async def _client(client, headers, credit=None):
    resp = await client.post("/clients", json={
        "full_name": "Cliente App", "credit_limit_cents": credit,
    }, headers=headers)
    assert resp.status_code == 201, resp.text
    return resp.json()["data"]


async def _role_headers(client, auth_headers, role):
    email = f"{role}_app@test.com"
    await client.post("/users", json={
        "email": email, "password": "Test1234!", "full_name": role, "role": role,
    }, headers=auth_headers)
    resp = await client.post("/auth/login", json={
        "email": email, "password": "Test1234!", "store_slug": "test-store",
    })
    assert resp.status_code == 200, resp.text
    return {"Authorization": f"Bearer {resp.json()['data']['access_token']}"}


@pytest.mark.asyncio
async def test_sale_out_includes_created_at(client, auth_headers):
    p = await _product(client, auth_headers)
    resp = await client.post("/sales", json={
        "items": [{"product_id": p["id"], "quantity": 1}],
        "payment_method": "cash", "payment_amount_cents": 5000,
    }, headers=auth_headers)
    assert resp.status_code == 201, resp.text
    assert resp.json()["data"]["created_at"]
    listed = await client.get("/sales", headers=auth_headers)
    assert listed.json()["data"][0]["created_at"]


@pytest.mark.asyncio
async def test_today_summary(client, auth_headers):
    p = await _product(client, auth_headers, stock=10)
    c = await _client(client, auth_headers)
    paid = await client.post("/sales", json={
        "items": [{"product_id": p["id"], "quantity": 2}],
        "payment_method": "cash", "payment_amount_cents": 10000,
    }, headers=auth_headers)
    assert paid.status_code == 201
    credit = await client.post("/sales", json={
        "client_id": c["id"], "items": [{"product_id": p["id"], "quantity": 1}], "discount_cents": 500,
    }, headers=auth_headers)
    assert credit.status_code == 201
    cancelled = await client.post("/sales", json={
        "client_id": c["id"], "items": [{"product_id": p["id"], "quantity": 1}],
    }, headers=auth_headers)
    await client.post(f"/sales/{cancelled.json()['data']['id']}/cancel", headers=auth_headers)

    resp = await client.get("/finance/today", headers=auth_headers)
    assert resp.status_code == 200, resp.text
    d = resp.json()["data"]
    assert d["sales_count"] == 2
    assert d["cancelled_count"] == 1
    assert d["sales_total_cents"] == 10000 + 4500
    assert d["credit_balance_cents"] == 4500
    assert d["collected_cents"] == 10000
    assert d["gross_profit_cents"] == (10000 - 4000) + (4500 - 2000)
    assert d["pending_debt_cents"] == 4500


@pytest.mark.asyncio
async def test_today_hides_profit_from_cashier(client, auth_headers):
    h = await _role_headers(client, auth_headers, "cashier")
    resp = await client.get("/finance/today", headers=h)
    assert resp.status_code == 200
    assert resp.json()["data"]["gross_profit_cents"] is None


@pytest.mark.asyncio
async def test_seed_creates_bolivian_store(tmp_path, monkeypatch):
    import database
    import scripts.seed as seed_mod
    from models.store import Store

    engine = create_async_engine(f"sqlite+aiosqlite:///{tmp_path / 'seed.db'}")
    factory = async_sessionmaker(engine, class_=AsyncSession, expire_on_commit=False)

    async def _create():
        async with engine.begin() as conn:
            await conn.run_sync(database.Base.metadata.create_all)

    monkeypatch.setattr(seed_mod, "AsyncSessionLocal", factory)
    monkeypatch.setattr(seed_mod, "create_tables", _create)
    await seed_mod.seed()
    from models.sale import SaleItem
    async with factory() as db:
        store = (await db.execute(select(Store))).scalar_one()
        items = (await db.execute(select(SaleItem))).scalars().all()
    await engine.dispose()
    assert store.currency_code == "BOB"
    assert store.timezone == "America/La_Paz"
    assert items and all(i.unit_cost_cents is not None for i in items)


@pytest.mark.asyncio
@pytest.mark.parametrize("field,value", [
    ("owner_password", "corta1"),
    ("store_slug", "Mi Tienda"),
    ("store_slug", "-tienda"),
])
async def test_register_store_rejects_weak_password_and_bad_slug(client, field, value):
    payload = {
        "store_name": "Tienda", "store_slug": "tienda-ok",
        "owner_email": "dueno@test.com", "owner_password": "Segura123!",
        "owner_full_name": "Dueño",
    }
    payload[field] = value
    resp = await client.post("/auth/register-store", json=payload)
    assert resp.status_code == 422


@pytest.mark.asyncio
async def test_adjust_stock_records_movement_with_reason(client, auth_headers):
    p = await _product(client, auth_headers, sku="ADJ-MOV", stock=10)
    resp = await client.post(f"/products/{p['id']}/adjust-stock", json={
        "quantity_delta": -2, "reason": "Cajas rotas en el depósito",
    }, headers=auth_headers)
    assert resp.status_code == 200, resp.text
    movs = (await client.get(f"/products/{p['id']}/movements", headers=auth_headers)).json()["data"]
    adj = [m for m in movs if m["reason"] == "adjustment"]
    assert len(adj) == 1
    assert adj[0]["quantity_change"] == -2
    assert adj[0]["note"] == "Cajas rotas en el depósito"


@pytest.mark.asyncio
async def test_me_includes_store_name(client, auth_headers, registered_store):
    resp = await client.get("/auth/me", headers=auth_headers)
    assert resp.status_code == 200
    d = resp.json()["data"]
    assert d["store_name"] == registered_store["store_name"]
    assert d["store_slug"] == registered_store["store_slug"]
