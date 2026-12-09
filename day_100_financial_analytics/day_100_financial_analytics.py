#!/usr/bin/env python3
"""
Financial Analytics Engine
Revenue, margins, profitability, cash flow, variance analysis and KPIs.

Runtime: Python 3.10+
Dependencies: Python standard library only.
"""

from __future__ import annotations

import argparse
import csv
import json
import logging
import math
import sys

from dataclasses import asdict, dataclass
from datetime import date
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP
from enum import Enum
from pathlib import Path
from typing import Iterable


logging.basicConfig(
    level=logging.INFO,
    format="%(levelname)s: %(message)s"
)

CENT = Decimal("0.01")
ZERO = Decimal("0.00")


class FinancialDataError(ValueError):
    """Raised when financial input violates domain rules."""


class TransactionType(str, Enum):
    REVENUE = "revenue"
    COST_OF_GOODS_SOLD = "cogs"
    OPERATING_EXPENSE = "opex"
    CASH_INFLOW = "cash_inflow"
    CASH_OUTFLOW = "cash_outflow"


@dataclass(frozen=True)
class FinancialRecord:
    transaction_id: str
    transaction_date: date
    category: TransactionType
    amount: Decimal
    department: str
    description: str = ""

    def __post_init__(self):
        if not self.transaction_id.strip():
            raise FinancialDataError("Transaction ID cannot be empty.")

        if not self.department.strip():
            raise FinancialDataError("Department cannot be empty.")

        if not self.amount.is_finite():
            raise FinancialDataError("Amount must be finite.")

        if self.amount <= ZERO:
            raise FinancialDataError("Amount must be positive.")

        if self.amount > Decimal("1000000000000"):
            raise FinancialDataError("Amount exceeds the permitted limit.")


@dataclass(frozen=True)
class Budget:
    period: str
    revenue: Decimal
    cogs: Decimal
    operating_expenses: Decimal

    def __post_init__(self):
        for name in ("revenue", "cogs", "operating_expenses"):
            value = getattr(self, name)
            if not value.is_finite() or value < ZERO:
                raise FinancialDataError(f"Invalid budget value: {name}")


@dataclass
class FinancialMetrics:
    revenue: Decimal
    cogs: Decimal
    gross_profit: Decimal
    operating_expenses: Decimal
    operating_profit: Decimal
    gross_margin: Decimal
    operating_margin: Decimal
    net_margin: Decimal
    total_cash_inflow: Decimal
    total_cash_outflow: Decimal
    net_cash_flow: Decimal


@dataclass
class Variance:
    actual: Decimal
    budget: Decimal
    amount: Decimal
    percentage: Decimal
    favorable: bool


def money(value: Decimal) -> Decimal:
    return value.quantize(CENT, rounding=ROUND_HALF_UP)


def percentage(numerator: Decimal, denominator: Decimal) -> Decimal:
    if denominator == ZERO:
        return ZERO

    return money((numerator / denominator) * Decimal("100"))


def calculate_variance(
    actual: Decimal,
    budget: Decimal,
    higher_is_better: bool
) -> Variance:
    difference = money(actual - budget)

    variance_percentage = (
        money((difference / abs(budget)) * Decimal("100"))
        if budget != ZERO
        else ZERO
    )

    favorable = (
        difference >= ZERO
        if higher_is_better
        else difference <= ZERO
    )

    return Variance(
        actual=money(actual),
        budget=money(budget),
        amount=difference,
        percentage=variance_percentage,
        favorable=favorable
    )


class FinancialAnalytics:
    """
    Processes financial records and calculates financial KPIs.

    Records are immutable. Duplicate transaction IDs are rejected.
    """

    def __init__(self):
        self._records: dict[str, FinancialRecord] = {}
        self._budgets: dict[str, Budget] = {}

    def add_record(self, record: FinancialRecord) -> None:
        if record.transaction_id in self._records:
            raise FinancialDataError(
                f"Duplicate transaction: {record.transaction_id}"
            )

        self._records[record.transaction_id] = record

    def add_records(self, records: Iterable[FinancialRecord]) -> None:
        """Validate the entire batch before committing it."""
        batch = list(records)
        identifiers = [r.transaction_id for r in batch]

        if len(identifiers) != len(set(identifiers)):
            raise FinancialDataError("Duplicate IDs within batch.")

        if any(identifier in self._records for identifier in identifiers):
            raise FinancialDataError("Batch contains existing transactions.")

        for record in batch:
            if not isinstance(record, FinancialRecord):
                raise FinancialDataError("Invalid financial record.")

        self._records.update(
            {record.transaction_id: record for record in batch}
        )

    def add_budget(self, budget: Budget) -> None:
        if budget.period in self._budgets:
            raise FinancialDataError("Budget already exists.")

        self._budgets[budget.period] = budget

    def records_for_period(self, period: str) -> list[FinancialRecord]:
        try:
            year, month = map(int, period.split("-"))
            date(year, month, 1)
        except (ValueError, TypeError):
            raise FinancialDataError("Period must use YYYY-MM format.")

        return [
            record
            for record in self._records.values()
            if record.transaction_date.strftime("%Y-%m") == period
        ]

    def calculate_metrics(self, period: str) -> FinancialMetrics:
        records = self.records_for_period(period)

        totals = {
            category: sum(
                (
                    record.amount
                    for record in records
                    if record.category == category
                ),
                ZERO
            )
            for category in TransactionType
        }

        revenue = money(totals[TransactionType.REVENUE])
        cogs = money(totals[TransactionType.COST_OF_GOODS_SOLD])
        expenses = money(totals[TransactionType.OPERATING_EXPENSE])

        gross_profit = money(revenue - cogs)
        operating_profit = money(gross_profit - expenses)

        # Net margin here is an operating-profit proxy because
        # interest, tax and non-operating items are not modeled.
        return FinancialMetrics(
            revenue=revenue,
            cogs=cogs,
            gross_profit=gross_profit,
            operating_expenses=expenses,
            operating_profit=operating_profit,
            gross_margin=percentage(gross_profit, revenue),
            operating_margin=percentage(operating_profit, revenue),
            net_margin=percentage(operating_profit, revenue),
            total_cash_inflow=money(totals[TransactionType.CASH_INFLOW]),
            total_cash_outflow=money(totals[TransactionType.CASH_OUTFLOW]),
            net_cash_flow=money(
                totals[TransactionType.CASH_INFLOW]
                - totals[TransactionType.CASH_OUTFLOW]
            )
        )

    def analyze_budget(self, period: str) -> dict:
        if period not in self._budgets:
            raise FinancialDataError("No budget available for this period.")

        actual = self.calculate_metrics(period)
        budget = self._budgets[period]

        return {
            "period": period,
            "revenue": calculate_variance(
                actual.revenue, budget.revenue, True
            ),
            "cogs": calculate_variance(
                actual.cogs, budget.cogs, False
            ),
            "operating_expenses": calculate_variance(
                actual.operating_expenses,
                budget.operating_expenses,
                False
            ),
            "gross_profit": calculate_variance(
                actual.gross_profit,
                money(budget.revenue - budget.cogs),
                True
            ),
            "operating_profit": calculate_variance(
                actual.operating_profit,
                money(
                    budget.revenue
                    - budget.cogs
                    - budget.operating_expenses
                ),
                True
            )
        }

    def department_report(self, period: str) -> dict:
        records = self.records_for_period(period)
        departments = sorted({r.department for r in records})

        report = {}

        for department in departments:
            selected = [
                r for r in records if r.department == department
            ]

            revenue = sum(
                (r.amount for r in selected
                 if r.category == TransactionType.REVENUE),
                ZERO
            )

            cogs = sum(
                (r.amount for r in selected
                 if r.category == TransactionType.COST_OF_GOODS_SOLD),
                ZERO
            )

            expenses = sum(
                (r.amount for r in selected
                 if r.category == TransactionType.OPERATING_EXPENSE),
                ZERO
            )

            report[department] = {
                "revenue": money(revenue),
                "gross_profit": money(revenue - cogs),
                "operating_profit": money(revenue - cogs - expenses)
            }

        return report

    def monthly_cash_flow(self, period: str) -> dict:
        records = self.records_for_period(period)

        inflow = sum(
            (r.amount for r in records
             if r.category == TransactionType.CASH_INFLOW),
            ZERO
        )

        outflow = sum(
            (r.amount for r in records
             if r.category == TransactionType.CASH_OUTFLOW),
            ZERO
        )

        return {
            "inflow": money(inflow),
            "outflow": money(outflow),
            "net_cash_flow": money(inflow - outflow)
        }

    def export_json(self, output: Path, period: str) -> None:
        metrics = self.calculate_metrics(period)

        payload = {
            "period": period,
            "metrics": {
                key: str(value)
                for key, value in asdict(metrics).items()
            },
            "departments": {
                department: {
                    key: str(value)
                    for key, value in values.items()
                }
                for department, values
                in self.department_report(period).items()
            }
        }

        output.parent.mkdir(parents=True, exist_ok=True)

        temporary = output.with_suffix(output.suffix + ".tmp")

        try:
            temporary.write_text(
                json.dumps(payload, indent=2),
                encoding="utf-8"
            )
            temporary.replace(output)
        except OSError:
            temporary.unlink(missing_ok=True)
            raise


def decimal_value(value: str) -> Decimal:
    try:
        result = Decimal(value)
    except InvalidOperation:
        raise FinancialDataError(f"Invalid decimal: {value}")

    if not result.is_finite():
        raise FinancialDataError("Non-finite monetary value.")

    return result


def load_csv(path: Path) -> list[FinancialRecord]:
    records = []

    with path.open("r", newline="", encoding="utf-8-sig") as file:
        reader = csv.DictReader(file)

        required = {
            "transaction_id",
            "transaction_date",
            "category",
            "amount",
            "department",
            "description"
        }

        if not required.issubset(reader.fieldnames or []):
            raise FinancialDataError("CSV is missing required columns.")

        for row in reader:
            records.append(
                FinancialRecord(
                    transaction_id=row["transaction_id"].strip(),
                    transaction_date=date.fromisoformat(
                        row["transaction_date"]
                    ),
                    category=TransactionType(row["category"]),
                    amount=decimal_value(row["amount"]),
                    department=row["department"].strip(),
                    description=row["description"].strip()
                )
            )

    return records


def build_demo() -> FinancialAnalytics:
    analytics = FinancialAnalytics()

    sample = [
        FinancialRecord(
            "TX001", date(2026, 12, 2),
            TransactionType.REVENUE, Decimal("500000"),
            "Sales", "Enterprise contracts"
        ),
        FinancialRecord(
            "TX002", date(2026, 12, 3),
            TransactionType.REVENUE, Decimal("300000"),
            "Sales", "Product subscriptions"
        ),
        FinancialRecord(
            "TX003", date(2026, 12, 4),
            TransactionType.COST_OF_GOODS_SOLD,
            Decimal("320000"), "Operations", "Production costs"
        ),
        FinancialRecord(
            "TX004", date(2026, 12, 5),
            TransactionType.OPERATING_EXPENSE,
            Decimal("110000"), "Administration", "Payroll and rent"
        ),
        FinancialRecord(
            "TX005", date(2026, 12, 6),
            TransactionType.CASH_INFLOW,
            Decimal("650000"), "Treasury", "Customer collections"
        ),
        FinancialRecord(
            "TX006", date(2026, 12, 7),
            TransactionType.CASH_OUTFLOW,
            Decimal("390000"), "Treasury", "Supplier payments"
        )
    ]

    analytics.add_records(sample)

    analytics.add_budget(
        Budget(
            period="2026-12",
            revenue=Decimal("850000"),
            cogs=Decimal("340000"),
            operating_expenses=Decimal("120000")
        )
    )

    return analytics


def run_tests() -> None:
    assert percentage(Decimal("250"), Decimal("1000")) == Decimal("25.00")
    assert percentage(Decimal("10"), ZERO) == ZERO

    favorable = calculate_variance(
        Decimal("120"), Decimal("100"), True
    )
    assert favorable.favorable

    unfavorable = calculate_variance(
        Decimal("120"), Decimal("100"), False
    )
    assert not unfavorable.favorable

    analytics = build_demo()
    metrics = analytics.calculate_metrics("2026-12")

    assert metrics.revenue == Decimal("800000.00")
    assert metrics.gross_profit == Decimal("480000.00")
    assert metrics.operating_profit == Decimal("370000.00")
    assert metrics.net_cash_flow == Decimal("260000.00")

    try:
        analytics.add_record(
            FinancialRecord(
                "TX001", date(2026, 12, 10),
                TransactionType.REVENUE,
                Decimal("100"), "Sales"
            )
        )
    except FinancialDataError:
        pass
    else:
        raise AssertionError("Duplicate transaction was accepted.")

    logging.info("All financial analytics tests passed.")


def print_report(analytics: FinancialAnalytics, period: str) -> None:
    metrics = analytics.calculate_metrics(period)

    print(f"\nFINANCIAL ANALYTICS REPORT: {period}")
    print("=" * 55)

    for key, value in asdict(metrics).items():
        print(f"{key.replace('_', ' ').title():25} {value}")

    print("\nBUDGET VARIANCE")
    print("-" * 55)

    for name, variance in analytics.analyze_budget(period).items():
        if isinstance(variance, Variance):
            status = "FAVORABLE" if variance.favorable else "UNFAVORABLE"
            print(
                f"{name:22} {variance.amount:>12} "
                f"{variance.percentage:>8}% {status}"
            )

    print("\nDEPARTMENT PERFORMANCE")
    print("-" * 55)

    for department, values in analytics.department_report(period).items():
        print(department, {
            key: str(value) for key, value in values.items()
        })

    print("\nCASH FLOW")
    print(analytics.monthly_cash_flow(period))


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Financial Analytics and KPI Engine"
    )

    parser.add_argument("--input", type=Path)
    parser.add_argument("--period", default="2026-12")
    parser.add_argument("--output", type=Path)
    parser.add_argument("--test", action="store_true")

    args = parser.parse_args()

    try:
        if args.test:
            run_tests()
            return 0

        analytics = FinancialAnalytics()

        if args.input:
            analytics.add_records(load_csv(args.input))
        else:
            analytics = build_demo()

        print_report(analytics, args.period)

        if args.output:
            analytics.export_json(args.output, args.period)
            print(f"\nReport exported to {args.output}")

        return 0

    except (FinancialDataError, OSError, ValueError, KeyError) as exc:
        logging.error("%s", exc)
        return 1


if __name__ == "__main__":
    sys.exit(main())
