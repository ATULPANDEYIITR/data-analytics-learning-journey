'use strict';

/**
 * COHORT ANALYSIS EVENT ENGINE
 *
 * Event-driven cohort construction and analytical processing.
 * Runtime: Node.js 18+
 * Dependencies: Node.js standard library only.
 */

const fs = require('node:fs/promises');
const path = require('node:path');
const { EventEmitter } = require('node:events');

class ValidationError extends Error {
    constructor(message) {
        super(message);
        this.name = 'ValidationError';
    }
}

class AnalysisError extends Error {
    constructor(message) {
        super(message);
        this.name = 'AnalysisError';
    }
}

const EventType = Object.freeze({
    SIGNUP: 'signup',
    ACTIVITY: 'activity',
    PURCHASE: 'purchase',
    REFUND: 'refund'
});

function parseDate(value) {
    if (!(value instanceof Date) && typeof value !== 'string') {
        throw new ValidationError('Date must be a Date or ISO string.');
    }

    const date = new Date(value);

    if (Number.isNaN(date.getTime())) {
        throw new ValidationError(`Invalid date: ${value}`);
    }

    return date;
}

function monthIndex(value) {
    return value.getUTCFullYear() * 12 + value.getUTCMonth();
}

function monthLabel(value) {
    return value.toISOString().slice(0, 7);
}

function monthOffset(start, end) {
    return monthIndex(end) - monthIndex(start);
}

function round(value, digits = 2) {
    const factor = 10 ** digits;
    return Math.round((value + Number.EPSILON) * factor) / factor;
}

class CohortStore extends EventEmitter {
    constructor() {
        super();
        this.customers = new Map();
        this.events = new Map();
        this.cohorts = new Map();
        this.activities = new Map();
        this.revenues = new Map();
        this.revision = 0;
    }

    registerCustomer(customer) {
        if (!customer || typeof customer.id !== 'string' ||
            !customer.id.trim()) {
            throw new ValidationError('Valid customer ID is required.');
        }

        if (this.customers.has(customer.id)) {
            throw new ValidationError('Customer already exists.');
        }

        if (typeof customer.channel !== 'string' ||
            !customer.channel.trim()) {
            throw new ValidationError('Acquisition channel is required.');
        }

        const acquisitionDate = parseDate(customer.acquisitionDate);

        const record = Object.freeze({
            id: customer.id,
            channel: customer.channel.trim(),
            acquisitionDate
        });

        this.customers.set(record.id, record);

        const cohort = monthLabel(acquisitionDate);

        if (!this.cohorts.has(cohort)) {
            this.cohorts.set(cohort, new Set());
        }

        this.cohorts.get(cohort).add(record.id);

        this.revision++;

        this.emit('customerRegistered', {
            customerId: record.id,
            cohort
        });

        return record;
    }

    appendEvent(event) {
        if (!event || typeof event.id !== 'string' ||
            !event.id.trim()) {
            throw new ValidationError('Event ID is required.');
        }

        if (this.events.has(event.id)) {
            throw new ValidationError('Duplicate event ID.');
        }

        const customer = this.customers.get(event.customerId);

        if (!customer) {
            throw new ValidationError('Unknown customer.');
        }

        if (!Object.values(EventType).includes(event.type)) {
            throw new ValidationError('Unsupported event type.');
        }

        const eventDate = parseDate(event.date);
        const amount = event.amount ?? 0;

        if (!Number.isFinite(amount) || amount < 0) {
            throw new ValidationError('Invalid monetary amount.');
        }

        if (eventDate < customer.acquisitionDate) {
            throw new ValidationError('Event predates acquisition.');
        }

        if (event.type === EventType.PURCHASE && amount <= 0) {
            throw new ValidationError('Purchase must have positive value.');
        }

        if (event.type !== EventType.PURCHASE &&
            event.type !== EventType.REFUND && amount !== 0) {
            throw new ValidationError(
                'Non-financial events cannot have an amount.'
            );
        }

        if (event.type === EventType.REFUND && amount <= 0) {
            throw new ValidationError('Refund must be positive.');
        }

        const record = Object.freeze({
            id: event.id,
            customerId: event.customerId,
            type: event.type,
            date: eventDate,
            amount
        });

        this.events.set(record.id, record);
        this.revision++;

        this.emit('eventRecorded', record);

        return record;
    }

    snapshot() {
        return Object.freeze({
            revision: this.revision,
            customers: new Map(this.customers),
            events: new Map(this.events),
            cohorts: new Map(
                [...this.cohorts].map(
                    ([key, value]) => [key, new Set(value)]
                )
            )
        });
    }
}

class CohortEngine {
    constructor(store) {
        if (!(store instanceof CohortStore)) {
            throw new ValidationError('A valid CohortStore is required.');
        }

        this.store = store;
        this.cache = null;
        this.cacheRevision = -1;

        store.on('eventRecorded', () => {
            this.invalidate();
        });

        store.on('customerRegistered', () => {
            this.invalidate();
        });
    }

    invalidate() {
        this.cache = null;
        this.cacheRevision = -1;
    }

    calculate() {
        if (this.cache &&
            this.cacheRevision === this.store.revision) {
            return this.cache;
        }

        const snapshot = this.store.snapshot();

        const periods = new Map();
        const active = new Map();
        const revenue = new Map();

        let maximumPeriod = 0;

        for (const event of snapshot.events.values()) {
            const customer = snapshot.customers.get(event.customerId);
            const cohort = monthLabel(customer.acquisitionDate);
            const period = monthOffset(
                customer.acquisitionDate,
                event.date
            );

            maximumPeriod = Math.max(maximumPeriod, period);

            if (!periods.has(cohort)) periods.set(cohort, new Map());
            if (!active.has(cohort)) active.set(cohort, new Map());
            if (!revenue.has(cohort)) revenue.set(cohort, new Map());

            if (event.type === EventType.ACTIVITY ||
                event.type === EventType.PURCHASE) {
                if (!active.get(cohort).has(period)) {
                    active.get(cohort).set(period, new Set());
                }

                active.get(cohort).get(period).add(event.customerId);
            }

            if (event.type === EventType.PURCHASE ||
                event.type === EventType.REFUND) {
                const current = revenue.get(cohort).get(period) || 0;

                const adjustment = event.type === EventType.PURCHASE
                    ? event.amount
                    : -event.amount;

                revenue.get(cohort).set(
                    period,
                    current + adjustment
                );
            }
        }

        for (const [cohort, members] of snapshot.cohorts) {
            const cohortDate = parseDate(`${cohort}-01`);
            const lastPeriod = Math.max(
                0,
                maximumPeriod - monthIndex(cohortDate) +
                monthIndex(parseDate('1970-01-01'))
            );

            const actualLatest = Math.max(
                0,
                ...[...snapshot.events.values()]
                    .filter(event => {
                        const customer = snapshot.customers.get(
                            event.customerId
                        );
                        return monthLabel(customer.acquisitionDate) === cohort;
                    })
                    .map(event => monthOffset(
                        cohortDate, event.date
                    ))
            );

            const row = new Map();

            for (let period = 0; period <= actualLatest; period++) {
                const users = active.get(cohort)?.get(period) || new Set();

                row.set(period, {
                    cohortSize: members.size,
                    activeCustomers: users.size,
                    retentionRate: round(
                        users.size / members.size * 100
                    ),
                    revenue: round(
                        revenue.get(cohort)?.get(period) || 0
                    ),
                    revenuePerCustomer: round(
                        (revenue.get(cohort)?.get(period) || 0) /
                        members.size
                    )
                });
            }

            periods.set(cohort, row);
        }

        const result = Object.freeze({
            revision: snapshot.revision,
            cohortCount: snapshot.cohorts.size,
            retention: periods
        });

        this.cache = result;
        this.cacheRevision = snapshot.revision;

        return result;
    }

    retentionTable() {
        const result = this.calculate();
        const table = [];

        for (const [cohort, periods] of result.retention) {
            const row = { cohort };

            for (const [period, metrics] of periods) {
                row[`M${period}`] = metrics.retentionRate;
            }

            table.push(row);
        }

        return table;
    }

    revenueTable() {
        const result = this.calculate();
        const table = [];

        for (const [cohort, periods] of result.retention) {
            const row = { cohort };

            for (const [period, metrics] of periods) {
                row[`M${period}`] = metrics.revenue;
            }

            table.push(row);
        }

        return table;
    }

    channelReport() {
        const customers = this.store.customers;
        const events = this.store.events;

        const channels = new Map();

        for (const customer of customers.values()) {
            if (!channels.has(customer.channel)) {
                channels.set(customer.channel, {
                    customers: new Set(),
                    revenue: 0,
                    active: new Set()
                });
            }

            channels.get(customer.channel).customers.add(customer.id);
        }

        for (const event of events.values()) {
            const customer = customers.get(event.customerId);
            const group = channels.get(customer.channel);

            if (event.type === EventType.PURCHASE) {
                group.revenue += event.amount;
            }

            if (event.type === EventType.REFUND) {
                group.revenue -= event.amount;
            }

            if (event.type === EventType.ACTIVITY ||
                event.type === EventType.PURCHASE) {
                group.active.add(event.customerId);
            }
        }

        return [...channels].map(([channel, data]) => {
            const size = data.customers.size;

            return {
                channel,
                customers: size,
                activeCustomers: data.active.size,
                retentionPercentage: round(
                    data.active.size / size * 100
                ),
                netRevenue: round(data.revenue),
                revenuePerCustomer: round(data.revenue / size)
            };
        });
    }

    async exportCSV(filename) {
        const rows = this.retentionTable();

        if (!rows.length) {
            throw new AnalysisError('No cohort records available.');
        }

        const columns = [
            'cohort',
            ...new Set(rows.flatMap(row =>
                Object.keys(row).filter(key => key !== 'cohort')
            ))
        ];

        const escape = value => {
            const text = String(value ?? '');
            return `"${text.replaceAll('"', '""')}"`;
        };

        const output = [
            columns.map(escape).join(','),
            ...rows.map(row =>
                columns.map(column => escape(row[column])).join(',')
            )
        ].join('\n');

        const target = path.resolve(filename);

        await fs.mkdir(path.dirname(target), { recursive: true });
        await fs.writeFile(target, output, {
            encoding: 'utf8',
            mode: 0o600
        });

        return target;
    }
}

function generateDemoData(store) {
    const dates = [
        '2026-01-05', '2026-01-12', '2026-01-20',
        '2026-02-04', '2026-02-14', '2026-02-22',
        '2026-03-03', '2026-03-11', '2026-03-19',
        '2026-03-25', '2026-04-02', '2026-04-13'
    ];

    const channels = ['Organic', 'Paid Search', 'Referral'];
    let eventNumber = 1;

    dates.forEach((date, index) => {
        const customerId = `C${String(index + 1).padStart(4, '0')}`;

        store.registerCustomer({
            id: customerId,
            acquisitionDate: date,
            channel: channels[index % channels.length]
        });

        store.appendEvent({
            id: `E${eventNumber++}`,
            customerId,
            type: EventType.PURCHASE,
            date,
            amount: 100 + index * 25
        });

        for (let period = 1; period <= 3; period++) {
            if ((index + period) % 3 === 0) continue;

            const activityDate = new Date(`${date}T00:00:00.000Z`);
            activityDate.setUTCMonth(
                activityDate.getUTCMonth() + period
            );

            const isoDate = activityDate.toISOString().slice(0, 10);

            store.appendEvent({
                id: `E${eventNumber++}`,
                customerId,
                type: EventType.ACTIVITY,
                date: isoDate
            });

            if ((index + period) % 2 === 0) {
                store.appendEvent({
                    id: `E${eventNumber++}`,
                    customerId,
                    type: EventType.PURCHASE,
                    date: isoDate,
                    amount: 75 + period * 20
                });
            }
        }
    });
}

async function main() {
    const store = new CohortStore();

    store.on('customerRegistered', event => {
        console.log(
            `Registered ${event.customerId} in ${event.cohort}`
        );
    });

    store.on('eventRecorded', event => {
        if (event.type === EventType.REFUND) {
            console.log(`Refund recorded: ${event.id}`);
        }
    });

    generateDemoData(store);

    const engine = new CohortEngine(store);

    console.log('\nRETENTION MATRIX');
    console.table(engine.retentionTable());

    console.log('\nREVENUE MATRIX');
    console.table(engine.revenueTable());

    console.log('\nCHANNEL PERFORMANCE');
    console.table(engine.channelReport());

    const filename = await engine.exportCSV(
        'reports/javascript_cohort_retention.csv'
    );

    console.log(`CSV exported: ${filename}`);

    // Demonstrate cache invalidation following a new event.
    const before = engine.calculate();

    store.appendEvent({
        id: 'E99999',
        customerId: 'C0001',
        type: EventType.ACTIVITY,
        date: '2026-05-10'
    });

    const after = engine.calculate();

    if (before.revision === after.revision) {
        throw new AnalysisError('Cache invalidation failed.');
    }

    console.log('Event processing and cache invalidation verified.');
}

main().catch(error => {
    console.error(`${error.name}: ${error.message}`);
    process.exitCode = 1;
});
