"use strict";

/*
 * Tableau Fundamentals
 *
 * Interactive analytics workbook simulation using Node.js.
 *
 * Features:
 * - Data-source metadata
 * - Dimensions and measures
 * - Field validation
 * - Aggregation
 * - Calculated fields
 * - Worksheet specifications
 * - Event-driven filtering
 * - Dashboard composition
 * - Story presentation
 * - Asynchronous data refresh
 *
 * Runtime: Node.js 18+
 * Dependencies: None
 */

const { EventEmitter } = require("node:events");
const fs = require("node:fs/promises");

const FieldRole = Object.freeze({
    DIMENSION: "dimension",
    MEASURE: "measure"
});

const DataType = Object.freeze({
    STRING: "string",
    NUMBER: "number",
    DATE: "date"
});

const Aggregation = Object.freeze({
    SUM: "sum",
    AVG: "avg",
    MIN: "min",
    MAX: "max",
    COUNT: "count",
    COUNTD: "countd"
});

const ViewType = Object.freeze({
    BAR: "bar",
    LINE: "line",
    TABLE: "table",
    PIE: "pie",
    SCATTER: "scatter"
});

class AnalyticsError extends Error {
    constructor(message) {
        super(message);
        this.name = "AnalyticsError";
    }
}

class Field {
    constructor({
        name,
        role,
        type,
        continuous = false,
        description = ""
    }) {
        if (!name || !Object.values(FieldRole).includes(role)) {
            throw new AnalyticsError("Invalid field definition");
        }

        if (!Object.values(DataType).includes(type)) {
            throw new AnalyticsError("Unsupported data type");
        }

        this.name = name;
        this.role = role;
        this.type = type;
        this.continuous = continuous;
        this.description = description;

        Object.freeze(this);
    }

    validate(value) {
        if (value === null || value === undefined) {
            return true;
        }

        switch (this.type) {
            case DataType.STRING:
                return typeof value === "string";

            case DataType.NUMBER:
                return typeof value === "number"
                    && Number.isFinite(value);

            case DataType.DATE:
                return value instanceof Date
                    && !Number.isNaN(value.getTime());

            default:
                return false;
        }
    }
}

class DataSource {
    #fields;
    #rows;

    constructor(name, definitions, records) {
        if (!name || !Array.isArray(records)) {
            throw new AnalyticsError("Invalid data source");
        }

        this.name = name;
        this.#fields = new Map();
        this.#rows = [];

        for (const definition of definitions) {
            const field = new Field(definition);

            if (this.#fields.has(field.name)) {
                throw new AnalyticsError(
                    `Duplicate field: ${field.name}`
                );
            }

            this.#fields.set(field.name, field);
        }

        for (const record of records) {
            this.addRecord(record);
        }
    }

    get fieldMetadata() {
        return [...this.#fields.values()].map(field => ({
            name: field.name,
            role: field.role,
            type: field.type,
            continuous: field.continuous
        }));
    }

    get rowCount() {
        return this.#rows.length;
    }

    getRows() {
        return this.#rows.map(row => ({ ...row }));
    }

    getField(name) {
        const field = this.#fields.get(name);

        if (!field) {
            throw new AnalyticsError(`Unknown field: ${name}`);
        }

        return field;
    }

    addRecord(record) {
        if (!record || typeof record !== "object" || Array.isArray(record)) {
            throw new AnalyticsError("Record must be an object");
        }

        const unknown = Object.keys(record).filter(
            key => !this.#fields.has(key)
        );

        if (unknown.length) {
            throw new AnalyticsError(
                `Unknown fields: ${unknown.join(", ")}`
            );
        }

        const normalized = {};

        for (const [name, definition] of this.#fields) {
            const value = record[name] ?? null;

            if (!definition.validate(value)) {
                throw new AnalyticsError(
                    `Invalid value for ${name}: ${value}`
                );
            }

            normalized[name] = value;
        }

        this.#rows.push(normalized);
    }

    filter(predicate = () => true) {
        if (typeof predicate !== "function") {
            throw new AnalyticsError("Filter must be a function");
        }

        return this.#rows.filter(predicate).map(row => ({ ...row }));
    }

    aggregate({
        dimension,
        measure,
        operation = Aggregation.SUM,
        rows = this.#rows
    }) {
        const dimensionField = this.getField(dimension);
        const measureField = this.getField(measure);

        if (dimensionField.role !== FieldRole.DIMENSION) {
            throw new AnalyticsError(
                "Grouping field must be a dimension"
            );
        }

        if (measureField.role !== FieldRole.MEASURE) {
            throw new AnalyticsError(
                "Aggregated field must be a measure"
            );
        }

        if (!Object.values(Aggregation).includes(operation)) {
            throw new AnalyticsError("Invalid aggregation");
        }

        const groups = new Map();

        for (const row of rows) {
            const key = row[dimension];
            const value = row[measure];

            if (key === null || value === null) {
                continue;
            }

            if (!groups.has(key)) {
                groups.set(key, []);
            }

            groups.get(key).push(value);
        }

        const result = new Map();

        for (const [key, values] of groups) {
            const total = values.reduce(
                (sum, value) => sum + value,
                0
            );

            const unique = new Set(values);

            const operations = {
                [Aggregation.SUM]: () => total,
                [Aggregation.AVG]: () => total / values.length,
                [Aggregation.MIN]: () => Math.min(...values),
                [Aggregation.MAX]: () => Math.max(...values),
                [Aggregation.COUNT]: () => values.length,
                [Aggregation.COUNTD]: () => unique.size
            };

            result.set(key, operations[operation]());
        }

        return new Map(
            [...result.entries()].sort(
                ([a], [b]) => String(a).localeCompare(String(b))
            )
        );
    }

    addCalculatedField(name, role, type, calculation) {
        if (this.#fields.has(name)) {
            throw new AnalyticsError(
                `Calculated field already exists: ${name}`
            );
        }

        if (typeof calculation !== "function") {
            throw new AnalyticsError("Calculation must be a function");
        }

        const definition = new Field({
            name,
            role,
            type
        });

        // Calculate and validate every value before modifying the source.
        const values = this.#rows.map(row => calculation({ ...row }));

        if (!values.every(value => definition.validate(value))) {
            throw new AnalyticsError(
                `Calculated field ${name} contains invalid values`
            );
        }

        this.#fields.set(name, definition);

        this.#rows.forEach((row, index) => {
            row[name] = values[index];
        });
    }

    describe() {
        const metadata = {};

        for (const [name, definition] of this.#fields) {
            const values = this.#rows.map(row => row[name]);

            metadata[name] = {
                role: definition.role,
                type: definition.type,
                missing: values.filter(value => value === null).length,
                distinct: new Set(
                    values.filter(value => value !== null)
                ).size
            };
        }

        return {
            name: this.name,
            rows: this.rowCount,
            fields: metadata
        };
    }
}

class Worksheet {
    constructor({
        name,
        viewType,
        dimension,
        measure,
        aggregation = Aggregation.SUM,
        predicate = () => true
    }) {
        if (!name || !Object.values(ViewType).includes(viewType)) {
            throw new AnalyticsError("Invalid worksheet configuration");
        }

        this.name = name;
        this.viewType = viewType;
        this.dimension = dimension;
        this.measure = measure;
        this.aggregation = aggregation;
        this.predicate = predicate;
        this.lastResult = new Map();
    }

    render(source, externalPredicate = () => true) {
        const rows = source.filter(
            row => this.predicate(row) && externalPredicate(row)
        );

        this.lastResult = source.aggregate({
            dimension: this.dimension,
            measure: this.measure,
            operation: this.aggregation,
            rows
        });

        return new Map(this.lastResult);
    }
}

class Dashboard extends EventEmitter {
    constructor(name, source) {
        super();

        this.name = name;
        this.source = source;
        this.worksheets = new Map();
        this.filters = new Map();
        this.revision = 0;
    }

    addWorksheet(worksheet) {
        if (!(worksheet instanceof Worksheet)) {
            throw new AnalyticsError("Invalid worksheet");
        }

        if (this.worksheets.has(worksheet.name)) {
            throw new AnalyticsError("Duplicate worksheet");
        }

        this.source.getField(worksheet.dimension);
        this.source.getField(worksheet.measure);

        this.worksheets.set(worksheet.name, worksheet);
    }

    setFilter(field, value) {
        this.source.getField(field);

        this.filters.set(field, value);
        this.revision++;

        this.emit("filterChanged", {
            field,
            value,
            revision: this.revision
        });
    }

    clearFilters() {
        this.filters.clear();
        this.revision++;

        this.emit("filtersCleared", {
            revision: this.revision
        });
    }

    getExternalPredicate() {
        const snapshot = new Map(this.filters);

        return row => {
            for (const [field, value] of snapshot) {
                if (row[field] !== value) {
                    return false;
                }
            }

            return true;
        };
    }

    render() {
        const predicate = this.getExternalPredicate();
        const output = {};

        for (const [name, worksheet] of this.worksheets) {
            output[name] = Object.fromEntries(
                worksheet.render(this.source, predicate)
            );
        }

        this.emit("dashboardRendered", {
            dashboard: this.name,
            revision: this.revision,
            worksheetCount: this.worksheets.size
        });

        return output;
    }

    async refresh(loader) {
        if (typeof loader !== "function") {
            throw new AnalyticsError("Refresh loader must be a function");
        }

        const records = await loader();

        if (!Array.isArray(records)) {
            throw new AnalyticsError("Refresh returned invalid records");
        }

        // Validate against a separate source before committing new records.
        const definitions = this.source.fieldMetadata;
        const replacement = new DataSource(
            this.source.name,
            definitions,
            records
        );

        this.source = replacement;

        this.emit("dataRefreshed", {
            rowCount: replacement.rowCount
        });
    }
}

class Story {
    constructor(name) {
        this.name = name;
        this.points = [];
    }

    addPoint({ title, worksheet, observation }) {
        if (!title || !worksheet || !observation) {
            throw new AnalyticsError("Incomplete story point");
        }

        this.points.push(
            Object.freeze({ title, worksheet, observation })
        );
    }

    present() {
        return this.points.map((point, index) => ({
            sequence: index + 1,
            ...point
        }));
    }
}

function createRetailSource() {
    const definitions = [
        {
            name: "OrderID",
            role: FieldRole.DIMENSION,
            type: DataType.STRING
        },
        {
            name: "Region",
            role: FieldRole.DIMENSION,
            type: DataType.STRING
        },
        {
            name: "Category",
            role: FieldRole.DIMENSION,
            type: DataType.STRING
        },
        {
            name: "Segment",
            role: FieldRole.DIMENSION,
            type: DataType.STRING
        },
        {
            name: "Sales",
            role: FieldRole.MEASURE,
            type: DataType.NUMBER,
            continuous: true
        },
        {
            name: "Profit",
            role: FieldRole.MEASURE,
            type: DataType.NUMBER,
            continuous: true
        },
        {
            name: "Quantity",
            role: FieldRole.MEASURE,
            type: DataType.NUMBER
        }
    ];

    const records = [
        { OrderID: "O001", Region: "East", Category: "Technology", Segment: "Consumer", Sales: 1200, Profit: 240, Quantity: 4 },
        { OrderID: "O002", Region: "West", Category: "Furniture", Segment: "Corporate", Sales: 850, Profit: 80, Quantity: 2 },
        { OrderID: "O003", Region: "North", Category: "Office Supplies", Segment: "Home Office", Sales: 430, Profit: 95, Quantity: 8 },
        { OrderID: "O004", Region: "South", Category: "Technology", Segment: "Corporate", Sales: 2100, Profit: 500, Quantity: 5 },
        { OrderID: "O005", Region: "East", Category: "Furniture", Segment: "Consumer", Sales: 760, Profit: -60, Quantity: 3 },
        { OrderID: "O006", Region: "West", Category: "Technology", Segment: "Home Office", Sales: 1650, Profit: 330, Quantity: 3 },
        { OrderID: "O007", Region: "North", Category: "Furniture", Segment: "Corporate", Sales: 920, Profit: 140, Quantity: 4 },
        { OrderID: "O008", Region: "South", Category: "Office Supplies", Segment: "Consumer", Sales: 380, Profit: 65, Quantity: 10 },
        { OrderID: "O009", Region: "East", Category: "Technology", Segment: "Corporate", Sales: 2450, Profit: 610, Quantity: 6 },
        { OrderID: "O010", Region: "West", Category: "Office Supplies", Segment: "Consumer", Sales: 510, Profit: 110, Quantity: 12 }
    ];

    return new DataSource("Retail Sales", definitions, records);
}

async function main() {
    const source = createRetailSource();

    console.log("\nTABLEAU FUNDAMENTALS");
    console.log("====================");

    console.log("\nDATA SOURCE");
    console.log(JSON.stringify(source.describe(), null, 2));

    source.addCalculatedField(
        "ProfitMargin",
        FieldRole.MEASURE,
        DataType.NUMBER,
        row => row.Sales === 0 ? 0 : row.Profit / row.Sales
    );

    const dashboard = new Dashboard(
        "Executive Sales Dashboard",
        source
    );

    const regionalSales = new Worksheet({
        name: "Regional Sales",
        viewType: ViewType.BAR,
        dimension: "Region",
        measure: "Sales",
        aggregation: Aggregation.SUM
    });

    const categoryProfit = new Worksheet({
        name: "Category Profit",
        viewType: ViewType.BAR,
        dimension: "Category",
        measure: "Profit",
        aggregation: Aggregation.SUM
    });

    const regionalMargin = new Worksheet({
        name: "Regional Profit Margin",
        viewType: ViewType.TABLE,
        dimension: "Region",
        measure: "ProfitMargin",
        aggregation: Aggregation.AVG
    });

    dashboard.addWorksheet(regionalSales);
    dashboard.addWorksheet(categoryProfit);
    dashboard.addWorksheet(regionalMargin);

    dashboard.on("filterChanged", event => {
        console.log("\nFILTER EVENT:", event);
    });

    dashboard.on("dashboardRendered", event => {
        console.log("\nRENDER EVENT:", event);
    });

    dashboard.on("dataRefreshed", event => {
        console.log("\nREFRESH EVENT:", event);
    });

    console.log("\nINITIAL DASHBOARD");
    console.log(JSON.stringify(dashboard.render(), null, 2));

    dashboard.setFilter("Segment", "Corporate");

    console.log("\nFILTERED DASHBOARD");
    console.log(JSON.stringify(dashboard.render(), null, 2));

    dashboard.clearFilters();

    const story = new Story("Retail Performance Analysis");

    story.addPoint({
        title: "Regional Sales",
        worksheet: "Regional Sales",
        observation: "Compare sales distribution across four regions."
    });

    story.addPoint({
        title: "Category Profitability",
        worksheet: "Category Profit",
        observation: "Identify categories with positive and negative profit."
    });

    story.addPoint({
        title: "Margin Analysis",
        worksheet: "Regional Profit Margin",
        observation: "Compare average profit margins between regions."
    });

    console.log("\nSTORY");
    console.log(JSON.stringify(story.present(), null, 2));

    console.log("\nAGGREGATION EXAMPLE");

    const distinctRegions = source.aggregate({
        dimension: "Region",
        measure: "OrderID",
        operation: Aggregation.COUNTD
    });

    console.log("Distinct order IDs by region:", Object.fromEntries(distinctRegions));

    console.log("\nASYNC DATA REFRESH");

    await dashboard.refresh(async () => source.getRows());

    console.log("Refreshed row count:", dashboard.source.rowCount);

    console.log("\nCSV EXPORT");

    const output = [
        "Region,Sales",
        ...[...source.aggregate({
            dimension: "Region",
            measure: "Sales"
        })].map(([region, sales]) => `${region},${sales}`)
    ].join("\n");

    await fs.writeFile(
        "tableau_regional_sales.csv",
        output,
        "utf8"
    );

    console.log("Export completed.");

    console.log("\nVALIDATION");

    try {
        source.addRecord({
            OrderID: "INVALID",
            Region: "East",
            Category: "Technology",
            Segment: "Consumer",
            Sales: "not-a-number",
            Profit: 10,
            Quantity: 1
        });
    } catch (error) {
        console.log("Expected error:", error.message);
    }

    if (source.rowCount !== 10) {
        throw new AnalyticsError("Unexpected source row count");
    }

    console.log("All checks passed.");
}

main().catch(error => {
    console.error("Application failure:", error.message);
    process.exitCode = 1;
});
