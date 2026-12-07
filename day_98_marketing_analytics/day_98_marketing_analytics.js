"use strict";

const { EventEmitter } = require("node:events");
const fs = require("node:fs/promises");
const path = require("node:path");
const { randomUUID } = require("node:crypto");

const CHANNELS = new Set([
    "Search",
    "Social",
    "Email",
    "Display",
    "Affiliate"
]);

const REVIEWABLE_SEGMENTS = new Set([
    "High Value",
    "Regular",
    "New",
    "Inactive"
]);

class ValidationError extends Error {
    constructor(message) {
        super(message);
        this.name = "ValidationError";
    }
}

class Campaign {
    constructor(data) {
        const required = [
            "campaignId", "name", "channel", "spend",
            "impressions", "clicks", "conversions", "revenue"
        ];

        for (const field of required) {
            if (data[field] === undefined || data[field] === null) {
                throw new ValidationError(`Missing field: ${field}`);
            }
        }

        if (!String(data.campaignId).trim()) {
            throw new ValidationError("Campaign ID is required");
        }

        if (!CHANNELS.has(data.channel)) {
            throw new ValidationError("Unsupported marketing channel");
        }

        for (const field of [
            "spend", "impressions", "clicks",
            "conversions", "revenue"
        ]) {
            if (!Number.isFinite(data[field]) || data[field] < 0) {
                throw new ValidationError(`Invalid ${field}`);
            }
        }

        if (
            !Number.isInteger(data.impressions) ||
            !Number.isInteger(data.clicks) ||
            !Number.isInteger(data.conversions)
        ) {
            throw new ValidationError("Campaign counts must be integers");
        }

        if (data.clicks > data.impressions) {
            throw new ValidationError("Clicks exceed impressions");
        }

        if (data.conversions > data.clicks) {
            throw new ValidationError("Conversions exceed clicks");
        }

        this.campaignId = data.campaignId;
        this.name = data.name;
        this.channel = data.channel;
        this.spend = data.spend;
        this.impressions = data.impressions;
        this.clicks = data.clicks;
        this.conversions = data.conversions;
        this.revenue = data.revenue;

        Object.freeze(this);
    }
}

class Customer {
    constructor(data) {
        if (!data.customerId || !String(data.customerId).trim()) {
            throw new ValidationError("Customer ID is required");
        }

        if (!Number.isInteger(data.age) || data.age < 18 || data.age > 120) {
            throw new ValidationError("Invalid customer age");
        }

        for (const field of [
            "totalPurchases",
            "lifetimeValue",
            "lastPurchaseDays",
            "acquisitionCost"
        ]) {
            if (!Number.isFinite(data[field]) || data[field] < 0) {
                throw new ValidationError(`Invalid customer ${field}`);
            }
        }

        Object.assign(this, data);
        Object.freeze(this);
    }
}

class MarketingAnalytics extends EventEmitter {
    #campaigns = new Map();
    #customers = new Map();
    #touchpoints = new Map();
    #results = new Map();

    constructor() {
        super();
        this.setMaxListeners(50);
    }

    registerCampaign(data) {
        const campaign = new Campaign(data);

        if (this.#campaigns.has(campaign.campaignId)) {
            throw new ValidationError("Duplicate campaign ID");
        }

        this.#campaigns.set(campaign.campaignId, campaign);
        this.emit("campaign:registered", campaign);

        return campaign;
    }

    registerCustomer(data) {
        const customer = new Customer(data);

        if (this.#customers.has(customer.customerId)) {
            throw new ValidationError("Duplicate customer ID");
        }

        this.#customers.set(customer.customerId, customer);
        this.emit("customer:registered", customer);

        return customer;
    }

    addTouchpoint(data) {
        const {
            customerId,
            campaignId,
            day,
            converted = false
        } = data;

        if (!this.#customers.has(customerId)) {
            throw new ValidationError("Unknown customer");
        }

        if (!this.#campaigns.has(campaignId)) {
            throw new ValidationError("Unknown campaign");
        }

        if (!Number.isInteger(day) || day < 0) {
            throw new ValidationError("Invalid touchpoint day");
        }

        if (typeof converted !== "boolean") {
            throw new ValidationError("Conversion flag must be boolean");
        }

        if (converted) {
            const alreadyConverted = this.#touchpoints.get(customerId)
                ?.some(item => item.converted);

            if (alreadyConverted) {
                throw new ValidationError("Duplicate conversion event");
            }
        }

        const event = Object.freeze({
            customerId,
            campaignId,
            day,
            converted
        });

        if (!this.#touchpoints.has(customerId)) {
            this.#touchpoints.set(customerId, []);
        }

        this.#touchpoints.get(customerId).push(event);
        this.emit("touchpoint:recorded", event);

        return event;
    }

    calculateCampaign(campaign) {
        const divide = (a, b) => b === 0 ? 0 : a / b;

        return Object.freeze({
            campaignId: campaign.campaignId,
            ctr: divide(
                campaign.clicks,
                campaign.impressions
            ) * 100,
            conversionRate: divide(
                campaign.conversions,
                campaign.clicks
            ) * 100,
            cpc: divide(campaign.spend, campaign.clicks),
            cpa: divide(campaign.spend, campaign.conversions),
            roas: divide(campaign.revenue, campaign.spend),
            profit: campaign.revenue - campaign.spend
        });
    }

    analyzeCampaigns() {
        const results = [];

        for (const campaign of this.#campaigns.values()) {
            const metrics = this.calculateCampaign(campaign);

            this.#results.set(campaign.campaignId, metrics);
            results.push(metrics);

            this.emit("campaign:analyzed", metrics);
        }

        return results.sort(
            (a, b) => b.roas - a.roas || b.profit - a.profit
        );
    }

    calculatePortfolio() {
        const campaigns = [...this.#campaigns.values()];

        const totals = campaigns.reduce((result, campaign) => {
            result.spend += campaign.spend;
            result.revenue += campaign.revenue;
            result.impressions += campaign.impressions;
            result.clicks += campaign.clicks;
            result.conversions += campaign.conversions;
            return result;
        }, {
            spend: 0,
            revenue: 0,
            impressions: 0,
            clicks: 0,
            conversions: 0
        });

        const divide = (a, b) => b === 0 ? 0 : a / b;

        return Object.freeze({
            ...totals,
            ctr: divide(totals.clicks, totals.impressions) * 100,
            conversionRate: divide(
                totals.conversions,
                totals.clicks
            ) * 100,
            roas: divide(totals.revenue, totals.spend),
            blendedCAC: divide(totals.spend, totals.conversions),
            profit: totals.revenue - totals.spend
        });
    }

    segmentCustomers() {
        const segments = new Map(
            [...REVIEWABLE_SEGMENTS].map(segment => [segment, []])
        );

        for (const customer of this.#customers.values()) {
            let segment;

            if (customer.lastPurchaseDays > 180) {
                segment = "Inactive";
            } else if (customer.totalPurchases === 0) {
                segment = "New";
            } else if (customer.lifetimeValue >= 50000) {
                segment = "High Value";
            } else {
                segment = "Regular";
            }

            segments.get(segment).push(customer.customerId);
        }

        return Object.fromEntries(segments);
    }

    attributeConversions() {
        const attribution = new Map();

        for (const [customerId, events] of this.#touchpoints) {
            const conversion = events
                .filter(event => event.converted)
                .sort((a, b) => a.day - b.day)[0];

            if (!conversion) continue;

            const eligible = events
                .filter(event =>
                    !event.converted && event.day <= conversion.day
                )
                .sort((a, b) => b.day - a.day);

            if (eligible.length === 0) continue;

            const campaignId = eligible[0].campaignId;

            attribution.set(
                campaignId,
                (attribution.get(campaignId) || 0) + 1
            );
        }

        this.emit(
            "attribution:calculated",
            Object.fromEntries(attribution)
        );

        return Object.fromEntries(attribution);
    }

    recommendation(metrics) {
        if (metrics.roas >= 4 && metrics.conversionRate >= 3) {
            return "Scale";
        }

        if (metrics.roas >= 2) {
            return "Maintain";
        }

        if (metrics.roas >= 1) {
            return "Optimize";
        }

        return "Investigate";
    }

    async exportReport(directory = "marketing_output") {
        const metrics = this.analyzeCampaigns();

        const report = {
            reportId: randomUUID(),
            generatedAt: new Date().toISOString(),
            portfolio: this.calculatePortfolio(),
            campaigns: metrics.map(metric => ({
                ...metric,
                recommendation: this.recommendation(metric)
            })),
            segments: this.segmentCustomers(),
            attribution: this.attributeConversions()
        };

        await fs.mkdir(directory, { recursive: true });

        const destination = path.join(directory, "marketing_report.json");
        const temporary = `${destination}.${randomUUID()}.tmp`;

        try {
            await fs.writeFile(
                temporary,
                JSON.stringify(report, null, 2),
                { encoding: "utf8", flag: "wx", mode: 0o600 }
            );

            await fs.rename(temporary, destination);
        } catch (error) {
            await fs.rm(temporary, { force: true }).catch(() => {});
            throw error;
        }

        this.emit("report:exported", destination);

        return report;
    }
}

function runAssertions() {
    const analytics = new MarketingAnalytics();

    analytics.on("campaign:registered", campaign => {
        console.log(`Registered: ${campaign.campaignId}`);
    });

    analytics.on("campaign:analyzed", metric => {
        console.log(
            `Analyzed ${metric.campaignId}: ROAS ${metric.roas.toFixed(2)}`
        );
    });

    const campaigns = [
        {
            campaignId: "C001",
            name: "Search Brand",
            channel: "Search",
            spend: 20000,
            impressions: 100000,
            clicks: 8000,
            conversions: 480,
            revenue: 120000
        },
        {
            campaignId: "C002",
            name: "Social Awareness",
            channel: "Social",
            spend: 30000,
            impressions: 300000,
            clicks: 6000,
            conversions: 180,
            revenue: 75000
        },
        {
            campaignId: "C003",
            name: "Email Retention",
            channel: "Email",
            spend: 5000,
            impressions: 50000,
            clicks: 7500,
            conversions: 900,
            revenue: 90000
        },
        {
            campaignId: "C004",
            name: "Display Retargeting",
            channel: "Display",
            spend: 15000,
            impressions: 200000,
            clicks: 5000,
            conversions: 250,
            revenue: 60000
        }
    ];

    for (const campaign of campaigns) {
        analytics.registerCampaign(campaign);
    }

    const customers = [
        ["U001", 28, "Delhi", 8, 75000, 10, 1500],
        ["U002", 35, "Mumbai", 3, 18000, 30, 2200],
        ["U003", 22, "Lucknow", 0, 0, 0, 0],
        ["U004", 45, "Pune", 12, 95000, 210, 1200]
    ];

    for (const [
        customerId, age, location, totalPurchases,
        lifetimeValue, lastPurchaseDays, acquisitionCost
    ] of customers) {
        analytics.registerCustomer({
            customerId,
            age,
            location,
            totalPurchases,
            lifetimeValue,
            lastPurchaseDays,
            acquisitionCost
        });
    }

    analytics.addTouchpoint({
        customerId: "U001",
        campaignId: "C001",
        day: 1
    });

    analytics.addTouchpoint({
        customerId: "U001",
        campaignId: "C003",
        day: 3
    });

    analytics.addTouchpoint({
        customerId: "U001",
        campaignId: "C003",
        day: 5,
        converted: true
    });

    analytics.addTouchpoint({
        customerId: "U002",
        campaignId: "C002",
        day: 2
    });

    analytics.addTouchpoint({
        customerId: "U002",
        campaignId: "C004",
        day: 4,
        converted: true
    });

    const results = analytics.analyzeCampaigns();
    const portfolio = analytics.calculatePortfolio();

    console.log("\nCAMPAIGN RANKING");
    console.table(results);

    console.log("\nPORTFOLIO");
    console.table([portfolio]);

    console.log("\nCUSTOMER SEGMENTS");
    console.log(analytics.segmentCustomers());

    console.log("\nATTRIBUTION");
    console.log(analytics.attributeConversions());

    console.assert(results.length === 4);
    console.assert(portfolio.spend === 70000);
    console.assert(portfolio.revenue === 345000);
    console.assert(portfolio.roas === 4.928571428571429);

    try {
        analytics.registerCampaign(campaigns[0]);
    } catch (error) {
        console.log("Expected validation:", error.message);
    }

    return analytics;
}

async function main() {
    const analytics = runAssertions();

    await analytics.exportReport();

    console.log("\nMarketing analytics completed.");
}

main().catch(error => {
    console.error("Execution failed:", error.message);
    process.exitCode = 1;
});
