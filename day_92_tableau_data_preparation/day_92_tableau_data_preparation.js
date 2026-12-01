"use strict";

/*
 * Tableau Data Preparation Engine
 *
 * Models:
 * - Data connections
 * - Physical joins
 * - Logical relationships
 * - Unions
 * - Extract creation and refresh
 * - Calculated fields
 * - Data quality checks
 *
 * Runtime: Node.js 18+
 *
 * Run:
 * node tableau_data_preparation.js
 */

const fs = require("node:fs/promises");
const path = require("node:path");
const EventEmitter = require("node:events");

class PreparationError extends Error {}
class ValidationError extends PreparationError {}
class ConnectionError extends PreparationError {}
class CalculationError extends PreparationError {}

const JoinType = Object.freeze({
    INNER: "INNER",
    LEFT: "LEFT",
    RIGHT: "RIGHT",
    FULL: "FULL"
});

const ConnectionMode = Object.freeze({
    LIVE: "LIVE",
    EXTRACT: "EXTRACT"
});

function validateRecords(records, sourceName) {
    if (!Array.isArray(records) || records.length === 0) {
        throw new ValidationError(
            `${sourceName}: records must be a non-empty array`
        );
    }

    if (
        records.some(
            row =>
                row === null ||
                typeof row !== "object" ||
                Array.isArray(row)
        )
    ) {
        throw new ValidationError("Every row must be an object.");
    }

    const columns = Object.keys(records[0]);

    if (columns.length === 0) {
        throw new ValidationError("Records must contain columns.");
    }

    const expected = [...columns].sort().join("|");

    records.forEach((row, index) => {
        if (
            Object.keys(row).sort().join("|") !== expected
        ) {
            throw new ValidationError(
                `Inconsistent schema at row ${index}`
            );
        }
    });

    return columns;
}

class ConnectionManager extends EventEmitter {
    #connections = new Map();

    connect(name, records, options = {}) {
        if (this.#connections.has(name)) {
            throw new ConnectionError(
                `Connection already exists: ${name}`
            );
        }

        const columns = validateRecords(records, name);

        const connection = Object.freeze({
            name,
            columns: Object.freeze([...columns]),
            records: records.map(row => ({ ...row })),
            mode: options.mode || ConnectionMode.LIVE,
            connectedAt: new Date()
        });

        this.#connections.set(name, connection);

        this.emit("connected", {
            name,
            mode: connection.mode
        });

        return connection;
    }

    get(name) {
        const connection = this.#connections.get(name);

        if (!connection) {
            throw new ConnectionError(
                `Connection not found: ${name}`
            );
        }

        return connection;
    }

    disconnect(name) {
        if (!this.#connections.delete(name)) {
            throw new ConnectionError(
                `Cannot disconnect unknown source: ${name}`
            );
        }

        this.emit("disconnected", name);
    }

    list() {
        return [...this.#connections.keys()];
    }
}

function indexRecords(records, key) {
    const index = new Map();

    for (const row of records) {
        const value = row[key];

        if (!index.has(value)) {
            index.set(value, []);
        }

        index.get(value).push(row);
    }

    return index;
}

function physicalJoin(
    left,
    right,
    leftKey,
    rightKey,
    type = JoinType.INNER
) {
    const leftColumns = validateRecords(left, "left");
    const rightColumns = validateRecords(right, "right");

    if (
        !leftColumns.includes(leftKey) ||
        !rightColumns.includes(rightKey)
    ) {
        throw new ValidationError("Invalid join keys.");
    }

    if (leftColumns.some(column => rightColumns.includes(column))) {
        throw new ValidationError(
            "Rename overlapping columns before joining."
        );
    }

    if (!Object.values(JoinType).includes(type)) {
        throw new ValidationError("Invalid join type.");
    }

    const rightIndex = indexRecords(right, rightKey);
    const matchedRight = new Set();
    const output = [];

    for (const leftRow of left) {
        const matches = rightIndex.get(leftRow[leftKey]) || [];

        if (matches.length > 0) {
            for (const rightRow of matches) {
                output.push({
                    ...leftRow,
                    ...rightRow
                });

                matchedRight.add(rightRow);
            }
        } else if (
            type === JoinType.LEFT ||
            type === JoinType.FULL
        ) {
            const nullRight = Object.fromEntries(
                rightColumns.map(column => [column, null])
            );

            output.push({
                ...leftRow,
                ...nullRight
            });
        }
    }

    if (
        type === JoinType.RIGHT ||
        type === JoinType.FULL
    ) {
        const nullLeft = Object.fromEntries(
            leftColumns.map(column => [column, null])
        );

        for (const rightRow of right) {
            if (!matchedRight.has(rightRow)) {
                output.push({
                    ...nullLeft,
                    ...rightRow
                });
            }
        }
    }

    return output;
}

function analyzeRelationship(
    left,
    right,
    leftKey,
    rightKey
) {
    validateRecords(left, "left");
    validateRecords(right, "right");

    const leftKeys = new Set(left.map(row => row[leftKey]));
    const rightKeys = new Set(right.map(row => row[rightKey]));

    if (
        !left[0].hasOwnProperty(leftKey) ||
        !right[0].hasOwnProperty(rightKey)
    ) {
        throw new ValidationError("Relationship key missing.");
    }

    return {
        leftRowCount: left.length,
        rightRowCount: right.length,
        matchingKeys: [...leftKeys].filter(
            key => rightKeys.has(key)
        ),
        unmatchedLeft: [...leftKeys].filter(
            key => !rightKeys.has(key)
        ),
        unmatchedRight: [...rightKeys].filter(
            key => !leftKeys.has(key)
        ),
        leftDistinctCount: leftKeys.size,
        rightDistinctCount: rightKeys.size
    };
}

function unionTables(tables) {
    if (!Array.isArray(tables) || tables.length < 2) {
        throw new ValidationError(
            "Union requires at least two tables."
        );
    }

    const schema = Object.keys(tables[0][0]).sort().join("|");

    for (const table of tables) {
        validateRecords(table, "union input");

        if (Object.keys(table[0]).sort().join("|") !== schema) {
            throw new ValidationError("Union schemas differ.");
        }
    }

    return tables.flatMap(table =>
        table.map(row => ({ ...row }))
    );
}

class CalculatedFieldEngine {
    #expressions = new Map();

    register(name, expression) {
        if (
            typeof expression !== "function" ||
            !name ||
            this.#expressions.has(name)
        ) {
            throw new ValidationError(
                `Invalid calculated field: ${name}`
            );
        }

        this.#expressions.set(name, expression);
    }

    evaluate(records) {
        return records.map((original, rowIndex) => {
            const row = { ...original };

            for (const [name, expression] of this.#expressions) {
                try {
                    row[name] = expression(row);
                } catch (error) {
                    throw new CalculationError(
                        `${name} failed at row ${rowIndex}: ${error.message}`
                    );
                }
            }

            return row;
        });
    }
}

class ExtractManager extends EventEmitter {
    async create(name, records, destination) {
        validateRecords(records, name);

        const directory = path.dirname(destination);
        await fs.mkdir(directory, { recursive: true });

        const temporary = `${destination}.tmp`;

        try {
            await fs.writeFile(
                temporary,
                JSON.stringify(records, null, 2),
                { encoding: "utf8", flag: "wx" }
            );

            await fs.rename(temporary, destination);

            const result = {
                name,
                rowCount: records.length,
                path: destination,
                createdAt: new Date().toISOString(),
                status: "CREATED"
            };

            this.emit("extractCreated", result);
            return result;
        } catch (error) {
            await fs.rm(temporary, { force: true });

            throw new PreparationError(
                `Extract creation failed: ${error.message}`
            );
        }
    }

    async refresh(destination, records) {
        validateRecords(records, "extract refresh");

        const temporary = `${destination}.refresh.tmp`;

        try {
            await fs.writeFile(
                temporary,
                JSON.stringify(records, null, 2),
                { encoding: "utf8", flag: "wx" }
            );

            await fs.rename(temporary, destination);

            this.emit("extractRefreshed", {
                destination,
                rowCount: records.length
            });
        } catch (error) {
            await fs.rm(temporary, { force: true });

            throw new PreparationError(
                `Extract refresh failed: ${error.message}`
            );
        }
    }

    async read(destination) {
        try {
            const content = await fs.readFile(
                destination,
                "utf8"
            );

            const records = JSON.parse(content);
            validateRecords(records, "stored extract");

            return records;
        } catch (error) {
            throw new PreparationError(
                `Extract read failed: ${error.message}`
            );
        }
    }
}

function aggregateBy(records, dimension, measure) {
    const groups = new Map();

    for (const row of records) {
        const key = row[dimension];

        if (typeof row[measure] !== "number") {
            throw new ValidationError(
                `Invalid numeric measure: ${measure}`
            );
        }

        const current = groups.get(key) || {
            count: 0,
            total: 0
        };

        current.count++;
        current.total += row[measure];

        groups.set(key, current);
    }

    return [...groups.entries()].map(([key, value]) => ({
        dimension: key,
        count: value.count,
        total: value.total,
        average: value.total / value.count
    }));
}

async function main() {
    console.log("\nTABLEAU DATA PREPARATION ENGINE");
    console.log("=".repeat(50));

    const manager = new ConnectionManager();

    manager.on("connected", event => {
        console.log(
            `Connection event: ${event.name} (${event.mode})`
        );
    });

    manager.on("disconnected", name => {
        console.log(`Disconnected: ${name}`);
    });

    const customers = [
        { customerId: 1, customer: "Aarav", region: "North" },
        { customerId: 2, customer: "Diya", region: "South" },
        { customerId: 3, customer: "Kabir", region: "West" },
        { customerId: 4, customer: "Meera", region: "East" }
    ];

    const sales2025 = [
        { orderId: 101, customerId: 1, sales: 12000, quantity: 3 },
        { orderId: 102, customerId: 2, sales: 8500, quantity: 2 },
        { orderId: 103, customerId: 1, sales: 5000, quantity: 1 }
    ];

    const sales2026 = [
        { orderId: 201, customerId: 3, sales: 18000, quantity: 4 },
        { orderId: 202, customerId: 2, sales: 9000, quantity: 3 },
        { orderId: 203, customerId: 5, sales: 7000, quantity: 2 }
    ];

    manager.connect("customers", customers);
    manager.connect("sales2025", sales2025);
    manager.connect("sales2026", sales2026, {
        mode: ConnectionMode.EXTRACT
    });

    console.log("\n1. Registered connections");
    console.log(manager.list());

    console.log("\n2. Physical LEFT JOIN");

    const joined = physicalJoin(
        sales2025,
        customers,
        "customerId",
        "customerId",
        JoinType.LEFT
    );

    console.table(joined);

    console.log("\n3. Logical relationship analysis");

    console.log(
        analyzeRelationship(
            sales2025,
            customers,
            "customerId",
            "customerId"
        )
    );

    console.log("\n4. UNION");

    const combined = unionTables([
        sales2025,
        sales2026
    ]);

    console.log(`Combined records: ${combined.length}`);

    console.log("\n5. Calculated fields");

    const calculations = new CalculatedFieldEngine();

    calculations.register(
        "salesPerUnit",
        row => row.quantity === 0
            ? null
            : row.sales / row.quantity
    );

    calculations.register(
        "salesCategory",
        row => row.sales >= 10000
            ? "High"
            : "Standard"
    );

    calculations.register(
        "revenueBand",
        row => row.sales >= 15000
            ? "Premium"
            : row.sales >= 8000
                ? "Medium"
                : "Low"
    );

    const enriched = calculations.evaluate(combined);

    console.table(enriched);

    console.log("\n6. Extract creation and refresh");

    const extractManager = new ExtractManager();

    extractManager.on("extractCreated", event => {
        console.log("Extract created:", event.rowCount);
    });

    extractManager.on("extractRefreshed", event => {
        console.log("Extract refreshed:", event.rowCount);
    });

    const extractPath = path.join(
        process.cwd(),
        "tableau_sales_extract.json"
    );

    await extractManager.create(
        "sales_extract",
        enriched,
        extractPath
    );

    const restored = await extractManager.read(extractPath);

    console.log("Restored rows:", restored.length);

    console.log("\n7. Regional aggregation");

    const regionIndex = new Map(
        customers.map(row => [
            row.customerId,
            row.region
        ])
    );

    const regional = enriched.map(row => ({
        ...row,
        region: regionIndex.get(row.customerId) || "Unknown"
    }));

    console.table(
        aggregateBy(regional, "region", "sales")
    );

    console.log("\n8. Data quality");

    const unknownCustomers = enriched.filter(
        row => !regionIndex.has(row.customerId)
    );

    const orderIds = enriched.map(row => row.orderId);

    const report = {
        totalRows: enriched.length,
        unknownCustomers: unknownCustomers.length,
        duplicateOrderIds:
            orderIds.length - new Set(orderIds).size,
        totalSales: enriched.reduce(
            (sum, row) => sum + row.sales,
            0
        )
    };

    console.table(report);

    if (
        enriched.length !== 6 ||
        report.duplicateOrderIds !== 0 ||
        report.unknownCustomers !== 1
    ) {
        throw new Error("Data quality assertions failed.");
    }

    console.log("\nAll validations passed.");
}

main().catch(error => {
    console.error("Workflow failed:", error.message);
    process.exitCode = 1;
});
