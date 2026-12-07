from __future__ import annotations

import csv
import json
import logging
import math
import statistics
from collections import defaultdict
from dataclasses import asdict, dataclass
from enum import Enum
from pathlib import Path
from typing import Optional


logging.basicConfig(
    level=logging.INFO,
    format="%(levelname)s: %(message)s"
)
logger = logging.getLogger("marketing_analytics")


class Channel(str, Enum):
    SEARCH = "Search"
    SOCIAL = "Social"
    EMAIL = "Email"
    DISPLAY = "Display"
    AFFILIATE = "Affiliate"


class Segment(str, Enum):
    HIGH_VALUE = "High Value"
    REGULAR = "Regular"
    NEW = "New"
    INACTIVE = "Inactive"


@dataclass(frozen=True)
class Campaign:
    campaign_id: str
    name: str
    channel: Channel
    spend: float
    impressions: int
    clicks: int
    conversions: int
    revenue: float

    def validate(self) -> None:
        if not self.campaign_id.strip():
            raise ValueError("Campaign ID cannot be empty")
        if self.spend < 0 or self.revenue < 0:
            raise ValueError("Financial values cannot be negative")
        if min(self.impressions, self.clicks, self.conversions) < 0:
            raise ValueError("Counts cannot be negative")
        if self.clicks > self.impressions:
            raise ValueError("Clicks cannot exceed impressions")
        if self.conversions > self.clicks:
            raise ValueError("Conversions cannot exceed clicks")


@dataclass(frozen=True)
class Customer:
    customer_id: str
    age: int
    location: str
    total_purchases: int
    lifetime_value: float
    last_purchase_days: int
    acquisition_cost: float

    def validate(self) -> None:
        if not self.customer_id.strip():
            raise ValueError("Customer ID cannot be empty")
        if not 18 <= self.age <= 120:
            raise ValueError("Customer age is outside valid limits")
        if min(
            self.total_purchases,
            self.lifetime_value,
            self.last_purchase_days,
            self.acquisition_cost
        ) < 0:
            raise ValueError("Customer metrics cannot be negative")


@dataclass(frozen=True)
class Touchpoint:
    customer_id: str
    campaign_id: str
    day: int
    converted: bool = False


@dataclass
class CampaignMetrics:
    campaign_id: str
    ctr: float
    conversion_rate: float
    cpc: float
    cpa: float
    roas: float
    revenue: float
    profit: float


def safe_divide(numerator: float, denominator: float) -> float:
    return numerator / denominator if denominator else 0.0


def calculate_metrics(campaign: Campaign) -> CampaignMetrics:
    campaign.validate()

    ctr = safe_divide(campaign.clicks, campaign.impressions) * 100
    conversion_rate = (
        safe_divide(campaign.conversions, campaign.clicks) * 100
    )
    cpc = safe_divide(campaign.spend, campaign.clicks)
    cpa = safe_divide(campaign.spend, campaign.conversions)
    roas = safe_divide(campaign.revenue, campaign.spend)

    return CampaignMetrics(
        campaign_id=campaign.campaign_id,
        ctr=round(ctr, 2),
        conversion_rate=round(conversion_rate, 2),
        cpc=round(cpc, 2),
        cpa=round(cpa, 2),
        roas=round(roas, 2),
        revenue=campaign.revenue,
        profit=round(campaign.revenue - campaign.spend, 2)
    )


def validate_unique_campaigns(
    campaigns: list[Campaign]
) -> None:
    identifiers = [c.campaign_id for c in campaigns]

    if len(identifiers) != len(set(identifiers)):
        raise ValueError("Duplicate campaign identifiers detected")


def classify_customer(customer: Customer) -> Segment:
    customer.validate()

    if customer.last_purchase_days > 180:
        return Segment.INACTIVE
    if customer.total_purchases == 0:
        return Segment.NEW
    if customer.lifetime_value >= 50000:
        return Segment.HIGH_VALUE

    return Segment.REGULAR


def customer_segmentation(
    customers: list[Customer]
) -> dict[str, list[str]]:
    segments = defaultdict(list)

    for customer in customers:
        segment = classify_customer(customer)
        segments[segment.value].append(customer.customer_id)

    return dict(segments)


def calculate_cac(
    acquisition_spend: float,
    new_customers: int
) -> float:
    if acquisition_spend < 0 or new_customers < 0:
        raise ValueError("CAC inputs cannot be negative")

    return round(safe_divide(acquisition_spend, new_customers), 2)


def attribute_last_touch(
    touchpoints: list[Touchpoint]
) -> dict[str, int]:
    """
    Assign each converted customer to the latest recorded
    campaign touchpoint before conversion.

    The input must contain only valid, deduplicated touchpoints.
    """
    grouped = defaultdict(list)
    result = defaultdict(int)

    for touch in touchpoints:
        if touch.day < 0:
            raise ValueError("Touchpoint day cannot be negative")
        if not touch.customer_id or not touch.campaign_id:
            raise ValueError("Touchpoint identifiers are required")

        grouped[touch.customer_id].append(touch)

    for customer_id, events in grouped.items():
        conversions = [event for event in events if event.converted]

        if not conversions:
            continue

        conversion_event = min(conversions, key=lambda event: event.day)

        eligible = [
            event for event in events
            if event.day <= conversion_event.day
            and not event.converted
        ]

        if eligible:
            latest = max(eligible, key=lambda event: event.day)
            result[latest.campaign_id] += 1

    return dict(result)


def analyze_campaigns(
    campaigns: list[Campaign]
) -> list[CampaignMetrics]:
    validate_unique_campaigns(campaigns)

    return [calculate_metrics(campaign) for campaign in campaigns]


def campaign_ranking(
    metrics: list[CampaignMetrics]
) -> list[CampaignMetrics]:
    return sorted(
        metrics,
        key=lambda item: (item.roas, item.profit),
        reverse=True
    )


def calculate_portfolio_metrics(
    campaigns: list[Campaign]
) -> dict[str, float]:
    total_spend = sum(c.spend for c in campaigns)
    total_revenue = sum(c.revenue for c in campaigns)
    total_clicks = sum(c.clicks for c in campaigns)
    total_impressions = sum(c.impressions for c in campaigns)
    total_conversions = sum(c.conversions for c in campaigns)

    return {
        "total_spend": round(total_spend, 2),
        "total_revenue": round(total_revenue, 2),
        "portfolio_roas": round(
            safe_divide(total_revenue, total_spend), 2
        ),
        "portfolio_ctr": round(
            safe_divide(total_clicks, total_impressions) * 100, 2
        ),
        "portfolio_conversion_rate": round(
            safe_divide(total_conversions, total_clicks) * 100, 2
        ),
        "total_conversions": total_conversions,
        "profit": round(total_revenue - total_spend, 2)
    }


def descriptive_statistics(
    values: list[float]
) -> dict[str, Optional[float]]:
    if not values:
        return {
            "mean": None,
            "median": None,
            "minimum": None,
            "maximum": None,
            "standard_deviation": None
        }

    return {
        "mean": round(statistics.mean(values), 2),
        "median": round(statistics.median(values), 2),
        "minimum": min(values),
        "maximum": max(values),
        "standard_deviation": round(
            statistics.stdev(values), 2
        ) if len(values) > 1 else 0.0
    }


def campaign_recommendation(
    metric: CampaignMetrics
) -> str:
    if metric.roas >= 4 and metric.conversion_rate >= 3:
        return "Scale: strong return and conversion performance"

    if metric.roas >= 2:
        return "Maintain: positive return, monitor efficiency"

    if metric.roas >= 1:
        return "Optimize: limited return above advertising cost"

    return "Investigate: revenue does not cover advertising spend"


def export_report(
    campaigns: list[Campaign],
    metrics: list[CampaignMetrics],
    portfolio: dict[str, float],
    output_dir: Path
) -> None:
    output_dir.mkdir(parents=True, exist_ok=True)

    report = {
        "portfolio": portfolio,
        "campaigns": [asdict(metric) for metric in metrics],
        "recommendations": {
            metric.campaign_id: campaign_recommendation(metric)
            for metric in metrics
        }
    }

    # Write through a temporary file before replacing the report.
    json_path = output_dir / "marketing_report.json"
    temporary_path = output_dir / "marketing_report.tmp"

    temporary_path.write_text(
        json.dumps(report, indent=4),
        encoding="utf-8"
    )
    temporary_path.replace(json_path)

    csv_path = output_dir / "campaign_metrics.csv"

    with csv_path.open("w", newline="", encoding="utf-8") as file:
        writer = csv.DictWriter(
            file,
            fieldnames=list(asdict(metrics[0]).keys())
            if metrics else [
                "campaign_id", "ctr", "conversion_rate",
                "cpc", "cpa", "roas", "revenue", "profit"
            ]
        )
        writer.writeheader()
        writer.writerows(asdict(metric) for metric in metrics)

    logger.info("Reports saved in %s", output_dir.resolve())


def create_sample_data():
    campaigns = [
        Campaign(
            "C001", "Search Brand", Channel.SEARCH,
            20000, 100000, 8000, 480, 120000
        ),
        Campaign(
            "C002", "Social Awareness", Channel.SOCIAL,
            30000, 300000, 6000, 180, 75000
        ),
        Campaign(
            "C003", "Email Retention", Channel.EMAIL,
            5000, 50000, 7500, 900, 90000
        ),
        Campaign(
            "C004", "Display Retargeting", Channel.DISPLAY,
            15000, 200000, 5000, 250, 60000
        ),
        Campaign(
            "C005", "Affiliate Growth", Channel.AFFILIATE,
            12000, 80000, 4000, 320, 72000
        )
    ]

    customers = [
        Customer("U001", 28, "Delhi", 8, 75000, 10, 1500),
        Customer("U002", 35, "Mumbai", 3, 18000, 30, 2200),
        Customer("U003", 22, "Lucknow", 0, 0, 0, 0),
        Customer("U004", 45, "Pune", 12, 95000, 210, 1200),
        Customer("U005", 31, "Delhi", 2, 12000, 45, 1800),
        Customer("U006", 26, "Jaipur", 1, 8000, 15, 2500)
    ]

    touchpoints = [
        Touchpoint("U001", "C001", 1),
        Touchpoint("U001", "C002", 3),
        Touchpoint("U001", "C003", 5, True),
        Touchpoint("U002", "C002", 2),
        Touchpoint("U002", "C004", 4, True),
        Touchpoint("U003", "C001", 6),
        Touchpoint("U003", "C005", 7, True)
    ]

    return campaigns, customers, touchpoints


def run_tests() -> None:
    assert safe_divide(10, 0) == 0
    assert calculate_cac(10000, 20) == 500

    test_campaign = Campaign(
        "TEST", "Validation", Channel.SEARCH,
        100, 1000, 100, 10, 500
    )
    assert calculate_metrics(test_campaign).roas == 5

    try:
        Campaign(
            "BAD", "Invalid", Channel.SEARCH,
            100, 100, 120, 10, 500
        ).validate()
    except ValueError:
        pass
    else:
        raise AssertionError("Invalid campaign was accepted")

    assert classify_customer(
        Customer("TEST", 25, "Delhi", 0, 0, 0, 0)
    ) == Segment.NEW

    logger.info("All validation tests passed")


def main() -> None:
    run_tests()

    campaigns, customers, touchpoints = create_sample_data()

    metrics = analyze_campaigns(campaigns)
    portfolio = calculate_portfolio_metrics(campaigns)
    segments = customer_segmentation(customers)
    attribution = attribute_last_touch(touchpoints)

    print("\nMARKETING ANALYTICS REPORT")
    print("=" * 65)

    print("\nCAMPAIGN PERFORMANCE")

    for metric in campaign_ranking(metrics):
        print(
            f"{metric.campaign_id}: "
            f"CTR={metric.ctr}% | "
            f"CVR={metric.conversion_rate}% | "
            f"CPC={metric.cpc} | "
            f"CPA={metric.cpa} | "
            f"ROAS={metric.roas} | "
            f"Profit={metric.profit}"
        )
        print("Recommendation:", campaign_recommendation(metric))

    print("\nPORTFOLIO PERFORMANCE")
    for name, value in portfolio.items():
        print(f"{name}: {value}")

    print("\nCUSTOMER SEGMENTATION")
    for segment, identifiers in segments.items():
        print(f"{segment}: {identifiers}")

    print("\nLAST-TOUCH ATTRIBUTION")
    for campaign_id, conversions in sorted(attribution.items()):
        print(f"{campaign_id}: {conversions} attributed conversions")

    print("\nCUSTOMER ACQUISITION COST")
    total_spend = sum(c.spend for c in campaigns)
    total_conversions = sum(c.conversions for c in campaigns)
    print("Blended CAC:", calculate_cac(total_spend, total_conversions))

    print("\nROAS DISTRIBUTION")
    print(descriptive_statistics([metric.roas for metric in metrics]))

    export_report(
        campaigns,
        metrics,
        portfolio,
        Path("marketing_output")
    )


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, ArithmeticError) as error:
        logger.exception("Marketing analytics execution failed: %s", error)
        raise SystemExit(1)
