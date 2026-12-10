#!/usr/bin/env python3
"""
COHORT ANALYSIS ENGINE

Implements:
- Acquisition cohort construction
- Monthly active-user retention
- Retention matrices
- Revenue cohort analysis
- Cohort size and retention calculations
- Revenue per acquired customer
- Data validation and anomaly detection
- CSV reporting
- Reproducible synthetic datasets

Python 3.10+
Standard library only.
"""

from __future__ import annotations

import csv
import logging
import random
from collections import defaultdict
from dataclasses import dataclass
from datetime import date, datetime
from enum import Enum
from pathlib import Path
from typing import Iterable


logging.basicConfig(
    level=logging.INFO,
    format="%(levelname)s: %(message)s"
)

LOGGER = logging.getLogger("cohort_analysis")


class EventType(str, Enum):
    SIGNUP = "signup"
    PURCHASE = "purchase"
    ACTIVITY = "activity"
    REFUND = "refund"


@dataclass(frozen=True)
class Customer:
    customer_id: str
    acquisition_date: date
    acquisition_channel: str


@dataclass(frozen=True)
class Event:
    event_id: str
    customer_id: str
    event_date: date
    event_type: EventType
    amount: float = 0.0


@dataclass(frozen=True)
class CohortMetrics:
    cohort: str
    period: int
    cohort_size: int
    active_customers: int
    retention_rate: float
    revenue: float
    revenue_per_customer: float


class CohortError(Exception):
    """Base exception for cohort analysis."""


class DataValidationError(CohortError):
    """Raised when input records violate domain constraints."""


def month_index(value: date) -> int:
    """Convert a date into a monotonically increasing month index."""
    return value.year * 12 + value.month - 1


def month_label(value: date) -> str:
    return value.strftime("%Y-%m")


def month_difference(start: date, end: date) -> int:
    return month_index(end) - month_index(start)


class CohortAnalyzer:
    def __init__(
        self,
        customers: Iterable[Customer],
        events: Iterable[Event]
    ):
        self.customers = list(customers)
        self.events = list(events)

        self.customer_map: dict[str, Customer] = {}
        self.cohort_members: dict[str, set[str]] = defaultdict(set)
        self.activity: dict[str, set[int]] = defaultdict(set)
        self.revenue: dict[str, dict[int, float]] = defaultdict(
            lambda: defaultdict(float)
        )

        self._validate()
        self._construct_cohorts()

    def _validate(self) -> None:
        if not self.customers:
            raise DataValidationError("At least one customer is required.")

        for customer in self.customers:
            if not customer.customer_id.strip():
                raise DataValidationError("Customer ID cannot be empty.")

            if customer.customer_id in self.customer_map:
                raise DataValidationError(
                    f"Duplicate customer: {customer.customer_id}"
                )

            if not customer.acquisition_channel.strip():
                raise DataValidationError("Acquisition channel is required.")

            self.customer_map[customer.customer_id] = customer

        event_ids = set()

        for event in self.events:
            if not event.event_id.strip():
                raise DataValidationError("Event ID cannot be empty.")

            if event.event_id in event_ids:
                raise DataValidationError(
                    f"Duplicate event: {event.event_id}"
                )

            event_ids.add(event.event_id)

            if event.customer_id not in self.customer_map:
                raise DataValidationError(
                    f"Unknown customer: {event.customer_id}"
                )

            customer = self.customer_map[event.customer_id]

            if event.event_date < customer.acquisition_date:
                raise DataValidationError(
                    f"Event {event.event_id} predates acquisition."
                )

            if not isinstance(event.amount, (int, float)):
                raise DataValidationError("Invalid monetary amount.")

            if event.amount < 0:
                raise DataValidationError("Negative event amounts are invalid.")

            if event.event_type == EventType.PURCHASE and event.amount <= 0:
                raise DataValidationError(
                    "Purchase amount must be positive."
                )

            if event.event_type != EventType.PURCHASE and event.amount != 0:
                raise DataValidationError(
                    "Only purchase events may contain revenue."
                )

    def _construct_cohorts(self) -> None:
        # Acquisition cohorts are determined by the first recorded
        # acquisition date, not by subsequent activity.
        for customer in self.customers:
            label = month_label(customer.acquisition_date)
            self.cohort_members[label].add(customer.customer_id)

        for event in self.events:
            customer = self.customer_map[event.customer_id]
            cohort_month = month_label(customer.acquisition_date)
            period = month_difference(
                customer.acquisition_date,
                event.event_date
            )

            if event.event_type in (
                EventType.ACTIVITY,
                EventType.PURCHASE
            ):
                self.activity[event.customer_id].add(period)

            if event.event_type == EventType.PURCHASE:
                self.revenue[cohort_month][period] += event.amount

            elif event.event_type == EventType.REFUND:
                # Refunds reduce recognized revenue in their event month.
                self.revenue[cohort_month][period] -= event.amount

    def cohort_sizes(self) -> dict[str, int]:
        return {
            cohort: len(members)
            for cohort, members in sorted(self.cohort_members.items())
        }

    def retention_matrix(self) -> dict[str, dict[int, float]]:
        result = {}

        for cohort, members in sorted(self.cohort_members.items()):
            result[cohort] = {}

            for period in self._periods_for_cohort(cohort):
                active = sum(
                    period in self.activity[customer_id]
                    for customer_id in members
                )

                result[cohort][period] = (
                    active / len(members) * 100
                )

        return result

    def _periods_for_cohort(self, cohort: str) -> range:
        year, month = map(int, cohort.split("-"))
        cohort_date = date(year, month, 1)

        latest = max(
            (month_index(event.event_date) for event in self.events),
            default=month_index(cohort_date)
        )

        maximum_period = max(
            0, latest - month_index(cohort_date)
        )

        return range(maximum_period + 1)

    def revenue_matrix(self) -> dict[str, dict[int, float]]:
        result = {}

        for cohort, members in sorted(self.cohort_members.items()):
            result[cohort] = {}

            for period in self._periods_for_cohort(cohort):
                amount = self.revenue[cohort].get(period, 0.0)
                result[cohort][period] = round(amount, 2)

        return result

    def calculate_metrics(self) -> list[CohortMetrics]:
        retention = self.retention_matrix()
        revenue = self.revenue_matrix()
        sizes = self.cohort_sizes()

        metrics = []

        for cohort, periods in retention.items():
            for period, rate in periods.items():
                size = sizes[cohort]
                amount = revenue[cohort][period]

                metrics.append(
                    CohortMetrics(
                        cohort=cohort,
                        period=period,
                        cohort_size=size,
                        active_customers=round(size * rate / 100),
                        retention_rate=round(rate, 2),
                        revenue=amount,
                        revenue_per_customer=round(
                            amount / size, 2
                        )
                    )
                )

        return metrics

    def channel_analysis(self) -> dict[str, dict[str, float]]:
        groups: dict[str, set[str]] = defaultdict(set)

        for customer in self.customers:
            groups[customer.acquisition_channel].add(
                customer.customer_id
            )

        results = {}

        for channel, customer_ids in groups.items():
            total_revenue = 0.0
            active = 0

            for customer_id in customer_ids:
                total_revenue += sum(
                    event.amount if event.event_type == EventType.PURCHASE
                    else -event.amount if event.event_type == EventType.REFUND
                    else 0.0
                    for event in self.events
                    if event.customer_id == customer_id
                )

                if self.activity[customer_id]:
                    active += 1

            size = len(customer_ids)

            results[channel] = {
                "customers": size,
                "active_customers": active,
                "activity_rate": round(active / size * 100, 2),
                "net_revenue": round(total_revenue, 2),
                "revenue_per_customer": round(
                    total_revenue / size, 2
                )
            }

        return results

    def export_metrics(self, filename: str) -> None:
        path = Path(filename)
        path.parent.mkdir(parents=True, exist_ok=True)

        rows = self.calculate_metrics()

        with path.open("w", newline="", encoding="utf-8") as file:
            writer = csv.DictWriter(
                file,
                fieldnames=list(CohortMetrics.__dataclass_fields__)
            )
            writer.writeheader()

            for metric in rows:
                writer.writerow(metric.__dict__)

        LOGGER.info("Exported %d records to %s", len(rows), path)

    def print_retention_matrix(self) -> None:
        matrix = self.retention_matrix()

        periods = sorted({
            period
            for values in matrix.values()
            for period in values
        })

        print("\nMONTHLY RETENTION MATRIX (%)")
        print("Cohort  " + " ".join(f"M{p:>7}" for p in periods))

        for cohort, values in matrix.items():
            row = [
                f"{values[p]:8.2f}" if p in values else "       -"
                for p in periods
            ]
            print(f"{cohort} " + " ".join(row))

    def print_revenue_matrix(self) -> None:
        matrix = self.revenue_matrix()

        periods = sorted({
            period
            for values in matrix.values()
            for period in values
        })

        print("\nMONTHLY COHORT REVENUE")
        print("Cohort  " + " ".join(f"M{p:>9}" for p in periods))

        for cohort, values in matrix.items():
            row = [
                f"{values[p]:10.2f}" if p in values else "         -"
                for p in periods
            ]
            print(f"{cohort} " + " ".join(row))


def generate_demo_data() -> tuple[list[Customer], list[Event]]:
    random.seed(42)

    customers = []
    events = []

    channels = ["Organic", "Paid Search", "Referral"]

    acquisition_dates = [
        date(2026, 1, 5),
        date(2026, 1, 12),
        date(2026, 1, 20),
        date(2026, 2, 4),
        date(2026, 2, 14),
        date(2026, 2, 22),
        date(2026, 3, 3),
        date(2026, 3, 11),
        date(2026, 3, 19),
        date(2026, 3, 25),
        date(2026, 4, 2),
        date(2026, 4, 13)
    ]

    event_counter = 1

    for index, acquired in enumerate(acquisition_dates):
        customer_id = f"C{index + 1:04d}"

        customer = Customer(
            customer_id=customer_id,
            acquisition_date=acquired,
            acquisition_channel=channels[index % len(channels)]
        )

        customers.append(customer)

        # Every customer has an acquisition-month purchase.
        events.append(
            Event(
                event_id=f"E{event_counter:05d}",
                customer_id=customer_id,
                event_date=acquired,
                event_type=EventType.PURCHASE,
                amount=round(random.uniform(100, 500), 2)
            )
        )
        event_counter += 1

        # Simulate subsequent activity and purchasing.
        for period in range(1, 4):
            if random.random() < 0.7 - period * 0.12:
                year = acquired.year + (
                    acquired.month - 1 + period
                ) // 12
                month = (acquired.month - 1 + period) % 12 + 1

                activity_date = date(year, month, 10)

                events.append(
                    Event(
                        event_id=f"E{event_counter:05d}",
                        customer_id=customer_id,
                        event_date=activity_date,
                        event_type=EventType.ACTIVITY
                    )
                )
                event_counter += 1

                if random.random() < 0.6:
                    events.append(
                        Event(
                            event_id=f"E{event_counter:05d}",
                            customer_id=customer_id,
                            event_date=activity_date,
                            event_type=EventType.PURCHASE,
                            amount=round(
                                random.uniform(50, 300), 2
                            )
                        )
                    )
                    event_counter += 1

    return customers, events


def run_tests(analyzer: CohortAnalyzer) -> None:
    sizes = analyzer.cohort_sizes()
    retention = analyzer.retention_matrix()

    assert sum(sizes.values()) == len(analyzer.customers)
    assert all(size > 0 for size in sizes.values())

    for cohort, periods in retention.items():
        assert periods[0] == 0.0
        assert all(0 <= value <= 100 for value in periods.values())

    metrics = analyzer.calculate_metrics()
    assert len(metrics) > 0

    # Every acquisition cohort must have a defined period zero.
    assert all(0 in periods for periods in retention.values())

    LOGGER.info("All validation assertions passed.")


def main() -> None:
    customers, events = generate_demo_data()

    analyzer = CohortAnalyzer(customers, events)

    run_tests(analyzer)

    print("\nACQUISITION COHORT SIZES")
    for cohort, size in analyzer.cohort_sizes().items():
        print(f"{cohort}: {size} customers")

    analyzer.print_retention_matrix()
    analyzer.print_revenue_matrix()

    print("\nCOHORT METRICS")
    for metric in analyzer.calculate_metrics():
        print(
            f"{metric.cohort} | M{metric.period} | "
            f"Size={metric.cohort_size} | "
            f"Active={metric.active_customers} | "
            f"Retention={metric.retention_rate:.2f}% | "
            f"Revenue={metric.revenue:.2f} | "
            f"Revenue/Customer={metric.revenue_per_customer:.2f}"
        )

    print("\nACQUISITION CHANNEL PERFORMANCE")
    for channel, metrics in analyzer.channel_analysis().items():
        print(f"{channel}: {metrics}")

    analyzer.export_metrics("reports/cohort_metrics.csv")


if __name__ == "__main__":
    try:
        main()
    except (CohortError, OSError, ValueError) as error:
        LOGGER.error("Cohort analysis failed: %s", error)
        raise SystemExit(1)
