#!/usr/bin/env python3
"""
Executive Business Intelligence Portfolio Dashboard
Features:
- Executive KPIs
- Revenue and profitability analysis
- Regional and product drilldowns
- Monthly performance trends
- Target achievement
- Management insights
- CSV and JSON exports
- Data validation and automated tests

Python 3.10+
Standard library only.
"""

from __future__ import annotations

import csv
import json
import logging
import statistics
from collections import defaultdict
from dataclasses import asdict, dataclass
from datetime import date, datetime
from enum import Enum
from pathlib import Path
from typing import Any


logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s | %(levelname)s | %(message)s"
)

logger = logging.getLogger("bi_portfolio")


class BusinessUnit(str, Enum):
    TECHNOLOGY = "Technology"
    CONSULTING = "Consulting"
    SERVICES = "Services"


class Region(str, Enum):
    NORTH = "North"
    SOUTH = "South"
    EAST = "East"
    WEST = "West"


@dataclass(frozen=True)
class SalesRecord:
    transaction_id: str
    transaction_date: date
    region: Region
    business_unit: BusinessUnit
    product: str
    revenue: float
    cost: float
    units_sold: int
    target_revenue: float

    def __post_init__(self) -> None:
        if not self.transaction_id.strip():
            raise ValueError("Transaction ID cannot be empty")

        if self.revenue < 0 or self.cost < 0:
            raise ValueError("Revenue and cost cannot be negative")

        if self.cost > self.revenue:
            raise ValueError("Cost cannot exceed revenue")

        if self.units_sold <= 0:
            raise ValueError("Units sold must be positive")

        if self.target_revenue <= 0:
            raise ValueError("Revenue target must be positive")

        if not self.product.strip():
            raise ValueError("Product cannot be empty")


class PortfolioError(Exception):
    """Base exception for portfolio operations."""


class DuplicateTransactionError(PortfolioError):
    """Raised when a transaction ID already exists."""


class Portfolio:
    def __init__(self, records: list[SalesRecord]) -> None:
        self.records: dict[str, SalesRecord] = {}
        for record in records:
            self.add_record(record)

    def add_record(self, record: SalesRecord) -> None:
        if record.transaction_id in self.records:
            raise DuplicateTransactionError(
                f"Duplicate transaction: {record.transaction_id}"
            )
        self.records[record.transaction_id] = record

    def get_records(
        self,
        region: Region | None = None,
        business_unit: BusinessUnit | None = None,
        product: str | None = None,
        start_date: date | None = None,
        end_date: date | None = None
    ) -> list[SalesRecord]:

        if start_date and end_date and start_date > end_date:
            raise ValueError("Start date cannot exceed end date")

        return [
            record
            for record in self.records.values()
            if (region is None or record.region == region)
            and (
                business_unit is None
                or record.business_unit == business_unit
            )
            and (product is None or record.product == product)
            and (
                start_date is None
                or record.transaction_date >= start_date
            )
            and (
                end_date is None
                or record.transaction_date <= end_date
            )
        ]

    def revenue(self, records: list[SalesRecord]) -> float:
        return sum(record.revenue for record in records)

    def cost(self, records: list[SalesRecord]) -> float:
        return sum(record.cost for record in records)

    def profit(self, records: list[SalesRecord]) -> float:
        return self.revenue(records) - self.cost(records)

    def calculate_kpis(
        self,
        records: list[SalesRecord]
    ) -> dict[str, Any]:

        if not records:
            return {
                "transactions": 0,
                "revenue": 0.0,
                "cost": 0.0,
                "profit": 0.0,
                "profit_margin_percent": 0.0,
                "units_sold": 0,
                "average_transaction_value": 0.0,
                "target_revenue": 0.0,
                "target_achievement_percent": 0.0
            }

        revenue = self.revenue(records)
        cost = self.cost(records)
        profit = revenue - cost
        target = sum(r.target_revenue for r in records)
        transactions = len(records)

        return {
            "transactions": transactions,
            "revenue": round(revenue, 2),
            "cost": round(cost, 2),
            "profit": round(profit, 2),
            "profit_margin_percent": round(
                profit / revenue * 100 if revenue else 0, 2
            ),
            "units_sold": sum(r.units_sold for r in records),
            "average_transaction_value": round(
                revenue / transactions, 2
            ),
            "target_revenue": round(target, 2),
            "target_achievement_percent": round(
                revenue / target * 100 if target else 0, 2
            )
        }

    def group_analysis(
        self,
        records: list[SalesRecord],
        dimension: str
    ) -> list[dict[str, Any]]:

        allowed = {"region", "business_unit", "product"}

        if dimension not in allowed:
            raise ValueError(f"Unsupported dimension: {dimension}")

        groups: dict[str, list[SalesRecord]] = defaultdict(list)

        for record in records:
            value = getattr(record, dimension)
            groups[value.value if isinstance(value, Enum) else value].append(
                record
            )

        results = []

        for name, group in groups.items():
            results.append({
                "dimension": dimension,
                "name": name,
                **self.calculate_kpis(group)
            })

        return sorted(
            results,
            key=lambda item: item["revenue"],
            reverse=True
        )

    def monthly_analysis(
        self,
        records: list[SalesRecord]
    ) -> list[dict[str, Any]]:

        groups: dict[str, list[SalesRecord]] = defaultdict(list)

        for record in records:
            month = record.transaction_date.strftime("%Y-%m")
            groups[month].append(record)

        return [
            {
                "month": month,
                **self.calculate_kpis(groups[month])
            }
            for month in sorted(groups)
        ]

    def management_insights(
        self,
        records: list[SalesRecord]
    ) -> list[str]:

        if not records:
            return ["No transactions available for analysis."]

        insights = []
        kpis = self.calculate_kpis(records)

        if kpis["target_achievement_percent"] < 100:
            insights.append(
                "Revenue is below the aggregate target. "
                "Review sales pipeline and regional performance."
            )
        else:
            insights.append(
                "Aggregate revenue target has been achieved."
            )

        if kpis["profit_margin_percent"] < 20:
            insights.append(
                "Profit margin is below 20%. Investigate operating costs "
                "and product-level profitability."
            )

        regions = self.group_analysis(records, "region")

        if regions:
            best = regions[0]
            insights.append(
                f"Highest-revenue region: {best['name']} "
                f"({best['revenue']:.2f})."
            )

            if len(regions) > 1:
                worst = regions[-1]
                insights.append(
                    f"Lowest-revenue region: {worst['name']} "
                    f"({worst['revenue']:.2f})."
                )

        products = self.group_analysis(records, "product")

        if products:
            insights.append(
                f"Leading product by revenue: {products[0]['name']}."
            )

        return insights

    def export_csv(
        self,
        records: list[SalesRecord],
        filename: str
    ) -> None:

        if not filename:
            raise ValueError("Filename cannot be empty")

        path = Path(filename)

        fields = list(asdict(records[0]).keys()) if records else [
            "transaction_id", "transaction_date", "region",
            "business_unit", "product", "revenue", "cost",
            "units_sold", "target_revenue"
        ]

        with path.open("w", newline="", encoding="utf-8") as file:
            writer = csv.DictWriter(file, fieldnames=fields)
            writer.writeheader()

            for record in records:
                row = asdict(record)
                row["transaction_date"] = record.transaction_date.isoformat()
                row["region"] = record.region.value
                row["business_unit"] = record.business_unit.value
                writer.writerow(row)

        logger.info("CSV exported to %s", path.resolve())

    def export_json(
        self,
        data: dict[str, Any],
        filename: str
    ) -> None:

        path = Path(filename)
        with path.open("w", encoding="utf-8") as file:
            json.dump(data, file, indent=4, default=str)

        logger.info("JSON dashboard exported to %s", path.resolve())


def create_sample_data() -> list[SalesRecord]:
    return [
        SalesRecord(
            "TX001", date(2026, 1, 10), Region.NORTH,
            BusinessUnit.TECHNOLOGY, "Cloud Platform",
            150000, 90000, 15, 140000
        ),
        SalesRecord(
            "TX002", date(2026, 1, 15), Region.SOUTH,
            BusinessUnit.CONSULTING, "Analytics Consulting",
            95000, 57000, 10, 110000
        ),
        SalesRecord(
            "TX003", date(2026, 2, 5), Region.EAST,
            BusinessUnit.SERVICES, "Managed Services",
            120000, 72000, 12, 115000
        ),
        SalesRecord(
            "TX004", date(2026, 2, 12), Region.WEST,
            BusinessUnit.TECHNOLOGY, "Cloud Platform",
            180000, 99000, 18, 170000
        ),
        SalesRecord(
            "TX005", date(2026, 3, 8), Region.NORTH,
            BusinessUnit.CONSULTING, "Analytics Consulting",
            135000, 81000, 14, 130000
        ),
        SalesRecord(
            "TX006", date(2026, 3, 19), Region.SOUTH,
            BusinessUnit.TECHNOLOGY, "Cybersecurity Suite",
            200000, 120000, 20, 190000
        ),
        SalesRecord(
            "TX007", date(2026, 4, 11), Region.EAST,
            BusinessUnit.TECHNOLOGY, "Cloud Platform",
            165000, 99000, 16, 160000
        ),
        SalesRecord(
            "TX008", date(2026, 4, 23), Region.WEST,
            BusinessUnit.SERVICES, "Managed Services",
            110000, 66000, 11, 120000
        ),
    ]


def build_dashboard(portfolio: Portfolio) -> dict[str, Any]:
    records = portfolio.get_records()

    return {
        "generated_at": datetime.now().isoformat(timespec="seconds"),
        "dashboard": "Executive BI Portfolio",
        "currency": "INR",
        "executive_kpis": portfolio.calculate_kpis(records),
        "regional_performance": portfolio.group_analysis(
            records, "region"
        ),
        "business_unit_performance": portfolio.group_analysis(
            records, "business_unit"
        ),
        "product_performance": portfolio.group_analysis(
            records, "product"
        ),
        "monthly_performance": portfolio.monthly_analysis(records),
        "management_insights": portfolio.management_insights(records)
    }


def run_tests(portfolio: Portfolio) -> None:
    records = portfolio.get_records()
    kpis = portfolio.calculate_kpis(records)

    assert kpis["transactions"] == len(records)
    assert kpis["revenue"] > 0
    assert kpis["profit"] >= 0

    north = portfolio.get_records(region=Region.NORTH)
    assert all(r.region == Region.NORTH for r in north)

    assert portfolio.calculate_kpis([])["revenue"] == 0

    try:
        portfolio.add_record(records[0])
        raise AssertionError("Duplicate transaction was accepted")
    except DuplicateTransactionError:
        pass

    try:
        portfolio.get_records(
            start_date=date(2026, 4, 1),
            end_date=date(2026, 1, 1)
        )
        raise AssertionError("Invalid date range was accepted")
    except ValueError:
        pass

    logger.info("All validation tests passed")


def main() -> None:
    try:
        portfolio = Portfolio(create_sample_data())
        run_tests(portfolio)

        dashboard = build_dashboard(portfolio)

        print("\nEXECUTIVE BUSINESS INTELLIGENCE DASHBOARD")
        print("=" * 55)

        for name, value in dashboard["executive_kpis"].items():
            print(f"{name.replace('_', ' ').title():35} {value}")

        print("\nREGIONAL DRILLDOWN")
        for region in dashboard["regional_performance"]:
            print(
                f"{region['name']:15} "
                f"Revenue: {region['revenue']:12,.2f} "
                f"Margin: {region['profit_margin_percent']:6.2f}%"
            )

        print("\nMONTHLY PERFORMANCE")
        for month in dashboard["monthly_performance"]:
            print(
                f"{month['month']}: "
                f"Revenue={month['revenue']:,.2f}, "
                f"Profit={month['profit']:,.2f}"
            )

        print("\nMANAGEMENT INSIGHTS")
        for insight in dashboard["management_insights"]:
            print(f"- {insight}")

        portfolio.export_csv(
            portfolio.get_records(),
            "bi_portfolio_transactions.csv"
        )

        portfolio.export_json(
            dashboard,
            "bi_executive_dashboard.json"
        )

    except (PortfolioError, ValueError, OSError) as error:
        logger.exception("Dashboard execution failed: %s", error)
        raise


if __name__ == "__main__":
    main()
