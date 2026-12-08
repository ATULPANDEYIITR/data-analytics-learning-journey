#!/usr/bin/env python3
"""
Customer Analytics Platform
============================
Implements:
- Customer lifetime value (CLV)
- Recency, frequency, monetary (RFM) analysis
- Churn-risk estimation
- Customer segmentation
- Customer profitability
- Revenue and retention reporting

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
from datetime import date, datetime, timedelta, timezone
from decimal import Decimal, InvalidOperation
from enum import Enum
from pathlib import Path
from typing import Iterable


logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(message)s"
)

LOGGER = logging.getLogger("customer_analytics")


class AnalyticsError(Exception):
    """Base exception for analytics failures."""


class ValidationError(AnalyticsError):
    """Raised when input data violates domain rules."""


class CustomerSegment(Enum):
    CHAMPIONS = "Champions"
    LOYAL = "Loyal Customers"
    POTENTIAL_LOYALISTS = "Potential Loyalists"
    NEW_CUSTOMERS = "New Customers"
    AT_RISK = "At Risk"
    CANNOT_LOSE = "Cannot Lose Them"
    HIBERNATING = "Hibernating"
    PROMISING = "Promising"
    NEEDS_ATTENTION = "Needs Attention"


class ChurnStatus(Enum):
    LOW = "Low"
    MEDIUM = "Medium"
    HIGH = "High"


@dataclass(frozen=True)
class Customer:
    customer_id: str
    name: str
    acquisition_date: date
    acquisition_cost: Decimal

    def __post_init__(self):
        if not self.customer_id.strip():
            raise ValidationError("Customer ID cannot be empty.")
        if not self.name.strip():
            raise ValidationError("Customer name cannot be empty.")
        if self.acquisition_cost < 0:
            raise ValidationError("Acquisition cost cannot be negative.")


@dataclass(frozen=True)
class Transaction:
    transaction_id: str
    customer_id: str
    transaction_date: date
    revenue: Decimal
    cost_of_goods: Decimal
    service_cost: Decimal = Decimal("0")

    def __post_init__(self):
        if not self.transaction_id.strip():
            raise ValidationError("Transaction ID cannot be empty.")
        if not self.customer_id.strip():
            raise ValidationError("Customer ID cannot be empty.")
        if self.revenue < 0:
            raise ValidationError("Revenue cannot be negative.")
        if self.cost_of_goods < 0 or self.service_cost < 0:
            raise ValidationError("Costs cannot be negative.")


@dataclass(frozen=True)
class RFMResult:
    customer_id: str
    recency: int
    frequency: int
    monetary: Decimal
    r_score: int
    f_score: int
    m_score: int
    rfm_score: int
    segment: CustomerSegment


@dataclass(frozen=True)
class CustomerMetrics:
    customer_id: str
    total_revenue: Decimal
    total_cost: Decimal
    gross_profit: Decimal
    acquisition_cost: Decimal
    net_profit: Decimal
    profit_margin: Decimal
    transaction_count: int
    average_order_value: Decimal
    predicted_clv: Decimal
    churn_probability: Decimal
    churn_status: ChurnStatus


class CustomerAnalytics:
    """
    Customer analytics engine.

    Monetary values use Decimal to avoid floating-point
    errors in financial calculations.
    """

    def __init__(
        self,
        customers: Iterable[Customer],
        transactions: Iterable[Transaction],
        analysis_date: date,
        inactivity_days: int = 90,
        annual_discount_rate: Decimal = Decimal("0.10")
    ):
        if inactivity_days <= 0:
            raise ValidationError("Inactivity threshold must be positive.")

        if annual_discount_rate < 0:
            raise ValidationError("Discount rate cannot be negative.")

        self.analysis_date = analysis_date
        self.inactivity_days = inactivity_days
        self.annual_discount_rate = annual_discount_rate

        self.customers = {}
        self.transactions = {}

        for customer in customers:
            if customer.customer_id in self.customers:
                raise ValidationError(
                    f"Duplicate customer: {customer.customer_id}"
                )
            if customer.acquisition_date > analysis_date:
                raise ValidationError(
                    "Acquisition date cannot be in the future."
                )
            self.customers[customer.customer_id] = customer

        for transaction in transactions:
            if transaction.transaction_id in self.transactions:
                raise ValidationError(
                    f"Duplicate transaction: {transaction.transaction_id}"
                )

            if transaction.customer_id not in self.customers:
                raise ValidationError(
                    f"Unknown customer: {transaction.customer_id}"
                )

            if transaction.transaction_date > analysis_date:
                raise ValidationError(
                    "Transaction cannot occur after analysis date."
                )

            if (
                transaction.transaction_date
                < self.customers[transaction.customer_id].acquisition_date
            ):
                raise ValidationError(
                    "Transaction predates customer acquisition."
                )

            self.transactions[transaction.transaction_id] = transaction

        self.by_customer = defaultdict(list)

        for transaction in self.transactions.values():
            self.by_customer[transaction.customer_id].append(transaction)

        for records in self.by_customer.values():
            records.sort(key=lambda item: item.transaction_date)

    @staticmethod
    def _quantile_score(
        value: Decimal | int,
        values: list,
        reverse: bool = False
    ) -> int:
        """
        Assign a deterministic score from 1 to 5.

        Equal values receive the same score.
        """
        if not values:
            return 1

        ordered = sorted(set(values), reverse=reverse)

        if len(ordered) == 1:
            return 3

        if reverse:
            index = ordered.index(value)
        else:
            index = len(ordered) - 1 - ordered.index(value)

        return min(5, max(1, 1 + (index * 5 // len(ordered))))

    def calculate_rfm(self) -> dict[str, RFMResult]:
        """Calculate RFM metrics and behavioral segments."""

        raw = {}

        for customer_id in self.customers:
            records = self.by_customer[customer_id]

            if not records:
                raw[customer_id] = (
                    self.inactivity_days + 1,
                    0,
                    Decimal("0")
                )
                continue

            last_purchase = max(
                record.transaction_date for record in records
            )

            recency = (self.analysis_date - last_purchase).days
            frequency = len(records)
            monetary = sum(
                (record.revenue for record in records),
                Decimal("0")
            )

            raw[customer_id] = (
                recency,
                frequency,
                monetary
            )

        recencies = [v[0] for v in raw.values()]
        frequencies = [v[1] for v in raw.values()]
        monetary_values = [v[2] for v in raw.values()]

        results = {}

        for customer_id, (r, f, m) in raw.items():
            rs = self._quantile_score(r, recencies, reverse=True)
            fs = self._quantile_score(f, frequencies)
            ms = self._quantile_score(m, monetary_values)

            score = rs * 100 + fs * 10 + ms

            if r > self.inactivity_days:
                segment = CustomerSegment.HIBERNATING
            elif rs >= 4 and fs >= 4 and ms >= 4:
                segment = CustomerSegment.CHAMPIONS
            elif rs >= 3 and fs >= 4:
                segment = CustomerSegment.LOYAL
            elif rs >= 3 and fs >= 2:
                segment = CustomerSegment.POTENTIAL_LOYALISTS
            elif f <= 1 and rs >= 4:
                segment = CustomerSegment.NEW_CUSTOMERS
            elif rs <= 2 and fs >= 4 and ms >= 4:
                segment = CustomerSegment.CANNOT_LOSE
            elif rs <= 2 and fs >= 3:
                segment = CustomerSegment.AT_RISK
            elif rs >= 3 and fs <= 2:
                segment = CustomerSegment.PROMISING
            else:
                segment = CustomerSegment.NEEDS_ATTENTION

            results[customer_id] = RFMResult(
                customer_id=customer_id,
                recency=r,
                frequency=f,
                monetary=m,
                r_score=rs,
                f_score=fs,
                m_score=ms,
                rfm_score=score,
                segment=segment
            )

        return results

    def calculate_clv(
        self,
        customer_id: str,
        annual_margin: Decimal,
        annual_retention_rate: Decimal,
        forecast_years: int = 5
    ) -> Decimal:
        """
        Calculate discounted expected customer lifetime value.

        Annual expected contribution:
            annual margin * probability of retention

        Future contributions are discounted to present value.
        """
        if customer_id not in self.customers:
            raise ValidationError("Unknown customer.")

        if annual_margin < 0:
            raise ValidationError("Annual margin cannot be negative.")

        if not Decimal("0") <= annual_retention_rate <= Decimal("1"):
            raise ValidationError("Retention rate must be between 0 and 1.")

        if forecast_years <= 0 or forecast_years > 50:
            raise ValidationError("Forecast period must be 1 to 50 years.")

        clv = Decimal("0")
        survival_probability = Decimal("1")

        for year in range(1, forecast_years + 1):
            survival_probability *= annual_retention_rate

            discount_factor = (
                Decimal("1") + self.annual_discount_rate
            ) ** year

            contribution = (
                annual_margin * survival_probability / discount_factor
            )

            clv += contribution

        return clv.quantize(Decimal("0.01"))

    def calculate_churn_probability(
        self,
        customer_id: str
    ) -> Decimal:
        """
        Transparent heuristic churn model.

        This is a rule-based risk indicator, not a trained
        predictive model or a calibrated probability.
        """
        if customer_id not in self.customers:
            raise ValidationError("Unknown customer.")

        records = self.by_customer[customer_id]

        if not records:
            return Decimal("0.95")

        last_purchase = max(
            transaction.transaction_date for transaction in records
        )

        recency = (self.analysis_date - last_purchase).days
        frequency = len(records)

        # Increasing inactivity raises risk.
        inactivity_component = min(
            Decimal("0.70"),
            Decimal(recency) / Decimal(self.inactivity_days * 2)
        )

        # Customers with few purchases have less demonstrated loyalty.
        frequency_component = (
            Decimal("0.20")
            if frequency == 1
            else Decimal("0.10") if frequency == 2
            else Decimal("0")
        )

        probability = min(
            Decimal("0.99"),
            Decimal("0.10")
            + inactivity_component
            + frequency_component
        )

        return probability.quantize(Decimal("0.01"))

    def churn_status(
        self,
        probability: Decimal
    ) -> ChurnStatus:
        if probability >= Decimal("0.70"):
            return ChurnStatus.HIGH
        if probability >= Decimal("0.40"):
            return ChurnStatus.MEDIUM
        return ChurnStatus.LOW

    def calculate_profitability(
        self,
        customer_id: str,
        clv: Decimal | None = None
    ) -> CustomerMetrics:
        if customer_id not in self.customers:
            raise ValidationError("Unknown customer.")

        customer = self.customers[customer_id]
        records = self.by_customer[customer_id]

        revenue = sum(
            (item.revenue for item in records),
            Decimal("0")
        )

        cogs = sum(
            (item.cost_of_goods for item in records),
            Decimal("0")
        )

        service_cost = sum(
            (item.service_cost for item in records),
            Decimal("0")
        )

        total_cost = cogs + service_cost
        gross_profit = revenue - total_cost
        net_profit = gross_profit - customer.acquisition_cost

        margin = (
            gross_profit / revenue * 100
            if revenue > 0
            else Decimal("0")
        )

        aov = (
            revenue / len(records)
            if records
            else Decimal("0")
        )

        churn = self.calculate_churn_probability(customer_id)

        return CustomerMetrics(
            customer_id=customer_id,
            total_revenue=revenue,
            total_cost=total_cost,
            gross_profit=gross_profit,
            acquisition_cost=customer.acquisition_cost,
            net_profit=net_profit,
            profit_margin=margin.quantize(Decimal("0.01")),
            transaction_count=len(records),
            average_order_value=aov.quantize(Decimal("0.01")),
            predicted_clv=clv or Decimal("0"),
            churn_probability=churn,
            churn_status=self.churn_status(churn)
        )

    def cohort_analysis(self) -> dict[str, dict]:
        """Group customers by acquisition month."""

        cohorts = defaultdict(
            lambda: {
                "customers": set(),
                "revenue": Decimal("0"),
                "transactions": 0
            }
        )

        for customer in self.customers.values():
            cohort = customer.acquisition_date.strftime("%Y-%m")
            cohorts[cohort]["customers"].add(customer.customer_id)

        for transaction in self.transactions.values():
            cohort = self.customers[
                transaction.customer_id
            ].acquisition_date.strftime("%Y-%m")

            cohorts[cohort]["revenue"] += transaction.revenue
            cohorts[cohort]["transactions"] += 1

        result = {}

        for cohort, data in sorted(cohorts.items()):
            count = len(data["customers"])

            result[cohort] = {
                "customer_count": count,
                "revenue": str(data["revenue"]),
                "transactions": data["transactions"],
                "revenue_per_customer": str(
                    (data["revenue"] / count).quantize(
                        Decimal("0.01")
                    )
                    if count else Decimal("0")
                )
            }

        return result

    def retention_report(self) -> dict:
        """Calculate observed purchase retention."""

        active = 0
        churned = 0
        never_purchased = 0

        for customer_id in self.customers:
            records = self.by_customer[customer_id]

            if not records:
                never_purchased += 1
                churned += 1
                continue

            last_purchase = max(
                item.transaction_date for item in records
            )

            days = (self.analysis_date - last_purchase).days

            if days <= self.inactivity_days:
                active += 1
            else:
                churned += 1

        total = len(self.customers)

        return {
            "total_customers": total,
            "active_customers": active,
            "churned_customers": churned,
            "never_purchased": never_purchased,
            "retention_rate_percent": round(
                active / total * 100, 2
            ) if total else 0
        }

    def segment_report(self, rfm: dict) -> dict:
        report = defaultdict(
            lambda: {
                "customers": 0,
                "revenue": Decimal("0")
            }
        )

        for customer_id, result in rfm.items():
            key = result.segment.value
            report[key]["customers"] += 1
            report[key]["revenue"] += result.monetary

        return {
            key: {
                "customers": value["customers"],
                "revenue": str(value["revenue"])
            }
            for key, value in sorted(report.items())
        }

    def export_csv(
        self,
        metrics: dict[str, CustomerMetrics],
        output_path: str
    ) -> None:
        """Export customer metrics without exposing unnecessary PII."""

        path = Path(output_path)
        path.parent.mkdir(parents=True, exist_ok=True)

        with path.open(
            "w",
            newline="",
            encoding="utf-8"
        ) as file:
            writer = csv.DictWriter(
                file,
                fieldnames=list(asdict(next(iter(metrics.values()))).keys())
                if metrics else [
                    "customer_id",
                    "total_revenue",
                    "total_cost",
                    "gross_profit",
                    "acquisition_cost",
                    "net_profit",
                    "profit_margin",
                    "transaction_count",
                    "average_order_value",
                    "predicted_clv",
                    "churn_probability",
                    "churn_status"
                ]
            )

            writer.writeheader()

            for metric in metrics.values():
                row = asdict(metric)
                for key, value in row.items():
                    if isinstance(value, Enum):
                        row[key] = value.value
                writer.writerow(row)

    def generate_report(self) -> dict:
        rfm = self.calculate_rfm()

        metrics = {}

        for customer_id, customer in self.customers.items():
            records = self.by_customer[customer_id]

            revenue = sum(
                (item.revenue for item in records),
                Decimal("0")
            )

            costs = sum(
                (
                    item.cost_of_goods + item.service_cost
                    for item in records
                ),
                Decimal("0")
            )

            elapsed_days = max(
                1,
                (self.analysis_date - customer.acquisition_date).days
            )

            elapsed_years = Decimal(elapsed_days) / Decimal("365")

            annual_margin = (
                max(Decimal("0"), revenue - costs) / elapsed_years
            )

            retention = max(
                Decimal("0.05"),
                min(
                    Decimal("0.95"),
                    Decimal("1") - self.calculate_churn_probability(
                        customer_id
                    ) / Decimal("2")
                )
            )

            clv = self.calculate_clv(
                customer_id,
                annual_margin,
                retention
            )

            metrics[customer_id] = self.calculate_profitability(
                customer_id,
                clv
            )

        total_revenue = sum(
            (m.total_revenue for m in metrics.values()),
            Decimal("0")
        )

        total_profit = sum(
            (m.net_profit for m in metrics.values()),
            Decimal("0")
        )

        return {
            "analysis_date": self.analysis_date.isoformat(),
            "customer_count": len(self.customers),
            "transaction_count": len(self.transactions),
            "financials": {
                "total_revenue": str(total_revenue),
                "total_net_profit": str(total_profit),
                "average_customer_revenue": str(
                    (total_revenue / len(metrics)).quantize(
                        Decimal("0.01")
                    ) if metrics else Decimal("0")
                )
            },
            "retention": self.retention_report(),
            "segments": self.segment_report(rfm),
            "cohorts": self.cohort_analysis(),
            "customers": {
                customer_id: {
                    "rfm": {
                        "recency": result.recency,
                        "frequency": result.frequency,
                        "monetary": str(result.monetary),
                        "score": result.rfm_score,
                        "segment": result.segment.value
                    },
                    "profitability": {
                        "revenue": str(metrics[customer_id].total_revenue),
                        "net_profit": str(metrics[customer_id].net_profit),
                        "clv": str(metrics[customer_id].predicted_clv),
                        "churn_probability": str(
                            metrics[customer_id].churn_probability
                        ),
                        "churn_status": metrics[
                            customer_id
                        ].churn_status.value
                    }
                }
                for customer_id, result in rfm.items()
            }
        }


def build_sample_data():
    customers = [
        Customer(
            "C001", "Customer Alpha",
            date(2025, 1, 10), Decimal("100")
        ),
        Customer(
            "C002", "Customer Beta",
            date(2025, 3, 15), Decimal("150")
        ),
        Customer(
            "C003", "Customer Gamma",
            date(2025, 6, 20), Decimal("80")
        ),
        Customer(
            "C004", "Customer Delta",
            date(2026, 1, 5), Decimal("120")
        ),
        Customer(
            "C005", "Customer Epsilon",
            date(2026, 7, 1), Decimal("90")
        ),
        Customer(
            "C006", "Customer Zeta",
            date(2026, 9, 1), Decimal("75")
        ),
        Customer(
            "C007", "Customer Eta",
            date(2026, 10, 1), Decimal("60")
        )
    ]

    transactions = [
        Transaction(
            "T001", "C001", date(2026, 10, 10),
            Decimal("1200"), Decimal("600"), Decimal("80")
        ),
        Transaction(
            "T002", "C001", date(2026, 11, 10),
            Decimal("1500"), Decimal("700"), Decimal("100")
        ),
        Transaction(
            "T003", "C001", date(2026, 12, 1),
            Decimal("1800"), Decimal("850"), Decimal("120")
        ),
        Transaction(
            "T004", "C002", date(2026, 11, 15),
            Decimal("900"), Decimal("400"), Decimal("50")
        ),
        Transaction(
            "T005", "C002", date(2026, 12, 2),
            Decimal("1100"), Decimal("500"), Decimal("60")
        ),
        Transaction(
            "T006", "C003", date(2026, 6, 10),
            Decimal("700"), Decimal("350"), Decimal("40")
        ),
        Transaction(
            "T007", "C003", date(2026, 7, 15),
            Decimal("800"), Decimal("400"), Decimal("50")
        ),
        Transaction(
            "T008", "C004", date(2026, 11, 20),
            Decimal("500"), Decimal("200"), Decimal("30")
        ),
        Transaction(
            "T009", "C005", date(2026, 12, 5),
            Decimal("600"), Decimal("250"), Decimal("40")
        ),
        Transaction(
            "T010", "C006", date(2026, 10, 15),
            Decimal("450"), Decimal("180"), Decimal("25")
        )
    ]

    return customers, transactions


def main():
    analysis_date = date(2026, 12, 8)

    customers, transactions = build_sample_data()

    engine = CustomerAnalytics(
        customers=customers,
        transactions=transactions,
        analysis_date=analysis_date,
        inactivity_days=90,
        annual_discount_rate=Decimal("0.10")
    )

    report = engine.generate_report()

    output_dir = Path("customer_analytics_output")
    output_dir.mkdir(exist_ok=True)

    json_path = output_dir / "customer_analytics_report.json"

    with json_path.open("w", encoding="utf-8") as file:
        json.dump(report, file, indent=4, ensure_ascii=False)

    metrics = {}

    for customer_id in engine.customers:
        metrics[customer_id] = engine.calculate_profitability(
            customer_id,
            Decimal(
                report["customers"][customer_id]["profitability"]["clv"]
            )
        )

    engine.export_csv(
        metrics,
        str(output_dir / "customer_profitability.csv")
    )

    assert report["customer_count"] == 7
    assert report["transaction_count"] == 10
    assert report["financials"]["total_revenue"] == "9550"

    print("CUSTOMER ANALYTICS REPORT")
    print("=" * 60)
    print(json.dumps(report, indent=4))
    print(f"\nReports saved to: {output_dir.resolve()}")


if __name__ == "__main__":
    try:
        main()
    except (AnalyticsError, OSError, InvalidOperation, ValueError) as exc:
        LOGGER.exception("Customer analytics execution failed: %s", exc)
        raise SystemExit(1)
