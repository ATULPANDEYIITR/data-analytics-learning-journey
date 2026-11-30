#!/usr/bin/env python3
"""
Tableau Fundamentals: Executable Analytics Workbook Simulation

Demonstrates:
- Tableau-style interface and workbook organization
- Dimensions and measures
- Discrete and continuous fields
- Worksheets and visualizations
- Filters, aggregations, and calculated fields
- Dashboards and interactive filtering
- Stories and sequential analytical narratives
- Data validation and CSV export

Python 3.10+
Standard library only.
"""

from __future__ import annotations

import csv
import json
import logging
from collections import defaultdict
from dataclasses import dataclass, field
from datetime import date
from enum import Enum
from pathlib import Path
from statistics import mean
from typing import Any, Callable, Iterable


logging.basicConfig(
    level=logging.INFO,
    format="%(levelname)s: %(message)s"
)
logger = logging.getLogger("tableau_fundamentals")


class FieldRole(Enum):
    DIMENSION = "dimension"
    MEASURE = "measure"


class DataType(Enum):
    STRING = "string"
    INTEGER = "integer"
    FLOAT = "float"
    DATE = "date"


class Aggregation(Enum):
    SUM = "sum"
    AVG = "avg"
    MIN = "min"
    MAX = "max"
    COUNT = "count"
    COUNTD = "countd"


class ViewType(Enum):
    TEXT_TABLE = "text_table"
    BAR_CHART = "bar_chart"
    LINE_CHART = "line_chart"
    PIE_CHART = "pie_chart"
    SCATTER_PLOT = "scatter_plot"


@dataclass(frozen=True)
class FieldDefinition:
    name: str
    role: FieldRole
    data_type: DataType
    description: str = ""
    continuous: bool = False

    def validate(self, value: Any) -> bool:
        if value is None:
            return True

        checks = {
            DataType.STRING: lambda x: isinstance(x, str),
            DataType.INTEGER: lambda x: isinstance(x, int)
            and not isinstance(x, bool),
            DataType.FLOAT: lambda x: isinstance(x, (int, float))
            and not isinstance(x, bool),
            DataType.DATE: lambda x: isinstance(x, date),
        }

        return checks[self.data_type](value)


@dataclass
class DataSource:
    name: str
    fields: dict[str, FieldDefinition]
    rows: list[dict[str, Any]] = field(default_factory=list)

    def add_row(self, row: dict[str, Any]) -> None:
        unknown = set(row) - set(self.fields)

        if unknown:
            raise ValueError(f"Unknown fields: {sorted(unknown)}")

        normalized = {}

        for name, definition in self.fields.items():
            value = row.get(name)

            if not definition.validate(value):
                raise ValueError(
                    f"Invalid value for {name}: {value!r}"
                )

            normalized[name] = value

        self.rows.append(normalized)

    def validate_dataset(self) -> dict[str, Any]:
        return {
            "source": self.name,
            "row_count": len(self.rows),
            "field_count": len(self.fields),
            "missing_values": {
                name: sum(row[name] is None for row in self.rows)
                for name in self.fields
            },
            "dimensions": [
                name for name, definition in self.fields.items()
                if definition.role == FieldRole.DIMENSION
            ],
            "measures": [
                name for name, definition in self.fields.items()
                if definition.role == FieldRole.MEASURE
            ],
        }

    def filter_rows(
        self,
        conditions: dict[str, Any] | None = None
    ) -> list[dict[str, Any]]:
        conditions = conditions or {}

        for name in conditions:
            if name not in self.fields:
                raise ValueError(f"Unknown filter field: {name}")

        return [
            row for row in self.rows
            if all(row.get(key) == value
                   for key, value in conditions.items())
        ]

    def aggregate(
        self,
        dimension: str,
        measure: str,
        aggregation: Aggregation = Aggregation.SUM,
        rows: Iterable[dict[str, Any]] | None = None
    ) -> dict[Any, float | int]:
        if dimension not in self.fields:
            raise ValueError(f"Unknown dimension: {dimension}")

        if measure not in self.fields:
            raise ValueError(f"Unknown measure: {measure}")

        if self.fields[dimension].role != FieldRole.DIMENSION:
            raise ValueError("Grouping field must be a dimension")

        if self.fields[measure].role != FieldRole.MEASURE:
            raise ValueError("Aggregated field must be a measure")

        selected_rows = list(rows if rows is not None else self.rows)

        groups = defaultdict(list)

        for row in selected_rows:
            key = row.get(dimension)
            value = row.get(measure)

            if key is not None and value is not None:
                groups[key].append(value)

        result = {}

        for key, values in groups.items():
            if aggregation == Aggregation.SUM:
                result[key] = sum(values)
            elif aggregation == Aggregation.AVG:
                result[key] = mean(values)
            elif aggregation == Aggregation.MIN:
                result[key] = min(values)
            elif aggregation == Aggregation.MAX:
                result[key] = max(values)
            elif aggregation == Aggregation.COUNT:
                result[key] = len(values)
            elif aggregation == Aggregation.COUNTD:
                result[key] = len(set(values))

        return dict(sorted(
            result.items(),
            key=lambda item: str(item[0])
        ))

    def calculated_field(
        self,
        name: str,
        calculation: Callable[[dict[str, Any]], Any],
        role: FieldRole = FieldRole.MEASURE,
        data_type: DataType = DataType.FLOAT
    ) -> None:
        if name in self.fields:
            raise ValueError(f"Field already exists: {name}")

        definition = FieldDefinition(
            name=name,
            role=role,
            data_type=data_type
        )

        calculated_values = []

        for row in self.rows:
            value = calculation(row)

            if not definition.validate(value):
                raise ValueError(
                    f"Calculated field produced invalid value: {value}"
                )

            calculated_values.append(value)

        self.fields[name] = definition

        for row, value in zip(self.rows, calculated_values):
            row[name] = value


@dataclass
class Worksheet:
    name: str
    view_type: ViewType
    dimension: str
    measure: str
    aggregation: Aggregation = Aggregation.SUM
    filters: dict[str, Any] = field(default_factory=dict)
    result: dict[Any, Any] = field(default_factory=dict)

    def render(self, source: DataSource) -> dict[Any, Any]:
        selected = source.filter_rows(self.filters)

        self.result = source.aggregate(
            self.dimension,
            self.measure,
            self.aggregation,
            selected
        )

        logger.info(
            "Rendered worksheet '%s' with %d categories",
            self.name,
            len(self.result)
        )

        return self.result


@dataclass
class Dashboard:
    name: str
    worksheets: list[Worksheet] = field(default_factory=list)
    global_filters: dict[str, Any] = field(default_factory=dict)

    def add_worksheet(self, worksheet: Worksheet) -> None:
        if any(w.name == worksheet.name for w in self.worksheets):
            raise ValueError("Duplicate worksheet in dashboard")

        self.worksheets.append(worksheet)

    def apply_filter(self, field_name: str, value: Any) -> None:
        self.global_filters[field_name] = value

    def render(self, source: DataSource) -> dict[str, dict]:
        output = {}

        for worksheet in self.worksheets:
            combined = {
                **worksheet.filters,
                **self.global_filters
            }

            selected = source.filter_rows(combined)

            output[worksheet.name] = source.aggregate(
                worksheet.dimension,
                worksheet.measure,
                worksheet.aggregation,
                selected
            )

        return output


@dataclass
class StoryPoint:
    title: str
    worksheet_name: str
    observation: str


@dataclass
class Story:
    name: str
    points: list[StoryPoint] = field(default_factory=list)

    def add_point(self, point: StoryPoint) -> None:
        if not point.title.strip():
            raise ValueError("Story point requires a title")

        self.points.append(point)

    def present(self) -> None:
        print(f"\nSTORY: {self.name}")

        for number, point in enumerate(self.points, start=1):
            print(f"\n{number}. {point.title}")
            print(f"Worksheet: {point.worksheet_name}")
            print(f"Observation: {point.observation}")


def create_sales_source() -> DataSource:
    fields = {
        "OrderID": FieldDefinition(
            "OrderID", FieldRole.DIMENSION, DataType.STRING
        ),
        "Region": FieldDefinition(
            "Region", FieldRole.DIMENSION, DataType.STRING
        ),
        "Category": FieldDefinition(
            "Category", FieldRole.DIMENSION, DataType.STRING
        ),
        "Segment": FieldDefinition(
            "Segment", FieldRole.DIMENSION, DataType.STRING
        ),
        "OrderDate": FieldDefinition(
            "OrderDate", FieldRole.DIMENSION, DataType.DATE,
            continuous=True
        ),
        "Sales": FieldDefinition(
            "Sales", FieldRole.MEASURE, DataType.FLOAT,
            continuous=True
        ),
        "Profit": FieldDefinition(
            "Profit", FieldRole.MEASURE, DataType.FLOAT,
            continuous=True
        ),
        "Quantity": FieldDefinition(
            "Quantity", FieldRole.MEASURE, DataType.INTEGER
        ),
        "Discount": FieldDefinition(
            "Discount", FieldRole.MEASURE, DataType.FLOAT
        ),
    }

    source = DataSource("Retail Sales", fields)

    records = [
        ("O001", "East", "Technology", "Consumer", date(2026, 1, 5), 1200, 240, 4, 0.10),
        ("O002", "West", "Furniture", "Corporate", date(2026, 1, 12), 850, 80, 2, 0.20),
        ("O003", "North", "Office Supplies", "Home Office", date(2026, 2, 3), 430, 95, 8, 0.05),
        ("O004", "South", "Technology", "Corporate", date(2026, 2, 18), 2100, 500, 5, 0.15),
        ("O005", "East", "Furniture", "Consumer", date(2026, 3, 8), 760, -60, 3, 0.25),
        ("O006", "West", "Technology", "Home Office", date(2026, 3, 21), 1650, 330, 3, 0.10),
        ("O007", "North", "Furniture", "Corporate", date(2026, 4, 4), 920, 140, 4, 0.05),
        ("O008", "South", "Office Supplies", "Consumer", date(2026, 4, 17), 380, 65, 10, 0.00),
        ("O009", "East", "Technology", "Corporate", date(2026, 5, 2), 2450, 610, 6, 0.10),
        ("O010", "West", "Office Supplies", "Consumer", date(2026, 5, 19), 510, 110, 12, 0.05),
    ]

    for record in records:
        keys = list(fields)
        source.add_row(dict(zip(keys, record)))

    return source


def export_aggregation(
    results: dict[Any, Any],
    path: Path
) -> None:
    try:
        with path.open("w", newline="", encoding="utf-8") as file:
            writer = csv.writer(file)
            writer.writerow(["Dimension", "Value"])

            for key, value in results.items():
                writer.writerow([key, value])

        logger.info("Exported results to %s", path)

    except OSError as exc:
        logger.error("Export failed: %s", exc)
        raise


def main() -> None:
    source = create_sales_source()

    print("\nTABLEAU FUNDAMENTALS")
    print("=" * 55)

    print("\n1. DATA SOURCE")
    print(json.dumps(
        source.validate_dataset(),
        indent=2,
        default=str
    ))

    source.calculated_field(
        "ProfitMargin",
        lambda row: (
            row["Profit"] / row["Sales"]
            if row["Sales"] else 0.0
        )
    )

    source.calculated_field(
        "SalesBand",
        lambda row: (
            "High" if row["Sales"] >= 1500
            else "Medium" if row["Sales"] >= 700
            else "Low"
        ),
        role=FieldRole.DIMENSION,
        data_type=DataType.STRING
    )

    print("\n2. DIMENSION AND MEASURE ANALYSIS")

    sales_by_region = source.aggregate(
        "Region", "Sales", Aggregation.SUM
    )

    print("Sales by region:", sales_by_region)

    profit_by_category = source.aggregate(
        "Category", "Profit", Aggregation.SUM
    )

    print("Profit by category:", profit_by_category)

    print("\n3. WORKSHEETS")

    region_sheet = Worksheet(
        "Regional Sales",
        ViewType.BAR_CHART,
        "Region",
        "Sales",
        Aggregation.SUM
    )

    category_sheet = Worksheet(
        "Category Profit",
        ViewType.BAR_CHART,
        "Category",
        "Profit",
        Aggregation.SUM
    )

    margin_sheet = Worksheet(
        "Average Profit Margin",
        ViewType.TEXT_TABLE,
        "Region",
        "ProfitMargin",
        Aggregation.AVG
    )

    for worksheet in (
        region_sheet,
        category_sheet,
        margin_sheet
    ):
        print(worksheet.name, worksheet.render(source))

    print("\n4. DASHBOARD")

    dashboard = Dashboard("Executive Sales Dashboard")

    dashboard.add_worksheet(region_sheet)
    dashboard.add_worksheet(category_sheet)
    dashboard.add_worksheet(margin_sheet)

    dashboard.apply_filter("Segment", "Corporate")

    dashboard_results = dashboard.render(source)

    for name, result in dashboard_results.items():
        print(f"{name}: {result}")

    print("\n5. STORY")

    story = Story("Retail Business Performance")

    story.add_point(StoryPoint(
        "Regional performance",
        "Regional Sales",
        "Regional sales aggregation identifies geographic differences."
    ))

    story.add_point(StoryPoint(
        "Category profitability",
        "Category Profit",
        "Category-level profit reveals profitable and loss-making areas."
    ))

    story.add_point(StoryPoint(
        "Corporate segment",
        "Executive Sales Dashboard",
        "A shared dashboard filter isolates corporate transactions."
    ))

    story.present()

    print("\n6. EDGE CASE VALIDATION")

    try:
        source.add_row({
            "OrderID": "INVALID",
            "Region": "East",
            "Category": "Technology",
            "Segment": "Consumer",
            "OrderDate": "2026-06-01",
            "Sales": 100,
            "Profit": 20,
            "Quantity": 1,
            "Discount": 0.1
        })
    except ValueError as exc:
        print("Expected validation error:", exc)

    print("\n7. CSV EXPORT")

    export_aggregation(
        sales_by_region,
        Path("tableau_regional_sales.csv")
    )

    assert len(source.rows) == 10
    assert len(sales_by_region) == 4
    assert sum(sales_by_region.values()) == 11250

    print("\nAll validation checks passed.")


if __name__ == "__main__":
    main()
