"use strict";

/**
 * Product analytics event processor.
 * Node.js 18+; no external dependencies.
 */

const { EventEmitter } = require("node:events");
const fs = require("node:fs/promises");

const EVENT_TYPES = Object.freeze({
  SIGNUP: "signup",
  ONBOARDING: "onboarding_completed",
  ACTIVATION: "activation",
  LOGIN: "login",
  FEATURE: "feature_used",
  PURCHASE: "purchase",
  CANCELLATION: "subscription_cancelled"
});

class AnalyticsError extends Error {}
class ValidationError extends AnalyticsError {}

function validateEvent(event) {
  if (!event || typeof event !== "object") {
    throw new ValidationError("Event must be an object.");
  }

  if (
    typeof event.id !== "string" ||
    !event.id.trim() ||
    typeof event.userId !== "string" ||
    !event.userId.trim()
  ) {
    throw new ValidationError("Event ID and user ID are required.");
  }

  if (!Object.values(EVENT_TYPES).includes(event.type)) {
    throw new ValidationError("Unsupported event type.");
  }

  if (
    typeof event.timestamp !== "string" ||
    !Number.isFinite(Date.parse(event.timestamp))
  ) {
    throw new ValidationError("A valid timestamp is required.");
  }

  if (
    !event.timestamp.endsWith("Z") &&
    !/[+-]\d{2}:\d{2}$/.test(event.timestamp)
  ) {
    throw new ValidationError("Timestamp must include a timezone.");
  }

  if (
    event.properties !== undefined &&
    (
      !event.properties ||
      typeof event.properties !== "object" ||
      Array.isArray(event.properties)
    )
  ) {
    throw new ValidationError("Properties must be an object.");
  }

  if (Object.keys(event.properties || {}).length > 50) {
    throw new ValidationError("Property limit exceeded.");
  }

  if (
    event.type === EVENT_TYPES.FEATURE &&
    (
      typeof event.properties?.feature !== "string" ||
      !event.properties.feature.trim()
    )
  ) {
    throw new ValidationError("Feature usage requires a feature name.");
  }

  return Object.freeze({
    id: event.id,
    userId: event.userId,
    type: event.type,
    timestamp: new Date(event.timestamp).toISOString(),
    properties: Object.freeze({ ...(event.properties || {}) })
  });
}

class ProductAnalytics extends EventEmitter {
  #events = [];
  #eventIds = new Set();
  #userEvents = new Map();
  #inactivityDays;

  constructor({ inactivityDays = 30 } = {}) {
    super();

    if (!Number.isInteger(inactivityDays) || inactivityDays < 1) {
      throw new ValidationError("Invalid inactivity threshold.");
    }

    this.#inactivityDays = inactivityDays;
  }

  ingest(rawEvent) {
    const event = validateEvent(rawEvent);

    if (this.#eventIds.has(event.id)) {
      return false;
    }

    this.#eventIds.add(event.id);
    this.#events.push(event);

    if (!this.#userEvents.has(event.userId)) {
      this.#userEvents.set(event.userId, []);
    }

    const userEvents = this.#userEvents.get(event.userId);
    userEvents.push(event);
    userEvents.sort(
      (a, b) => Date.parse(a.timestamp) - Date.parse(b.timestamp)
    );

    this.emit("event:ingested", event);
    this.emit(`event:${event.type}`, event);

    return true;
  }

  ingestBatch(events) {
    if (!Array.isArray(events)) {
      throw new ValidationError("Batch must be an array.");
    }

    const accepted = [];
    const rejected = [];

    for (const event of events) {
      try {
        if (this.ingest(event)) {
          accepted.push(event.id);
        }
      } catch (error) {
        rejected.push({
          id: event?.id ?? null,
          error: error.message
        });
      }
    }

    return {
      accepted: accepted.length,
      rejected,
      acceptedIds: accepted
    };
  }

  get totalEvents() {
    return this.#events.length;
  }

  get totalUsers() {
    return this.#userEvents.size;
  }

  funnel(steps) {
    if (
      !Array.isArray(steps) ||
      !steps.length ||
      new Set(steps).size !== steps.length ||
      steps.some(step => !Object.values(EVENT_TYPES).includes(step))
    ) {
      throw new ValidationError("Invalid funnel definition.");
    }

    const counts = Array(steps.length).fill(0);

    for (const userEvents of this.#userEvents.values()) {
      let position = 0;

      for (const event of userEvents) {
        if (event.type === steps[position]) {
          counts[position]++;

          if (++position === steps.length) {
            break;
          }
        }
      }
    }

    return {
      steps: steps.map((step, index) => ({
        event: step,
        users: counts[index],
        conversion: index === 0
          ? 1
          : counts[index - 1]
            ? Number((counts[index] / counts[index - 1]).toFixed(4))
            : 0
      })),
      overallConversion: counts[0]
        ? Number((counts.at(-1) / counts[0]).toFixed(4))
        : 0
    };
  }

  activation() {
    const signups = new Set();
    const activated = new Set();

    for (const event of this.#events) {
      if (event.type === EVENT_TYPES.SIGNUP) {
        signups.add(event.userId);
      }
      if (event.type === EVENT_TYPES.ACTIVATION) {
        activated.add(event.userId);
      }
    }

    let converted = 0;
    for (const user of signups) {
      if (activated.has(user)) converted++;
    }

    return {
      signedUp: signups.size,
      activated: converted,
      rate: signups.size
        ? Number((converted / signups.size).toFixed(4))
        : 0
    };
  }

  engagement(start, end) {
    const from = Date.parse(start);
    const to = Date.parse(end);

    if (!Number.isFinite(from) || !Number.isFinite(to) || from > to) {
      throw new ValidationError("Invalid engagement period.");
    }

    const activeUsers = new Map();

    for (const event of this.#events) {
      const timestamp = Date.parse(event.timestamp);

      if (
        timestamp < from ||
        timestamp > to ||
        ![
          EVENT_TYPES.LOGIN,
          EVENT_TYPES.FEATURE,
          EVENT_TYPES.PURCHASE
        ].includes(event.type)
      ) {
        continue;
      }

      if (!activeUsers.has(event.userId)) {
        activeUsers.set(event.userId, {
          interactions: 0,
          days: new Set()
        });
      }

      const activity = activeUsers.get(event.userId);
      activity.interactions++;
      activity.days.add(event.timestamp.slice(0, 10));
    }

    const values = [...activeUsers.values()];
    const interactions = values.reduce(
      (sum, user) => sum + user.interactions, 0
    );

    return {
      activeUsers: values.length,
      interactions,
      averageInteractions: values.length
        ? Number((interactions / values.length).toFixed(2))
        : 0,
      averageActiveDays: values.length
        ? Number((
          values.reduce((sum, user) => sum + user.days.size, 0) /
          values.length
        ).toFixed(2))
        : 0
    };
  }

  featureAdoption() {
    const usage = new Map();

    for (const event of this.#events) {
      if (event.type !== EVENT_TYPES.FEATURE) continue;

      const feature = event.properties.feature;

      if (!usage.has(feature)) usage.set(feature, new Set());
      usage.get(feature).add(event.userId);
    }

    return [...usage.entries()]
      .map(([feature, users]) => ({
        feature,
        uniqueUsers: users.size,
        adoptionRate: this.totalUsers
          ? Number((users.size / this.totalUsers).toFixed(4))
          : 0
      }))
      .sort((a, b) => b.uniqueUsers - a.uniqueUsers);
  }

  retention(periods = 4) {
    if (!Number.isInteger(periods) || periods < 1 || periods > 52) {
      throw new ValidationError("Periods must be between 1 and 52.");
    }

    const cohorts = new Map();
    const activity = new Map();
    const firstSignup = new Map();

    const monday = timestamp => {
      const d = new Date(timestamp);
      const day = (d.getUTCDay() + 6) % 7;
      d.setUTCDate(d.getUTCDate() - day);
      d.setUTCHours(0, 0, 0, 0);
      return d.toISOString().slice(0, 10);
    };

    for (const event of this.#events) {
      if (event.type === EVENT_TYPES.SIGNUP) {
        const existing = firstSignup.get(event.userId);
        if (!existing || event.timestamp < existing) {
          firstSignup.set(event.userId, event.timestamp);
        }
      }

      if (
        [
          EVENT_TYPES.LOGIN,
          EVENT_TYPES.FEATURE,
          EVENT_TYPES.PURCHASE
        ].includes(event.type)
      ) {
        const week = monday(event.timestamp);
        if (!activity.has(week)) activity.set(week, new Set());
        activity.get(week).add(event.userId);
      }
    }

    for (const [userId, timestamp] of firstSignup) {
      const week = monday(timestamp);
      if (!cohorts.has(week)) cohorts.set(week, new Set());
      cohorts.get(week).add(userId);
    }

    return [...cohorts.entries()]
      .sort(([a], [b]) => a.localeCompare(b))
      .map(([cohort, members]) => ({
        cohort,
        size: members.size,
        retention: Array.from({ length: periods }, (_, index) => {
          const week = new Date(cohort);
          week.setUTCDate(week.getUTCDate() + index * 7);
          const users = activity.get(week.toISOString().slice(0, 10)) || new Set();
          let retained = 0;

          for (const user of members) {
            if (users.has(user)) retained++;
          }

          return {
            period: index,
            retained,
            rate: Number((retained / members.size).toFixed(4))
          };
        })
      }));
  }

  churn(asOf) {
    const end = Date.parse(asOf);

    if (!Number.isFinite(end)) {
      throw new ValidationError("Invalid churn assessment date.");
    }

    const lastSeen = new Map();

    for (const event of this.#events) {
      if (
        [
          EVENT_TYPES.LOGIN,
          EVENT_TYPES.FEATURE,
          EVENT_TYPES.PURCHASE
        ].includes(event.type)
      ) {
        lastSeen.set(
          event.userId,
          Math.max(
            lastSeen.get(event.userId) || 0,
            Date.parse(event.timestamp)
          )
        );
      }
    }

    const threshold = this.#inactivityDays * 86400000;
    const churned = [...lastSeen.entries()]
      .filter(([, timestamp]) => end - timestamp > threshold)
      .map(([user]) => user);

    return {
      eligibleUsers: lastSeen.size,
      churnedUsers: churned.length,
      rate: lastSeen.size
        ? Number((churned.length / lastSeen.size).toFixed(4))
        : 0,
      users: churned
    };
  }

  async exportReport(path, report) {
    const temporary = `${path}.tmp`;

    try {
      await fs.writeFile(
        temporary,
        JSON.stringify(report, null, 2),
        { encoding: "utf8", flag: "w" }
      );
      await fs.rename(temporary, path);
    } catch (error) {
      await fs.rm(temporary, { force: true });
      throw new AnalyticsError(`Report export failed: ${error.message}`);
    }
  }
}

function sampleEvents() {
  const rows = [
    ["u001", "signup", 0],
    ["u001", "onboarding_completed", 0],
    ["u001", "activation", 1],
    ["u001", "login", 2],
    ["u001", "feature_used", 3, "dashboard"],
    ["u001", "purchase", 4],
    ["u002", "signup", 0],
    ["u002", "onboarding_completed", 2],
    ["u002", "activation", 3],
    ["u002", "login", 5],
    ["u002", "feature_used", 6, "dashboard"],
    ["u002", "purchase", 7],
    ["u003", "signup", 7],
    ["u003", "login", 8],
    ["u003", "feature_used", 8, "reports"],
    ["u004", "signup", 14],
    ["u004", "activation", 16],
    ["u004", "login", 17],
    ["u004", "feature_used", 18, "dashboard"],
    ["u005", "signup", 21],
    ["u005", "login", 21],
    ["u005", "feature_used", 21, "export"],
    ["u006", "signup", 0],
    ["u006", "activation", 2],
    ["u006", "login", 3],
    ["u006", "purchase", 4]
  ];

  const base = Date.UTC(2026, 9, 5, 9);

  return rows.map(([userId, type, days, feature], index) => ({
    id: `event-${String(index + 1).padStart(4, "0")}`,
    userId,
    type,
    timestamp: new Date(base + days * 86400000).toISOString(),
    properties: feature ? { feature } : {}
  }));
}

async function main() {
  const analytics = new ProductAnalytics({ inactivityDays: 30 });

  analytics.on("event:ingested", event => {
    if (event.type === EVENT_TYPES.ACTIVATION) {
      console.log(`Activation recorded for ${event.userId}`);
    }
  });

  const batch = analytics.ingestBatch(sampleEvents());

  const report = {
    generatedAt: new Date().toISOString(),
    ingestion: batch,
    totalUsers: analytics.totalUsers,
    totalEvents: analytics.totalEvents,
    activation: analytics.activation(),
    funnel: analytics.funnel([
      EVENT_TYPES.SIGNUP,
      EVENT_TYPES.ONBOARDING,
      EVENT_TYPES.ACTIVATION,
      EVENT_TYPES.PURCHASE
    ]),
    engagement: analytics.engagement(
      "2026-10-01T00:00:00Z",
      "2026-11-15T23:59:59Z"
    ),
    retention: analytics.retention(4),
    churn: analytics.churn("2026-11-15T23:59:59Z"),
    featureAdoption: analytics.featureAdoption()
  };

  console.log(JSON.stringify(report, null, 2));

  await analytics.exportReport("product_analytics_report.json", report);

  // Validation of duplicate handling and invalid event rejection.
  console.assert(analytics.ingest(sampleEvents()[0]) === false);

  try {
    analytics.ingest({
      id: "invalid",
      userId: "u999",
      type: "unknown",
      timestamp: new Date().toISOString()
    });
  } catch (error) {
    console.log("Expected validation failure:", error.message);
  }

  console.log("Report saved to product_analytics_report.json");
}

main().catch(error => {
  console.error("Analytics execution failed:", error.message);
  process.exitCode = 1;
});
