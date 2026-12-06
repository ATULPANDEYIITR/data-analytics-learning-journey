#!/usr/bin/env python3
"""Product analytics engine: funnels, activation, engagement, retention, churn and adoption."""

from __future__ import annotations

import json
import logging
import statistics
import unittest
from collections import defaultdict
from dataclasses import asdict, dataclass
from datetime import date, datetime, timedelta, timezone
from enum import Enum
from pathlib import Path
from typing import Iterable


logging.basicConfig(level=logging.INFO, format="%(levelname)s: %(message)s")
LOGGER = logging.getLogger("product_analytics")


class AnalyticsError(Exception):
    pass


class ValidationError(AnalyticsError):
    pass


class EventType(str, Enum):
    SIGNUP = "signup"
    ONBOARDING_COMPLETED = "onboarding_completed"
    ACTIVATION = "activation"
    LOGIN = "login"
    FEATURE_USED = "feature_used"
    PURCHASE = "purchase"
    SUBSCRIPTION_CANCELLED = "subscription_cancelled"


@dataclass(frozen=True)
class Event:
    event_id: str
    user_id: str
    event_type: EventType
    timestamp: datetime
    properties: dict

    def __post_init__(self):
        if not self.event_id.strip() or not self.user_id.strip():
            raise ValidationError("Event and user identifiers are required.")
        if self.timestamp.tzinfo is None:
            raise ValidationError("Event timestamps must include a timezone.")
        if len(self.properties) > 50:
            raise ValidationError("Too many event properties.")
        if any(not isinstance(k, str) for k in self.properties):
            raise ValidationError("Property keys must be strings.")


class ProductAnalytics:
    def __init__(self, inactivity_days: int = 30):
        if inactivity_days < 1:
            raise ValueError("Inactivity threshold must be positive.")
        self.inactivity_days = inactivity_days
        self.events: list[Event] = []
        self.event_ids: set[str] = set()

    def ingest(self, event: Event) -> bool:
        """Idempotent ingestion prevents duplicate event processing."""
        if event.event_id in self.event_ids:
            return False
        self.events.append(event)
        self.event_ids.add(event.event_id)
        self.events.sort(key=lambda e: e.timestamp)
        return True

    def ingest_many(self, events: Iterable[Event]) -> int:
        accepted = 0
        for event in events:
            accepted += self.ingest(event)
        return accepted

    def users(self) -> set[str]:
        return {event.user_id for event in self.events}

    def user_events(self, user_id: str) -> list[Event]:
        return [e for e in self.events if e.user_id == user_id]

    def funnel(self, steps: list[EventType]) -> dict:
        """Sequential funnel: each step must occur after the preceding step."""
        if not steps or len(set(steps)) != len(steps):
            raise ValidationError("Funnel steps must be nonempty and unique.")

        by_user = defaultdict(list)
        for event in self.events:
            by_user[event.user_id].append(event)

        counts = [0] * len(steps)
        for user_events in by_user.values():
            position = 0
            for event in user_events:
                if event.event_type == steps[position]:
                    counts[position] += 1
                    position += 1
                    if position == len(steps):
                        break

        results = []
        previous = None
        for step, count in zip(steps, counts):
            conversion = count / previous if previous else (
                1.0 if count else 0.0
            )
            results.append({
                "step": step.value,
                "users": count,
                "conversion_from_previous": round(conversion, 4)
            })
            previous = count

        initial = counts[0]
        return {
            "steps": results,
            "overall_conversion": round(counts[-1] / initial, 4)
            if initial else 0.0
        }

    def activation_rate(self) -> float:
        signed_up = {
            e.user_id for e in self.events
            if e.event_type == EventType.SIGNUP
        }
        activated = {
            e.user_id for e in self.events
            if e.event_type == EventType.ACTIVATION
        }
        return round(len(signed_up & activated) / len(signed_up), 4) if signed_up else 0.0

    def engagement(self, start: datetime, end: datetime) -> dict:
        if start.tzinfo is None or end.tzinfo is None or start > end:
            raise ValidationError("Invalid engagement date range.")

        active = defaultdict(int)
        sessions = defaultdict(set)
        for event in self.events:
            if start <= event.timestamp <= end:
                if event.event_type in {
                    EventType.LOGIN, EventType.FEATURE_USED,
                    EventType.PURCHASE
                }:
                    active[event.user_id] += 1
                if event.event_type == EventType.LOGIN:
                    sessions[event.user_id].add(event.timestamp.date())

        counts = list(active.values())
        return {
            "active_users": len(active),
            "total_interactions": sum(counts),
            "average_interactions_per_active_user":
                round(statistics.mean(counts), 2) if counts else 0.0,
            "average_active_days_per_user":
                round(statistics.mean(map(len, sessions.values())), 2)
                if sessions else 0.0
        }

    def retention(self, cohort_start: date, periods: int = 4) -> list[dict]:
        """Weekly signup cohorts and subsequent weekly active-user retention."""
        if periods < 1 or periods > 52:
            raise ValidationError("Periods must be between 1 and 52.")

        signups = {}
        for event in self.events:
            if event.event_type == EventType.SIGNUP:
                signups[event.user_id] = min(
                    signups.get(event.user_id, event.timestamp.date()),
                    event.timestamp.date()
                )

        cohorts = defaultdict(set)
        for user, signup_date in signups.items():
            monday = signup_date - timedelta(days=signup_date.weekday())
            if monday >= cohort_start:
                cohorts[monday].add(user)

        active_by_week = defaultdict(set)
        for event in self.events:
            if event.event_type in {
                EventType.LOGIN, EventType.FEATURE_USED, EventType.PURCHASE
            }:
                monday = event.timestamp.date() - timedelta(
                    days=event.timestamp.weekday()
                )
                active_by_week[monday].add(event.user_id)

        output = []
        for cohort, members in sorted(cohorts.items()):
            weekly = []
            for week in range(periods):
                active = members & active_by_week[
                    cohort + timedelta(weeks=week)
                ]
                weekly.append({
                    "week": week,
                    "active_users": len(active),
                    "retention_rate": round(len(active) / len(members), 4)
                    if members else 0.0
                })
            output.append({
                "cohort": cohort.isoformat(),
                "cohort_size": len(members),
                "periods": weekly
            })
        return output

    def churn(self, as_of: date) -> dict:
        """Operational inactivity-based churn estimate, not cancellation churn."""
        last_activity = {}
        for event in self.events:
            if event.event_type in {
                EventType.LOGIN, EventType.FEATURE_USED, EventType.PURCHASE
            }:
                last_activity[event.user_id] = max(
                    last_activity.get(event.user_id, event.timestamp.date()),
                    event.timestamp.date()
                )

        churned = [
            user for user, last_seen in last_activity.items()
            if (as_of - last_seen).days > self.inactivity_days
        ]
        return {
            "users_with_activity": len(last_activity),
            "churned_users": len(churned),
            "churn_rate": round(len(churned) / len(last_activity), 4)
            if last_activity else 0.0,
            "inactivity_threshold_days": self.inactivity_days,
            "churned_user_ids": sorted(churned)
        }

    def feature_adoption(self) -> list[dict]:
        total = len(self.users())
        usage = defaultdict(set)
        for event in self.events:
            if event.event_type == EventType.FEATURE_USED:
                feature = event.properties.get("feature")
                if isinstance(feature, str) and feature.strip():
                    usage[feature].add(event.user_id)

        return [
            {
                "feature": feature,
                "unique_users": len(users),
                "adoption_rate": round(len(users) / total, 4) if total else 0.0
            }
            for feature, users in sorted(
                usage.items(), key=lambda item: (-len(item[1]), item[0])
            )
        ]

    def cancellation_metrics(self) -> dict:
        cancelled = {
            e.user_id for e in self.events
            if e.event_type == EventType.SUBSCRIPTION_CANCELLED
        }
        subscribers = {
            e.user_id for e in self.events
            if e.event_type == EventType.PURCHASE
        }
        return {
            "subscribers": len(subscribers),
            "cancelled_users": len(cancelled & subscribers),
            "cancellation_rate": round(
                len(cancelled & subscribers) / len(subscribers), 4
            ) if subscribers else 0.0
        }

    def report(self, as_of: date) -> dict:
        start = datetime.combine(
            as_of - timedelta(days=29), datetime.min.time(),
            tzinfo=timezone.utc
        )
        end = datetime.combine(
            as_of, datetime.max.time(), tzinfo=timezone.utc
        )
        return {
            "generated_at": datetime.now(timezone.utc).isoformat(),
            "total_users": len(self.users()),
            "total_events": len(self.events),
            "activation_rate": self.activation_rate(),
            "engagement": self.engagement(start, end),
            "funnel": self.funnel([
                EventType.SIGNUP,
                EventType.ONBOARDING_COMPLETED,
                EventType.ACTIVATION,
                EventType.PURCHASE
            ]),
            "retention": self.retention(
                as_of - timedelta(days=90), 4
            ),
            "inactivity_churn": self.churn(as_of),
            "subscription_cancellations": self.cancellation_metrics(),
            "feature_adoption": self.feature_adoption()
        }

    def export(self, path: str, as_of: date) -> None:
        destination = Path(path)
        destination.parent.mkdir(parents=True, exist_ok=True)
        temporary = destination.with_suffix(destination.suffix + ".tmp")
        try:
            temporary.write_text(
                json.dumps(self.report(as_of), indent=2),
                encoding="utf-8"
            )
            temporary.replace(destination)
        except OSError:
            temporary.unlink(missing_ok=True)
            raise


def create_sample_events() -> list[Event]:
    base = datetime(2026, 10, 5, 9, tzinfo=timezone.utc)
    specifications = [
        ("u001", EventType.SIGNUP, 0, {}),
        ("u001", EventType.ONBOARDING_COMPLETED, 0, {}),
        ("u001", EventType.ACTIVATION, 1, {}),
        ("u001", EventType.LOGIN, 2, {}),
        ("u001", EventType.FEATURE_USED, 3, {"feature": "dashboard"}),
        ("u001", EventType.PURCHASE, 4, {}),
        ("u001", EventType.LOGIN, 10, {}),
        ("u001", EventType.FEATURE_USED, 11, {"feature": "reports"}),
        ("u002", EventType.SIGNUP, 0, {}),
        ("u002", EventType.ONBOARDING_COMPLETED, 2, {}),
        ("u002", EventType.ACTIVATION, 3, {}),
        ("u002", EventType.LOGIN, 5, {}),
        ("u002", EventType.FEATURE_USED, 6, {"feature": "dashboard"}),
        ("u002", EventType.PURCHASE, 7, {}),
        ("u002", EventType.SUBSCRIPTION_CANCELLED, 15, {}),
        ("u003", EventType.SIGNUP, 7, {}),
        ("u003", EventType.LOGIN, 8, {}),
        ("u003", EventType.FEATURE_USED, 8, {"feature": "reports"}),
        ("u004", EventType.SIGNUP, 14, {}),
        ("u004", EventType.ONBOARDING_COMPLETED, 15, {}),
        ("u004", EventType.ACTIVATION, 16, {}),
        ("u004", EventType.LOGIN, 17, {}),
        ("u004", EventType.FEATURE_USED, 18, {"feature": "dashboard"}),
        ("u005", EventType.SIGNUP, 21, {}),
        ("u005", EventType.LOGIN, 21, {}),
        ("u005", EventType.FEATURE_USED, 21, {"feature": "export"}),
        ("u006", EventType.SIGNUP, 0, {}),
        ("u006", EventType.ONBOARDING_COMPLETED, 1, {}),
        ("u006", EventType.ACTIVATION, 2, {}),
        ("u006", EventType.LOGIN, 3, {}),
        ("u006", EventType.PURCHASE, 4, {})
    ]
    return [
        Event(
            f"evt-{index:04d}", user, kind,
            base + timedelta(days=day), properties
        )
        for index, (user, kind, day, properties) in enumerate(
            specifications, start=1
        )
    ]


class AnalyticsTests(unittest.TestCase):
    def setUp(self):
        self.analytics = ProductAnalytics()
        self.analytics.ingest_many(create_sample_events())

    def test_activation_rate(self):
        self.assertAlmostEqual(self.analytics.activation_rate(), 0.5)

    def test_duplicate_event(self):
        event = create_sample_events()[0]
        self.assertFalse(self.analytics.ingest(event))

    def test_feature_adoption(self):
        result = self.analytics.feature_adoption()
        self.assertTrue(any(x["feature"] == "dashboard" for x in result))

    def test_funnel(self):
        result = self.analytics.funnel([
            EventType.SIGNUP, EventType.ACTIVATION
        ])
        self.assertEqual(result["steps"][0]["users"], 6)
        self.assertEqual(result["steps"][1]["users"], 4)

    def test_invalid_funnel(self):
        with self.assertRaises(ValidationError):
            self.analytics.funnel([])

    def test_naive_timestamp_rejected(self):
        with self.assertRaises(ValidationError):
            Event("invalid", "u1", EventType.LOGIN, datetime.now(), {})


def main():
    analytics = ProductAnalytics(inactivity_days=30)
    analytics.ingest_many(create_sample_events())

    as_of = date(2026, 11, 15)
    report = analytics.report(as_of)

    print("PRODUCT ANALYTICS REPORT")
    print(json.dumps(report, indent=2))

    analytics.export("product_analytics_report.json", as_of)
    print("\nReport exported to product_analytics_report.json")

    test_result = unittest.TextTestRunner(verbosity=2).run(
        unittest.defaultTestLoader.loadTestsFromTestCase(AnalyticsTests)
    )
    if not test_result.wasSuccessful():
        raise SystemExit(1)


if __name__ == "__main__":
    main()
