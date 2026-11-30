"use strict";

/*
 * Executive BI Portfolio Dashboard
 * Node.js 18+
 *
 * Event-driven analytics with:
 * - KPI computation
 * - Interactive filtering
 * - Drilldown navigation
 * - Monthly trend analysis
 * - Management alerts
 * - Asynchronous dashboard refresh
 * - Exportable JSON reports
 */

const fs = require("node:fs/promises");
const { EventEmitter } = require("node:events");

const CONFIG = Object.freeze({
    currency: "INR",
    lowMarginThreshold: 20,
    targetAchievementThreshold: 100
});

class ValidationError extends Error {}
class DataAccessError extends Error {}

const transactions = Object.freeze([
    {
        id: "TX001",
        date: "2026-01-10",
        region: "North",
        unit: "Technology",
        product: "Cloud Platform",
        revenue: 150000,
        cost: 90000,
        units: 15,
        target: 140000
    },
    {
        id: "TX002",
        date: "2026-01-15",
        region: "South",
        unit: "Consulting",
        product: "Analytics Consulting",
        revenue: 95000,
        cost: 57000,
        units: 10,
        target: 110000
    },
    {
        id: "TX003",
        date: "2026-02-05",
        region: "East",
        unit: "Services",
        product: "Managed Services",
        revenue: 120000,
        cost: 72000,
        units: 12,
        target: 115000
    },
    {
        id: "TX004",
        date: "2026-02-12",
        region: "West",
        unit: "Technology",
        product: "Cloud Platform",
        revenue: 180000,
        cost: 99000,
        units: 18,
        target: 170000
    },
    {
        id: "TX005",
        date: "2026-03-08",
        region: "North",
        unit: "Consulting",
        product: "Analytics Consulting",
        revenue: 135000,
        cost: 81000,
        units: 14,
        target: 130000
    },
    {
        id: "TX006",
        date: "2026-03-19",
        region: "South",
        unit: "Technology",
        product: "Cybersecurity Suite",
        revenue: 200000,
        cost: 120000,
        units: 20,
        target: 190000
    },
    {
        id: "TX007",
        date: "2026-04-11",
        region: "East",
        unit: "Technology",
        product: "Cloud Platform",
        revenue: 165000,
        cost: 99000,
        units: 16,
        target: 160000
    },
    {
        id: "TX008",
        date: "2026-04-23",
        region: "West",
        unit: "Services",
        product: "Managed Services",
        revenue: 110000,
        cost: 66000,
        units: 11,
        target: 120000
    }
]);

function validateTransaction(record) {
    if (!record || typeof record !== "object") {
        throw new ValidationError("Transaction must be an object");
    }

    const required = [
        "id", "date", "region", "unit", "product"
    ];

    for (const field of required) {
        if (typeof record[field] !== "string" ||
            record[field].trim() === "") {
            throw new ValidationError(`Invalid field: ${field}`);
        }
    }

    if (!/^\d{4}-\d{2}-\d{2}$/.test(record.date) ||
        Number.isNaN(Date.parse(record.date)) ||
        new Date(record.date).toISOString().slice(0, 10) !== record.date) {
        throw new ValidationError("Invalid transaction date");
    }

    for (const field of ["revenue", "cost", "units", "target"]) {
        if (!Number.isFinite(record[field])) {
            throw new ValidationError(`Invalid numeric field: ${field}`);
        }
    }

    if (
        record.revenue < 0 ||
        record.cost < 0 ||
        record.cost > record.revenue ||
        record.units <= 0 ||
        !Number.isInteger(record.units) ||
        record.target <= 0
    ) {
        throw new ValidationError("Transaction violates business rules");
    }
}

class PortfolioRepository {
    #records = new Map();

    constructor(data) {
        for (const record of data) {
            this.insert(record);
        }
    }

    insert(record) {
        validateTransaction(record);

        if (this.#records.has(record.id)) {
            throw new ValidationError(
                `Duplicate transaction: ${record.id}`
            );
        }

        this.#records.set(record.id, Object.freeze({ ...record }));
    }

    query(filters = {}) {
        return [...this.#records.values()].filter(record => {
            return (
                (!filters.region || record.region === filters.region) &&
                (!filters.unit || record.unit === filters.unit) &&
                (!filters.product || record.product === filters.product) &&
                (!filters.startDate || record.date >= filters.startDate) &&
                (!filters.endDate || record.date <= filters.endDate)
            );
        });
    }

    count() {
        return this.#records.size;
    }
}

class AnalyticsEngine {
    static kpis(records) {
        const revenue = records.reduce(
            (sum, item) => sum + item.revenue, 0
        );

        const cost = records.reduce(
            (sum, item) => sum + item.cost, 0
        );

        const target = records.reduce(
            (sum, item) => sum + item.target, 0
        );

        const profit = revenue - cost;

        return Object.freeze({
            transactions: records.length,
            revenue,
            cost,
            profit,
            margin: revenue ? profit / revenue * 100 : 0,
            units: records.reduce((sum, item) => sum + item.units, 0),
            averageTransactionValue:
                records.length ? revenue / records.length : 0,
            target,
            targetAchievement:
                target ? revenue / target * 100 : 0
        });
    }

    static group(records, dimension) {
        const allowed = new Set([
            "region", "unit", "product"
        ]);

        if (!allowed.has(dimension)) {
            throw new ValidationError(
                `Unsupported drilldown: ${dimension}`
            );
        }

        const groups = Map.groupBy
            ? Map.groupBy(records, item => item[dimension])
            : records.reduce((map, item) => {
                const key = item[dimension];
                if (!map.has(key)) map.set(key, []);
                map.get(key).push(item);
                return map;
            }, new Map());

        return [...groups.entries()]
            .map(([name, values]) => ({
                name,
                ...AnalyticsEngine.kpis(values)
            }))
            .sort((a, b) => b.revenue - a.revenue);
    }

    static monthly(records) {
        const groups = new Map();

        for (const record of records) {
            const month = record.date.slice(0, 7);

            if (!groups.has(month)) groups.set(month, []);
            groups.get(month).push(record);
        }

        return [...groups.entries()]
            .sort(([a], [b]) => a.localeCompare(b))
            .map(([month, values]) => ({
                month,
                ...AnalyticsEngine.kpis(values)
            }));
    }

    static insights(records) {
        if (!records.length) {
            return ["No data is available for the selected filters."];
        }

        const kpis = AnalyticsEngine.kpis(records);
        const insights = [];

        if (kpis.targetAchievement < CONFIG.targetAchievementThreshold) {
            insights.push("Revenue is below the aggregate target.");
        } else {
            insights.push("Aggregate revenue target achieved.");
        }

        if (kpis.margin < CONFIG.lowMarginThreshold) {
            insights.push("Profit margin requires management attention.");
        }

        const regions = AnalyticsEngine.group(records, "region");

        if (regions.length) {
            insights.push(
                `Leading region: ${regions[0].name} (${regions[0].revenue}).`
            );

            if (regions.length > 1) {
                insights.push(
                    `Lowest revenue region: ${regions.at(-1).name}.`
                );
            }
        }

        return insights;
    }
}

class ExecutiveDashboard extends EventEmitter {
    #repository;
    #filters = Object.freeze({});

    constructor(repository) {
        super();
        this.#repository = repository;
    }

    setFilters(filters) {
        const allowed = new Set([
            "region", "unit", "product", "startDate", "endDate"
        ]);

        for (const key of Object.keys(filters)) {
            if (!allowed.has(key)) {
                throw new ValidationError(`Unknown filter: ${key}`);
            }
        }

        if (
            filters.startDate &&
            filters.endDate &&
            filters.startDate > filters.endDate
        ) {
            throw new ValidationError("Invalid date range");
        }

        this.#filters = Object.freeze({ ...filters });
        this.emit("filtersChanged", this.#filters);
    }

    async refresh() {
        try {
            // Yield to the event loop to support asynchronous consumers.
            await new Promise(resolve => setImmediate(resolve));

            const records = this.#repository.query(this.#filters);

            const report = {
                generatedAt: new Date().toISOString(),
                filters: this.#filters,
                kpis: AnalyticsEngine.kpis(records),
                regions: AnalyticsEngine.group(records, "region"),
                businessUnits: AnalyticsEngine.group(records, "unit"),
                products: AnalyticsEngine.group(records, "product"),
                monthly: AnalyticsEngine.monthly(records),
                insights: AnalyticsEngine.insights(records)
            };

            this.emit("refreshed", report);
            return report;
        } catch (error) {
            this.emit("refreshError", error);
            throw error;
        }
    }

    async export(report, filename) {
        if (!report || typeof report !== "object") {
            throw new ValidationError("Invalid report");
        }

        if (!/^[a-zA-Z0-9_-]+\.json$/.test(filename)) {
            throw new ValidationError("Unsafe export filename");
        }

        try {
            await fs.writeFile(
                filename,
                JSON.stringify(report, null, 2),
                { encoding: "utf8", flag: "w" }
            );
        } catch (error) {
            throw new DataAccessError(
                `Export failed: ${error.message}`
            );
        }
    }
}

async function main() {
    const repository = new PortfolioRepository(transactions);
    const dashboard = new ExecutiveDashboard(repository);

    dashboard.on("filtersChanged", filters => {
        console.log("Dashboard filters updated:", filters);
    });

    dashboard.on("refreshed", report => {
        console.log("Dashboard refresh completed.");
    });

    dashboard.on("refreshError", error => {
        console.error("Dashboard refresh failed:", error.message);
    });

    console.log("\nEXECUTIVE BI PORTFOLIO DASHBOARD");

    let report = await dashboard.refresh();

    console.log("\nEXECUTIVE KPIs");
    console.table([report.kpis]);

    console.log("\nREGIONAL DRILLDOWN");
    console.table(report.regions);

    console.log("\nPRODUCT DRILLDOWN");
    console.table(report.products);

    console.log("\nMONTHLY PERFORMANCE");
    console.table(report.monthly);

    console.log("\nMANAGEMENT INSIGHTS");
    report.insights.forEach(item => console.log("-", item));

    console.log("\nINTERACTIVE FILTER EXAMPLE");

    dashboard.setFilters({ region: "North" });
    report = await dashboard.refresh();

    console.table([report.kpis]);

    await dashboard.export(
        report,
        "bi_regional_dashboard.json"
    );

    console.log("\nReport exported successfully.");
}

if (require.main === module) {
    main().catch(error => {
        console.error("Application error:", error.message);
        process.exitCode = 1;
    });
}

module.exports = {
    PortfolioRepository,
    AnalyticsEngine,
    ExecutiveDashboard,
    validateTransaction
};
