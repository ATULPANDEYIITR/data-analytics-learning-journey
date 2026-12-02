#!/usr/bin/env python3
"""
Tableau Visualization: Seven visualization types.
Self-contained analytical visualization engine using Python standard library.

Visualizations:
1. Bar chart
2. Line chart
3. Scatter plot
4. Geographic map
5. Heatmap
6. Treemap
7. Box plot

Generates an interactive HTML report containing SVG visualizations.
"""

from __future__ import annotations

import html
import json
import math
import random
import statistics
import webbrowser
from collections import defaultdict
from dataclasses import dataclass
from pathlib import Path
from typing import Any


# ---------------------------------------------------------
# 1. DOMAIN MODEL
# ---------------------------------------------------------

@dataclass(frozen=True)
class SalesRecord:
    region: str
    category: str
    month: str
    sales: float
    profit: float
    quantity: int
    latitude: float
    longitude: float

    def __post_init__(self):
        if not self.region or not self.category:
            raise ValueError("Region and category are required.")
        if not math.isfinite(self.sales) or self.sales < 0:
            raise ValueError("Sales must be finite and non-negative.")
        if not math.isfinite(self.profit):
            raise ValueError("Profit must be finite.")
        if self.quantity < 0:
            raise ValueError("Quantity cannot be negative.")
        if not -90 <= self.latitude <= 90:
            raise ValueError("Invalid latitude.")
        if not -180 <= self.longitude <= 180:
            raise ValueError("Invalid longitude.")


MONTHS = [
    "Jan", "Feb", "Mar", "Apr", "May", "Jun",
    "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"
]

random.seed(42)


def create_dataset() -> list[SalesRecord]:
    regions = {
        "North": (28.6139, 77.2090),
        "South": (12.9716, 77.5946),
        "East": (22.5726, 88.3639),
        "West": (19.0760, 72.8777),
        "Central": (26.8467, 80.9462),
    }

    categories = ["Technology", "Furniture", "Office Supplies"]
    records = []

    for region, (lat, lon) in regions.items():
        for month_index, month in enumerate(MONTHS):
            for category in categories:
                sales = random.uniform(1200, 9500)
                profit = sales * random.uniform(-0.12, 0.32)

                records.append(
                    SalesRecord(
                        region=region,
                        category=category,
                        month=month,
                        sales=round(sales, 2),
                        profit=round(profit, 2),
                        quantity=random.randint(5, 100),
                        latitude=lat,
                        longitude=lon,
                    )
                )

    return records


# ---------------------------------------------------------
# 2. DATA VALIDATION AND AGGREGATION
# ---------------------------------------------------------

class AnalyticsEngine:

    def __init__(self, records: list[SalesRecord]):
        if not records:
            raise ValueError("Dataset cannot be empty.")
        self.records = tuple(records)

    def total_sales(self) -> float:
        return sum(r.sales for r in self.records)

    def sales_by_category(self) -> dict[str, float]:
        result = defaultdict(float)
        for r in self.records:
            result[r.category] += r.sales
        return dict(sorted(result.items()))

    def sales_by_region(self) -> dict[str, float]:
        result = defaultdict(float)
        for r in self.records:
            result[r.region] += r.sales
        return dict(sorted(result.items()))

    def monthly_sales(self) -> dict[str, float]:
        result = defaultdict(float)
        for r in self.records:
            result[r.month] += r.sales
        return {m: result[m] for m in MONTHS}

    def scatter_data(self) -> list[tuple[float, float]]:
        return [(r.sales, r.profit) for r in self.records]

    def geographic_data(self) -> dict[str, dict[str, float]]:
        result = defaultdict(lambda: {"sales": 0.0, "lat": 0.0,
                                       "lon": 0.0, "count": 0})

        for r in self.records:
            item = result[r.region]
            item["sales"] += r.sales
            item["lat"] += r.latitude
            item["lon"] += r.longitude
            item["count"] += 1

        return {
            region: {
                "sales": item["sales"],
                "lat": item["lat"] / item["count"],
                "lon": item["lon"] / item["count"],
            }
            for region, item in result.items()
        }

    def heatmap_data(self) -> dict[str, dict[str, float]]:
        result = defaultdict(lambda: defaultdict(float))

        for r in self.records:
            result[r.category][r.month] += r.sales

        return {
            category: dict(values)
            for category, values in result.items()
        }

    def treemap_data(self) -> dict[str, float]:
        return self.sales_by_category()

    def boxplot_data(self) -> dict[str, list[float]]:
        result = defaultdict(list)

        for r in self.records:
            result[r.category].append(r.profit)

        return dict(result)

    def summary(self) -> dict[str, Any]:
        profits = [r.profit for r in self.records]

        return {
            "records": len(self.records),
            "total_sales": round(self.total_sales(), 2),
            "average_profit": round(statistics.mean(profits), 2),
            "median_profit": round(statistics.median(profits), 2),
            "profitable_records": sum(p > 0 for p in profits),
            "loss_records": sum(p < 0 for p in profits),
        }


# ---------------------------------------------------------
# 3. SVG VISUALIZATION ENGINE
# ---------------------------------------------------------

WIDTH = 720
HEIGHT = 400


def escape(value: Any) -> str:
    return html.escape(str(value), quote=True)


def svg_start(title: str) -> str:
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" '
        f'viewBox="0 0 {WIDTH} {HEIGHT}" role="img" '
        f'aria-label="{escape(title)}">'
        f'<rect width="100%" height="100%" fill="#ffffff"/>'
        f'<text x="25" y="30" font-size="20" '
        f'font-family="Arial" font-weight="bold">'
        f'{escape(title)}</text>'
    )


def svg_end() -> str:
    return "</svg>"


def bar_chart(data: dict[str, float]) -> str:
    maximum = max(data.values()) or 1
    chart = svg_start("Bar Chart: Sales by Category")

    for i, (label, value) in enumerate(data.items()):
        y = 80 + i * 85
        width = value / maximum * 430

        chart += (
            f'<text x="20" y="{y + 20}" font-size="13">'
            f'{escape(label)}</text>'
            f'<rect x="180" y="{y}" width="{width:.2f}" '
            f'height="35" fill="#3274a1" rx="3"/>'
            f'<text x="{190 + width:.2f}" y="{y + 22}" '
            f'font-size="12">{value:,.0f}</text>'
        )

    return chart + svg_end()


def line_chart(data: dict[str, float]) -> str:
    values = list(data.values())
    low, high = min(values), max(values)
    span = high - low or 1

    points = []

    for i, value in enumerate(values):
        x = 55 + i * 55
        y = 325 - ((value - low) / span) * 235
        points.append((x, y))

    chart = svg_start("Line Chart: Monthly Sales")

    chart += '<path d="M50 325 H680" stroke="#777"/>'
    chart += '<path d="M50 70 V325" stroke="#777"/>'

    coordinates = " ".join(f"{x},{y:.2f}" for x, y in points)
    chart += (
        f'<polyline points="{coordinates}" fill="none" '
        f'stroke="#e45756" stroke-width="3"/>'
    )

    for (x, y), month in zip(points, data):
        chart += (
            f'<circle cx="{x}" cy="{y:.2f}" r="5" '
            f'fill="#e45756"/>'
            f'<text x="{x}" y="350" text-anchor="middle" '
            f'font-size="11">{escape(month)}</text>'
        )

    return chart + svg_end()


def scatter_chart(data: list[tuple[float, float]]) -> str:
    xs = [p[0] for p in data]
    ys = [p[1] for p in data]

    xmin, xmax = min(xs), max(xs)
    ymin, ymax = min(ys), max(ys)

    xspan = xmax - xmin or 1
    yspan = ymax - ymin or 1

    chart = svg_start("Scatter Plot: Sales versus Profit")

    for x, y in data:
        px = 55 + (x - xmin) / xspan * 610
        py = 330 - (y - ymin) / yspan * 260

        chart += (
            f'<circle cx="{px:.2f}" cy="{py:.2f}" '
            f'r="4" fill="#4c956c" opacity="0.65"/>'
        )

    chart += '<path d="M50 330 H680 M50 60 V330" stroke="#777"/>'

    return chart + svg_end()


def map_chart(data: dict[str, dict[str, float]]) -> str:
    # Equirectangular coordinate projection for the sample dataset.
    chart = svg_start("Geographic Map: Regional Sales")

    for region, item in data.items():
        x = 80 + (item["lon"] - 70) / 25 * 550
        y = 330 - (item["lat"] - 5) / 35 * 260
        radius = 8 + math.sqrt(item["sales"]) / 30

        chart += (
            f'<circle cx="{x:.2f}" cy="{y:.2f}" '
            f'r="{radius:.2f}" fill="#e45756" opacity="0.65"/>'
            f'<text x="{x:.2f}" y="{y - radius - 7:.2f}" '
            f'text-anchor="middle" font-size="12">'
            f'{escape(region)}</text>'
        )

    return chart + svg_end()


def heatmap_chart(data: dict[str, dict[str, float]]) -> str:
    maximum = max(
        value
        for row in data.values()
        for value in row.values()
    ) or 1

    chart = svg_start("Heatmap: Category and Month")

    for row_index, (category, values) in enumerate(data.items()):
        y = 90 + row_index * 75

        chart += (
            f'<text x="15" y="{y + 30}" font-size="12">'
            f'{escape(category)}</text>'
        )

        for col_index, month in enumerate(MONTHS):
            value = values.get(month, 0)
            intensity = value / maximum
            red = int(245 - intensity * 170)
            green = int(245 - intensity * 100)
            color = f"rgb({red},{green},245)"

            x = 180 + col_index * 42

            chart += (
                f'<rect x="{x}" y="{y}" width="39" height="55" '
                f'fill="{color}" stroke="white">'
                f'<title>{escape(category)} / {month}: '
                f'{value:,.2f}</title></rect>'
                f'<text x="{x + 19}" y="{y + 72}" '
                f'text-anchor="middle" font-size="9">'
                f'{month}</text>'
            )

    return chart + svg_end()


def treemap_chart(data: dict[str, float]) -> str:
    # Slice-and-dice treemap: areas are proportional to sales.
    total = sum(data.values()) or 1
    chart = svg_start("Treemap: Sales Distribution")

    x = 20
    y = 70
    available_width = 680
    available_height = 280
    colors = ["#3274a1", "#e45756", "#4c956c"]

    for index, (category, value) in enumerate(data.items()):
        width = available_width * value / total

        chart += (
            f'<rect x="{x:.2f}" y="{y}" width="{width:.2f}" '
            f'height="{available_height}" fill="{colors[index % 3]}" '
            f'stroke="white" stroke-width="3"/>'
            f'<text x="{x + width / 2:.2f}" y="190" '
            f'text-anchor="middle" fill="white" font-size="14">'
            f'{escape(category)}</text>'
            f'<text x="{x + width / 2:.2f}" y="215" '
            f'text-anchor="middle" fill="white" font-size="12">'
            f'{value:,.0f}</text>'
        )

        x += width

    return chart + svg_end()


def percentile(values: list[float], p: float) -> float:
    ordered = sorted(values)

    if not ordered:
        raise ValueError("Cannot calculate percentile of empty data.")

    position = (len(ordered) - 1) * p
    lower = math.floor(position)
    upper = math.ceil(position)

    return (
        ordered[lower] * (upper - position)
        + ordered[upper] * (position - lower)
    )


def boxplot_chart(data: dict[str, list[float]]) -> str:
    chart = svg_start("Box Plot: Profit Distribution")

    all_values = [v for values in data.values() for v in values]
    minimum = min(all_values)
    maximum = max(all_values)
    span = maximum - minimum or 1

    def scale(value: float) -> float:
        return 340 - (value - minimum) / span * 260

    for index, (category, values) in enumerate(data.items()):
        values = sorted(values)

        q1 = percentile(values, 0.25)
        median = percentile(values, 0.50)
        q3 = percentile(values, 0.75)
        iqr = q3 - q1

        lower_limit = q1 - 1.5 * iqr
        upper_limit = q3 + 1.5 * iqr

        lower = min(v for v in values if v >= lower_limit)
        upper = max(v for v in values if v <= upper_limit)

        x = 230 + index * 160

        chart += (
            f'<text x="{x}" y="370" text-anchor="middle" '
            f'font-size="12">{escape(category)}</text>'
            f'<line x1="{x}" y1="{scale(upper)}" '
            f'x2="{x}" y2="{scale(lower)}" stroke="#333"/>'
            f'<rect x="{x - 35}" y="{scale(q3)}" width="70" '
            f'height="{scale(q1) - scale(q3)}" '
            f'fill="#75b9be" stroke="#333"/>'
            f'<line x1="{x - 35}" y1="{scale(median)}" '
            f'x2="{x + 35}" y2="{scale(median)}" '
            f'stroke="#d62828" stroke-width="3"/>'
            f'<line x1="{x - 20}" y1="{scale(upper)}" '
            f'x2="{x + 20}" y2="{scale(upper)}" stroke="#333"/>'
            f'<line x1="{x - 20}" y1="{scale(lower)}" '
            f'x2="{x + 20}" y2="{scale(lower)}" stroke="#333"/>'
        )

        for value in values:
            if value < lower_limit or value > upper_limit:
                chart += (
                    f'<circle cx="{x}" cy="{scale(value)}" '
                    f'r="3" fill="#d62828"><title>'
                    f'Outlier: {value:.2f}</title></circle>'
                )

    return chart + svg_end()


# ---------------------------------------------------------
# 4. REPORT GENERATION
# ---------------------------------------------------------

def generate_report(engine: AnalyticsEngine,
                    output: str = "tableau_visualization_report.html"):
    visualizations = [
        bar_chart(engine.sales_by_category()),
        line_chart(engine.monthly_sales()),
        scatter_chart(engine.scatter_data()),
        map_chart(engine.geographic_data()),
        heatmap_chart(engine.heatmap_data()),
        treemap_chart(engine.treemap_data()),
        boxplot_chart(engine.boxplot_data()),
    ]

    summary = engine.summary()

    cards = "".join(
        f'<section class="chart">{chart}</section>'
        for chart in visualizations
    )

    summary_html = "".join(
        f'<div class="metric"><strong>{escape(key.replace("_", " ").title())}'
        f'</strong><br>{escape(value)}</div>'
        for key, value in summary.items()
    )

    document = f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Tableau Visualization Analytics</title>
<style>
body {{font-family:Arial,sans-serif;background:#f3f5f7;color:#222;margin:25px}}
h1 {{color:#243b53}}
.metrics {{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:12px}}
.metric {{background:white;padding:18px;border-radius:8px;box-shadow:0 2px 8px #ddd}}
.chart {{background:white;padding:15px;margin:18px 0;border-radius:8px;overflow-x:auto}}
svg {{width:100%;max-width:900px;height:auto}}
</style>
</head>
<body>
<h1>Tableau Visualization Analytics</h1>
<h2>Dataset Metrics</h2>
<div class="metrics">{summary_html}</div>
<h2>Visualization Dashboard</h2>
{cards}
</body>
</html>"""

    Path(output).write_text(document, encoding="utf-8")
    return Path(output)


# ---------------------------------------------------------
# 5. EXECUTABLE VALIDATION
# ---------------------------------------------------------

def run_tests(engine: AnalyticsEngine):
    assert len(engine.records) == 180
    assert engine.total_sales() > 0
    assert len(engine.sales_by_category()) == 3
    assert len(engine.sales_by_region()) == 5
    assert len(engine.monthly_sales()) == 12
    assert len(engine.geographic_data()) == 5
    assert len(engine.heatmap_data()) == 3
    assert len(engine.boxplot_data()) == 3

    assert percentile([10, 20, 30, 40], 0.5) == 25

    try:
        SalesRecord(
            "North", "Technology", "Jan",
            -100, 20, 5, 28, 77
        )
        raise AssertionError("Negative sales were accepted.")
    except ValueError:
        pass

    try:
        AnalyticsEngine([])
        raise AssertionError("Empty dataset was accepted.")
    except ValueError:
        pass

    print("All validation tests passed.")


def main():
    records = create_dataset()
    engine = AnalyticsEngine(records)

    run_tests(engine)

    report = generate_report(engine)

    print("\nDATASET SUMMARY")
    print(json.dumps(engine.summary(), indent=4))

    print(f"\nReport generated: {report.resolve()}")
    print("Visualizations: bar, line, scatter, map, heatmap, treemap, box plot.")

    # Open automatically only when explicitly requested.
    import os
    if os.environ.get("OPEN_REPORT") == "1":
        webbrowser.open(report.resolve().as_uri())


if __name__ == "__main__":
    main()
