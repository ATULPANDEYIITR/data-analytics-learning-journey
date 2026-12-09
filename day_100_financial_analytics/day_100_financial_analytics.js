"use strict";

/**
 * Financial Analytics Event-Driven Engine
 *
 * Runtime: Node.js 18+
 * Dependencies: Node.js standard library only.
 *
 * Focus:
 * - Event-driven financial transaction processing
 * - Revenue recognition and cost classification
 * - Financial KPI evaluation
 * - Budget variance policies
 * - Cash flow monitoring
 * - Period closing and immutable reporting
 */

const { EventEmitter } = require("node:events");
const fs = require("node:fs/promises");
const path = require("node:path");
const crypto = require("node:crypto");

class FinancialError extends Error {
    constructor(message, code = "FINANCIAL_ERROR") {
        super(message);
        this.name = "FinancialError";
        this.code = code;
    }
}

const TransactionType = Object.freeze({
    REVENUE: "REVENUE",
    COGS: "COGS",
    OPEX: "OPEX",
    CASH_INFLOW: "CASH_INFLOW",
    CASH_OUTFLOW: "CASH_OUTFLOW"
});

const ALLOWED_TYPES = new Set(Object.values(TransactionType));

function toCents(value) {
    if (typeof value !== "number" || !Number.isFinite(value)) {
        throw new FinancialError("Amount must be a finite number.");
    }

    if (value <= 0 || value > 1_000_000_000_000) {
        throw new FinancialError("Amount is outside permitted limits.");
    }

    const cents = Math.round((value + Number.EPSILON) * 100);

    if (!Number.isSafeInteger(cents)) {
        throw new FinancialError("Amount exceeds safe integer precision.");
    }

    return cents;
}

function fromCents(cents) {
    return Number((cents / 100).toFixed(2));
}

function percentage(numerator, denominator) {
    if (denominator === 0) return 0;

    return Number(
        ((numerator / denominator) * 100).toFixed(2)
    );
}

function validatePeriod(period) {
    if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(period)) {
        throw new FinancialError("Period must use YYYY-MM.");
    }
}

class FinancialTransaction {
    constructor({
        id = crypto.randomUUID(),
        date,
        type,
        amount,
        department,
        description = ""
    }) {
        if (typeof id !== "string" || !id.trim()) {
            throw new FinancialError("Transaction ID is required.");
        }

        if (!date || Number.isNaN(Date.parse(date))) {
            throw new FinancialError("Invalid transaction date.");
        }

        if (!ALLOWED_TYPES.has(type)) {
            throw new FinancialError("Unsupported transaction category.");
        }

        if (typeof department !== "string" || !department.trim()) {
            throw new FinancialError("Department is required.");
        }

        if (typeof description !== "string" || description.length > 500) {
            throw new FinancialError("Invalid description.");
        }

        this.id = id;
        this.date = new Date(date).toISOString().slice(0, 10);
        this.period = this.date.slice(0, 7);
        this.type = type;
        this.amountCents = toCents(amount);
        this.department = department.trim();
        this.description = description.trim();

        Object.freeze(this);
    }
}

class Budget {
    constructor(period, revenue, cogs, opex) {
        validatePeriod(period);

        this.period = period;
        this.revenue = toCents(revenue);
        this.cogs = toCents(cogs);
        this.opex = toCents(opex);

        Object.freeze(this);
    }
}

class VariancePolicy {
    constructor() {
        this.rules = new Map([
            ["revenue", { higherIsBetter: true }],
            ["grossProfit", { higherIsBetter: true }],
            ["operatingProfit", { higherIsBetter: true }],
            ["cogs", { higherIsBetter: false }],
            ["opex", { higherIsBetter: false }]
        ]);
    }

    evaluate(name, actual, budget) {
        const policy = this.rules.get(name);

        if (!policy) {
            throw new FinancialError(`Unknown KPI policy: ${name}`);
        }

        const difference = actual - budget;

        const favorable = policy.higherIsBetter
            ? difference >= 0
            : difference <= 0;

        return Object.freeze({
            actual: fromCents(actual),
            budget: fromCents(budget),
            variance: fromCents(difference),
            variancePercentage: budget === 0
                ? null
                : percentage(difference, Math.abs(budget)),
            favorable
        });
    }
}

class FinancialAnalyticsEngine extends EventEmitter {
    #transactions = new Map();
    #budgets = new Map();
    #closedPeriods = new Set();
    #policy = new VariancePolicy();

    constructor() {
        super();

        this.on("transaction.accepted", transaction => {
            this.emit("audit", {
                action: "TRANSACTION_ACCEPTED",
                transactionId: transaction.id,
                timestamp: new Date().toISOString()
            });
        });

        this.on("period.closed", period => {
            this.emit("audit", {
                action: "PERIOD_CLOSED",
                period,
                timestamp: new Date().toISOString()
            });
        });
    }

    addBudget(budget) {
        if (!(budget instanceof Budget)) {
            throw new FinancialError("A valid Budget instance is required.");
        }

        if (this.#budgets.has(budget.period)) {
            throw new FinancialError("Budget already exists.");
        }

        if (this.#closedPeriods.has(budget.period)) {
            throw new FinancialError("Period is closed.");
        }

        this.#budgets.set(budget.period, budget);
    }

    addTransaction(transaction) {
        if (!(transaction instanceof FinancialTransaction)) {
            throw new FinancialError("Invalid transaction object.");
        }

        if (this.#transactions.has(transaction.id)) {
            throw new FinancialError("Duplicate transaction ID.");
        }

        if (this.#closedPeriods.has(transaction.period)) {
            throw new FinancialError("Cannot modify a closed period.");
        }

        this.#transactions.set(transaction.id, transaction);

        this.emit("transaction.accepted", transaction);
    }

    addBatch(transactions) {
        if (!Array.isArray(transactions) || transactions.length === 0) {
            throw new FinancialError("Batch must contain transactions.");
        }

        const identifiers = new Set();

        for (const transaction of transactions) {
            if (!(transaction instanceof FinancialTransaction)) {
                throw new FinancialError("Invalid batch record.");
            }

            if (
                identifiers.has(transaction.id) ||
                this.#transactions.has(transaction.id)
            ) {
                throw new FinancialError("Duplicate transaction in batch.");
            }

            if (this.#closedPeriods.has(transaction.period)) {
                throw new FinancialError("Batch contains a closed period.");
            }

            identifiers.add(transaction.id);
        }

        // Commit only after every record passes validation.
        for (const transaction of transactions) {
            this.#transactions.set(transaction.id, transaction);
        }

        for (const transaction of transactions) {
            this.emit("transaction.accepted", transaction);
        }
    }

    getPeriodTransactions(period) {
        validatePeriod(period);

        return [...this.#transactions.values()].filter(
            transaction => transaction.period === period
        );
    }

    calculate(period) {
        const transactions = this.getPeriodTransactions(period);

        const totals = new Map(
            [...ALLOWED_TYPES].map(type => [type, 0])
        );

        const departments = new Map();

        for (const transaction of transactions) {
            totals.set(
                transaction.type,
                totals.get(transaction.type) + transaction.amountCents
            );

            if (!departments.has(transaction.department)) {
                departments.set(transaction.department, {
                    revenue: 0,
                    cogs: 0,
                    opex: 0
                });
            }

            const department = departments.get(transaction.department);

            if (transaction.type === TransactionType.REVENUE) {
                department.revenue += transaction.amountCents;
            } else if (transaction.type === TransactionType.COGS) {
                department.cogs += transaction.amountCents;
            } else if (transaction.type === TransactionType.OPEX) {
                department.opex += transaction.amountCents;
            }
        }

        const revenue = totals.get(TransactionType.REVENUE);
        const cogs = totals.get(TransactionType.COGS);
        const opex = totals.get(TransactionType.OPEX);

        const grossProfit = revenue - cogs;
        const operatingProfit = grossProfit - opex;

        const cashInflow = totals.get(TransactionType.CASH_INFLOW);
        const cashOutflow = totals.get(TransactionType.CASH_OUTFLOW);

        const departmentReport = Object.fromEntries(
            [...departments.entries()].map(([name, values]) => [
                name,
                Object.freeze({
                    revenue: fromCents(values.revenue),
                    grossProfit: fromCents(
                        values.revenue - values.cogs
                    ),
                    operatingProfit: fromCents(
                        values.revenue - values.cogs - values.opex
                    )
                })
            ])
        );

        return Object.freeze({
            period,
            transactionCount: transactions.length,
            revenue: fromCents(revenue),
            cogs: fromCents(cogs),
            grossProfit: fromCents(grossProfit),
            grossMargin: percentage(grossProfit, revenue),
            operatingExpenses: fromCents(opex),
            operatingProfit: fromCents(operatingProfit),
            operatingMargin: percentage(operatingProfit, revenue),
            netMargin: percentage(operatingProfit, revenue),
            cashInflow: fromCents(cashInflow),
            cashOutflow: fromCents(cashOutflow),
            netCashFlow: fromCents(cashInflow - cashOutflow),
            departments: departmentReport
        });
    }

    analyzeBudget(period) {
        const budget = this.#budgets.get(period);

        if (!budget) {
            throw new FinancialError("Budget not found.");
        }

        const metrics = this.calculate(period);

        const actual = {
            revenue: toCents(metrics.revenue),
            cogs: toCents(metrics.cogs),
            opex: toCents(metrics.operatingExpenses),
            grossProfit: toCents(metrics.grossProfit),
            operatingProfit: toCents(metrics.operatingProfit)
        };

        const planned = {
            revenue: budget.revenue,
            cogs: budget.cogs,
            opex: budget.opex,
            grossProfit: budget.revenue - budget.cogs,
            operatingProfit: budget.revenue - budget.cogs - budget.opex
        };

        return Object.freeze(
            Object.fromEntries(
                Object.keys(actual).map(key => [
                    key,
                    this.#policy.evaluate(
                        key,
                        actual[key],
                        planned[key]
                    )
                ])
            )
        );
    }

    closePeriod(period) {
        validatePeriod(period);

        if (this.#closedPeriods.has(period)) {
            throw new FinancialError("Period already closed.");
        }

        if (!this.#budgets.has(period)) {
            throw new FinancialError("Cannot close without a budget.");
        }

        const report = this.calculate(period);

        this.#closedPeriods.add(period);
        this.emit("period.closed", period);

        return report;
    }

    isClosed(period) {
        return this.#closedPeriods.has(period);
    }

    async exportReport(period, destination) {
        const report = {
            metrics: this.calculate(period),
            variance: this.analyzeBudget(period),
            generatedAt: new Date().toISOString()
        };

        const directory = path.dirname(destination);
        await fs.mkdir(directory, { recursive: true });

        const temporary = `${destination}.${crypto.randomUUID()}.tmp`;

        try {
            await fs.writeFile(
                temporary,
                JSON.stringify(report, null, 2),
                { encoding: "utf8", flag: "wx" }
            );

            await fs.rename(temporary, destination);
        } catch (error) {
            await fs.rm(temporary, { force: true });
            throw error;
        }

        return destination;
    }
}

async function main() {
    const engine = new FinancialAnalyticsEngine();

    engine.on("audit", event => {
        console.log("[AUDIT]", JSON.stringify(event));
    });

    const transactions = [
        new FinancialTransaction({
            id: "TX001",
            date: "2026-12-02",
            type: TransactionType.REVENUE,
            amount: 500000,
            department: "Sales"
        }),
        new FinancialTransaction({
            id: "TX002",
            date: "2026-12-03",
            type: TransactionType.REVENUE,
            amount: 300000,
            department: "Sales"
        }),
        new FinancialTransaction({
            id: "TX003",
            date: "2026-12-04",
            type: TransactionType.COGS,
            amount: 320000,
            department: "Operations"
        }),
        new FinancialTransaction({
            id: "TX004",
            date: "2026-12-05",
            type: TransactionType.OPEX,
            amount: 110000,
            department: "Administration"
        }),
        new FinancialTransaction({
            id: "TX005",
            date: "2026-12-06",
            type: TransactionType.CASH_INFLOW,
            amount: 650000,
            department: "Treasury"
        }),
        new FinancialTransaction({
            id: "TX006",
            date: "2026-12-07",
            type: TransactionType.CASH_OUTFLOW,
            amount: 390000,
            department: "Treasury"
        })
    ];

    engine.addBudget(
        new Budget("2026-12", 850000, 340000, 120000)
    );

    engine.addBatch(transactions);

    console.log("\nFINANCIAL PERFORMANCE");
    console.table(engine.calculate("2026-12"));

    console.log("\nBUDGET VARIANCE");
    console.table(engine.analyzeBudget("2026-12"));

    console.log("\nPERIOD CLOSE");
    const closingReport = engine.closePeriod("2026-12");
    console.log(JSON.stringify(closingReport, null, 2));

    try {
        engine.addTransaction(
            new FinancialTransaction({
                id: "TX007",
                date: "2026-12-20",
                type: TransactionType.REVENUE,
                amount: 10000,
                department: "Sales"
            })
        );
    } catch (error) {
        if (error instanceof FinancialError) {
            console.log("Expected rejection:", error.message);
        } else {
            throw error;
        }
    }

    console.log("\nAll financial processing completed.");
}

main().catch(error => {
    console.error("Financial engine failure:", error.message);
    process.exitCode = 1;
});
