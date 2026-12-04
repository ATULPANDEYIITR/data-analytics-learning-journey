"use strict";

/*
 * Tableau Advanced Dashboards
 * Event-driven model for dashboard actions, filters,
 * navigation, storytelling, and performance management.
 *
 * Runtime: Node.js 18+
 * Dependencies: Node.js standard library only.
 */

const { performance } = require("node:perf_hooks");
const { EventEmitter } = require("node:events");
const { URL } = require("node:url");

class DashboardError extends Error {}
class ValidationError extends DashboardError {}
class ActionError extends DashboardError {}

const ActionType = Object.freeze({
    FILTER: "filter",
    HIGHLIGHT: "highlight",
    NAVIGATE: "navigate",
    PARAMETER: "parameter",
    URL: "url"
});

const Aggregation = Object.freeze({
    SUM: "sum",
    AVG: "avg",
    COUNT: "count",
    MIN: "min",
    MAX: "max"
});

function validateRecord(record) {
    const required = [
        "orderId", "region", "category",
        "product", "sales", "profit", "quantity"
    ];

    for (const key of required) {
        if (!(key in record)) {
            throw new ValidationError(`Missing field: ${key}`);
        }
    }

    if (
        typeof record.sales !== "number" ||
        !Number.isFinite(record.sales) ||
        record.sales < 0
    ) {
        throw new ValidationError("Invalid sales value.");
    }

    if (
        typeof record.profit !== "number" ||
        !Number.isFinite(record.profit)
    ) {
        throw new ValidationError("Invalid profit value.");
    }

    if (!Number.isInteger(record.quantity) || record.quantity < 0) {
        throw new ValidationError("Invalid quantity.");
    }

    if (typeof record.orderId !== "string" || !record.orderId.trim()) {
        throw new ValidationError("Invalid order identifier.");
    }
}

class PerformanceTracker {
    #metrics = new Map();

    async measure(name, operation) {
        const start = performance.now();

        try {
            return await operation();
        } finally {
            const elapsed = performance.now() - start;

            if (!this.#metrics.has(name)) {
                this.#metrics.set(name, []);
            }

            this.#metrics.get(name).push(elapsed);
        }
    }

    report() {
        const result = {};

        for (const [name, values] of this.#metrics) {
            const sorted = [...values].sort((a, b) => a - b);
            const total = values.reduce((sum, value) => sum + value, 0);

            result[name] = {
                calls: values.length,
                averageMs: Number((total / values.length).toFixed(4)),
                p95Ms: Number(
                    sorted[Math.min(
                        sorted.length - 1,
                        Math.ceil(sorted.length * 0.95) - 1
                    )].toFixed(4)
                )
            };
        }

        return result;
    }
}

class DashboardFilter {
    constructor({ field, operator, value }) {
        this.field = field;
        this.operator = operator;
        this.value = value;

        const supportedFields = new Set([
            "region", "category", "product",
            "sales", "profit", "quantity", "orderDate"
        ]);

        if (!supportedFields.has(field)) {
            throw new ValidationError(`Unsupported field: ${field}`);
        }

        if (![
            "eq", "in", "between",
            "gt", "lt", "gte", "lte"
        ].includes(operator)) {
            throw new ValidationError("Unsupported filter operator.");
        }

        if (operator === "between") {
            if (
                !Array.isArray(value) ||
                value.length !== 2 ||
                value[0] > value[1]
            ) {
                throw new ValidationError("Invalid range.");
            }
        }

        if (operator === "in" && !Array.isArray(value)) {
            throw new ValidationError("IN requires an array.");
        }
    }

    test(record) {
        const actual = record[this.field];

        switch (this.operator) {
            case "eq":
                return actual === this.value;
            case "in":
                return this.value.includes(actual);
            case "between":
                return actual >= this.value[0] &&
                    actual <= this.value[1];
            case "gt":
                return actual > this.value;
            case "lt":
                return actual < this.value;
            case "gte":
                return actual >= this.value;
            case "lte":
                return actual <= this.value;
            default:
                throw new ValidationError("Invalid operator.");
        }
    }
}

class DashboardSheet {
    constructor(name, title) {
        if (!name || !title) {
            throw new ValidationError("Sheet name and title are required.");
        }

        this.name = name;
        this.title = title;
        this.filters = new Map();
        this.highlights = new Set();
        this.visible = true;
    }

    setFilter(name, filter) {
        if (!(filter instanceof DashboardFilter)) {
            throw new ValidationError("Invalid filter object.");
        }

        this.filters.set(name, filter);
    }

    clearFilters() {
        this.filters.clear();
    }
}

class DashboardController extends EventEmitter {
    #records;
    #sheets = new Map();
    #actions = new Map();
    #parameters = new Map();
    #history = [];
    #current;
    #tracker = new PerformanceTracker();

    constructor(records) {
        super();

        if (!Array.isArray(records) || records.length === 0) {
            throw new ValidationError("Dataset must not be empty.");
        }

        const identifiers = new Set();

        for (const record of records) {
            validateRecord(record);

            if (identifiers.has(record.orderId)) {
                throw new ValidationError("Duplicate order ID.");
            }

            identifiers.add(record.orderId);
        }

        // The records are copied to prevent accidental external mutation.
        this.#records = records.map(record => Object.freeze({ ...record }));
    }

    registerSheet(sheet) {
        if (!(sheet instanceof DashboardSheet)) {
            throw new ValidationError("Invalid sheet.");
        }

        if (this.#sheets.has(sheet.name)) {
            throw new ValidationError("Duplicate sheet.");
        }

        this.#sheets.set(sheet.name, sheet);

        if (!this.#current) {
            this.#current = sheet.name;
            this.#history.push(sheet.name);
        }
    }

    registerAction(action) {
        if (!action.id || this.#actions.has(action.id)) {
            throw new ValidationError("Invalid or duplicate action ID.");
        }

        if (!this.#sheets.has(action.source)) {
            throw new ValidationError("Action source does not exist.");
        }

        if (!Object.values(ActionType).includes(action.type)) {
            throw new ValidationError("Invalid action type.");
        }

        if (
            action.type === ActionType.FILTER &&
            !this.#sheets.has(action.target)
        ) {
            throw new ValidationError("Filter target does not exist.");
        }

        if (
            action.type === ActionType.NAVIGATE &&
            (!action.target || action.target.length > 120)
        ) {
            throw new ValidationError("Invalid navigation target.");
        }

        this.#actions.set(action.id, Object.freeze({ ...action }));
    }

    async filteredData(sheetName) {
        const sheet = this.#sheets.get(sheetName);

        if (!sheet || !sheet.visible) {
            throw new DashboardError("Sheet is unavailable.");
        }

        return this.#tracker.measure(
            `filter:${sheetName}`,
            async () => {
                const filters = [...sheet.filters.values()];

                return this.#records.filter(record =>
                    filters.every(filter => filter.test(record))
                );
            }
        );
    }

    async aggregate(sheetName, dimension, measure, operation) {
        const allowedDimensions = new Set([
            "region", "category", "product"
        ]);

        const allowedMeasures = new Set([
            "sales", "profit", "quantity"
        ]);

        if (!allowedDimensions.has(dimension)) {
            throw new ValidationError("Invalid dimension.");
        }

        if (!allowedMeasures.has(measure)) {
            throw new ValidationError("Invalid measure.");
        }

        if (!Object.values(Aggregation).includes(operation)) {
            throw new ValidationError("Invalid aggregation.");
        }

        return this.#tracker.measure(
            `aggregate:${sheetName}`,
            async () => {
                const records = await this.filteredData(sheetName);
                const groups = new Map();

                for (const record of records) {
                    const key = record[dimension];

                    if (!groups.has(key)) {
                        groups.set(key, []);
                    }

                    groups.get(key).push(record[measure]);
                }

                const result = new Map();

                for (const [key, values] of groups) {
                    const sum = values.reduce((a, b) => a + b, 0);

                    let value;

                    switch (operation) {
                        case Aggregation.SUM:
                            value = sum;
                            break;
                        case Aggregation.AVG:
                            value = sum / values.length;
                            break;
                        case Aggregation.COUNT:
                            value = values.length;
                            break;
                        case Aggregation.MIN:
                            value = Math.min(...values);
                            break;
                        case Aggregation.MAX:
                            value = Math.max(...values);
                            break;
                    }

                    result.set(key, Number(value.toFixed(2)));
                }

                return Object.fromEntries(
                    [...result.entries()].sort((a, b) =>
                        String(a[0]).localeCompare(String(b[0]))
                    )
                );
            }
        );
    }

    async executeAction(actionId, selectedValue) {
        const action = this.#actions.get(actionId);

        if (!action) {
            throw new ActionError("Unknown action.");
        }

        if (action.enabled === false) {
            throw new ActionError("Action is disabled.");
        }

        let result;

        switch (action.type) {
            case ActionType.FILTER: {
                const target = this.#sheets.get(action.target);
                const filter = new DashboardFilter({
                    field: action.field,
                    operator: "eq",
                    value: selectedValue
                });

                target.setFilter(`action:${action.id}`, filter);
                result = { status: "filtered", target: action.target };
                break;
            }

            case ActionType.HIGHLIGHT: {
                const source = this.#sheets.get(action.source);

                if (selectedValue === undefined || selectedValue === null) {
                    throw new ActionError("Highlight value is required.");
                }

                source.highlights.add(String(selectedValue));
                result = {
                    status: "highlighted",
                    value: String(selectedValue)
                };
                break;
            }

            case ActionType.NAVIGATE:
                result = this.navigate(action.target);
                break;

            case ActionType.PARAMETER:
                this.#parameters.set(action.parameter, selectedValue);
                result = {
                    status: "parameter_updated",
                    parameter: action.parameter
                };
                break;

            case ActionType.URL:
                result = this.validateExternalURL(action.url);
                break;

            default:
                throw new ActionError("Unsupported action.");
        }

        this.emit("actionExecuted", {
            actionId,
            type: action.type,
            result
        });

        return result;
    }

    validateExternalURL(input) {
        const parsed = new URL(input);

        if (
            parsed.protocol !== "https:" ||
            !["example.com", "reports.example.com"].includes(parsed.hostname)
        ) {
            throw new ActionError("External URL is not permitted.");
        }

        return {
            status: "url_validated",
            url: parsed.toString()
        };
    }

    navigate(destination) {
        if (!destination || destination.length > 120) {
            throw new ActionError("Invalid destination.");
        }

        this.#history.push(destination);
        this.#current = destination;

        const event = {
            status: "navigated",
            destination
        };

        this.emit("navigation", event);
        return event;
    }

    back() {
        if (this.#history.length <= 1) {
            throw new ActionError("Navigation history is empty.");
        }

        this.#history.pop();
        this.#current = this.#history[this.#history.length - 1];

        return this.#current;
    }

    synchronizeFilter(sourceName, targetName, filterName) {
        const source = this.#sheets.get(sourceName);
        const target = this.#sheets.get(targetName);

        if (!source || !target) {
            throw new ValidationError("Unknown sheet.");
        }

        const filter = source.filters.get(filterName);

        if (!filter) {
            throw new ValidationError("Source filter not found.");
        }

        target.setFilter(
            `synchronized:${filterName}`,
            new DashboardFilter({
                field: filter.field,
                operator: filter.operator,
                value: Array.isArray(filter.value)
                    ? [...filter.value]
                    : filter.value
            })
        );
    }

    async generateStory(sheetName) {
        const data = await this.aggregate(
            sheetName,
            "region",
            "sales",
            Aggregation.SUM
        );

        const entries = Object.entries(data);

        if (entries.length === 0) {
            return [];
        }

        const sorted = [...entries].sort((a, b) => b[1] - a[1]);
        const total = entries.reduce((sum, item) => sum + item[1], 0);

        return [
            {
                title: "Sales overview",
                observation: `Total regional sales: ${total.toFixed(2)}`,
                implication: "Evaluate the overall sales distribution."
            },
            {
                title: "Leading region",
                observation: `${sorted[0][0]} leads with ${sorted[0][1]}.`,
                implication: "Identify the factors supporting its performance."
            },
            {
                title: "Lowest region",
                observation:
                    `${sorted[sorted.length - 1][0]} records the lowest sales.`,
                implication: "Investigate product mix and regional demand."
            }
        ];
    }

    performanceReport() {
        return this.#tracker.report();
    }

    get state() {
        return Object.freeze({
            currentDashboard: this.#current,
            navigationHistory: [...this.#history],
            parameters: Object.fromEntries(this.#parameters),
            sheetCount: this.#sheets.size,
            actionCount: this.#actions.size
        });
    }
}

function sampleRecords() {
    return [
        {
            orderId: "O1001", region: "North",
            category: "Technology", product: "Laptop",
            sales: 12500, profit: 2100, quantity: 2
        },
        {
            orderId: "O1002", region: "South",
            category: "Furniture", product: "Chair",
            sales: 4500, profit: 900, quantity: 5
        },
        {
            orderId: "O1003", region: "East",
            category: "Technology", product: "Monitor",
            sales: 7200, profit: 1400, quantity: 3
        },
        {
            orderId: "O1004", region: "West",
            category: "Office Supplies", product: "Paper",
            sales: 1800, profit: 250, quantity: 12
        },
        {
            orderId: "O1005", region: "North",
            category: "Furniture", product: "Desk",
            sales: 9800, profit: 1600, quantity: 2
        },
        {
            orderId: "O1006", region: "South",
            category: "Technology", product: "Laptop",
            sales: 15000, profit: 2800, quantity: 3
        },
        {
            orderId: "O1007", region: "East",
            category: "Office Supplies", product: "Pen",
            sales: 900, profit: 180, quantity: 20
        },
        {
            orderId: "O1008", region: "West",
            category: "Furniture", product: "Chair",
            sales: 5200, profit: 1000, quantity: 6
        }
    ];
}

async function main() {
    const dashboard = new DashboardController(sampleRecords());

    dashboard.registerSheet(
        new DashboardSheet("executive", "Executive Overview")
    );

    dashboard.registerSheet(
        new DashboardSheet("regional", "Regional Analysis")
    );

    dashboard.registerSheet(
        new DashboardSheet("products", "Product Analysis")
    );

    dashboard.on("actionExecuted", event => {
        console.log("[EVENT] Action:", event);
    });

    dashboard.on("navigation", event => {
        console.log("[EVENT] Navigation:", event);
    });

    dashboard.registerAction({
        id: "filter-north",
        type: ActionType.FILTER,
        source: "executive",
        target: "regional",
        field: "region",
        enabled: true
    });

    dashboard.registerAction({
        id: "open-regional",
        type: ActionType.NAVIGATE,
        source: "executive",
        target: "regional"
    });

    dashboard.registerAction({
        id: "highlight-north",
        type: ActionType.HIGHLIGHT,
        source: "executive"
    });

    dashboard.registerAction({
        id: "period-selection",
        type: ActionType.PARAMETER,
        source: "executive",
        parameter: "reportingPeriod"
    });

    console.log("\n1. Initial aggregation");

    console.log(
        await dashboard.aggregate(
            "executive", "region", "sales", Aggregation.SUM
        )
    );

    console.log("\n2. Dashboard filter action");

    await dashboard.executeAction("filter-north", "North");

    console.log(
        await dashboard.aggregate(
            "regional", "product", "sales", Aggregation.SUM
        )
    );

    console.log("\n3. Highlight interaction");

    await dashboard.executeAction("highlight-north", "North");

    console.log("\n4. Parameter interaction");

    await dashboard.executeAction("period-selection", "Q1-2026");

    console.log("\n5. Dashboard navigation");

    await dashboard.executeAction("open-regional");
    console.log("Back:", dashboard.back());

    console.log("\n6. Cross-sheet filter synchronization");

    dashboard.registerSheet(
        new DashboardSheet("detail", "Detailed Analysis")
    );

    dashboard.synchronizeFilter(
        "regional",
        "detail",
        "action:filter-north"
    );

    console.log(
        await dashboard.aggregate(
            "detail", "category", "sales", Aggregation.SUM
        )
    );

    console.log("\n7. Storytelling");

    console.log(
        await dashboard.generateStory("executive")
    );

    console.log("\n8. Performance");

    console.log(dashboard.performanceReport());

    console.log("\n9. Current dashboard state");

    console.log(dashboard.state);

    console.log("\n10. Error handling");

    try {
        await dashboard.executeAction("unknown-action", "North");
    } catch (error) {
        console.error(error.name + ":", error.message);
    }

    try {
        new DashboardFilter({
            field: "sales",
            operator: "between",
            value: [1000, 100]
        });
    } catch (error) {
        console.error(error.name + ":", error.message);
    }
}

main().catch(error => {
    console.error("Application failure:", error.message);
    process.exitCode = 1;
});
