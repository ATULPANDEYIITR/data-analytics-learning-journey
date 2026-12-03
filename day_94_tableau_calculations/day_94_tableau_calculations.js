"use strict";

/*
 * Tableau Calculations: Event-driven Analytical Engine
 *
 * Demonstrates:
 * - Aggregations and table calculations
 * - FIXED, INCLUDE, and EXCLUDE LOD behavior
 * - Dynamic parameters
 * - Static and dynamic sets
 * - Set combinations
 * - Partitioned calculations
 * - Parameter-change events
 * - Asynchronous report execution
 *
 * Runtime: Node.js 18+
 */

const { EventEmitter } = require("node:events");
const { performance } = require("node:perf_hooks");

// ============================================================
// DOMAIN DATA
// ============================================================

const SALES = Object.freeze([
    { id: "O001", date: "2026-01-05", region: "East", category: "Technology", customer: "C01", segment: "Consumer", sales: 1200, profit: 240 },
    { id: "O002", date: "2026-01-08", region: "East", category: "Furniture", customer: "C02", segment: "Corporate", sales: 800, profit: 120 },
    { id: "O003", date: "2026-01-12", region: "West", category: "Technology", customer: "C01", segment: "Consumer", sales: 2500, profit: 500 },
    { id: "O004", date: "2026-01-15", region: "West", category: "Office Supplies", customer: "C03", segment: "Home Office", sales: 300, profit: 60 },
    { id: "O005", date: "2026-02-03", region: "North", category: "Technology", customer: "C04", segment: "Corporate", sales: 1800, profit: 360 },
    { id: "O006", date: "2026-02-10", region: "North", category: "Furniture", customer: "C02", segment: "Consumer", sales: 1400, profit: 140 },
    { id: "O007", date: "2026-02-14", region: "South", category: "Technology", customer: "C05", segment: "Consumer", sales: 3200, profit: 640 },
    { id: "O008", date: "2026-02-18", region: "South", category: "Office Supplies", customer: "C06", segment: "Corporate", sales: 450, profit: 90 },
    { id: "O009", date: "2026-03-02", region: "East", category: "Technology", customer: "C03", segment: "Consumer", sales: 1600, profit: 320 },
    { id: "O010", date: "2026-03-08", region: "West", category: "Furniture", customer: "C07", segment: "Home Office", sales: 900, profit: 135 },
    { id: "O011", date: "2026-03-11", region: "North", category: "Office Supplies", customer: "C01", segment: "Consumer", sales: 250, profit: 50 },
    { id: "O012", date: "2026-03-20", region: "South", category: "Technology", customer: "C08", segment: "Corporate", sales: 4000, profit: 800 }
]);

const VALID_REGIONS = new Set([
    "East", "West", "North", "South"
]);

// ============================================================
// VALIDATION
// ============================================================

class ValidationError extends Error {
    constructor(message) {
        super(message);
        this.name = "ValidationError";
    }
}

function validateDataset(records) {
    if (!Array.isArray(records) || records.length === 0) {
        throw new ValidationError("Dataset must not be empty.");
    }

    const identifiers = new Set();

    for (const record of records) {
        if (identifiers.has(record.id)) {
            throw new ValidationError(
                `Duplicate order identifier: ${record.id}`
            );
        }

        identifiers.add(record.id);

        if (!Number.isFinite(record.sales) || record.sales < 0) {
            throw new ValidationError("Invalid sales amount.");
        }

        if (!Number.isFinite(record.profit)) {
            throw new ValidationError("Invalid profit amount.");
        }
    }
}

// ============================================================
// AGGREGATION UTILITIES
// ============================================================

class Aggregator {
    static sum(records, keySelector, measureSelector) {
        const result = new Map();

        for (const record of records) {
            const key = keySelector(record);
            const value = measureSelector(record);

            result.set(key, (result.get(key) ?? 0) + value);
        }

        return result;
    }

    static average(records, keySelector, measureSelector) {
        const totals = new Map();
        const counts = new Map();

        for (const record of records) {
            const key = keySelector(record);

            totals.set(
                key,
                (totals.get(key) ?? 0) + measureSelector(record)
            );

            counts.set(key, (counts.get(key) ?? 0) + 1);
        }

        return new Map(
            [...totals].map(([key, total]) => [
                key,
                total / counts.get(key)
            ])
        );
    }
}

// ============================================================
// TABLE CALCULATIONS
// ============================================================

class TableCalculations {
    static runningSum(values) {
        let running = 0;

        return values.map(value => {
            running += value;
            return running;
        });
    }

    static percentOfTotal(values) {
        const total = values.reduce((sum, value) => sum + value, 0);

        if (total === 0) {
            return values.map(() => 0);
        }

        return values.map(value => value / total * 100);
    }

    static rank(values, descending = true) {
        const sorted = [...values].sort((a, b) =>
            descending ? b.value - a.value : a.value - b.value
        );

        const ranks = new Map();
        let previousValue;
        let currentRank = 0;

        sorted.forEach((item, index) => {
            if (item.value !== previousValue) {
                currentRank = index + 1;
                previousValue = item.value;
            }

            ranks.set(item.key, currentRank);
        });

        return ranks;
    }

    static movingAverage(values, windowSize) {
        if (!Number.isInteger(windowSize) || windowSize <= 0) {
            throw new ValidationError("Invalid moving-average window.");
        }

        const result = [];

        for (let i = 0; i < values.length; i++) {
            const start = Math.max(0, i - windowSize + 1);
            const window = values.slice(start, i + 1);

            result.push(
                window.reduce((sum, value) => sum + value, 0)
                / window.length
            );
        }

        return result;
    }

    static lookup(values, offset) {
        return values.map((_, index) => {
            const target = index + offset;

            return target >= 0 && target < values.length
                ? values[target]
                : null;
        });
    }

    static windowSum(values, startOffset, endOffset) {
        return values.map((_, index) => {
            const start = Math.max(0, index + startOffset);
            const end = Math.min(
                values.length - 1,
                index + endOffset
            );

            if (start > end) return 0;

            return values
                .slice(start, end + 1)
                .reduce((sum, value) => sum + value, 0);
        });
    }

    static percentDifference(values) {
        return values.map((value, index) => {
            if (index === 0 || values[index - 1] === 0) {
                return null;
            }

            return (
                (value - values[index - 1])
                / Math.abs(values[index - 1])
            ) * 100;
        });
    }
}

// ============================================================
// LEVEL OF DETAIL ENGINE
// ============================================================

class LODEngine {
    constructor(records) {
        this.records = records;
    }

    group(dimensions, measure = "sales") {
        if (!dimensions.length) {
            throw new ValidationError(
                "At least one LOD dimension is required."
            );
        }

        const result = new Map();

        for (const record of this.records) {
            const key = dimensions
                .map(dimension => record[dimension])
                .join("|");

            result.set(
                key,
                (result.get(key) ?? 0) + record[measure]
            );
        }

        return result;
    }

    fixed(dimensions, measure = "sales") {
        /*
         * FIXED calculates at explicitly declared dimensions.
         * View dimensions do not change this grouping.
         */
        return this.group(dimensions, measure);
    }

    include(viewDimensions, extraDimensions, measure = "sales") {
        /*
         * INCLUDE adds dimensions to the view grain.
         */
        return this.group(
            [...new Set([...viewDimensions, ...extraDimensions])],
            measure
        );
    }

    exclude(viewDimensions, excludedDimensions, measure = "sales") {
        /*
         * EXCLUDE removes dimensions from the view grain.
         */
        const remaining = viewDimensions.filter(
            dimension => !excludedDimensions.includes(dimension)
        );

        if (!remaining.length) {
            const total = this.records.reduce(
                (sum, record) => sum + record[measure],
                0
            );

            return new Map([["ALL", total]]);
        }

        return this.group(remaining, measure);
    }
}

// ============================================================
// PARAMETER MANAGEMENT
// ============================================================

class ParameterStore extends EventEmitter {
    #definitions;
    #values;

    constructor() {
        super();

        this.#definitions = new Map([
            ["minimumSales", value =>
                Number.isFinite(value) && value >= 0],
            ["topN", value =>
                Number.isInteger(value) && value >= 1 && value <= 100],
            ["region", value =>
                value === "All" || VALID_REGIONS.has(value)],
            ["profitTarget", value =>
                Number.isFinite(value) && value >= 0]
        ]);

        this.#values = new Map([
            ["minimumSales", 500],
            ["topN", 3],
            ["region", "All"],
            ["profitTarget", 200]
        ]);
    }

    get(name) {
        if (!this.#definitions.has(name)) {
            throw new ValidationError(`Unknown parameter: ${name}`);
        }

        return this.#values.get(name);
    }

    set(name, value) {
        const validator = this.#definitions.get(name);

        if (!validator || !validator(value)) {
            throw new ValidationError(
                `Invalid parameter value: ${name}`
            );
        }

        const previous = this.#values.get(name);

        if (Object.is(previous, value)) return;

        this.#values.set(name, value);

        this.emit("changed", {
            name,
            previous,
            current: value
        });
    }

    snapshot() {
        return Object.fromEntries(this.#values);
    }
}

// ============================================================
// SET OPERATIONS
// ============================================================

class AnalyticalSet {
    constructor(name, members) {
        this.name = name;
        this.members = new Set(members);
    }

    contains(value) {
        return this.members.has(value);
    }

    union(other) {
        return new AnalyticalSet(
            `${this.name}_UNION_${other.name}`,
            [...this.members, ...other.members]
        );
    }

    intersection(other) {
        return new AnalyticalSet(
            `${this.name}_INTERSECTION_${other.name}`,
            [...this.members].filter(value =>
                other.members.has(value)
            )
        );
    }

    difference(other) {
        return new AnalyticalSet(
            `${this.name}_DIFFERENCE_${other.name}`,
            [...this.members].filter(value =>
                !other.members.has(value)
            )
        );
    }

    evaluateDynamic(records, predicate) {
        return new AnalyticalSet(
            `${this.name}_DYNAMIC`,
            records
                .filter(predicate)
                .map(record => record.customer)
        );
    }
}

// ============================================================
// ANALYTICAL APPLICATION
// ============================================================

class TableauAnalyticsApplication extends EventEmitter {
    constructor(records) {
        super();

        validateDataset(records);

        this.records = records;
        this.parameters = new ParameterStore();
        this.lod = new LODEngine(records);

        this.parameters.on("changed", event => {
            this.emit("recalculate", event);
        });
    }

    filteredRecords() {
        const minimum = this.parameters.get("minimumSales");
        const region = this.parameters.get("region");

        return this.records.filter(record =>
            record.sales >= minimum &&
            (region === "All" || record.region === region)
        );
    }

    salesByRegion(records = this.records) {
        return Aggregator.sum(
            records,
            record => record.region,
            record => record.sales
        );
    }

    async generateReport() {
        const started = performance.now();

        await new Promise(resolve => setImmediate(resolve));

        const regionSales = this.salesByRegion();

        const ranked = TableCalculations.rank(
            [...regionSales].map(([key, value]) => ({
                key,
                value
            }))
        );

        const sorted = [...regionSales].sort(
            (a, b) => a[0].localeCompare(b[0])
        );

        const running = TableCalculations.runningSum(
            sorted.map(([, value]) => value)
        );

        const percentages = TableCalculations.percentOfTotal(
            sorted.map(([, value]) => value)
        );

        const fixedCustomer = this.lod.fixed(["customer"]);
        const includeRegionCategory = this.lod.include(
            ["category"],
            ["region"]
        );
        const excludeRegion = this.lod.exclude(
            ["region", "category"],
            ["region"]
        );

        const highValueSet = new AnalyticalSet(
            "HighValue",
            ["C01", "C05", "C08"]
        );

        const corporateSet = new AnalyticalSet(
            "Corporate",
            this.records
                .filter(record => record.segment === "Corporate")
                .map(record => record.customer)
        );

        const profitableCustomers = highValueSet.evaluateDynamic(
            this.records,
            record => record.profit >=
                this.parameters.get("profitTarget")
        );

        const topN = this.parameters.get("topN");

        const report = {
            parameters: this.parameters.snapshot(),

            regionSales: Object.fromEntries(regionSales),

            ranks: Object.fromEntries(ranked),

            runningTotals: Object.fromEntries(
                sorted.map(([region], index) => [
                    region,
                    running[index]
                ])
            ),

            percentOfTotal: Object.fromEntries(
                sorted.map(([region], index) => [
                    region,
                    percentages[index]
                ])
            ),

            fixedCustomerSales: Object.fromEntries(fixedCustomer),

            includeRegionCategory:
                Object.fromEntries(includeRegionCategory),

            excludeRegion:
                Object.fromEntries(excludeRegion),

            topRegions: [...regionSales]
                .sort((a, b) => b[1] - a[1])
                .slice(0, topN),

            setUnion: [
                ...highValueSet.union(corporateSet).members
            ].sort(),

            setIntersection: [
                ...highValueSet.intersection(corporateSet).members
            ].sort(),

            setDifference: [
                ...highValueSet.difference(corporateSet).members
            ].sort(),

            profitableHighValueCustomers:
                [...profitableCustomers.members].sort(),

            filteredRecordCount: this.filteredRecords().length,

            executionMilliseconds:
                Number((performance.now() - started).toFixed(3))
        };

        return Object.freeze(report);
    }
}

// ============================================================
// EXECUTION AND TESTING
// ============================================================

async function main() {
    const application = new TableauAnalyticsApplication(SALES);

    application.on("recalculate", event => {
        console.log(
            `Parameter changed: ${event.name}`,
            `${event.previous} -> ${event.current}`
        );
    });

    console.log("TABLEAU CALCULATIONS ENGINE");
    console.log("===========================");

    const firstReport = await application.generateReport();

    console.log("\nInitial report:");
    console.log(JSON.stringify(firstReport, null, 2));

    application.parameters.set("topN", 2);
    application.parameters.set("minimumSales", 1000);
    application.parameters.set("region", "East");

    const secondReport = await application.generateReport();

    console.log("\nUpdated report:");
    console.log(JSON.stringify(secondReport, null, 2));

    // Deterministic edge-case tests.
    console.assert(
        TableCalculations.runningSum([10, 20, 30]).join(",") === "10,30,60"
    );

    console.assert(
        TableCalculations.movingAverage([10, 20, 30], 2)
            .join(",") === "10,15,25"
    );

    console.assert(
        TableCalculations.percentOfTotal([0, 0]).join(",") === "0,0"
    );

    console.assert(
        TableCalculations.lookup([10, 20, 30], -1)
            .map(value => value ?? "NULL").join(",") === "NULL,10,20"
    );

    try {
        application.parameters.set("topN", -1);
        throw new Error("Invalid parameter was accepted.");
    } catch (error) {
        if (!(error instanceof ValidationError)) {
            throw error;
        }
    }

    console.log("\nAll JavaScript analytical tests passed.");
}

main().catch(error => {
    console.error("Analytical execution failed:", error.message);
    process.exitCode = 1;
});
