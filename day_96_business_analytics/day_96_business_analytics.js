"use strict";

/**
 * Business Analytics Event-Driven KPI Engine.
 *
 * Runtime: Node.js 18+
 * Dependencies: Node.js standard library.
 *
 * This implementation focuses on:
 * - Event-driven business metric updates.
 * - KPI evaluation.
 * - Business targets and benchmarks.
 * - Dimension-based aggregation.
 * - Revenue and profitability drivers.
 * - Asynchronous report generation.
 * - Data validation and operational controls.
 */

const fs = require("node:fs/promises");
const EventEmitter = require("node:events");

// -------------------------------------------------------
// 1. CONFIGURATION
// -------------------------------------------------------

const CONFIG = Object.freeze({
    currency: "INR",
    reportingPeriod: "2026-Q1",
    maximumRecords: 100000,
    varianceThreshold: 0.05
});

const KPI_STATUS = Object.freeze({
    ABOVE: "ABOVE_TARGET",
    ON: "ON_TARGET",
    BELOW: "BELOW_TARGET",
    NO_DATA: "NO_DATA"
});

const KPI_DEFINITIONS = Object.freeze({
    revenue: {
        target: 1000000,
        direction: "higher",
        tolerance: 0,
        category: "financial"
    },
    profitMargin: {
        target: 25,
        direction: "higher",
        tolerance: 2,
        category: "financial"
    },
    conversionRate: {
        target: 5,
        direction: "higher",
        tolerance: 0.5,
        category: "marketing"
    },
    averageOrderValue: {
        target: 3000,
        direction: "higher",
        tolerance: 100,
        category: "customer"
    },
    customerRetention: {
        target: 40,
        direction: "higher",
        tolerance: 2,
        category: "customer"
    },
    returnRate: {
        target: 5,
        direction: "lower",
        tolerance: 0.5,
        category: "operational"
    }
});

// -------------------------------------------------------
// 2. VALIDATION
// -------------------------------------------------------

class ValidationError extends Error {
    constructor(message) {
        super(message);
        this.name = "ValidationError";
    }
}

function requireNonNegative(value, field) {
    if (
        typeof value !== "number" ||
        !Number.isFinite(value) ||
        value < 0
    ) {
        throw new ValidationError(
            `${field} must be a finite nonnegative number.`
        );
    }
}

function validateRecord(record) {
    const requiredStrings = [
        "region",
        "product",
        "channel",
        "period"
    ];

    for (const field of requiredStrings) {
        if (
            typeof record[field] !== "string" ||
            record[field].trim() === ""
        ) {
            throw new ValidationError(
                `Invalid dimension: ${field}`
            );
        }
    }

    const numericFields = [
        "revenue",
        "cost",
        "orders",
        "visitors",
        "customers",
        "returningCustomers",
        "marketingSpend",
        "unitsSold",
        "unitsReturned"
    ];

    for (const field of numericFields) {
        requireNonNegative(record[field], field);
    }

    for (const field of [
        "orders",
        "visitors",
        "customers",
        "returningCustomers",
        "unitsSold",
        "unitsReturned"
    ]) {
        if (!Number.isSafeInteger(record[field])) {
            throw new ValidationError(
                `${field} must be a safe integer.`
            );
        }
    }

    if (record.orders > record.visitors) {
        throw new ValidationError(
            "Orders cannot exceed visitors."
        );
    }

    if (record.returningCustomers > record.customers) {
        throw new ValidationError(
            "Returning customers exceed customers."
        );
    }

    if (record.unitsReturned > record.unitsSold) {
        throw new ValidationError(
            "Returned units exceed sold units."
        );
    }

    if (record.revenue > 0 && record.orders === 0) {
        throw new ValidationError(
            "Revenue requires at least one order."
        );
    }

    return Object.freeze({ ...record });
}

// -------------------------------------------------------
// 3. BUSINESS DATA
// -------------------------------------------------------

function createRecords() {
    const source = [
        {
            id: 1,
            region: "North",
            product: "Laptop",
            channel: "Online",
            period: "2026-Q1",
            revenue: 250000,
            cost: 175000,
            orders: 50,
            visitors: 1000,
            customers: 45,
            returningCustomers: 20,
            marketingSpend: 25000,
            unitsSold: 50,
            unitsReturned: 2
        },
        {
            id: 2,
            region: "South",
            product: "Laptop",
            channel: "Retail",
            period: "2026-Q1",
            revenue: 180000,
            cost: 135000,
            orders: 36,
            visitors: 900,
            customers: 32,
            returningCustomers: 15,
            marketingSpend: 18000,
            unitsSold: 36,
            unitsReturned: 3
        },
        {
            id: 3,
            region: "East",
            product: "Mobile",
            channel: "Online",
            period: "2026-Q1",
            revenue: 300000,
            cost: 210000,
            orders: 100,
            visitors: 2000,
            customers: 90,
            returningCustomers: 40,
            marketingSpend: 30000,
            unitsSold: 100,
            unitsReturned: 5
        },
        {
            id: 4,
            region: "West",
            product: "Mobile",
            channel: "Retail",
            period: "2026-Q1",
            revenue: 160000,
            cost: 128000,
            orders: 80,
            visitors: 1000,
            customers: 70,
            returningCustomers: 30,
            marketingSpend: 20000,
            unitsSold: 80,
            unitsReturned: 4
        },
        {
            id: 5,
            region: "North",
            product: "Tablet",
            channel: "Online",
            period: "2026-Q2",
            revenue: 220000,
            cost: 154000,
            orders: 55,
            visitors: 1100,
            customers: 50,
            returningCustomers: 25,
            marketingSpend: 22000,
            unitsSold: 55,
            unitsReturned: 2
        },
        {
            id: 6,
            region: "South",
            product: "Tablet",
            channel: "Retail",
            period: "2026-Q2",
            revenue: 140000,
            cost: 112000,
            orders: 35,
            visitors: 700,
            customers: 33,
            returningCustomers: 12,
            marketingSpend: 16000,
            unitsSold: 35,
            unitsReturned: 3
        }
    ];

    return source.map(validateRecord);
}

// -------------------------------------------------------
// 4. METRIC AGGREGATION
// -------------------------------------------------------

class MetricEngine {

    static sum(records, field) {
        return records.reduce(
            (total, record) => total + record[field],
            0
        );
    }

    static ratio(numerator, denominator) {
        return denominator === 0
            ? null
            : numerator / denominator * 100;
    }

    static calculate(records) {
        if (records.length === 0) {
            throw new ValidationError(
                "Cannot calculate metrics from an empty dataset."
            );
        }

        const revenue = this.sum(records, "revenue");
        const cost = this.sum(records, "cost");
        const orders = this.sum(records, "orders");
        const visitors = this.sum(records, "visitors");
        const customers = this.sum(records, "customers");
        const returning = this.sum(records, "returningCustomers");
        const sold = this.sum(records, "unitsSold");
        const returned = this.sum(records, "unitsReturned");
        const marketingSpend = this.sum(
            records,
            "marketingSpend"
        );

        const grossProfit = revenue - cost;

        return Object.freeze({
            revenue,
            cost,
            grossProfit,

            profitMargin: this.ratio(
                grossProfit,
                revenue
            ),

            conversionRate: this.ratio(
                orders,
                visitors
            ),

            averageOrderValue: orders === 0
                ? null
                : revenue / orders,

            customerRetention: this.ratio(
                returning,
                customers
            ),

            returnRate: this.ratio(
                returned,
                sold
            ),

            marketingROI: marketingSpend === 0
                ? null
                : (
                    (grossProfit - marketingSpend)
                    / marketingSpend
                ) * 100
        });
    }
}

// -------------------------------------------------------
// 5. KPI POLICY EVALUATION
// -------------------------------------------------------

class KPIEvaluator {

    evaluate(metrics) {
        const results = [];

        for (const [name, policy] of Object.entries(
            KPI_DEFINITIONS
        )) {
            const actual = metrics[name];

            if (actual === null || actual === undefined) {
                results.push({
                    name,
                    actual: null,
                    target: policy.target,
                    variance: null,
                    status: KPI_STATUS.NO_DATA
                });

                continue;
            }

            let status;
            let variance;

            if (policy.direction === "higher") {
                variance = actual - policy.target;

                if (
                    actual > policy.target + policy.tolerance
                ) {
                    status = KPI_STATUS.ABOVE;
                } else if (
                    actual >= policy.target - policy.tolerance
                ) {
                    status = KPI_STATUS.ON;
                } else {
                    status = KPI_STATUS.BELOW;
                }
            } else {
                variance = policy.target - actual;

                if (
                    actual < policy.target - policy.tolerance
                ) {
                    status = KPI_STATUS.ABOVE;
                } else if (
                    actual <= policy.target + policy.tolerance
                ) {
                    status = KPI_STATUS.ON;
                } else {
                    status = KPI_STATUS.BELOW;
                }
            }

            results.push({
                name,
                category: policy.category,
                actual: Number(actual.toFixed(2)),
                target: policy.target,
                variance: Number(variance.toFixed(2)),
                status
            });
        }

        return results;
    }
}

// -------------------------------------------------------
// 6. DIMENSIONAL ANALYSIS
// -------------------------------------------------------

class DimensionEngine {

    static aggregate(records, dimension) {
        const allowed = new Set([
            "region",
            "product",
            "channel",
            "period"
        ]);

        if (!allowed.has(dimension)) {
            throw new ValidationError(
                "Unsupported dimension."
            );
        }

        const groups = new Map();

        for (const record of records) {
            const key = record[dimension];

            if (!groups.has(key)) {
                groups.set(key, []);
            }

            groups.get(key).push(record);
        }

        return Array.from(
            groups.entries(),
            ([key, group]) => {
                const metrics = MetricEngine.calculate(group);

                return {
                    dimension: dimension,
                    value: key,
                    revenue: metrics.revenue,
                    profit: metrics.grossProfit,
                    profitMargin: metrics.profitMargin
                };
            }
        ).sort((a, b) => b.revenue - a.revenue);
    }
}

// -------------------------------------------------------
// 7. BUSINESS DRIVER DETECTION
// -------------------------------------------------------

class DriverEngine {

    static analyze(metrics) {
        const drivers = [];

        if (
            metrics.profitMargin !== null &&
            metrics.profitMargin < 25
        ) {
            drivers.push({
                driver: "Cost structure",
                observation: "Gross profit margin is below 25%.",
                suggestedInvestigation:
                    "Examine purchasing, logistics and operating costs."
            });
        }

        if (
            metrics.conversionRate !== null &&
            metrics.conversionRate < 5
        ) {
            drivers.push({
                driver: "Customer conversion",
                observation: "Conversion is below the target.",
                suggestedInvestigation:
                    "Analyze traffic sources and checkout abandonment."
            });
        }

        if (
            metrics.returnRate !== null &&
            metrics.returnRate > 5
        ) {
            drivers.push({
                driver: "Product returns",
                observation: "Returns exceed the configured threshold.",
                suggestedInvestigation:
                    "Analyze product quality and return reasons."
            });
        }

        if (
            metrics.marketingROI !== null &&
            metrics.marketingROI < 100
        ) {
            drivers.push({
                driver: "Marketing efficiency",
                observation: "Marketing ROI is below 100%.",
                suggestedInvestigation:
                    "Compare acquisition cost and contribution by channel."
            });
        }

        return drivers;
    }
}

// -------------------------------------------------------
// 8. EVENT-DRIVEN ANALYTICS
// -------------------------------------------------------

class BusinessAnalyticsSystem extends EventEmitter {

    constructor(records) {
        super();

        if (!Array.isArray(records)) {
            throw new ValidationError(
                "Records must be an array."
            );
        }

        if (records.length > CONFIG.maximumRecords) {
            throw new ValidationError(
                "Dataset exceeds configured capacity."
            );
        }

        this.records = new Map();

        for (const record of records) {
            const validated = validateRecord(record);

            if (
                !Number.isSafeInteger(validated.id) ||
                validated.id <= 0
            ) {
                throw new ValidationError(
                    "Record ID must be a positive integer."
                );
            }

            if (this.records.has(validated.id)) {
                throw new ValidationError(
                    "Duplicate business record ID."
                );
            }

            this.records.set(validated.id, validated);
        }

        this.evaluator = new KPIEvaluator();
        this.revision = 0;
    }

    getRecords() {
        return Array.from(this.records.values());
    }

    addRecord(record) {
        const validated = validateRecord(record);

        if (this.records.has(validated.id)) {
            throw new ValidationError(
                "Record already exists."
            );
        }

        if (this.records.size >= CONFIG.maximumRecords) {
            throw new ValidationError(
                "Maximum dataset capacity reached."
            );
        }

        this.records.set(validated.id, validated);
        this.revision++;

        this.emit("recordAdded", {
            id: validated.id,
            revision: this.revision
        });
    }

    removeRecord(id) {
        if (!this.records.has(id)) {
            throw new ValidationError(
                "Cannot remove a missing record."
            );
        }

        this.records.delete(id);
        this.revision++;

        this.emit("recordRemoved", {
            id,
            revision: this.revision
        });
    }

    generateReport() {
        const records = this.getRecords();
        const metrics = MetricEngine.calculate(records);

        const report = {
            revision: this.revision,
            reportingPeriod: CONFIG.reportingPeriod,
            currency: CONFIG.currency,
            metrics,
            kpis: this.evaluator.evaluate(metrics),
            regionalAnalysis:
                DimensionEngine.aggregate(records, "region"),
            productAnalysis:
                DimensionEngine.aggregate(records, "product"),
            channelAnalysis:
                DimensionEngine.aggregate(records, "channel"),
            drivers: DriverEngine.analyze(metrics)
        };

        this.emit("reportGenerated", {
            revision: this.revision,
            metricCount: Object.keys(metrics).length
        });

        return report;
    }

    async exportReport(filePath) {
        // A revision check prevents exporting a report that became stale
        // while asynchronous file operations were in progress.
        const startingRevision = this.revision;
        const report = this.generateReport();

        await fs.writeFile(
            filePath,
            JSON.stringify(report, null, 2),
            {
                encoding: "utf8",
                flag: "w"
            }
        );

        if (startingRevision !== this.revision) {
            throw new Error(
                "Dataset changed during report export."
            );
        }

        return filePath;
    }
}

// -------------------------------------------------------
// 9. PERIOD COMPARISON
// -------------------------------------------------------

function comparePeriods(records, firstPeriod, secondPeriod) {
    const first = records.filter(
        record => record.period === firstPeriod
    );

    const second = records.filter(
        record => record.period === secondPeriod
    );

    if (!first.length || !second.length) {
        throw new ValidationError(
            "Both comparison periods require observations."
        );
    }

    const firstRevenue = MetricEngine.sum(first, "revenue");
    const secondRevenue = MetricEngine.sum(second, "revenue");

    return {
        firstPeriod,
        secondPeriod,
        firstRevenue,
        secondRevenue,
        absoluteChange: secondRevenue - firstRevenue,
        growthRate: firstRevenue === 0
            ? null
            : (
                (secondRevenue - firstRevenue)
                / firstRevenue
            ) * 100
    };
}

// -------------------------------------------------------
// 10. APPLICATION EXECUTION
// -------------------------------------------------------

async function main() {
    const records = createRecords();

    const system = new BusinessAnalyticsSystem(records);

    // Event listeners separate business events from calculations.
    system.on("recordAdded", event => {
        console.log("Business record added:", event);
    });

    system.on("recordRemoved", event => {
        console.log("Business record removed:", event);
    });

    system.on("reportGenerated", event => {
        console.log("Report event:", event);
    });

    const report = system.generateReport();

    console.log("\nBUSINESS METRICS");
    console.table(report.metrics);

    console.log("\nKPI EVALUATION");
    console.table(report.kpis);

    console.log("\nREGIONAL ANALYSIS");
    console.table(report.regionalAnalysis);

    console.log("\nPRODUCT ANALYSIS");
    console.table(report.productAnalysis);

    console.log("\nCHANNEL ANALYSIS");
    console.table(report.channelAnalysis);

    console.log("\nBUSINESS DRIVERS");
    console.table(report.drivers);

    console.log("\nPERIOD COMPARISON");
    console.log(
        comparePeriods(
            records,
            "2026-Q1",
            "2026-Q2"
        )
    );

    // Verify key calculations.
    if (report.metrics.revenue !== 1250000) {
        throw new Error("Revenue validation failed.");
    }

    if (report.metrics.grossProfit !== 366000) {
        throw new Error("Profit validation failed.");
    }

    await system.exportReport(
        "business_analytics_report.json"
    );

    console.log("\nReport exported successfully.");
}

main().catch(error => {
    console.error(
        "Business analytics execution failed:",
        error.message
    );

    process.exitCode = 1;
});
