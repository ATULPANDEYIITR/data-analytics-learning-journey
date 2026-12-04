#!/usr/bin/env python3
"""
Tableau Advanced Dashboards
A self-contained simulation of advanced dashboard interactions,
filter propagation, navigation, storytelling, and performance monitoring.

Runtime: Python 3.10+
Dependencies: Python standard library only.
"""

from __future__ import annotations

import json
import logging
import statistics
import time
from collections import defaultdict
from dataclasses import asdict, dataclass, field
from enum import Enum
from typing import Any, Callable, Optional


logging.basicConfig(
    level=logging.INFO,
    format="%(levelname)s: %(message)s"
)
logger = logging.getLogger("tableau_dashboard")


class DashboardError(Exception):
    """Base exception for dashboard operations."""


class ValidationError(DashboardError):
    """Raised when dashboard configuration is invalid."""


class NavigationError(DashboardError):
    """Raised when navigation cannot be completed."""


class ActionType(Enum):
    FILTER = "filter"
    HIGHLIGHT = "highlight"
    NAVIGATION = "navigation"
    URL = "url"
    PARAMETER = "parameter"


class FilterType(Enum):
    EXACT = "exact"
    RANGE = "range"
    SET = "set"


class DashboardState(Enum):
    ACTIVE = "active"
    INACTIVE = "inactive"
    LOADING = "loading"
    ERROR = "error"


@dataclass(frozen=True)
class SalesRecord:
    order_id: str
    region: str
    category: str
    product: str
    sales: float
    profit: float
    quantity: int
    order_date: str

    def __post_init__(self):
        if not self.order_id:
            raise ValidationError("Order ID cannot be empty.")
        if self.sales < 0:
            raise ValidationError("Sales cannot be negative.")
        if self.quantity < 0:
            raise ValidationError("Quantity cannot be negative.")
        if not self.region or not self.category:
            raise ValidationError("Region and category are required.")


@dataclass
class DashboardFilter:
    name: str
    field_name: str
    filter_type: FilterType
    value: Any = None
    enabled: bool = True

    def validate(self):
        allowed = {f.name for f in SalesRecord.__dataclass_fields__.values()}
        if self.field_name not in allowed:
            raise ValidationError(
                f"Unknown filter field: {self.field_name}"
            )

        if self.filter_type == FilterType.RANGE:
            if (
                not isinstance(self.value, (tuple, list))
                or len(self.value) != 2
                or self.value[0] > self.value[1]
            ):
                raise ValidationError(
                    f"Invalid range filter: {self.name}"
                )

        if self.filter_type == FilterType.SET:
            if not isinstance(self.value, (set, list, tuple)):
                raise ValidationError(
                    f"Set filter requires a collection: {self.name}"
                )

    def matches(self, record: SalesRecord) -> bool:
        if not self.enabled or self.value is None:
            return True

        actual = getattr(record, self.field_name)

        if self.filter_type == FilterType.EXACT:
            return actual == self.value

        if self.filter_type == FilterType.RANGE:
            lower, upper = self.value
            return lower <= actual <= upper

        if self.filter_type == FilterType.SET:
            return actual in self.value

        raise ValidationError("Unsupported filter type.")


@dataclass
class DashboardAction:
    action_id: str
    action_type: ActionType
    source_sheet: str
    target_sheet: Optional[str] = None
    target_dashboard: Optional[str] = None
    field_mapping: dict[str, str] = field(default_factory=dict)
    enabled: bool = True


@dataclass
class DashboardSheet:
    name: str
    description: str
    filters: dict[str, DashboardFilter] = field(default_factory=dict)
    state: DashboardState = DashboardState.ACTIVE


@dataclass
class StoryPoint:
    title: str
    observation: str
    metric: str
    value: float
    implication: str


class PerformanceMonitor:
    """Collects execution measurements and reports latency."""

    def __init__(self):
        self.measurements: dict[str, list[float]] = defaultdict(list)

    def measure(self, operation: str, function: Callable):
        start = time.perf_counter()
        try:
            return function()
        finally:
            elapsed = (time.perf_counter() - start) * 1000
            self.measurements[operation].append(elapsed)

    def report(self):
        result = {}

        for operation, values in self.measurements.items():
            result[operation] = {
                "calls": len(values),
                "average_ms": round(statistics.mean(values), 4),
                "maximum_ms": round(max(values), 4),
            }

        return result


class DashboardEngine:
    """
    Simulates a multi-sheet analytical dashboard.

    Filters are evaluated before aggregation.
    Actions modify dashboard state without modifying source records.
    """

    def __init__(self, records: list[SalesRecord]):
        self.records = records
        self.sheets: dict[str, DashboardSheet] = {}
        self.actions: dict[str, DashboardAction] = {}
        self.current_dashboard = "Executive Overview"
        self.dashboard_history = [self.current_dashboard]
        self.parameters: dict[str, Any] = {}
        self.highlighted: set[str] = set()
        self.monitor = PerformanceMonitor()

        self._validate_dataset()

    def _validate_dataset(self):
        identifiers = [record.order_id for record in self.records]

        if len(identifiers) != len(set(identifiers)):
            raise ValidationError("Duplicate order IDs detected.")

        if not self.records:
            raise ValidationError("Dataset cannot be empty.")

    def add_sheet(self, sheet: DashboardSheet):
        if not sheet.name:
            raise ValidationError("Sheet name cannot be empty.")

        if sheet.name in self.sheets:
            raise ValidationError("Sheet already exists.")

        self.sheets[sheet.name] = sheet

    def add_action(self, action: DashboardAction):
        if action.action_id in self.actions:
            raise ValidationError("Duplicate action ID.")

        if action.source_sheet not in self.sheets:
            raise ValidationError("Source sheet does not exist.")

        if (
            action.action_type == ActionType.NAVIGATION
            and action.target_dashboard is None
        ):
            raise ValidationError(
                "Navigation action requires a destination."
            )

        if (
            action.action_type == ActionType.FILTER
            and action.target_sheet not in self.sheets
        ):
            raise ValidationError(
                "Filter action requires an existing target sheet."
            )

        self.actions[action.action_id] = action

    def apply_filter(
        self,
        sheet_name: str,
        dashboard_filter: DashboardFilter
    ):
        if sheet_name not in self.sheets:
            raise ValidationError("Unknown dashboard sheet.")

        dashboard_filter.validate()

        self.sheets[sheet_name].filters[
            dashboard_filter.name
        ] = dashboard_filter

    def clear_filters(self, sheet_name: str):
        if sheet_name not in self.sheets:
            raise ValidationError("Unknown dashboard sheet.")

        self.sheets[sheet_name].filters.clear()

    def filtered_records(
        self,
        sheet_name: str
    ) -> list[SalesRecord]:
        if sheet_name not in self.sheets:
            raise ValidationError("Unknown dashboard sheet.")

        sheet = self.sheets[sheet_name]

        if sheet.state != DashboardState.ACTIVE:
            raise DashboardError("Dashboard sheet is not active.")

        filters = list(sheet.filters.values())

        return self.monitor.measure(
            f"filter:{sheet_name}",
            lambda: [
                record
                for record in self.records
                if all(f.matches(record) for f in filters)
            ]
        )

    def aggregate(
        self,
        sheet_name: str,
        group_field: str,
        metric: str = "sales"
    ) -> dict[str, float]:
        allowed_fields = {
            "region", "category", "product", "order_date"
        }

        if group_field not in allowed_fields:
            raise ValidationError("Invalid aggregation dimension.")

        if metric not in {"sales", "profit", "quantity"}:
            raise ValidationError("Invalid aggregation metric.")

        def calculate():
            grouped = defaultdict(float)

            for record in self.filtered_records(sheet_name):
                key = getattr(record, group_field)
                grouped[key] += getattr(record, metric)

            return dict(sorted(grouped.items()))

        return self.monitor.measure(
            f"aggregate:{sheet_name}",
            calculate
        )

    def execute_action(
        self,
        action_id: str,
        selected_value: Any = None
    ):
        if action_id not in self.actions:
            raise ValidationError("Unknown dashboard action.")

        action = self.actions[action_id]

        if not action.enabled:
            raise DashboardError("Dashboard action is disabled.")

        if action.action_type == ActionType.FILTER:
            target = self.sheets[action.target_sheet]

            for source_field, target_field in (
                action.field_mapping.items()
            ):
                if source_field not in {
                    "region", "category", "product", "order_date"
                }:
                    raise ValidationError(
                        "Invalid source action field."
                    )

                if target_field not in SalesRecord.__dataclass_fields__:
                    raise ValidationError(
                        "Invalid target action field."
                    )

                dashboard_filter = DashboardFilter(
                    name=f"action_{source_field}",
                    field_name=target_field,
                    filter_type=FilterType.EXACT,
                    value=selected_value
                )

                dashboard_filter.validate()
                target.filters[dashboard_filter.name] = dashboard_filter

            return "Filter action executed."

        if action.action_type == ActionType.HIGHLIGHT:
            if selected_value is None:
                raise ValidationError("Highlight value is required.")

            self.highlighted.add(str(selected_value))
            return "Highlight action executed."

        if action.action_type == ActionType.NAVIGATION:
            return self.navigate(action.target_dashboard)

        if action.action_type == ActionType.PARAMETER:
            self.parameters[action.action_id] = selected_value
            return "Parameter updated."

        if action.action_type == ActionType.URL:
            raise DashboardError(
                "External URL execution is disabled in this simulation."
            )

        raise ValidationError("Unsupported action.")

    def navigate(self, destination: str):
        if not destination or len(destination) > 120:
            raise NavigationError("Invalid dashboard destination.")

        self.dashboard_history.append(destination)
        self.current_dashboard = destination

        return f"Navigated to {destination}."

    def go_back(self):
        if len(self.dashboard_history) <= 1:
            raise NavigationError("No previous dashboard exists.")

        self.dashboard_history.pop()
        self.current_dashboard = self.dashboard_history[-1]

        return self.current_dashboard

    def synchronize_filters(
        self,
        source_sheet: str,
        target_sheet: str,
        field_name: str
    ):
        if source_sheet not in self.sheets:
            raise ValidationError("Unknown source sheet.")

        if target_sheet not in self.sheets:
            raise ValidationError("Unknown target sheet.")

        source_filters = self.sheets[source_sheet].filters

        matching = [
            f for f in source_filters.values()
            if f.field_name == field_name
        ]

        if not matching:
            raise ValidationError(
                "No matching source filter exists."
            )

        original = matching[-1]

        copied = DashboardFilter(
            name=f"synchronized_{original.name}",
            field_name=original.field_name,
            filter_type=original.filter_type,
            value=original.value,
            enabled=original.enabled
        )

        copied.validate()
        self.sheets[target_sheet].filters[copied.name] = copied

    def create_story(
        self,
        sheet_name: str
    ) -> list[StoryPoint]:
        grouped = self.aggregate(sheet_name, "region")

        if not grouped:
            return []

        total = sum(grouped.values())
        average = statistics.mean(grouped.values())
        highest = max(grouped, key=grouped.get)
        lowest = min(grouped, key=grouped.get)

        return [
            StoryPoint(
                title="Sales distribution",
                observation="Sales are distributed across geographic regions.",
                metric="total_sales",
                value=round(total, 2),
                implication="Use regional performance to prioritize analysis."
            ),
            StoryPoint(
                title="Leading region",
                observation=f"{highest} has the highest sales.",
                metric="leading_region_sales",
                value=round(grouped[highest], 2),
                implication="Investigate the practices supporting this result."
            ),
            StoryPoint(
                title="Lowest-performing region",
                observation=f"{lowest} has the lowest sales.",
                metric="lowest_region_sales",
                value=round(grouped[lowest], 2),
                implication="Investigate demand, product mix, and profitability."
            ),
            StoryPoint(
                title="Regional average",
                observation="The average sales value provides a comparison baseline.",
                metric="average_regional_sales",
                value=round(average, 2),
                implication="Compare individual regions against the baseline."
            )
        ]

    def performance_report(self):
        return self.monitor.report()


def create_sample_data() -> list[SalesRecord]:
    raw = [
        ("O1001", "North", "Technology", "Laptop", 12500, 2100, 2, "2026-01-10"),
        ("O1002", "South", "Furniture", "Chair", 4500, 900, 5, "2026-01-11"),
        ("O1003", "East", "Technology", "Monitor", 7200, 1400, 3, "2026-01-12"),
        ("O1004", "West", "Office Supplies", "Paper", 1800, 250, 12, "2026-01-13"),
        ("O1005", "North", "Furniture", "Desk", 9800, 1600, 2, "2026-01-14"),
        ("O1006", "South", "Technology", "Laptop", 15000, 2800, 3, "2026-01-15"),
        ("O1007", "East", "Office Supplies", "Pen", 900, 180, 20, "2026-01-16"),
        ("O1008", "West", "Furniture", "Chair", 5200, 1000, 6, "2026-01-17"),
        ("O1009", "North", "Technology", "Monitor", 8500, 1750, 4, "2026-01-18"),
        ("O1010", "South", "Office Supplies", "Paper", 2100, 350, 15, "2026-01-19"),
    ]

    return [SalesRecord(*row) for row in raw]


def run_demonstration():
    engine = DashboardEngine(create_sample_data())

    engine.add_sheet(
        DashboardSheet("Executive", "Executive sales overview")
    )
    engine.add_sheet(
        DashboardSheet("Regional", "Regional performance analysis")
    )
    engine.add_sheet(
        DashboardSheet("Product", "Product performance analysis")
    )

    engine.add_action(
        DashboardAction(
            action_id="region_filter",
            action_type=ActionType.FILTER,
            source_sheet="Executive",
            target_sheet="Regional",
            field_mapping={"region": "region"}
        )
    )

    engine.add_action(
        DashboardAction(
            action_id="regional_navigation",
            action_type=ActionType.NAVIGATION,
            source_sheet="Executive",
            target_dashboard="Regional Analysis"
        )
    )

    engine.add_action(
        DashboardAction(
            action_id="highlight_region",
            action_type=ActionType.HIGHLIGHT,
            source_sheet="Executive"
        )
    )

    engine.apply_filter(
        "Executive",
        DashboardFilter(
            name="technology_only",
            field_name="category",
            filter_type=FilterType.EXACT,
            value="Technology"
        )
    )

    print("\nTABLEAU ADVANCED DASHBOARD SIMULATION")
    print("=" * 55)

    print("\n1. Executive regional sales:")
    print(
        json.dumps(
            engine.aggregate("Executive", "region"),
            indent=2
        )
    )

    print("\n2. Filter action:")
    print(engine.execute_action("region_filter", "North"))
    print(
        json.dumps(
            engine.aggregate("Regional", "product"),
            indent=2
        )
    )

    print("\n3. Navigation:")
    print(engine.execute_action("regional_navigation"))
    print("Current dashboard:", engine.current_dashboard)
    print("Back navigation:", engine.go_back())

    print("\n4. Highlight action:")
    print(engine.execute_action("highlight_region", "North"))
    print("Highlighted values:", sorted(engine.highlighted))

    print("\n5. Filter synchronization:")
    engine.synchronize_filters(
        "Executive",
        "Product",
        "category"
    )
    print(
        json.dumps(
            engine.aggregate("Product", "product"),
            indent=2
        )
    )

    print("\n6. Dashboard storytelling:")
    for point in engine.create_story("Executive"):
        print(
            f"{point.title}: {point.observation} "
            f"| {point.metric}={point.value} "
            f"| {point.implication}"
        )

    print("\n7. Performance measurements:")
    print(json.dumps(engine.performance_report(), indent=2))

    print("\n8. Validation and failure handling:")

    try:
        engine.apply_filter(
            "Executive",
            DashboardFilter(
                name="invalid_range",
                field_name="sales",
                filter_type=FilterType.RANGE,
                value=(10000, 100)
            )
        )
    except ValidationError as error:
        logger.warning("Expected validation failure: %s", error)

    try:
        engine.navigate("")
    except NavigationError as error:
        logger.warning("Expected navigation failure: %s", error)

    print("\n9. Source data integrity:")
    print("Original records:", len(engine.records))
    print("Unique order IDs:", len({
        record.order_id for record in engine.records
    }))
    print("Source records remain unchanged.")


if __name__ == "__main__":
    run_demonstration()
