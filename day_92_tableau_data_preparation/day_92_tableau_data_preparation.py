#!/usr/bin/env python3
"""
Tableau Data Preparation: Connections, Joins, Relationships,
Unions, Extracts, and Calculated Fields.

A self-contained simulation of a Tableau-style data preparation
workflow using Python's standard library.

Run:
    python tableau_data_preparation.py

Python: 3.10+
"""

from __future__ import annotations

import csv
import json
import logging
import math
import statistics
from collections import defaultdict
from dataclasses import dataclass, field
from datetime import date, datetime
from enum import Enum
from pathlib import Path
from typing import Any, Callable, Iterable, Optional


logging.basicConfig(
    level=logging.INFO,
    format="%(levelname)s: %(message)s"
)
logger = logging.getLogger("tableau_preparation")


class PreparationError(Exception):
    """Base exception for data preparation failures."""


class ValidationError(PreparationError):
    pass


class ConnectionError(PreparationError):
    pass


class CalculationError(PreparationError):
    pass


class JoinType(Enum):
    INNER = "inner"
    LEFT = "left"
    RIGHT = "right"
    FULL = "full"


class ConnectionType(Enum):
    LIVE = "live"
    EXTRACT = "extract"


class ExtractStatus(Enum):
    CREATED = "created"
    REFRESHED = "refreshed"
    FAILED = "failed"


@dataclass
class DataSource:
    name: str
    records: list[dict[str, Any]]
    connection_type: ConnectionType = ConnectionType.LIVE
    unique_key: Optional[str] = None

    def validate(self) -> None:
        if not self.name.strip():
            raise ValidationError("Data source name cannot be empty.")

        if not self.records:
            raise ValidationError(f"{self.name}: source contains no records.")

        fields = set(self.records[0])

        if not fields:
            raise ValidationError(f"{self.name}: no columns found.")

        for index, record in enumerate(self.records):
            if set(record) != fields:
                raise ValidationError(
                    f"{self.name}: inconsistent columns at row {index}."
                )

        if self.unique_key:
            if self.unique_key not in fields:
                raise ValidationError(
                    f"Missing unique key: {self.unique_key}"
                )

            values = [r[self.unique_key] for r in self.records]

            if None in values or len(values) != len(set(values)):
                raise ValidationError(
                    f"{self.name}: duplicate or null unique keys."
                )

    @property
    def columns(self) -> set[str]:
        return set(self.records[0]) if self.records else set()


@dataclass
class Extract:
    source_name: str
    records: list[dict[str, Any]]
    created_at: datetime
    refreshed_at: Optional[datetime] = None
    status: ExtractStatus = ExtractStatus.CREATED

    def refresh(self, new_records: list[dict[str, Any]]) -> None:
        if not new_records:
            raise ValidationError("Cannot refresh extract with empty data.")

        self.records = [dict(row) for row in new_records]
        self.refreshed_at = datetime.now()
        self.status = ExtractStatus.REFRESHED

    def save(self, path: str) -> None:
        destination = Path(path)
        destination.parent.mkdir(parents=True, exist_ok=True)

        temporary = destination.with_suffix(destination.suffix + ".tmp")

        try:
            with temporary.open("w", encoding="utf-8") as file:
                json.dump(self.records, file, default=str, indent=2)

            temporary.replace(destination)
        except OSError as exc:
            self.status = ExtractStatus.FAILED
            raise PreparationError(f"Extract storage failed: {exc}") from exc

    @classmethod
    def load(cls, path: str, source_name: str) -> "Extract":
        try:
            with Path(path).open(encoding="utf-8") as file:
                records = json.load(file)
        except (OSError, json.JSONDecodeError) as exc:
            raise PreparationError(f"Cannot load extract: {exc}") from exc

        if not isinstance(records, list):
            raise ValidationError("Extract must contain a list of records.")

        return cls(
            source_name=source_name,
            records=records,
            created_at=datetime.now(),
            status=ExtractStatus.REFRESHED
        )


class DataConnector:
    """Manages logical connections to structured data sources."""

    def __init__(self):
        self.sources: dict[str, DataSource] = {}

    def connect(self, source: DataSource) -> None:
        source.validate()

        if source.name in self.sources:
            raise ConnectionError(
                f"Connection already exists: {source.name}"
            )

        self.sources[source.name] = source
        logger.info("Connected to %s", source.name)

    def get(self, name: str) -> DataSource:
        try:
            return self.sources[name]
        except KeyError as exc:
            raise ConnectionError(f"Unknown source: {name}") from exc

    def disconnect(self, name: str) -> None:
        if name not in self.sources:
            raise ConnectionError(f"Unknown source: {name}")

        del self.sources[name]


def join_data(
    left: list[dict[str, Any]],
    right: list[dict[str, Any]],
    left_key: str,
    right_key: str,
    join_type: JoinType,
    right_prefix: str = "right_"
) -> list[dict[str, Any]]:
    """
    Physical join implementation.

    Duplicate keys produce multiple output rows.
    Unmatched rows receive None for missing-side fields.
    """

    if not left or not right:
        raise ValidationError("Both join inputs must contain records.")

    if left_key not in left[0] or right_key not in right[0]:
        raise ValidationError("Join key does not exist.")

    left_fields = set(left[0])
    right_fields = set(right[0])

    if left_fields & right_fields:
        collisions = left_fields & right_fields
        raise ValidationError(
            f"Overlapping column names: {sorted(collisions)}"
        )

    right_index: dict[Any, list[dict[str, Any]]] = defaultdict(list)

    for row in right:
        right_index[row[right_key]].append(row)

    output = []
    matched_right_ids: set[int] = set()

    null_right = {field: None for field in right_fields}
    null_left = {field: None for field in left_fields}

    for left_row in left:
        matches = right_index.get(left_row[left_key], [])

        if matches:
            for right_row in matches:
                result = dict(left_row)
                result.update(right_row)
                output.append(result)
                matched_right_ids.add(id(right_row))

        elif join_type in (JoinType.LEFT, JoinType.FULL):
            output.append({**left_row, **null_right})

    if join_type in (JoinType.RIGHT, JoinType.FULL):
        for right_row in right:
            if id(right_row) not in matched_right_ids:
                output.append({**null_left, **right_row})

    if join_type == JoinType.INNER:
        pass

    elif join_type not in (
        JoinType.LEFT,
        JoinType.RIGHT,
        JoinType.FULL
    ):
        raise ValidationError("Unsupported join type.")

    return output


def union_data(
    sources: list[list[dict[str, Any]]],
    strict_schema: bool = True
) -> list[dict[str, Any]]:
    """Append records vertically while validating column structures."""

    if not sources or any(not source for source in sources):
        raise ValidationError("Union inputs cannot be empty.")

    expected = set(sources[0][0])

    if not expected:
        raise ValidationError("Union inputs must contain columns.")

    output = []

    for source in sources:
        for row in source:
            if strict_schema and set(row) != expected:
                raise ValidationError("Union schema mismatch.")

            if not strict_schema and set(row) != expected:
                row = {
                    column: row.get(column)
                    for column in expected
                }

            output.append(dict(row))

    return output


@dataclass
class Relationship:
    left_source: str
    right_source: str
    left_key: str
    right_key: str
    cardinality: str = "many-to-many"
    referential_integrity: str = "some-records-match"

    def validate(self, left: DataSource, right: DataSource) -> None:
        if self.left_key not in left.columns:
            raise ValidationError("Invalid left relationship key.")

        if self.right_key not in right.columns:
            raise ValidationError("Invalid right relationship key.")

        if self.cardinality not in (
            "one-to-one",
            "one-to-many",
            "many-to-one",
            "many-to-many"
        ):
            raise ValidationError("Invalid relationship cardinality.")


def analyze_relationship(
    left: DataSource,
    right: DataSource,
    relationship: Relationship
) -> dict[str, Any]:
    """Inspect matching keys without physically joining the tables."""

    relationship.validate(left, right)

    left_values = [r[relationship.left_key] for r in left.records]
    right_values = [r[relationship.right_key] for r in right.records]

    left_set = set(left_values)
    right_set = set(right_values)

    matching = left_set & right_set

    return {
        "left_rows": len(left.records),
        "right_rows": len(right.records),
        "matching_distinct_keys": len(matching),
        "unmatched_left_keys": sorted(
            left_set - right_set, key=str
        ),
        "unmatched_right_keys": sorted(
            right_set - left_set, key=str
        ),
        "left_duplicate_keys": len(left_values) - len(left_set),
        "right_duplicate_keys": len(right_values) - len(right_set)
    }


class CalculationEngine:
    """Evaluates validated calculated fields against individual records."""

    def __init__(self):
        self.calculations: dict[
            str, Callable[[dict[str, Any]], Any]
        ] = {}

    def register(
        self,
        name: str,
        expression: Callable[[dict[str, Any]], Any]
    ) -> None:
        if not name or name in self.calculations:
            raise ValidationError(
                f"Invalid or duplicate calculation: {name}"
            )

        self.calculations[name] = expression

    def apply(
        self,
        records: list[dict[str, Any]]
    ) -> list[dict[str, Any]]:
        output = []

        for index, original in enumerate(records):
            record = dict(original)

            for name, expression in self.calculations.items():
                try:
                    record[name] = expression(record)
                except (ValueError, TypeError, ZeroDivisionError) as exc:
                    raise CalculationError(
                        f"Calculation '{name}' failed at row {index}: {exc}"
                    ) from exc

            output.append(record)

        return output


def safe_divide(numerator: Any, denominator: Any) -> Optional[float]:
    """Return None for missing values or division by zero."""

    if numerator is None or denominator is None:
        return None

    if denominator == 0:
        return None

    return numerator / denominator


def prepare_sample_data():
    customers = DataSource(
        name="customers",
        unique_key="customer_id",
        records=[
            {"customer_id": 1, "customer": "Aarav", "region": "North"},
            {"customer_id": 2, "customer": "Diya", "region": "South"},
            {"customer_id": 3, "customer": "Kabir", "region": "West"},
            {"customer_id": 4, "customer": "Meera", "region": "East"}
        ]
    )

    sales_2025 = DataSource(
        name="sales_2025",
        records=[
            {
                "order_id": 101,
                "customer_id": 1,
                "sales": 12000.0,
                "quantity": 3,
                "order_date": date(2025, 1, 10)
            },
            {
                "order_id": 102,
                "customer_id": 2,
                "sales": 8500.0,
                "quantity": 2,
                "order_date": date(2025, 2, 15)
            },
            {
                "order_id": 103,
                "customer_id": 1,
                "sales": 5000.0,
                "quantity": 1,
                "order_date": date(2025, 3, 20)
            }
        ]
    )

    sales_2026 = DataSource(
        name="sales_2026",
        records=[
            {
                "order_id": 201,
                "customer_id": 3,
                "sales": 18000.0,
                "quantity": 4,
                "order_date": date(2026, 1, 5)
            },
            {
                "order_id": 202,
                "customer_id": 2,
                "sales": 9000.0,
                "quantity": 3,
                "order_date": date(2026, 2, 12)
            },
            {
                "order_id": 203,
                "customer_id": 5,
                "sales": 7000.0,
                "quantity": 2,
                "order_date": date(2026, 3, 18)
            }
        ]
    )

    return customers, sales_2025, sales_2026


def main() -> None:
    print("\nTABLEAU DATA PREPARATION SIMULATION")
    print("=" * 55)

    customers, sales_2025, sales_2026 = prepare_sample_data()

    # 1. Connections
    connector = DataConnector()

    for source in (customers, sales_2025, sales_2026):
        connector.connect(source)

    print("\n1. CONNECTIONS")
    print("Connected sources:", list(connector.sources))

    # 2. Physical join
    joined = join_data(
        sales_2025.records,
        customers.records,
        "customer_id",
        "customer_id",
        JoinType.LEFT
    )

    print("\n2. LEFT JOIN")
    for row in joined:
        print(row)

    # 3. Logical relationship
    relationship = Relationship(
        "sales_2025",
        "customers",
        "customer_id",
        "customer_id",
        cardinality="many-to-one"
    )

    relationship_analysis = analyze_relationship(
        sales_2025,
        customers,
        relationship
    )

    print("\n3. RELATIONSHIP ANALYSIS")
    print(json.dumps(relationship_analysis, indent=2))

    # 4. Union
    combined_sales = union_data([
        sales_2025.records,
        sales_2026.records
    ])

    print("\n4. UNION")
    print("Combined records:", len(combined_sales))

    # 5. Calculated fields
    calculations = CalculationEngine()

    calculations.register(
        "sales_per_unit",
        lambda row: safe_divide(
            row["sales"], row["quantity"]
        )
    )

    calculations.register(
        "sales_category",
        lambda row: (
            "High" if row["sales"] >= 10000
            else "Standard"
        )
    )

    calculations.register(
        "order_year",
        lambda row: row["order_date"].year
    )

    enriched_sales = calculations.apply(combined_sales)

    print("\n5. CALCULATED FIELDS")
    for row in enriched_sales:
        print(row)

    # 6. Extract
    extract = Extract(
        source_name="combined_sales",
        records=enriched_sales,
        created_at=datetime.now()
    )

    extract_path = "tableau_sales_extract.json"
    extract.save(extract_path)

    restored = Extract.load(
        extract_path,
        "combined_sales"
    )

    print("\n6. EXTRACT")
    print("Status:", restored.status.value)
    print("Extract rows:", len(restored.records))
    print("Extract path:", extract_path)

    # 7. Aggregation
    regional_sales = defaultdict(float)

    customer_index = {
        row["customer_id"]: row["region"]
        for row in customers.records
    }

    for row in enriched_sales:
        region = customer_index.get(
            row["customer_id"], "Unknown"
        )
        regional_sales[region] += row["sales"]

    print("\n7. REGIONAL SALES")
    for region, amount in sorted(regional_sales.items()):
        print(f"{region}: {amount:.2f}")

    # 8. Data quality
    sales_values = [r["sales"] for r in enriched_sales]

    quality_report = {
        "row_count": len(enriched_sales),
        "missing_customer_count": sum(
            r["customer_id"] not in customer_index
            for r in enriched_sales
        ),
        "total_sales": sum(sales_values),
        "average_sales": statistics.mean(sales_values),
        "minimum_sales": min(sales_values),
        "maximum_sales": max(sales_values),
        "duplicate_order_ids": (
            len(enriched_sales)
            - len({r["order_id"] for r in enriched_sales})
        )
    }

    print("\n8. DATA QUALITY REPORT")
    print(json.dumps(quality_report, indent=2))

    # 9. Edge cases and assertions
    assert len(combined_sales) == 6
    assert len(joined) == 3
    assert safe_divide(100, 0) is None
    assert safe_divide(None, 5) is None
    assert quality_report["duplicate_order_ids"] == 0
    assert quality_report["missing_customer_count"] == 1

    print("\n9. VALIDATION")
    print("All assertions passed.")

    print("\nPreparation workflow completed.")


if __name__ == "__main__":
    main()
