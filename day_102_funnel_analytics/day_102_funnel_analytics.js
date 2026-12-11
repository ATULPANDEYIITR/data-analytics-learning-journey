"use strict";

/**
 * Funnel Analytics Engine
 * Node.js 18+
 *
 * Features:
 * - Event-driven ingestion
 * - Sequential funnel evaluation
 * - Conversion and drop-off calculations
 * - Cohort and channel analysis
 * - Bottleneck detection
 * - Async JSON reporting
 * - Input validation and idempotent ingestion
 */

const fs = require("node:fs/promises");
const path = require("node:path");
const { EventEmitter } = require("node:events");
const crypto = require("node:crypto");

class FunnelError extends Error {
    constructor(message) {
        super(message);
        this.name = "FunnelError";
    }
}

class ValidationError extends FunnelError {
    constructor(message) {
        super(message);
        this.name = "ValidationError";
    }
}

const STAGES = Object.freeze([
    "visit",
    "signup",
    "activation",
    "add_to_cart",
    "checkout",
    "purchase"
]);

const DAY_MS = 24 * 60 * 60 * 1000;

function validateEvent(event) {
    if (!event || typeof event !== "object") {
        throw new ValidationError("Event must be an object.");
    }

    const required = [
        "eventId",
        "userId",
        "type",
        "timestamp",
        "source",
        "campaign"
    ];

    for (const field of required) {
        if (
            typeof event[field] !== "string" ||
            event[field].trim() === ""
        ) {
            throw new ValidationError(
                `Invalid or missing field: ${field}`
            );
        }
    }

    if (!STAGES.includes(event.type)) {
        throw new ValidationError("Unknown funnel stage.");
    }

    const timestamp = Date.parse(event.timestamp);

    if (!Number.isFinite(timestamp)) {
        throw new ValidationError("Invalid event timestamp.");
    }

    return Object.freeze({
        eventId: event.eventId,
        userId: event.userId,
        type: event.type,
        timestamp,
        source: event.source,
        campaign: event.campaign
    });
}

class FunnelEngine extends EventEmitter {
    #events = new Map();
    #maxConversionDays;
    #stages;

    constructor({
        stages = STAGES,
        maxConversionDays = 30
    } = {}) {
        super();

        if (!Array.isArray(stages) || stages.length < 2) {
            throw new ValidationError(
                "At least two stages are required."
            );
        }

        if (
            new Set(stages).size !== stages.length ||
            stages.some(stage => typeof stage !== "string" || !stage)
        ) {
            throw new ValidationError(
                "Stages must be unique non-empty strings."
            );
        }

        if (
            !Number.isInteger(maxConversionDays) ||
            maxConversionDays <= 0
        ) {
            throw new ValidationError(
                "Conversion window must be a positive integer."
            );
        }

        this.#stages = Object.freeze([...stages]);
        this.#maxConversionDays = maxConversionDays;
    }

    get eventCount() {
        return this.#events.size;
    }

    ingest(rawEvent) {
        const event = validateEvent(rawEvent);

        const existing = this.#events.get(event.eventId);

        if (existing) {
            if (
                JSON.stringify(existing) !== JSON.stringify(event)
            ) {
                throw new ValidationError(
                    "Event ID collision with different event data."
                );
            }

            return false;
        }

        this.#events.set(event.eventId, event);
        this.emit("event:ingested", event);

        return true;
    }

    async ingestBatch(events, concurrency = 100) {
        if (!Array.isArray(events)) {
            throw new ValidationError(
                "Batch input must be an array."
            );
        }

        if (!Number.isInteger(concurrency) || concurrency < 1) {
            throw new ValidationError("Invalid batch concurrency.");
        }

        const results = [];

        // Chunking limits temporary memory use for large input batches.
        for (let i = 0; i < events.length; i += concurrency) {
            const chunk = events.slice(i, i + concurrency);

            for (const event of chunk) {
                results.push(this.ingest(event));
            }

            await Promise.resolve();
        }

        return {
            received: events.length,
            inserted: results.filter(Boolean).length,
            duplicates: results.filter(value => !value).length
        };
    }

    #groupEvents() {
        const groups = new Map();

        for (const event of this.#events.values()) {
            if (!groups.has(event.userId)) {
                groups.set(event.userId, []);
            }

            groups.get(event.userId).push(event);
        }

        for (const events of groups.values()) {
            events.sort(
                (a, b) =>
                    a.timestamp - b.timestamp ||
                    a.eventId.localeCompare(b.eventId)
            );
        }

        return groups;
    }

    #qualify(events) {
        const timestamps = [];
        let cursor = 0;
        const firstTimestamp = events[0]?.timestamp;

        for (const stage of this.#stages) {
            let matched = false;

            while (cursor < events.length) {
                const event = events[cursor++];

                if (event.type !== stage) {
                    continue;
                }

                if (
                    timestamps.length > 0 &&
                    event.timestamp <= timestamps[timestamps.length - 1]
                ) {
                    continue;
                }

                if (
                    event.timestamp - firstTimestamp >
                    this.#maxConversionDays * DAY_MS
                ) {
                    return timestamps;
                }

                timestamps.push(event.timestamp);
                matched = true;
                break;
            }

            if (!matched) {
                break;
            }
        }

        return timestamps;
    }

    analyze() {
        const groups = this.#groupEvents();
        const totalUsers = groups.size;
        const counts = new Array(this.#stages.length).fill(0);
        const completedTimes = [];

        for (const events of groups.values()) {
            const timestamps = this.#qualify(events);

            for (let i = 0; i < timestamps.length; i++) {
                counts[i]++;
            }

            if (timestamps.length === this.#stages.length) {
                completedTimes.push(
                    timestamps[timestamps.length - 1] -
                    timestamps[0]
                );
            }
        }

        const metrics = this.#stages.map((stage, index) => {
            const previous = index === 0
                ? totalUsers
                : counts[index - 1];

            const users = counts[index];
            const dropped = Math.max(0, previous - users);

            return {
                stage,
                users,
                previousStageUsers: previous,
                conversionRate: previous
                    ? Number((users / previous * 100).toFixed(2))
                    : 0,
                dropOffRate: previous
                    ? Number((dropped / previous * 100).toFixed(2))
                    : 0,
                droppedUsers: dropped
            };
        });

        const finalUsers = counts[counts.length - 1];

        const sortedTimes = [...completedTimes].sort((a, b) => a - b);

        const median = sortedTimes.length
            ? (
                sortedTimes.length % 2
                    ? sortedTimes[Math.floor(sortedTimes.length / 2)]
                    : (
                        sortedTimes[sortedTimes.length / 2 - 1] +
                        sortedTimes[sortedTimes.length / 2]
                    ) / 2
            )
            : null;

        const bottleneck = metrics.length
            ? metrics.reduce((worst, current) =>
                current.dropOffRate > worst.dropOffRate
                    ? current
                    : worst
            ).stage
            : null;

        return Object.freeze({
            totalUsers,
            stages: metrics,
            overallConversionRate: totalUsers
                ? Number((finalUsers / totalUsers * 100).toFixed(2))
                : 0,
            overallDropOffRate: totalUsers
                ? Number(
                    (100 - finalUsers / totalUsers * 100).toFixed(2)
                )
                : 0,
            bottleneck,
            completedConversions: completedTimes.length,
            averageConversionTimeMs: completedTimes.length
                ? completedTimes.reduce((a, b) => a + b, 0) /
                    completedTimes.length
                : null,
            medianConversionTimeMs: median
        });
    }

    analyzeBySource() {
        return this.#analyzeDimension("source");
    }

    analyzeByCampaign() {
        return this.#analyzeDimension("campaign");
    }

    #analyzeDimension(dimension) {
        const userEvents = this.#groupEvents();
        const partitions = new Map();

        for (const [userId, events] of userEvents) {
            const value = events[0][dimension];

            if (!partitions.has(value)) {
                partitions.set(value, new Set());
            }

            partitions.get(value).add(userId);
        }

        const output = {};

        for (const [value, users] of partitions) {
            const subset = new FunnelEngine({
                stages: this.#stages,
                maxConversionDays: this.#maxConversionDays
            });

            for (const event of this.#events.values()) {
                if (users.has(event.userId)) {
                    subset.ingest({
                        ...event,
                        timestamp: new Date(event.timestamp).toISOString()
                    });
                }
            }

            const report = subset.analyze();

            output[value] = {
                users: report.totalUsers,
                conversionRate: report.overallConversionRate,
                bottleneck: report.bottleneck
            };
        }

        return output;
    }

    async exportReport(filename = "funnel_report.json") {
        const report = this.analyze();
        const target = path.resolve(filename);
        const temporary = `${target}.${crypto.randomUUID()}.tmp`;

        try {
            await fs.mkdir(path.dirname(target), {
                recursive: true
            });

            await fs.writeFile(
                temporary,
                JSON.stringify(report, null, 2),
                { encoding: "utf8", flag: "wx", mode: 0o600 }
            );

            await fs.rename(temporary, target);
        } catch (error) {
            await fs.rm(temporary, { force: true }).catch(() => {});
            throw new FunnelError(
                `Report export failed: ${error.message}`
            );
        }

        return target;
    }
}

function createDemoEvents() {
    const scenarios = {
        U001: [0, 1, 2, 3, 4, 5],
        U002: [0, 1, 2, 3, 4, 5],
        U003: [0, 1, 2, 4],
        U004: [0, 1, 2],
        U005: [0, 1],
        U006: [0, 1, 2, 3, 4],
        U007: [0, 1, 2, 3, 4, 5],
        U008: [0],
        U009: [0, 1, 2, 3],
        U010: [0, 1, 2, 3, 4, 5]
    };

    const base = Date.UTC(2026, 11, 1, 9, 0, 0);
    const events = [];

    for (const [index, [userId, completed]] of
        Object.entries(scenarios).entries()) {

        completed.forEach(position => {
            events.push({
                eventId: `E-${userId}-${position}`,
                userId,
                type: STAGES[position],
                timestamp: new Date(
                    base + index * DAY_MS + position * 15 * 60 * 1000
                ).toISOString(),
                source: index % 2 === 0 ? "organic" : "advertising",
                campaign: index % 3 === 0
                    ? "winter_campaign"
                    : "general"
            });
        });
    }

    return events;
}

async function runTests() {
    const engine = new FunnelEngine();

    const result = await engine.ingestBatch(createDemoEvents());

    if (result.inserted !== 35) {
        throw new Error("Unexpected demo event count.");
    }

    const report = engine.analyze();

    if (report.totalUsers !== 10) {
        throw new Error("Unique-user calculation failed.");
    }

    if (report.overallConversionRate !== 40) {
        throw new Error("Conversion calculation failed.");
    }

    if (report.stages[1].users !== 9) {
        throw new Error("Signup count failed.");
    }

    if (engine.ingest(createDemoEvents()[0]) !== false) {
        throw new Error("Duplicate event was not ignored.");
    }

    const empty = new FunnelEngine().analyze();

    if (empty.totalUsers !== 0 || empty.overallConversionRate !== 0) {
        throw new Error("Empty funnel handling failed.");
    }

    try {
        engine.ingest({
            eventId: "INVALID",
            userId: "U001",
            type: "unknown",
            timestamp: new Date().toISOString(),
            source: "organic",
            campaign: "general"
        });
        throw new Error("Invalid stage was accepted.");
    } catch (error) {
        if (!(error instanceof ValidationError)) {
            throw error;
        }
    }

    console.log("All JavaScript assertions passed.");
}

async function main() {
    await runTests();

    const engine = new FunnelEngine({
        maxConversionDays: 30
    });

    engine.on("event:ingested", event => {
        if (event.type === "purchase") {
            console.log(`Purchase recorded for ${event.userId}`);
        }
    });

    await engine.ingestBatch(createDemoEvents());

    console.log("\nFUNNEL REPORT");
    console.log(JSON.stringify(engine.analyze(), null, 2));

    console.log("\nSOURCE PERFORMANCE");
    console.log(JSON.stringify(engine.analyzeBySource(), null, 2));

    console.log("\nCAMPAIGN PERFORMANCE");
    console.log(JSON.stringify(engine.analyzeByCampaign(), null, 2));

    const filename = await engine.exportReport();

    console.log(`\nReport exported to ${filename}`);
}

if (require.main === module) {
    main().catch(error => {
        console.error("Execution failed:", error.message);
        process.exitCode = 1;
    });
}

module.exports = {
    FunnelEngine,
    FunnelError,
    ValidationError,
    validateEvent,
    createDemoEvents
};
