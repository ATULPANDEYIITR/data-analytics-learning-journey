"use strict";

/*
 * Customer Analytics Event-Driven Platform
 *
 * Implements:
 * 1. Event-based transaction processing
 * 2. Customer lifetime value estimation
 * 3. RFM behavioral scoring
 * 4. Churn-risk evaluation
 * 5. Customer segmentation
 * 6. Customer profitability
 * 7. Analytics event notifications
 *
 * Runtime: Node.js 18+
 * Dependencies: Node.js standard library only
 */

const fs = require("node:fs/promises");
const path = require("node:path");
const { EventEmitter } = require("node:events");

class AnalyticsError extends Error {
    constructor(message) {
        super(message);
        this.name = "AnalyticsError";
    }
}

class ValidationError extends AnalyticsError {
    constructor(message) {
        super(message);
        this.name = "ValidationError";
    }
}

const Segment = Object.freeze({
    CHAMPIONS: "Champions",
    LOYAL: "Loyal Customers",
    NEW: "New Customers",
    POTENTIAL: "Potential Loyalists",
    AT_RISK: "At Risk",
    CANNOT_LOSE: "Cannot Lose Them",
    HIBERNATING: "Hibernating",
    PROMISING: "Promising",
    ATTENTION: "Needs Attention"
});

const ChurnLevel = Object.freeze({
    LOW: "Low",
    MEDIUM: "Medium",
    HIGH: "High"
});

function money(value, field = "amount") {
    const number = Number(value);

    if (!Number.isFinite(number) || number < 0) {
        throw new ValidationError(`${field} must be a non-negative number.`);
    }

    return Math.round((number + Number.EPSILON) * 100) / 100;
}

function validateDate(value, field) {
    const date = new Date(value);

    if (Number.isNaN(date.getTime())) {
        throw new ValidationError(`Invalid ${field}.`);
    }

    return date;
}

function daysBetween(later, earlier) {
    return Math.floor(
        (Date.UTC(
            later.getUTCFullYear(),
            later.getUTCMonth(),
            later.getUTCDate()
        ) - Date.UTC(
            earlier.getUTCFullYear(),
            earlier.getUTCMonth(),
            earlier.getUTCDate()
        )) / 86400000
    );
}

class Customer {
    constructor({
        id,
        name,
        acquisitionDate,
        acquisitionCost
    }) {
        if (typeof id !== "string" || !id.trim()) {
            throw new ValidationError("Customer ID is required.");
        }

        if (typeof name !== "string" || !name.trim()) {
            throw new ValidationError("Customer name is required.");
        }

        this.id = id;
        this.name = name;
        this.acquisitionDate = validateDate(
            acquisitionDate,
            "acquisition date"
        );
        this.acquisitionCost = money(
            acquisitionCost,
            "acquisition cost"
        );

        Object.freeze(this);
    }
}

class Transaction {
    constructor({
        id,
        customerId,
        date,
        revenue,
        productCost,
        serviceCost = 0
    }) {
        if (!id || !customerId) {
            throw new ValidationError(
                "Transaction and customer IDs are required."
            );
        }

        this.id = id;
        this.customerId = customerId;
        this.date = validateDate(date, "transaction date");
        this.revenue = money(revenue, "revenue");
        this.productCost = money(productCost, "product cost");
        this.serviceCost = money(serviceCost, "service cost");

        Object.freeze(this);
    }
}

class CustomerRepository {
    constructor() {
        this.customers = new Map();
        this.transactions = new Map();
        this.customerTransactions = new Map();
    }

    addCustomer(customer) {
        if (!(customer instanceof Customer)) {
            throw new ValidationError("Invalid customer object.");
        }

        if (this.customers.has(customer.id)) {
            throw new ValidationError("Duplicate customer ID.");
        }

        this.customers.set(customer.id, customer);
        this.customerTransactions.set(customer.id, []);
    }

    addTransaction(transaction, analysisDate) {
        if (!(transaction instanceof Transaction)) {
            throw new ValidationError("Invalid transaction object.");
        }

        if (this.transactions.has(transaction.id)) {
            throw new ValidationError("Duplicate transaction ID.");
        }

        const customer = this.customers.get(transaction.customerId);

        if (!customer) {
            throw new ValidationError("Unknown customer.");
        }

        if (transaction.date > analysisDate) {
            throw new ValidationError("Future transactions are rejected.");
        }

        if (transaction.date < customer.acquisitionDate) {
            throw new ValidationError(
                "Transaction predates customer acquisition."
            );
        }

        this.transactions.set(transaction.id, transaction);

        this.customerTransactions
            .get(transaction.customerId)
            .push(transaction);
    }

    getCustomerTransactions(customerId) {
        if (!this.customers.has(customerId)) {
            throw new ValidationError("Unknown customer.");
        }

        return [...this.customerTransactions.get(customerId)]
            .sort((a, b) => a.date - b.date);
    }
}

class AnalyticsPolicy {
    constructor({
        inactivityDays = 90,
        annualDiscountRate = 0.10,
        forecastYears = 5
    } = {}) {
        if (!Number.isInteger(inactivityDays) || inactivityDays <= 0) {
            throw new ValidationError("Invalid inactivity threshold.");
        }

        if (
            !Number.isFinite(annualDiscountRate) ||
            annualDiscountRate < 0
        ) {
            throw new ValidationError("Invalid discount rate.");
        }

        if (
            !Number.isInteger(forecastYears) ||
            forecastYears < 1 ||
            forecastYears > 50
        ) {
            throw new ValidationError("Invalid CLV forecast period.");
        }

        this.inactivityDays = inactivityDays;
        this.annualDiscountRate = annualDiscountRate;
        this.forecastYears = forecastYears;

        Object.freeze(this);
    }
}

class CustomerAnalyticsEngine extends EventEmitter {
    constructor(repository, policy, analysisDate) {
        super();

        if (!(repository instanceof CustomerRepository)) {
            throw new ValidationError("Invalid customer repository.");
        }

        this.repository = repository;
        this.policy = policy;
        this.analysisDate = validateDate(
            analysisDate,
            "analysis date"
        );
    }

    score(values, value, reverse = false) {
        const ordered = [...new Set(values)].sort(
            (a, b) => reverse ? b - a : a - b
        );

        if (ordered.length <= 1) {
            return 3;
        }

        const index = ordered.indexOf(value);

        return Math.max(
            1,
            Math.min(
                5,
                1 + Math.floor(index * 5 / ordered.length)
            )
        );
    }

    determineSegment(r, f, m) {
        if (r.recency > this.policy.inactivityDays) {
            return Segment.HIBERNATING;
        }

        if (r.rScore >= 4 && r.fScore >= 4 && r.mScore >= 4) {
            return Segment.CHAMPIONS;
        }

        if (r.rScore <= 2 && r.fScore >= 4 && r.mScore >= 4) {
            return Segment.CANNOT_LOSE;
        }

        if (r.rScore <= 2 && r.fScore >= 3) {
            return Segment.AT_RISK;
        }

        if (r.fScore >= 4 && r.rScore >= 3) {
            return Segment.LOYAL;
        }

        if (r.recency <= 30 && r.frequency === 1) {
            return Segment.NEW;
        }

        if (r.rScore >= 3 && r.fScore >= 2) {
            return Segment.POTENTIAL;
        }

        if (r.rScore >= 3) {
            return Segment.PROMISING;
        }

        return Segment.ATTENTION;
    }

    calculateRFM() {
        const customers = [...this.repository.customers.values()];

        const raw = customers.map(customer => {
            const transactions =
                this.repository.getCustomerTransactions(customer.id);

            const lastPurchase = transactions.length
                ? transactions[transactions.length - 1].date
                : null;

            return {
                customerId: customer.id,
                recency: lastPurchase
                    ? daysBetween(this.analysisDate, lastPurchase)
                    : this.policy.inactivityDays + 1,
                frequency: transactions.length,
                monetary: transactions.reduce(
                    (sum, transaction) => sum + transaction.revenue,
                    0
                )
            };
        });

        const allR = raw.map(item => item.recency);
        const allF = raw.map(item => item.frequency);
        const allM = raw.map(item => item.monetary);

        const results = new Map();

        for (const item of raw) {
            const rScore = this.score(allR, item.recency, true);
            const fScore = this.score(allF, item.frequency);
            const mScore = this.score(allM, item.monetary);

            const scores = {
                customerId: item.customerId,
                recency: item.recency,
                frequency: item.frequency,
                monetary: money(item.monetary),
                rScore,
                fScore,
                mScore,
                combinedScore: rScore * 100 + fScore * 10 + mScore
            };

            scores.segment = this.determineSegment(
                scores,
                scores,
                scores
            );

            results.set(item.customerId, Object.freeze(scores));
        }

        this.emit("rfm:calculated", {
            customerCount: results.size
        });

        return results;
    }

    calculateChurn(customerId) {
        const transactions =
            this.repository.getCustomerTransactions(customerId);

        if (!transactions.length) {
            return 0.95;
        }

        const last = transactions[transactions.length - 1];

        const recency = daysBetween(
            this.analysisDate,
            last.date
        );

        const inactivityComponent = Math.min(
            0.70,
            recency / (this.policy.inactivityDays * 2)
        );

        const frequencyComponent =
            transactions.length === 1 ? 0.20 :
            transactions.length === 2 ? 0.10 : 0;

        return money(
            Math.min(
                0.99,
                0.10 + inactivityComponent + frequencyComponent
            )
        );
    }

    churnLevel(probability) {
        if (probability >= 0.70) return ChurnLevel.HIGH;
        if (probability >= 0.40) return ChurnLevel.MEDIUM;
        return ChurnLevel.LOW;
    }

    calculateCLV(customerId, annualMargin, retentionRate) {
        if (!this.repository.customers.has(customerId)) {
            throw new ValidationError("Unknown customer.");
        }

        annualMargin = money(annualMargin, "annual margin");

        if (
            !Number.isFinite(retentionRate) ||
            retentionRate < 0 ||
            retentionRate > 1
        ) {
            throw new ValidationError("Invalid retention rate.");
        }

        let survival = 1;
        let clv = 0;

        for (
            let year = 1;
            year <= this.policy.forecastYears;
            year++
        ) {
            survival *= retentionRate;

            clv += (
                annualMargin * survival /
                Math.pow(
                    1 + this.policy.annualDiscountRate,
                    year
                )
            );
        }

        return money(clv);
    }

    calculateProfitability(customerId) {
        const customer = this.repository.customers.get(customerId);

        if (!customer) {
            throw new ValidationError("Unknown customer.");
        }

        const transactions =
            this.repository.getCustomerTransactions(customerId);

        const revenue = transactions.reduce(
            (sum, transaction) => sum + transaction.revenue,
            0
        );

        const operatingCosts = transactions.reduce(
            (sum, transaction) =>
                sum + transaction.productCost + transaction.serviceCost,
            0
        );

        const grossProfit = revenue - operatingCosts;
        const netProfit = grossProfit - customer.acquisitionCost;

        const margin = revenue > 0
            ? grossProfit / revenue * 100
            : 0;

        const churnProbability = this.calculateChurn(customerId);

        const elapsedDays = Math.max(
            1,
            daysBetween(this.analysisDate, customer.acquisitionDate)
        );

        const annualMargin = Math.max(
            0,
            grossProfit / (elapsedDays / 365)
        );

        const retention = Math.max(
            0.05,
            Math.min(0.95, 1 - churnProbability / 2)
        );

        return Object.freeze({
            customerId,
            revenue: money(revenue),
            operatingCosts: money(operatingCosts),
            grossProfit: money(grossProfit),
            acquisitionCost: customer.acquisitionCost,
            netProfit: money(netProfit),
            profitMargin: money(margin),
            averageOrderValue: money(
                transactions.length ? revenue / transactions.length : 0
            ),
            transactionCount: transactions.length,
            churnProbability,
            churnLevel: this.churnLevel(churnProbability),
            clv: this.calculateCLV(
                customerId,
                annualMargin,
                retention
            )
        });
    }

    generateReport() {
        const rfm = this.calculateRFM();

        const customerMetrics = new Map();

        const segmentTotals = new Map();

        for (const [customerId, rfmData] of rfm) {
            const metrics = this.calculateProfitability(customerId);

            customerMetrics.set(customerId, metrics);

            if (!segmentTotals.has(rfmData.segment)) {
                segmentTotals.set(rfmData.segment, {
                    customers: 0,
                    revenue: 0,
                    profit: 0
                });
            }

            const aggregate = segmentTotals.get(rfmData.segment);

            aggregate.customers++;
            aggregate.revenue += metrics.revenue;
            aggregate.profit += metrics.netProfit;
        }

        const customers = [...customerMetrics.values()];

        const report = {
            generatedAt: this.analysisDate.toISOString(),
            customerCount: customers.length,
            transactionCount: this.repository.transactions.size,
            revenue: money(
                customers.reduce((sum, item) => sum + item.revenue, 0)
            ),
            netProfit: money(
                customers.reduce((sum, item) => sum + item.netProfit, 0)
            ),
            customers: customers.map(metrics => ({
                ...metrics,
                rfm: rfm.get(metrics.customerId)
            })),
            segments: Object.fromEntries(
                [...segmentTotals.entries()].map(([name, data]) => [
                    name,
                    {
                        customers: data.customers,
                        revenue: money(data.revenue),
                        profit: money(data.profit)
                    }
                ])
            )
        };

        this.emit("report:generated", {
            customerCount: report.customerCount,
            revenue: report.revenue
        });

        return report;
    }
}

class AnalyticsApplication {
    constructor() {
        this.repository = new CustomerRepository();

        this.policy = new AnalyticsPolicy({
            inactivityDays: 90,
            annualDiscountRate: 0.10,
            forecastYears: 5
        });

        this.analysisDate = new Date("2026-12-08T00:00:00Z");

        this.engine = new CustomerAnalyticsEngine(
            this.repository,
            this.policy,
            this.analysisDate
        );

        this.engine.on("rfm:calculated", event => {
            process.stdout.write(
                `RFM calculated for ${event.customerCount} customers.\n`
            );
        });

        this.engine.on("report:generated", event => {
            process.stdout.write(
                `Report generated. Revenue: ${event.revenue}\n`
            );
        });
    }

    async loadSampleData() {
        const customerData = [
            ["C001", "Alpha", "2025-01-10", 100],
            ["C002", "Beta", "2025-03-15", 150],
            ["C003", "Gamma", "2025-06-20", 80],
            ["C004", "Delta", "2026-01-05", 120],
            ["C005", "Epsilon", "2026-07-01", 90],
            ["C006", "Zeta", "2026-09-01", 75],
            ["C007", "Eta", "2026-10-01", 60]
        ];

        const transactionData = [
            ["T001", "C001", "2026-10-10", 1200, 600, 80],
            ["T002", "C001", "2026-11-10", 1500, 700, 100],
            ["T003", "C001", "2026-12-01", 1800, 850, 120],
            ["T004", "C002", "2026-11-15", 900, 400, 50],
            ["T005", "C002", "2026-12-02", 1100, 500, 60],
            ["T006", "C003", "2026-06-10", 700, 350, 40],
            ["T007", "C003", "2026-07-15", 800, 400, 50],
            ["T008", "C004", "2026-11-20", 500, 200, 30],
            ["T009", "C005", "2026-12-05", 600, 250, 40],
            ["T010", "C006", "2026-10-15", 450, 180, 25]
        ];

        for (const [id, name, acquisitionDate, cost] of customerData) {
            this.repository.addCustomer(
                new Customer({
                    id,
                    name,
                    acquisitionDate,
                    acquisitionCost: cost
                })
            );
        }

        for (const [
            id,
            customerId,
            date,
            revenue,
            productCost,
            serviceCost
        ] of transactionData) {
            this.repository.addTransaction(
                new Transaction({
                    id,
                    customerId,
                    date,
                    revenue,
                    productCost,
                    serviceCost
                }),
                this.analysisDate
            );
        }
    }

    async saveReport(report) {
        const outputDirectory = path.resolve(
            process.cwd(),
            "customer_analytics_output"
        );

        await fs.mkdir(outputDirectory, {
            recursive: true,
            mode: 0o700
        });

        const outputFile = path.join(
            outputDirectory,
            "analytics_report.json"
        );

        const temporaryFile = `${outputFile}.tmp`;

        await fs.writeFile(
            temporaryFile,
            JSON.stringify(report, null, 2),
            {
                encoding: "utf8",
                mode: 0o600,
                flag: "w"
            }
        );

        await fs.rename(temporaryFile, outputFile);

        return outputFile;
    }

    async run() {
        await this.loadSampleData();

        const report = this.engine.generateReport();

        if (report.customerCount !== 7) {
            throw new AnalyticsError("Customer count validation failed.");
        }

        if (report.transactionCount !== 10) {
            throw new AnalyticsError("Transaction count validation failed.");
        }

        if (report.revenue !== 9550) {
            throw new AnalyticsError("Revenue reconciliation failed.");
        }

        const outputFile = await this.saveReport(report);

        console.log("\nCUSTOMER ANALYTICS REPORT");
        console.log(JSON.stringify(report, null, 2));
        console.log(`\nSaved report: ${outputFile}`);
    }
}

async function main() {
    const application = new AnalyticsApplication();

    try {
        await application.run();
    } catch (error) {
        console.error("Analytics execution failed:", error.message);
        process.exitCode = 1;
    }
}

if (require.main === module) {
    main();
}

module.exports = {
    Customer,
    Transaction,
    CustomerRepository,
    AnalyticsPolicy,
    CustomerAnalyticsEngine,
    AnalyticsApplication,
    Segment,
    ChurnLevel
};
