#!/usr/bin/env python3
"""
Tableau Calculations: Table Calculations, LOD Expressions, Parameters, and Sets.

A self-contained analytical simulation using Python's standard library.
Demonstrates aggregation, table calculations, FIXED/INCLUDE/EXCLUDE LOD,
dynamic parameters, set membership, filtering, and analytical validation.
"""

from __future__ import annotations

from collections import defaultdict
from dataclasses import dataclass
from datetime import date
from decimal import Decimal, ROUND_HALF_UP
from enum import Enum
from typing import Callable, Iterable


# ============================================================
# DOMAIN MODEL
# ============================================================

class Region(str, Enum):
    EAST = "East"
    WEST = "West"
    NORTH = "North"
    SOUTH = "South"


class Segment(str, Enum):
    CONSUMER = "Consumer"
    CORPORATE = "Corporate"
    HOME_OFFICE = "Home Office"


@dataclass(frozen=True)
class Sale:
    order_id: str
    order_date: date
    region: Region
    category: str
    subcategory: str
    customer_id: str
    segment: Segment
    sales: Decimal
    profit: Decimal
    quantity: int

    def __post_init__(self) -> None:
        if not self.order_id or not self.customer_id:
            raise ValueError("Order and customer identifiers are required.")
        if self.sales < 0:
            raise ValueError("Sales cannot be negative.")
        if self.quantity <= 0:
            raise ValueError("Quantity must be positive.")


def money(value: Decimal) -> Decimal:
    return value.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)


# ============================================================
# SAMPLE ANALYTICAL DATA
# ============================================================

def create_sales() -> list[Sale]:
    raw = [
        ("O001", "2026-01-05", "East", "Technology", "Phones", "C01", "Consumer", "1200", "240", 2),
        ("O002", "2026-01-08", "East", "Furniture", "Chairs", "C02", "Corporate", "800", "120", 4),
        ("O003", "2026-01-12", "West", "Technology", "Laptops", "C01", "Consumer", "2500", "500", 1),
        ("O004", "2026-01-15", "West", "Office Supplies", "Paper", "C03", "Home Office", "300", "60", 10),
        ("O005", "2026-02-03", "North", "Technology", "Phones", "C04", "Corporate", "1800", "360", 3),
        ("O006", "2026-02-10", "North", "Furniture", "Tables", "C02", "Consumer", "1400", "140", 2),
        ("O007", "2026-02-14", "South", "Technology", "Laptops", "C05", "Consumer", "3200", "640", 2),
        ("O008", "2026-02-18", "South", "Office Supplies", "Paper", "C06", "Corporate", "450", "90", 15),
        ("O009", "2026-03-02", "East", "Technology", "Phones", "C03", "Consumer", "1600", "320", 2),
        ("O010", "2026-03-08", "West", "Furniture", "Chairs", "C07", "Home Office", "900", "135", 3),
        ("O011", "2026-03-11", "North", "Office Supplies", "Paper", "C01", "Consumer", "250", "50", 8),
        ("O012", "2026-03-20", "South", "Technology", "Laptops", "C08", "Corporate", "4000", "800", 2),
    ]

    return [
        Sale(
            order_id=row[0],
            order_date=date.fromisoformat(row[1]),
            region=Region(row[2]),
            category=row[3],
            subcategory=row[4],
            customer_id=row[5],
            segment=Segment(row[6]),
            sales=Decimal(row[7]),
            profit=Decimal(row[8]),
            quantity=row[9],
        )
        for row in raw
    ]


# ============================================================
# PARAMETERS
# ============================================================

@dataclass
class Parameter:
    name: str
    value: object
    validator: Callable[[object], bool]

    def set(self, value: object) -> None:
        if not self.validator(value):
            raise ValueError(f"Invalid value for parameter: {self.name}")
        self.value = value


class ParameterManager:
    """Maintains validated, user-controlled analytical inputs."""

    def __init__(self) -> None:
        self.parameters = {
            "minimum_sales": Parameter(
                "minimum_sales",
                Decimal("500"),
                lambda value: isinstance(value, Decimal) and value >= 0,
            ),
            "selected_region": Parameter(
                "selected_region",
                "All",
                lambda value: value == "All"
                or value in {region.value for region in Region},
            ),
            "top_n": Parameter(
                "top_n",
                3,
                lambda value: isinstance(value, int)
                and not isinstance(value, bool)
                and 1 <= value <= 100,
            ),
            "profit_target": Parameter(
                "profit_target",
                Decimal("200"),
                lambda value: isinstance(value, Decimal) and value >= 0,
            ),
        }

    def get(self, name: str) -> object:
        if name not in self.parameters:
            raise KeyError(f"Unknown parameter: {name}")
        return self.parameters[name].value

    def update(self, name: str, value: object) -> None:
        if name not in self.parameters:
            raise KeyError(f"Unknown parameter: {name}")
        self.parameters[name].set(value)


# ============================================================
# SETS
# ============================================================

class AnalyticalSet:
    """
    Represents a Tableau-style set.

    Static membership is explicitly defined.
    Dynamic membership is evaluated from a condition.
    """

    def __init__(self, name: str, members: Iterable[str]) -> None:
        self.name = name
        self.members = frozenset(members)

    def contains(self, value: str) -> bool:
        return value in self.members

    def evaluate(self, records: Iterable[Sale]) -> set[str]:
        return {
            record.customer_id
            for record in records
            if record.customer_id in self.members
        }

    def combine(
        self,
        other: "AnalyticalSet",
        operation: str,
    ) -> "AnalyticalSet":
        operations = {
            "union": self.members | other.members,
            "intersection": self.members & other.members,
            "difference": self.members - other.members,
        }

        if operation not in operations:
            raise ValueError("Supported operations: union, intersection, difference")

        return AnalyticalSet(
            f"{self.name}_{operation}_{other.name}",
            operations[operation],
        )


class DynamicSet:
    def __init__(self, name: str, predicate: Callable[[Sale], bool]) -> None:
        self.name = name
        self.predicate = predicate

    def evaluate(self, records: Iterable[Sale]) -> set[str]:
        return {
            record.customer_id
            for record in records
            if self.predicate(record)
        }


# ============================================================
# AGGREGATION ENGINE
# ============================================================

class AnalyticsEngine:
    def __init__(self, records: list[Sale]) -> None:
        if not records:
            raise ValueError("Dataset cannot be empty.")

        self.records = records
        self.parameters = ParameterManager()

    def filter_records(self) -> list[Sale]:
        minimum = self.parameters.get("minimum_sales")
        region = self.parameters.get("selected_region")

        return [
            record
            for record in self.records
            if record.sales >= minimum
            and (region == "All" or record.region.value == region)
        ]

    @staticmethod
    def group_sum(
        records: Iterable[Sale],
        key_function: Callable[[Sale], object],
        measure: Callable[[Sale], Decimal],
    ) -> dict[object, Decimal]:
        result: dict[object, Decimal] = defaultdict(Decimal)

        for record in records:
            result[key_function(record)] += measure(record)

        return dict(result)

    def sales_by_region(self) -> dict[str, Decimal]:
        grouped = self.group_sum(
            self.records,
            lambda record: record.region.value,
            lambda record: record.sales,
        )
        return {str(key): money(value) for key, value in grouped.items()}

    # ========================================================
    # TABLE CALCULATIONS
    # ========================================================

    def running_total(
        self,
        values: list[tuple[object, Decimal]],
    ) -> list[tuple[object, Decimal]]:
        """
        Running Sum:
        WINDOW_SUM with an expanding partition from first row
        to current row.
        """
        running = Decimal("0")
        result = []

        for key, value in values:
            running += value
            result.append((key, money(running)))

        return result

    @staticmethod
    def percent_of_total(
        values: dict[object, Decimal],
    ) -> dict[object, Decimal]:
        total = sum(values.values(), Decimal("0"))

        if total == 0:
            return {key: Decimal("0") for key in values}

        return {
            key: money(value / total * 100)
            for key, value in values.items()
        }

    @staticmethod
    def rank_values(
        values: dict[object, Decimal],
        descending: bool = True,
    ) -> dict[object, int]:
        """
        Competition ranking:
        1, 2, 2, 4.

        Equal values receive equal ranks.
        """
        ordered = sorted(
            values.items(),
            key=lambda item: item[1],
            reverse=descending,
        )

        ranks: dict[object, int] = {}
        previous = None
        current_rank = 0

        for position, (key, value) in enumerate(ordered, start=1):
            if value != previous:
                current_rank = position
                previous = value

            ranks[key] = current_rank

        return ranks

    @staticmethod
    def moving_average(
        values: list[Decimal],
        window: int = 3,
    ) -> list[Decimal]:
        if window <= 0:
            raise ValueError("Window must be positive.")

        result = []

        for index in range(len(values)):
            start = max(0, index - window + 1)
            section = values[start:index + 1]
            result.append(
                money(sum(section, Decimal("0")) / len(section))
            )

        return result

    @staticmethod
    def lookup_previous(
        values: list[tuple[object, Decimal]],
    ) -> list[tuple[object, Decimal | None]]:
        """Equivalent to LOOKUP(SUM([Sales]), -1)."""
        return [
            (key, values[index - 1][1] if index > 0 else None)
            for index, (key, _) in enumerate(values)
        ]

    # ========================================================
    # LEVEL OF DETAIL EXPRESSIONS
    # ========================================================

    def fixed_region_sales(self) -> dict[str, Decimal]:
        """
        FIXED [Region] : SUM([Sales])

        Calculates region-level sales independently of the
        dimensions used to display the visualization.
        """
        return self.sales_by_region()

    def fixed_customer_sales(self) -> dict[str, Decimal]:
        """FIXED [Customer ID] : SUM([Sales])"""
        grouped = self.group_sum(
            self.records,
            lambda record: record.customer_id,
            lambda record: record.sales,
        )
        return {str(k): money(v) for k, v in grouped.items()}

    def include_region_category(self) -> dict[tuple[str, str], Decimal]:
        """
        INCLUDE [Region], [Category] : SUM([Sales])

        Adds finer dimensions to the current visualization grain.
        The example view grain is Category.
        """
        grouped = self.group_sum(
            self.records,
            lambda record: (record.region.value, record.category),
            lambda record: record.sales,
        )
        return {
            key: money(value)
            for key, value in grouped.items()
        }

    def exclude_region_sales(self) -> dict[str, Decimal]:
        """
        EXCLUDE [Region] : SUM([Sales])

        The displayed grain is Region + Category.
        Removing Region produces category-level sales.
        """
        grouped = self.group_sum(
            self.records,
            lambda record: record.category,
            lambda record: record.sales,
        )
        return {
            str(key): money(value)
            for key, value in grouped.items()
        }

    def customer_average_order_value(self) -> dict[str, Decimal]:
        """FIXED [Customer ID] : AVG([Sales])"""
        totals: dict[str, Decimal] = defaultdict(Decimal)
        counts: dict[str, int] = defaultdict(int)

        for record in self.records:
            totals[record.customer_id] += record.sales
            counts[record.customer_id] += 1

        return {
            customer: money(total / counts[customer])
            for customer, total in totals.items()
        }

    # ========================================================
    # PARAMETER-DRIVEN ANALYSIS
    # ========================================================

    def top_regions(self) -> list[tuple[str, Decimal]]:
        totals = self.sales_by_region()
        limit = self.parameters.get("top_n")

        return sorted(
            totals.items(),
            key=lambda item: item[1],
            reverse=True,
        )[:limit]

    def profit_target_status(self) -> dict[str, str]:
        target = self.parameters.get("profit_target")

        profits = self.group_sum(
            self.records,
            lambda record: record.region.value,
            lambda record: record.profit,
        )

        return {
            str(region): (
                "TARGET MET" if profit >= target else "BELOW TARGET"
            )
            for region, profit in profits.items()
        }

    # ========================================================
    # SET-BASED ANALYSIS
    # ========================================================

    def customer_sets(self) -> tuple[AnalyticalSet, AnalyticalSet]:
        high_value = AnalyticalSet(
            "High Value Customers",
            {"C01", "C05", "C08"},
        )

        corporate_customers = AnalyticalSet(
            "Corporate Customers",
            {
                record.customer_id
                for record in self.records
                if record.segment == Segment.CORPORATE
            },
        )

        return high_value, corporate_customers

    def dynamic_profitable_customers(self) -> set[str]:
        target = self.parameters.get("profit_target")

        profits: dict[str, Decimal] = defaultdict(Decimal)

        for record in self.records:
            profits[record.customer_id] += record.profit

        return {
            customer
            for customer, profit in profits.items()
            if profit >= target
        }

    # ========================================================
    # VALIDATION AND REPORTING
    # ========================================================

    def validate_dataset(self) -> None:
        identifiers = [record.order_id for record in self.records]

        if len(identifiers) != len(set(identifiers)):
            raise ValueError("Duplicate order identifiers detected.")

        if any(record.quantity <= 0 for record in self.records):
            raise ValueError("Invalid quantity detected.")

    def report(self) -> None:
        self.validate_dataset()

        print("\nTABLEAU CALCULATIONS ANALYTICS REPORT")
        print("=" * 55)

        print("\n1. Sales by Region")
        region_sales = self.sales_by_region()

        for region, sales in sorted(region_sales.items()):
            print(f"{region:12} {sales:>12}")

        print("\n2. Percent of Total")
        for region, percentage in self.percent_of_total(region_sales).items():
            print(f"{region:12} {percentage:>8}%")

        print("\n3. Region Ranking")
        for region, rank in self.rank_values(region_sales).items():
            print(f"{region:12} Rank {rank}")

        print("\n4. Running Total by Region")
        ordered = sorted(region_sales.items())
        for region, value in self.running_total(ordered):
            print(f"{region:12} {value}")

        print("\n5. FIXED Customer Sales")
        for customer, total in sorted(self.fixed_customer_sales().items()):
            print(f"{customer:12} {total}")

        print("\n6. INCLUDE Region and Category")
        for key, total in sorted(self.include_region_category().items()):
            print(f"{key}: {total}")

        print("\n7. EXCLUDE Region")
        for category, total in sorted(self.exclude_region_sales().items()):
            print(f"{category:20} {total}")

        print("\n8. Parameter-Driven Top Regions")
        for region, total in self.top_regions():
            print(f"{region:12} {total}")

        print("\n9. Profit Target Evaluation")
        for region, status in self.profit_target_status().items():
            print(f"{region:12} {status}")

        print("\n10. Set Operations")
        high_value, corporate = self.customer_sets()

        union = high_value.combine(corporate, "union")
        intersection = high_value.combine(corporate, "intersection")
        difference = high_value.combine(corporate, "difference")

        print("High-value:", sorted(high_value.members))
        print("Corporate:", sorted(corporate.members))
        print("Union:", sorted(union.members))
        print("Intersection:", sorted(intersection.members))
        print("Difference:", sorted(difference.members))

        print("\n11. Dynamic Profitable Customer Set")
        print(sorted(self.dynamic_profitable_customers()))

        print("\n12. Customer Average Order Value")
        for customer, average in sorted(
            self.customer_average_order_value().items()
        ):
            print(f"{customer:12} {average}")

        print("\n13. Moving Average of Region Sales")
        monthly_values = [
            money(sum(
                (record.sales for record in self.records
                 if record.order_date.month == month),
                Decimal("0"),
            ))
            for month in (1, 2, 3)
        ]

        print(self.moving_average(monthly_values, window=2))

        print("\nReport completed successfully.")


# ============================================================
# EXECUTABLE TESTS
# ============================================================

def run_tests() -> None:
    assert AnalyticsEngine.moving_average(
        [Decimal("10"), Decimal("20"), Decimal("30")], 2
    ) == [
        Decimal("10.00"),
        Decimal("15.00"),
        Decimal("25.00"),
    ]

    ranks = AnalyticsEngine.rank_values({
        "A": Decimal("100"),
        "B": Decimal("100"),
        "C": Decimal("50"),
    })
    assert ranks == {"A": 1, "B": 1, "C": 3}

    percentages = AnalyticsEngine.percent_of_total({
        "A": Decimal("25"),
        "B": Decimal("75"),
    })
    assert percentages["A"] == Decimal("25.00")
    assert percentages["B"] == Decimal("75.00")

    try:
        ParameterManager().update("top_n", 0)
        raise AssertionError("Invalid parameter was accepted.")
    except ValueError:
        pass

    empty_total = AnalyticsEngine.percent_of_total({
        "A": Decimal("0"),
        "B": Decimal("0"),
    })
    assert all(value == 0 for value in empty_total.values())

    print("All analytical tests passed.")


def main() -> None:
    run_tests()

    engine = AnalyticsEngine(create_sales())
    engine.report()

    # Demonstrate controlled parameter modification.
    engine.parameters.update("top_n", 2)
    engine.parameters.update("minimum_sales", Decimal("1000"))

    print("\nFiltered records:", len(engine.filter_records()))
    print("Updated top regions:", engine.top_regions())


if __name__ == "__main__":
    main()
