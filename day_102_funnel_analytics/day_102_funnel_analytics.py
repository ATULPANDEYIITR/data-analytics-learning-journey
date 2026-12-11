#!/usr/bin/env python3
"""
Funnel Analytics Engine
----------------------
Measures funnel progression, conversion rates, drop-offs, stage bottlenecks,
time-to-convert, cohort performance, and segment performance.

Python 3.10+
Standard library only.
"""

from __future__ import annotations

import csv
import json
import logging
import statistics
from collections import defaultdict
from dataclasses import dataclass, asdict
from datetime import datetime, timedelta, timezone
from enum import Enum
from pathlib import Path
from typing import Optional


logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s %(message)s"
)
logger = logging.getLogger("funnel_analytics")


class FunnelError(Exception):
    pass


class ValidationError(FunnelError):
    pass


class EventType(str, Enum):
    VISIT = "visit"
    SIGNUP = "signup"
    ACTIVATION = "activation"
    ADD_TO_CART = "add_to_cart"
    CHECKOUT = "checkout"
    PURCHASE = "purchase"


@dataclass(frozen=True)
class FunnelStage:
    name: str
    position: int


@dataclass(frozen=True)
class AnalyticsEvent:
    event_id: str
    user_id: str
    event_type: EventType
    timestamp: datetime
    source: str
    campaign: str


@dataclass
class StageMetric:
    stage: str
    users: int
    previous_stage_users: int
    conversion_rate: float
    drop_off_rate: float
    dropped_users: int


@dataclass
class FunnelReport:
    total_users: int
    stages: list[dict]
    overall_conversion_rate: float
    overall_drop_off_rate: float
    bottleneck: Optional[str]
    average_conversion_time_seconds: Optional[float]
    median_conversion_time_seconds: Optional[float]
    generated_at: str


class FunnelAnalytics:
    """
    Sequential unique-user funnel.

    A user qualifies for stage N only if the user completed all
    preceding stages in chronological order.

    Each stage uses the earliest qualifying event after the
    preceding stage. Duplicate events do not increase user counts.
    """

    def __init__(
        self,
        stages: list[FunnelStage],
        max_conversion_days: int = 30
    ):
        if len(stages) < 2:
            raise ValidationError("A funnel requires at least two stages.")

        positions = [stage.position for stage in stages]
        names = [stage.name for stage in stages]

        if len(set(positions)) != len(positions):
            raise ValidationError("Stage positions must be unique.")

        if len(set(names)) != len(names):
            raise ValidationError("Stage names must be unique.")

        if sorted(positions) != list(range(len(stages))):
            raise ValidationError("Stage positions must start at zero.")

        if max_conversion_days <= 0:
            raise ValidationError("Conversion window must be positive.")

        self.stages = sorted(stages, key=lambda stage: stage.position)
        self.max_conversion_days = max_conversion_days
        self.events: dict[str, AnalyticsEvent] = {}

    def add_event(self, event: AnalyticsEvent) -> None:
        if not event.event_id or not event.user_id:
            raise ValidationError("Event ID and user ID are required.")

        if not event.source or not event.campaign:
            raise ValidationError("Source and campaign are required.")

        if event.timestamp.tzinfo is None:
            raise ValidationError("Timestamps must include a timezone.")

        if event.event_id in self.events:
            existing = self.events[event.event_id]
            if existing != event:
                raise ValidationError("Conflicting duplicate event ID.")
            return

        self.events[event.event_id] = event

    def add_events(self, events: list[AnalyticsEvent]) -> None:
        for event in events:
            self.add_event(event)

    def _user_events(self) -> dict[str, list[AnalyticsEvent]]:
        grouped = defaultdict(list)

        for event in self.events.values():
            grouped[event.user_id].append(event)

        for events in grouped.values():
            events.sort(key=lambda item: (item.timestamp, item.event_id))

        return grouped

    def _qualified_users(
        self,
        user_events: dict[str, list[AnalyticsEvent]]
    ) -> dict[str, list[datetime]]:
        """
        Returns each qualifying user's timestamp for every
        sequentially completed stage.
        """
        result = {}

        for user_id, events in user_events.items():
            cursor = 0
            timestamps = []
            previous_time = None

            for stage in self.stages:
                match = None

                while cursor < len(events):
                    event = events[cursor]
                    cursor += 1

                    if event.event_type.value != stage.name:
                        continue

                    if previous_time is not None:
                        if event.timestamp <= previous_time:
                            continue

                        if (
                            event.timestamp - timestamps[0]
                            > timedelta(days=self.max_conversion_days)
                        ):
                            break

                    match = event
                    break

                if match is None:
                    break

                timestamps.append(match.timestamp)
                previous_time = match.timestamp

            if timestamps:
                result[user_id] = timestamps

        return result

    def analyze(self) -> FunnelReport:
        grouped = self._user_events()
        qualified = self._qualified_users(grouped)

        total_users = len(grouped)
        stage_counts = [0] * len(self.stages)

        for timestamps in qualified.values():
            for index in range(len(timestamps)):
                stage_counts[index] += 1

        metrics = []

        for index, stage in enumerate(self.stages):
            current = stage_counts[index]
            previous = total_users if index == 0 else stage_counts[index - 1]

            conversion = (
                current / previous * 100 if previous else 0.0
            )

            dropped = max(0, previous - current)

            drop_off = (
                dropped / previous * 100 if previous else 0.0
            )

            metrics.append(
                StageMetric(
                    stage=stage.name,
                    users=current,
                    previous_stage_users=previous,
                    conversion_rate=round(conversion, 2),
                    drop_off_rate=round(drop_off, 2),
                    dropped_users=dropped
                )
            )

        final_users = stage_counts[-1]

        overall_conversion = (
            final_users / total_users * 100 if total_users else 0.0
        )

        conversion_times = [
            (timestamps[-1] - timestamps[0]).total_seconds()
            for timestamps in qualified.values()
            if len(timestamps) == len(self.stages)
        ]

        bottleneck = None

        if metrics:
            bottleneck = max(
                metrics,
                key=lambda metric: metric.drop_off_rate
            ).stage

        return FunnelReport(
            total_users=total_users,
            stages=[asdict(metric) for metric in metrics],
            overall_conversion_rate=round(overall_conversion, 2),
            overall_drop_off_rate=round(
                100 - overall_conversion, 2
            ),
            bottleneck=bottleneck,
            average_conversion_time_seconds=(
                round(statistics.mean(conversion_times), 2)
                if conversion_times else None
            ),
            median_conversion_time_seconds=(
                round(statistics.median(conversion_times), 2)
                if conversion_times else None
            ),
            generated_at=datetime.now(timezone.utc).isoformat()
        )

    def analyze_by_dimension(self, dimension: str) -> dict:
        if dimension not in {"source", "campaign"}:
            raise ValidationError(
                "Dimension must be source or campaign."
            )

        groups = defaultdict(list)

        # First-touch attribution: use the earliest event for each user.
        for user_id, events in self._user_events().items():
            first_event = events[0]
            key = getattr(first_event, dimension)
            groups[key].append(user_id)

        reports = {}

        for key, user_ids in groups.items():
            subset = FunnelAnalytics(
                self.stages,
                self.max_conversion_days
            )

            selected = set(user_ids)

            subset.add_events([
                event for event in self.events.values()
                if event.user_id in selected
            ])

            report = subset.analyze()

            reports[key] = {
                "total_users": report.total_users,
                "conversion_rate": report.overall_conversion_rate,
                "bottleneck": report.bottleneck
            }

        return reports

    def export_json(self, path: str = "funnel_report.json") -> None:
        report = self.analyze()

        target = Path(path)
        target.parent.mkdir(parents=True, exist_ok=True)

        temporary = target.with_suffix(target.suffix + ".tmp")

        try:
            temporary.write_text(
                json.dumps(asdict(report), indent=2),
                encoding="utf-8"
            )
            temporary.replace(target)
        except OSError:
            temporary.unlink(missing_ok=True)
            raise


def create_demo_events() -> list[AnalyticsEvent]:
    base = datetime(2026, 12, 1, 9, 0, tzinfo=timezone.utc)

    scenarios = {
        "U001": [0, 1, 2, 3, 4, 5],
        "U002": [0, 1, 2, 3, 4, 5],
        "U003": [0, 1, 2, 4],
        "U004": [0, 1, 2],
        "U005": [0, 1],
        "U006": [0, 1, 2, 3, 4],
        "U007": [0, 1, 2, 3, 4, 5],
        "U008": [0],
        "U009": [0, 1, 2, 3],
        "U010": [0, 1, 2, 3, 4, 5],
    }

    stages = list(EventType)
    events = []

    for user_number, (user_id, completed) in enumerate(
        scenarios.items()
    ):
        source = "organic" if user_number % 2 == 0 else "advertising"
        campaign = "winter_campaign" if user_number % 3 == 0 else "general"

        for position in completed:
            events.append(
                AnalyticsEvent(
                    event_id=f"E-{user_id}-{position}",
                    user_id=user_id,
                    event_type=stages[position],
                    timestamp=base + timedelta(
                        days=user_number,
                        minutes=position * 15
                    ),
                    source=source,
                    campaign=campaign
                )
            )

    # Duplicate delivery with the same event ID is idempotent.
    events.append(events[0])

    return events


def print_report(report: FunnelReport) -> None:
    print("\nFUNNEL ANALYTICS REPORT")
    print("=" * 76)
    print(f"Total unique users: {report.total_users}")
    print(f"Overall conversion: {report.overall_conversion_rate}%")
    print(f"Overall drop-off: {report.overall_drop_off_rate}%")
    print(f"Bottleneck: {report.bottleneck or 'Not available'}")
    print("\nSTAGE PERFORMANCE")
    print("-" * 76)

    print(
        f"{'Stage':<16} {'Users':>8} {'Conversion':>13} "
        f"{'Drop-off':>12} {'Dropped':>10}"
    )

    for stage in report.stages:
        print(
            f"{stage['stage']:<16} "
            f"{stage['users']:>8} "
            f"{stage['conversion_rate']:>12.2f}% "
            f"{stage['drop_off_rate']:>11.2f}% "
            f"{stage['dropped_users']:>10}"
        )

    print("\nCONVERSION TIME")
    print(f"Average: {report.average_conversion_time_seconds}")
    print(f"Median: {report.median_conversion_time_seconds}")


def run_tests() -> None:
    stages = [
        FunnelStage(stage.value, index)
        for index, stage in enumerate(EventType)
    ]

    analytics = FunnelAnalytics(stages, max_conversion_days=30)
    analytics.add_events(create_demo_events())

    report = analytics.analyze()

    assert report.total_users == 10
    assert report.stages[0]["users"] == 10
    assert report.stages[-1]["users"] == 4
    assert report.overall_conversion_rate == 40.0
    assert report.stages[1]["users"] == 9

    # Duplicate delivery must not change the result.
    analytics.add_event(create_demo_events()[0])
    assert analytics.analyze().total_users == 10

    # Conflicting duplicate event IDs must fail.
    original = analytics.events["E-U001-0"]

    try:
        analytics.add_event(
            AnalyticsEvent(
                event_id=original.event_id,
                user_id="DIFFERENT",
                event_type=original.event_type,
                timestamp=original.timestamp,
                source=original.source,
                campaign=original.campaign
            )
        )
        raise AssertionError("Conflicting duplicate was accepted.")
    except ValidationError:
        pass

    # Empty funnel input must produce a valid zero-valued report.
    empty = FunnelAnalytics(stages)
    assert empty.analyze().total_users == 0

    logger.info("All assertions passed.")


def main() -> None:
    run_tests()

    stages = [
        FunnelStage(stage.value, index)
        for index, stage in enumerate(EventType)
    ]

    analytics = FunnelAnalytics(
        stages=stages,
        max_conversion_days=30
    )

    analytics.add_events(create_demo_events())

    report = analytics.analyze()
    print_report(report)

    print("\nSOURCE PERFORMANCE")
    print(json.dumps(
        analytics.analyze_by_dimension("source"),
        indent=2
    ))

    print("\nCAMPAIGN PERFORMANCE")
    print(json.dumps(
        analytics.analyze_by_dimension("campaign"),
        indent=2
    ))

    analytics.export_json()
    print("\nReport saved to funnel_report.json")


if __name__ == "__main__":
    try:
        main()
    except (FunnelError, OSError, ValueError) as exc:
        logger.exception("Analytics execution failed: %s", exc)
        raise SystemExit(1)
