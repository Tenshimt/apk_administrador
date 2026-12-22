from datetime import datetime, time, timedelta, timezone
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from config import get_settings
from models.client import Client
from models.finance import Expense
from models.product import Product
from models.sale import Payment, Sale, SaleItem, SaleStatus
from models.store import Store
from models.supplier import PurchaseOrder
from models.user import User, UserRole
from schemas.finance import ExpenseCreate

settings = get_settings()


class FinanceService:
    def __init__(self, db: AsyncSession, store_id: str, current_user: User | None = None) -> None:
        self.db = db
        self.store_id = store_id
        self.user = current_user

    async def get_dashboard(self, period_days: int = 30) -> dict:
        now = datetime.now(timezone.utc)
        from datetime import timedelta

        since = now - timedelta(days=period_days)

        revenue_q = select(func.coalesce(func.sum(Payment.amount_cents), 0)).where(
            Payment.store_id == self.store_id, Payment.created_at >= since
        )
        revenue = (await self.db.execute(revenue_q)).scalar_one()

        expenses_q = select(func.coalesce(func.sum(Expense.amount_cents), 0)).where(
            Expense.store_id == self.store_id,
            Expense.is_active.is_(True),
            Expense.created_at >= since,
        )
        expenses = (await self.db.execute(expenses_q)).scalar_one()

        sales_q = select(func.count()).where(
            Sale.store_id == self.store_id,
            Sale.is_active.is_(True),
            Sale.created_at >= since,
        )
        sales_count = (await self.db.execute(sales_q)).scalar_one()

        debt_q = select(func.coalesce(func.sum(Client.debt_cents), 0)).where(
            Client.store_id == self.store_id, Client.is_active.is_(True)
        )
        pending_debt = (await self.db.execute(debt_q)).scalar_one()

        low_stock_q = select(func.count()).where(
            Product.store_id == self.store_id,
            Product.is_active.is_(True),
            Product.stock_quantity <= Product.low_stock_threshold,
        )
        low_stock_count = (await self.db.execute(low_stock_q)).scalar_one()

        # Accounts payable: sum of unpaid PO balances
        ap_q = select(
            func.coalesce(func.sum(PurchaseOrder.total_cents - PurchaseOrder.paid_cents), 0)
        ).where(
            PurchaseOrder.store_id == self.store_id,
            PurchaseOrder.is_active.is_(True),
        )
        accounts_payable = (await self.db.execute(ap_q)).scalar_one()

        return {
            "period_label": f"Last {period_days} days",
            "revenue_cents": revenue,
            "expenses_cents": expenses,
            "profit_cents": revenue - expenses,
            "sales_count": sales_count,
            "pending_debt_cents": pending_debt,
            "low_stock_count": low_stock_count,
            "accounts_receivable_cents": pending_debt,
            "accounts_payable_cents": accounts_payable,
            "top_products": [],
        }

    async def _store_zone(self) -> ZoneInfo:
        tz_name = (await self.db.execute(select(Store.timezone).where(Store.id == self.store_id))).scalar_one_or_none()
        try:
            return ZoneInfo(tz_name or "UTC")
        except (ZoneInfoNotFoundError, ValueError):
            return ZoneInfo("UTC")

    async def get_today(self) -> dict:
        tz = await self._store_zone()
        local_date = datetime.now(tz).date()
        start = datetime.combine(local_date, time.min, tzinfo=tz).astimezone(timezone.utc)
        end = start + timedelta(days=1)

        sales = (await self.db.execute(
            select(Sale.id, Sale.status, Sale.total_cents, Sale.paid_cents, Sale.discount_cents).where(
                Sale.store_id == self.store_id,
                Sale.is_active.is_(True),
                Sale.created_at >= start,
                Sale.created_at < end,
            )
        )).all()
        valid = [s for s in sales if s.status != SaleStatus.cancelled]
        valid_ids = [s.id for s in valid]

        cogs = 0
        items_total = 0
        if valid_ids:
            items = (await self.db.execute(
                select(SaleItem.total_cents, SaleItem.unit_cost_cents, SaleItem.quantity).where(
                    SaleItem.sale_id.in_(valid_ids)
                )
            )).all()
            for it in items:
                items_total += it.total_cents
                if it.unit_cost_cents is not None:
                    cogs += int(round(it.unit_cost_cents * it.quantity))
        sale_discounts = sum(s.discount_cents for s in valid)

        collected = (await self.db.execute(
            select(func.coalesce(func.sum(Payment.amount_cents), 0)).where(
                Payment.store_id == self.store_id,
                Payment.created_at >= start,
                Payment.created_at < end,
            )
        )).scalar_one()

        expenses = (await self.db.execute(
            select(func.coalesce(func.sum(Expense.amount_cents), 0)).where(
                Expense.store_id == self.store_id,
                Expense.is_active.is_(True),
                Expense.created_at >= start,
                Expense.created_at < end,
            )
        )).scalar_one()

        pending_debt = (await self.db.execute(
            select(func.coalesce(func.sum(Client.debt_cents), 0)).where(
                Client.store_id == self.store_id, Client.is_active.is_(True)
            )
        )).scalar_one()

        low_stock_count = (await self.db.execute(
            select(func.count()).where(
                Product.store_id == self.store_id,
                Product.is_active.is_(True),
                Product.stock_quantity <= Product.low_stock_threshold,
            )
        )).scalar_one()

        can_see_profit = self.user is not None and self.user.role in (UserRole.owner, UserRole.admin)
        gross_profit = items_total - sale_discounts - cogs

        return {
            "date": local_date.isoformat(),
            "timezone": str(tz.key),
            "sales_count": len(valid),
            "cancelled_count": len(sales) - len(valid),
            "sales_total_cents": sum(s.total_cents for s in valid),
            "credit_balance_cents": sum(s.total_cents - s.paid_cents for s in valid),
            "collected_cents": collected,
            "expenses_cents": expenses,
            "gross_profit_cents": gross_profit if can_see_profit else None,
            "pending_debt_cents": pending_debt,
            "low_stock_count": low_stock_count,
        }

    async def create_expense(self, data: ExpenseCreate) -> Expense:
        if data.client_generated_id:
            result = await self.db.execute(
                select(Expense).where(
                    Expense.client_generated_id == data.client_generated_id,
                    Expense.store_id == self.store_id,
                )
            )
            if existing := result.scalar_one_or_none():
                return existing

        expense = Expense(
            **data.model_dump(),
            store_id=self.store_id,
            recorded_by_id=self.user.id if self.user else None,
        )
        self.db.add(expense)
        await self.db.flush()
        return expense

    async def get_cashflow(self, from_date: datetime, to_date: datetime) -> dict:
        revenue_q = select(func.coalesce(func.sum(Payment.amount_cents), 0)).where(
            Payment.store_id == self.store_id,
            Payment.created_at >= from_date,
            Payment.created_at <= to_date,
        )
        revenue = (await self.db.execute(revenue_q)).scalar_one()

        expenses_q = select(func.coalesce(func.sum(Expense.amount_cents), 0)).where(
            Expense.store_id == self.store_id,
            Expense.is_active.is_(True),
            Expense.created_at >= from_date,
            Expense.created_at <= to_date,
        )
        expenses = (await self.db.execute(expenses_q)).scalar_one()

        return {
            "from_date": from_date,
            "to_date": to_date,
            "revenue_cents": revenue,
            "expenses_cents": expenses,
            "net_cents": revenue - expenses,
            "by_day": [],
        }

    async def get_profit_loss(self, from_date: datetime, to_date: datetime) -> dict:
        # Revenue: sum of sale items sold in period
        revenue_q = select(
            func.coalesce(func.sum(SaleItem.total_cents), 0)
        ).join(Sale, SaleItem.sale_id == Sale.id).where(
            Sale.store_id == self.store_id,
            Sale.is_active.is_(True),
            Sale.created_at >= from_date,
            Sale.created_at <= to_date,
            Sale.status.in_([SaleStatus.completed, SaleStatus.partial]),
        )
        revenue = (await self.db.execute(revenue_q)).scalar_one()

        # COGS: unit_cost_cents * quantity per item
        cogs_q = select(
            func.coalesce(
                func.sum(SaleItem.unit_cost_cents * SaleItem.quantity), 0
            )
        ).join(Sale, SaleItem.sale_id == Sale.id).where(
            Sale.store_id == self.store_id,
            Sale.is_active.is_(True),
            Sale.created_at >= from_date,
            Sale.created_at <= to_date,
            Sale.status.in_([SaleStatus.completed, SaleStatus.partial]),
            SaleItem.unit_cost_cents.isnot(None),
        )
        cogs = (await self.db.execute(cogs_q)).scalar_one()

        expenses_q = select(func.coalesce(func.sum(Expense.amount_cents), 0)).where(
            Expense.store_id == self.store_id,
            Expense.is_active.is_(True),
            Expense.created_at >= from_date,
            Expense.created_at <= to_date,
        )
        expenses = (await self.db.execute(expenses_q)).scalar_one()

        gross_profit = revenue - cogs
        net_profit = gross_profit - expenses

        return {
            "from_date": from_date,
            "to_date": to_date,
            "revenue_cents": revenue,
            "cogs_cents": cogs,
            "gross_profit_cents": gross_profit,
            "expenses_cents": expenses,
            "net_profit_cents": net_profit,
        }

    async def list_expenses(
        self, limit: int = 20, offset: int = 0
    ) -> tuple[list[Expense], int]:
        q = (
            select(Expense)
            .where(Expense.store_id == self.store_id, Expense.is_active.is_(True))
            .order_by(Expense.created_at.desc())
        )
        from sqlalchemy import func as f

        total = (await self.db.execute(select(f.count()).select_from(q.subquery()))).scalar_one()
        expenses = (await self.db.execute(q.offset(offset).limit(limit))).scalars().all()
        return list(expenses), total

    async def inventory_valuation(self) -> dict:
        result = await self.db.execute(
            select(
                func.count(Product.id),
                func.coalesce(func.sum(Product.stock_quantity * Product.cost_cents), 0),
                func.coalesce(func.sum(Product.stock_quantity * Product.price_cents), 0),
            ).where(Product.store_id == self.store_id, Product.is_active.is_(True))
        )
        row = result.one()
        return {
            "product_count": row[0],
            "cost_value_cents": row[1],
            "retail_value_cents": row[2],
            "potential_margin_cents": row[2] - row[1],
        }
