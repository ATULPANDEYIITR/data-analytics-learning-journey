#!/usr/bin/env python3
"""
Business Analytics: KPI Measurement, Performance Evaluation and
Business Driver Analysis.

Scenario:
A retail business evaluates revenue, profit, conversion rate,
average order value, customer retention and operational performance.

Runtime: Python 3.10+
Dependencies: Python standard library only.
"""

from __future__ import annotations

import csv
import json
import logging
import statistics
from dataclasses import dataclass, field, asdict
from datetime import date
from enum import Enum
from pathlib import Path
from typing import Optional


logging.basicConfig(
    level=logging.INFO,
    format="%(levelname)s | %(message)s"
)

LOGGER = logging.getLogger("business_analytics")


# ---------------------------------------------------------
# 1. DOMAIN DEFINITIONS
# ---------------------------------------------------------

class MetricType(Enum):
    FINANCIAL = "financial"
    CUSTOMER = "customer"
    OPERATIONAL = "operational"
    MARKETING = "marketing"


class Direction(Enum):
    HIGHER = "higher"
    LOWER = "lower"


class PerformanceStatus(Enum):
    ABOVE_TARGET = "above_target"
    ON_TARGET = "on_target"
    BELOW_TARGET = "below_target"
    NO_DATA = "no_data"


@dataclass(frozen=True)
class Dimension:
    region: str
    product: str
    channel: str
    period: str

    def validate(self) -> None:
        for name, value in asdict(self).items():
            if not isinstance(value, str) or not value.strip():
                raise ValueError(f"Invalid dimension: {name}")


@dataclass
class BusinessRecord:
    record_id: int
    dimension: Dimension
    revenue: float
    cost: float
    orders: int
    visitors: int
    customers: int
    returning_customers: int
    marketing_spend: float
    units_sold: int
    units_returned: int

    def validate(self) -> None:
        if self.record_id <= 0:
            raise ValueError("Record ID must be positive.")

        self.dimension.validate()

        monetary = (
            self.revenue,
            self.cost,
            self.marketing_spend
        )

        if any(value < 0 for value in monetary):
            raise ValueError("Monetary values cannot be negative.")

        if self.orders < 0 or self.visitors < 0:
            raise ValueError("Orders and visitors cannot be negative.")

        if self.customers < 0:
            raise ValueError("Customers cannot be negative.")

        if self.returning_customers > self.customers:
            raise ValueError("Returning customers exceed customers.")

        if self.units_sold < 0 or self.units_returned < 0:
            raise ValueError("Unit counts cannot be negative.")

        if self.units_returned > self.units_sold:
            raise ValueError("Returned units exceed sold units.")

        if self.orders > self.visitors:
            raise ValueError("Orders cannot exceed visitors.")

        if self.revenue > 0 and self.orders == 0:
            raise ValueError("Revenue requires at least one order.")


@dataclass(frozen=True)
class KPI:
    name: str
    metric_type: MetricType
    target: float
    direction: Direction
    tolerance: float = 0.0
    unit: str = ""

    def __post_init__(self):
        if not self.name.strip():
            raise ValueError("KPI name cannot be empty.")

        if self.target < 0 or self.tolerance < 0:
            raise ValueError("Target and tolerance must be nonnegative.")


@dataclass
class KPIResult:
    name: str
    actual: Optional[float]
    target: float
    variance: Optional[float]
    achievement_percent: Optional[float]
    status: PerformanceStatus
    unit: str


# ---------------------------------------------------------
# 2. SAMPLE BUSINESS DATA
# ---------------------------------------------------------

def create_sample_data() -> list[BusinessRecord]:
    records = [
        BusinessRecord(
            1, Dimension("North", "Laptop", "Online", "2026-Q1"),
            250000, 175000, 50, 1000, 45, 20,
            25000, 50, 2
        ),
        BusinessRecord(
            2, Dimension("South", "Laptop", "Retail", "2026-Q1"),
            180000, 135000, 36, 900, 32, 15,
            18000, 36, 3
        ),
        BusinessRecord(
            3, Dimension("East", "Mobile", "Online", "2026-Q1"),
            300000, 210000, 100, 2000, 90, 40,
            30000, 100, 5
        ),
        BusinessRecord(
            4, Dimension("West", "Mobile", "Retail", "2026-Q1"),
            160000, 128000, 80, 1000, 70, 30,
            20000, 80, 4
        ),
        BusinessRecord(
            5, Dimension("North", "Tablet", "Online", "2026-Q2"),
            220000, 154000, 55, 1100, 50, 25,
            22000, 55, 2
        ),
        BusinessRecord(
            6, Dimension("South", "Tablet", "Retail", "2026-Q2"),
            140000, 112000, 35, 700, 33, 12,
            16000, 35, 3
        ),
    ]

    for record in records:
        record.validate()

    return records


# ---------------------------------------------------------
# 3. BUSINESS METRIC CALCULATIONS
# ---------------------------------------------------------

class MetricCalculator:

    @staticmethod
    def total_revenue(records: list[BusinessRecord]) -> float:
        return sum(r.revenue for r in records)

    @staticmethod
    def total_cost(records: list[BusinessRecord]) -> float:
        return sum(r.cost for r in records)

    @staticmethod
    def gross_profit(records: list[BusinessRecord]) -> float:
        return (
            MetricCalculator.total_revenue(records)
            - MetricCalculator.total_cost(records)
        )

    @staticmethod
    def profit_margin(records: list[BusinessRecord]) -> Optional[float]:
        revenue = MetricCalculator.total_revenue(records)

        if revenue == 0:
            return None

        return (
            MetricCalculator.gross_profit(records)
            / revenue
        ) * 100

    @staticmethod
    def conversion_rate(records: list[BusinessRecord]) -> Optional[float]:
        visitors = sum(r.visitors for r in records)

        if visitors == 0:
            return None

        orders = sum(r.orders for r in records)

        return orders / visitors * 100

    @staticmethod
    def average_order_value(records: list[BusinessRecord]) -> Optional[float]:
        orders = sum(r.orders for r in records)

        if orders == 0:
            return None

        return MetricCalculator.total_revenue(records) / orders

    @staticmethod
    def customer_retention(records: list[BusinessRecord]) -> Optional[float]:
        customers = sum(r.customers for r in records)

        if customers == 0:
            return None

        returning = sum(r.returning_customers for r in records)

        return returning / customers * 100

    @staticmethod
    def return_rate(records: list[BusinessRecord]) -> Optional[float]:
        units = sum(r.units_sold for r in records)

        if units == 0:
            return None

        returned = sum(r.units_returned for r in records)

        return returned / units * 100

    @staticmethod
    def marketing_roi(records: list[BusinessRecord]) -> Optional[float]:
        spend = sum(r.marketing_spend for r in records)

        if spend == 0:
            return None

        profit = MetricCalculator.gross_profit(records)

        return ((profit - spend) / spend) * 100

    @staticmethod
    def calculate_all(
        records: list[BusinessRecord]
    ) -> dict[str, Optional[float]]:

        return {
            "revenue": MetricCalculator.total_revenue(records),
            "cost": MetricCalculator.total_cost(records),
            "gross_profit": MetricCalculator.gross_profit(records),
            "profit_margin": MetricCalculator.profit_margin(records),
            "conversion_rate": MetricCalculator.conversion_rate(records),
            "average_order_value": MetricCalculator.average_order_value(records),
            "customer_retention": MetricCalculator.customer_retention(records),
            "return_rate": MetricCalculator.return_rate(records),
            "marketing_roi": MetricCalculator.marketing_roi(records),
        }


# ---------------------------------------------------------
# 4. KPI TARGETS AND BENCHMARKS
# ---------------------------------------------------------

class KPIEvaluator:

    def __init__(self, kpis: list[KPI]):
        self.kpis = {kpi.name: kpi for kpi in kpis}

        if len(self.kpis) != len(kpis):
            raise ValueError("KPI names must be unique.")

    def evaluate(
        self,
        actuals: dict[str, Optional[float]]
    ) -> list[KPIResult]:

        results = []

        for name, kpi in self.kpis.items():
            actual = actuals.get(name)

            if actual is None:
                results.append(
                    KPIResult(
                        name, None, kpi.target, None,
                        None, PerformanceStatus.NO_DATA, kpi.unit
                    )
                )
                continue

            if kpi.direction == Direction.HIGHER:
                variance = actual - kpi.target
                achieved = (
                    100.0 if kpi.target == 0 and actual >= 0
                    else actual / kpi.target * 100
                    if kpi.target > 0 else 0.0
                )

                if actual > kpi.target + kpi.tolerance:
                    status = PerformanceStatus.ABOVE_TARGET
                elif actual >= kpi.target - kpi.tolerance:
                    status = PerformanceStatus.ON_TARGET
                else:
                    status = PerformanceStatus.BELOW_TARGET

            else:
                variance = kpi.target - actual

                achieved = (
                    100.0 if actual == 0 and kpi.target > 0
                    else kpi.target / actual * 100
                    if actual > 0 else 100.0
                )

                if actual < kpi.target - kpi.tolerance:
                    status = PerformanceStatus.ABOVE_TARGET
                elif actual <= kpi.target + kpi.tolerance:
                    status = PerformanceStatus.ON_TARGET
                else:
                    status = PerformanceStatus.BELOW_TARGET

            results.append(
                KPIResult(
                    name=name,
                    actual=round(actual, 2),
                    target=kpi.target,
                    variance=round(variance, 2),
                    achievement_percent=round(achieved, 2),
                    status=status,
                    unit=kpi.unit
                )
            )

        return results


# ---------------------------------------------------------
# 5. BUSINESS DIMENSION ANALYSIS
# ---------------------------------------------------------

class DimensionAnalyzer:

    @staticmethod
    def group_by(
        records: list[BusinessRecord],
        dimension_name: str
    ) -> dict[str, list[BusinessRecord]]:

        if dimension_name not in {
            "region", "product", "channel", "period"
        }:
            raise ValueError("Unsupported business dimension.")

        groups: dict[str, list[BusinessRecord]] = {}

        for record in records:
            key = getattr(record.dimension, dimension_name)
            groups.setdefault(key, []).append(record)

        return groups

    @staticmethod
    def revenue_report(
        records: list[BusinessRecord],
        dimension_name: str
    ) -> list[dict]:

        groups = DimensionAnalyzer.group_by(
            records, dimension_name
        )

        total = MetricCalculator.total_revenue(records)

        report = []

        for name, group in groups.items():
            revenue = MetricCalculator.total_revenue(group)

            report.append({
                "dimension": name,
                "revenue": round(revenue, 2),
                "share_percent": round(
                    revenue / total * 100, 2
                ) if total else 0.0,
                "profit": round(
                    MetricCalculator.gross_profit(group), 2
                )
            })

        return sorted(
            report,
            key=lambda item: item["revenue"],
            reverse=True
        )


# ---------------------------------------------------------
# 6. BUSINESS DRIVER ANALYSIS
# ---------------------------------------------------------

@dataclass
class BusinessDriver:
    name: str
    description: str
    impact: str
    evidence: str


class DriverAnalyzer:

    @staticmethod
    def analyze(records: list[BusinessRecord]) -> list[BusinessDriver]:
        drivers = []

        metrics = MetricCalculator.calculate_all(records)

        if metrics["conversion_rate"] is not None:
            if metrics["conversion_rate"] < 5:
                drivers.append(
                    BusinessDriver(
                        "Website conversion",
                        "A low proportion of visitors place orders.",
                        "Potential negative revenue impact",
                        f"Conversion rate: {metrics['conversion_rate']:.2f}%"
                    )
                )

        if metrics["profit_margin"] is not None:
            if metrics["profit_margin"] < 20:
                drivers.append(
                    BusinessDriver(
                        "Cost structure",
                        "Production, purchasing or operating costs are high.",
                        "Potential reduction in profitability",
                        f"Gross margin: {metrics['profit_margin']:.2f}%"
                    )
                )

        if metrics["return_rate"] is not None:
            if metrics["return_rate"] > 5:
                drivers.append(
                    BusinessDriver(
                        "Product returns",
                        "Returns may indicate quality or expectation issues.",
                        "Potential increase in operating costs",
                        f"Return rate: {metrics['return_rate']:.2f}%"
                    )
                )

        if metrics["marketing_roi"] is not None:
            if metrics["marketing_roi"] < 100:
                drivers.append(
                    BusinessDriver(
                        "Marketing efficiency",
                        "Marketing spending requires channel-level evaluation.",
                        "Potential inefficient resource allocation",
                        f"Marketing ROI: {metrics['marketing_roi']:.2f}%"
                    )
                )

        if not drivers:
            drivers.append(
                BusinessDriver(
                    "No threshold exception",
                    "No configured business-driver threshold was breached.",
                    "No immediate exception identified",
                    "Review individual segments and external factors."
                )
            )

        return drivers


# ---------------------------------------------------------
# 7. PERIOD COMPARISON
# ---------------------------------------------------------

def compare_periods(
    records: list[BusinessRecord],
    first_period: str,
    second_period: str
) -> dict:

    first = [
        r for r in records
        if r.dimension.period == first_period
    ]

    second = [
        r for r in records
        if r.dimension.period == second_period
    ]

    if not first or not second:
        raise ValueError("Both comparison periods need records.")

    first_revenue = MetricCalculator.total_revenue(first)
    second_revenue = MetricCalculator.total_revenue(second)

    change = second_revenue - first_revenue

    growth = (
        change / first_revenue * 100
        if first_revenue else None
    )

    return {
        "first_period": first_period,
        "second_period": second_period,
        "first_revenue": first_revenue,
        "second_revenue": second_revenue,
        "absolute_change": change,
        "growth_percent": growth
    }


# ---------------------------------------------------------
# 8. BUSINESS ANALYTICS ENGINE
# ---------------------------------------------------------

class BusinessAnalyticsEngine:

    def __init__(self, records: list[BusinessRecord]):
        self.records = records
        self.validate_dataset()

    def validate_dataset(self) -> None:
        if not self.records:
            raise ValueError("Dataset cannot be empty.")

        ids = set()

        for record in self.records:
            record.validate()

            if record.record_id in ids:
                raise ValueError("Duplicate record ID.")

            ids.add(record.record_id)

    def run(self) -> dict:

        actuals = MetricCalculator.calculate_all(self.records)

        kpis = [
            KPI("revenue", MetricType.FINANCIAL, 1000000,
                Direction.HIGHER, 0, "currency"),
            KPI("profit_margin", MetricType.FINANCIAL, 25,
                Direction.HIGHER, 2, "%"),
            KPI("conversion_rate", MetricType.MARKETING, 5,
                Direction.HIGHER, 0.5, "%"),
            KPI("average_order_value", MetricType.CUSTOMER, 3000,
                Direction.HIGHER, 100, "currency"),
            KPI("customer_retention", MetricType.CUSTOMER, 40,
                Direction.HIGHER, 2, "%"),
            KPI("return_rate", MetricType.OPERATIONAL, 5,
                Direction.LOWER, 0.5, "%"),
        ]

        evaluator = KPIEvaluator(kpis)

        results = evaluator.evaluate(actuals)

        return {
            "generated_on": date.today().isoformat(),
            "business_metrics": actuals,
            "kpi_results": [
                {
                    **asdict(result),
                    "status": result.status.value
                }
                for result in results
            ],
            "regional_analysis": DimensionAnalyzer.revenue_report(
                self.records, "region"
            ),
            "product_analysis": DimensionAnalyzer.revenue_report(
                self.records, "product"
            ),
            "channel_analysis": DimensionAnalyzer.revenue_report(
                self.records, "channel"
            ),
            "business_drivers": [
                asdict(driver)
                for driver in DriverAnalyzer.analyze(self.records)
            ],
            "period_comparison": compare_periods(
                self.records, "2026-Q1", "2026-Q2"
            )
        }


# ---------------------------------------------------------
# 9. CSV EXPORT
# ---------------------------------------------------------

def export_csv(
    results: list[KPIResult],
    output_path: Path
) -> None:

    fields = [
        "name", "actual", "target", "variance",
        "achievement_percent", "status", "unit"
    ]

    with output_path.open(
        "w", newline="", encoding="utf-8"
    ) as file:

        writer = csv.DictWriter(file, fieldnames=fields)
        writer.writeheader()

        for result in results:
            writer.writerow({
                **asdict(result),
                "status": result.status.value
            })


# ---------------------------------------------------------
# 10. EXECUTION AND VALIDATION
# ---------------------------------------------------------

def main() -> None:

    try:
        records = create_sample_data()

        engine = BusinessAnalyticsEngine(records)

        report = engine.run()

        print("\nBUSINESS ANALYTICS REPORT")
        print("=" * 65)

        print("\nBUSINESS METRICS")

        for name, value in report["business_metrics"].items():
            print(f"{name:25s}: {value}")

        print("\nKPI PERFORMANCE")

        for result in report["kpi_results"]:
            print(
                f"{result['name']:25s} "
                f"Actual={result['actual']} "
                f"Target={result['target']} "
                f"Status={result['status']}"
            )

        print("\nREGIONAL PERFORMANCE")

        for row in report["regional_analysis"]:
            print(row)

        print("\nPRODUCT PERFORMANCE")

        for row in report["product_analysis"]:
            print(row)

        print("\nCHANNEL PERFORMANCE")

        for row in report["channel_analysis"]:
            print(row)

        print("\nBUSINESS DRIVER ANALYSIS")

        for driver in report["business_drivers"]:
            print(
                f"{driver['name']}: "
                f"{driver['description']} | "
                f"{driver['evidence']}"
            )

        print("\nPERIOD COMPARISON")
        print(report["period_comparison"])

        # Export a machine-readable report.
        Path("business_analytics_report.json").write_text(
            json.dumps(report, indent=4),
            encoding="utf-8"
        )

        export_csv(
            [
                KPIResult(
                    name=row["name"],
                    actual=row["actual"],
                    target=row["target"],
                    variance=row["variance"],
                    achievement_percent=row["achievement_percent"],
                    status=PerformanceStatus(row["status"]),
                    unit=row["unit"]
                )
                for row in report["kpi_results"]
            ],
            Path("business_kpi_report.csv")
        )

        # Verify key mathematical relationships.
        assert MetricCalculator.total_revenue(records) == 1250000

        assert MetricCalculator.gross_profit(records) == 366000

        assert round(
            MetricCalculator.profit_margin(records), 2
        ) == 29.28

        print("\nValidation completed successfully.")
        print("JSON and CSV reports exported.")

    except (ValueError, OSError, KeyError) as error:
        LOGGER.error("Analytics execution failed: %s", error)
        raise


if __name__ == "__main__":
    main()
