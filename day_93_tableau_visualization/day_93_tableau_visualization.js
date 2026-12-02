'use strict';

/*
 * Tableau Visualization Analytics
 *
 * Node.js standard-library implementation.
 * Demonstrates:
 * - Data transformation and aggregation
 * - Event-driven filters
 * - Seven visualization specifications
 * - Interactive HTML/SVG reporting
 * - Asynchronous report generation
 * - Input validation and error handling
 */

const fs = require('node:fs/promises');
const path = require('node:path');
const crypto = require('node:crypto');
const EventEmitter = require('node:events');

const MONTHS = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

const REGIONS = {
    North: [28.6139, 77.2090],
    South: [12.9716, 77.5946],
    East: [22.5726, 88.3639],
    West: [19.0760, 72.8777],
    Central: [26.8467, 80.9462]
};

const CATEGORIES = ['Technology', 'Furniture', 'Office Supplies'];

function assert(condition, message) {
    if (!condition) {
        throw new Error(message);
    }
}

function escapeHtml(value) {
    return String(value).replace(/[&<>"']/g, character => ({
        '&': '&amp;',
        '<': '&lt;',
        '>': '&gt;',
        '"': '&quot;',
        "'": '&#39;'
    })[character]);
}

// --------------------------------------------------
// 1. DATA GENERATION
// --------------------------------------------------

function generateDataset(seed = 42) {
    let state = seed >>> 0;

    function random() {
        state = (1664525 * state + 1013904223) >>> 0;
        return state / 4294967296;
    }

    const records = [];

    for (const [region, coordinates] of Object.entries(REGIONS)) {
        for (const month of MONTHS) {
            for (const category of CATEGORIES) {
                const sales = 1200 + random() * 8300;

                records.push({
                    id: crypto.randomUUID(),
                    region,
                    category,
                    month,
                    sales: Number(sales.toFixed(2)),
                    profit: Number(
                        (sales * (-0.12 + random() * 0.44)).toFixed(2)
                    ),
                    quantity: Math.floor(5 + random() * 96),
                    latitude: coordinates[0],
                    longitude: coordinates[1]
                });
            }
        }
    }

    return records;
}

// --------------------------------------------------
// 2. DATA VALIDATION
// --------------------------------------------------

function validateRecord(record) {
    assert(record && typeof record === 'object', 'Invalid record.');

    for (const field of ['region', 'category', 'month']) {
        assert(
            typeof record[field] === 'string' &&
            record[field].trim().length > 0,
            `Invalid ${field}.`
        );
    }

    assert(MONTHS.includes(record.month), 'Unknown month.');

    for (const field of ['sales', 'profit', 'latitude', 'longitude']) {
        assert(
            typeof record[field] === 'number' &&
            Number.isFinite(record[field]),
            `Invalid numeric field: ${field}`
        );
    }

    assert(record.sales >= 0, 'Sales cannot be negative.');
    assert(Number.isInteger(record.quantity) && record.quantity >= 0,
        'Quantity must be a non-negative integer.');

    assert(record.latitude >= -90 && record.latitude <= 90,
        'Invalid latitude.');
    assert(record.longitude >= -180 && record.longitude <= 180,
        'Invalid longitude.');

    return true;
}

// --------------------------------------------------
// 3. ANALYTICS SERVICE
// --------------------------------------------------

class AnalyticsService {
    constructor(records) {
        assert(Array.isArray(records) && records.length > 0,
            'Dataset cannot be empty.');

        records.forEach(validateRecord);
        this.records = Object.freeze(records.map(record =>
            Object.freeze({...record})
        ));
    }

    filter(criteria = {}) {
        return this.records.filter(record =>
            (!criteria.region || record.region === criteria.region) &&
            (!criteria.category || record.category === criteria.category) &&
            (!criteria.month || record.month === criteria.month)
        );
    }

    aggregate(records, dimension, measure = 'sales') {
        const result = new Map();

        for (const record of records) {
            const key = record[dimension];

            result.set(
                key,
                (result.get(key) || 0) + record[measure]
            );
        }

        return new Map(
            [...result.entries()].sort((a, b) =>
                String(a[0]).localeCompare(String(b[0]))
            )
        );
    }

    monthlySeries(records) {
        const totals = this.aggregate(records, 'month');

        return MONTHS.map(month => ({
            month,
            value: totals.get(month) || 0
        }));
    }

    calculateBoxStatistics(values) {
        if (!values.length) {
            throw new Error('Box plot requires observations.');
        }

        const sorted = [...values].sort((a, b) => a - b);

        const quantile = p => {
            const position = (sorted.length - 1) * p;
            const lower = Math.floor(position);
            const upper = Math.ceil(position);

            return sorted[lower] +
                (sorted[upper] - sorted[lower]) *
                (position - lower);
        };

        const q1 = quantile(0.25);
        const median = quantile(0.5);
        const q3 = quantile(0.75);
        const iqr = q3 - q1;

        const lowLimit = q1 - 1.5 * iqr;
        const highLimit = q3 + 1.5 * iqr;

        const regular = sorted.filter(
            value => value >= lowLimit && value <= highLimit
        );

        return {
            minimum: regular[0],
            q1,
            median,
            q3,
            maximum: regular[regular.length - 1],
            outliers: sorted.filter(
                value => value < lowLimit || value > highLimit
            )
        };
    }

    getSpecifications(records) {
        const grouped = dimension => this.aggregate(records, dimension);

        const scatter = records.map(r => ({
            x: r.sales,
            y: r.profit,
            category: r.category
        }));

        const geography = new Map();

        for (const record of records) {
            const item = geography.get(record.region) || {
                latitude: record.latitude,
                longitude: record.longitude,
                sales: 0
            };

            item.sales += record.sales;
            geography.set(record.region, item);
        }

        const heatmap = new Map();

        for (const record of records) {
            const key = `${record.category}:${record.month}`;
            heatmap.set(key, (heatmap.get(key) || 0) + record.sales);
        }

        const boxPlots = new Map();

        for (const category of CATEGORIES) {
            const values = records
                .filter(r => r.category === category)
                .map(r => r.profit);

            if (values.length) {
                boxPlots.set(category, this.calculateBoxStatistics(values));
            }
        }

        return {
            bar: {
                type: 'bar',
                title: 'Sales by Category',
                data: [...grouped('category')]
            },
            line: {
                type: 'line',
                title: 'Monthly Sales',
                data: this.monthlySeries(records)
            },
            scatter: {
                type: 'scatter',
                title: 'Sales versus Profit',
                data: scatter
            },
            map: {
                type: 'map',
                title: 'Geographic Sales',
                data: [...geography.entries()]
            },
            heatmap: {
                type: 'heatmap',
                title: 'Category and Month',
                data: [...heatmap.entries()]
            },
            treemap: {
                type: 'treemap',
                title: 'Sales Composition',
                data: [...grouped('category')]
            },
            boxplot: {
                type: 'boxplot',
                title: 'Profit Distribution',
                data: [...boxPlots.entries()]
            }
        };
    }

    summary(records) {
        const total = records.reduce((sum, r) => sum + r.sales, 0);

        const profits = records.map(r => r.profit);
        const mean = profits.reduce((sum, value) => sum + value, 0) /
            profits.length;

        return {
            count: records.length,
            sales: Number(total.toFixed(2)),
            averageProfit: Number(mean.toFixed(2))
        };
    }
}

// --------------------------------------------------
// 4. EVENT-DRIVEN DASHBOARD
// --------------------------------------------------

class Dashboard extends EventEmitter {
    constructor(analytics) {
        super();
        this.analytics = analytics;
        this.filters = Object.freeze({});
        this.version = 0;
    }

    updateFilters(nextFilters) {
        const allowed = ['region', 'category', 'month'];

        for (const key of Object.keys(nextFilters)) {
            assert(allowed.includes(key), `Unsupported filter: ${key}`);

            const value = nextFilters[key];

            if (value !== null && value !== undefined && value !== '') {
                assert(
                    typeof value === 'string' &&
                    value.length <= 100,
                    `Invalid filter value: ${key}`
                );
            }
        }

        this.filters = Object.freeze({...nextFilters});
        this.version++;

        const records = this.analytics.filter(this.filters);

        const state = {
            version: this.version,
            filters: this.filters,
            summary: this.analytics.summary(records),
            visualizations: this.analytics.getSpecifications(records)
        };

        this.emit('filterChanged', state);
        return state;
    }
}

// --------------------------------------------------
// 5. SVG RENDERING
// --------------------------------------------------

function svgHeader(title) {
    return `<svg xmlns="http://www.w3.org/2000/svg"
viewBox="0 0 720 400">
<rect width="720" height="400" fill="white"/>
<text x="25" y="35" font-size="20" font-family="Arial">
${escapeHtml(title)}</text>`;
}

function renderBar(spec) {
    const maximum = Math.max(...spec.data.map(item => item[1]), 1);

    let result = svgHeader(spec.title);

    spec.data.forEach(([label, value], index) => {
        const y = 75 + index * 85;
        const width = 430 * value / maximum;

        result += `<text x="15" y="${y + 20}">${escapeHtml(label)}</text>
<rect x="180" y="${y}" width="${width}" height="35" fill="#3274a1"/>
<text x="${185 + width}" y="${y + 22}">${value.toFixed(0)}</text>`;
    });

    return result + '</svg>';
}

function renderLine(spec) {
    const values = spec.data.map(item => item.value);
    const min = Math.min(...values);
    const span = Math.max(...values) - min || 1;

    const points = spec.data.map((item, index) => {
        const x = 55 + index * 55;
        const y = 325 - (item.value - min) / span * 240;
        return {x, y, label: item.month};
    });

    let result = svgHeader(spec.title);

    result += `<polyline fill="none" stroke="#e45756"
stroke-width="3" points="${points.map(p =>
        `${p.x},${p.y}`).join(' ')}"/>`;

    for (const point of points) {
        result += `<circle cx="${point.x}" cy="${point.y}" r="5"
fill="#e45756"/>
<text x="${point.x}" y="350" font-size="11"
text-anchor="middle">${point.label}</text>`;
    }

    return result + '</svg>';
}

function renderScatter(spec) {
    const xs = spec.data.map(p => p.x);
    const ys = spec.data.map(p => p.y);

    const minX = Math.min(...xs);
    const spanX = Math.max(...xs) - minX || 1;
    const minY = Math.min(...ys);
    const spanY = Math.max(...ys) - minY || 1;

    let result = svgHeader(spec.title);

    for (const point of spec.data) {
        const x = 50 + (point.x - minX) / spanX * 620;
        const y = 330 - (point.y - minY) / spanY * 260;

        result += `<circle cx="${x}" cy="${y}" r="4"
fill="#4c956c" opacity=".65"/>`;
    }

    return result + '</svg>';
}

function renderMap(spec) {
    let result = svgHeader(spec.title);

    for (const [region, item] of spec.data) {
        const x = 80 + (item.longitude - 70) / 25 * 550;
        const y = 330 - (item.latitude - 5) / 35 * 260;
        const radius = 8 + Math.sqrt(item.sales) / 30;

        result += `<circle cx="${x}" cy="${y}" r="${radius}"
fill="#e45756" opacity=".65"/>
<text x="${x}" y="${y - radius - 6}"
text-anchor="middle">${escapeHtml(region)}</text>`;
    }

    return result + '</svg>';
}

function renderHeatmap(spec) {
    const values = spec.data;

    const maximum = Math.max(...values.map(item => item[1]), 1);
    let result = svgHeader(spec.title);

    spec.data.forEach(([key, value], index) => {
        const intensity = value / maximum;
        const red = Math.round(245 - intensity * 170);
        const green = Math.round(245 - intensity * 100);
        const x = 25 + index % 12 * 57;
        const y = 75 + Math.floor(index / 12) * 85;

        result += `<rect x="${x}" y="${y}" width="54" height="55"
fill="rgb(${red},${green},245)">
<title>${escapeHtml(key)}: ${value.toFixed(2)}</title>
</rect>
<text x="${x}" y="${y + 70}" font-size="9">${escapeHtml(key)}</text>`;
    });

    return result + '</svg>';
}

function renderTreemap(spec) {
    const total = spec.data.reduce((sum, item) => sum + item[1], 0) || 1;

    let x = 20;
    let result = svgHeader(spec.title);

    const colors = ['#3274a1', '#e45756', '#4c956c'];

    spec.data.forEach(([label, value], index) => {
        const width = 680 * value / total;

        result += `<rect x="${x}" y="75" width="${width}" height="270"
fill="${colors[index % colors.length]}" stroke="white"/>
<text x="${x + width / 2}" y="190"
text-anchor="middle" fill="white">${escapeHtml(label)}</text>`;

        x += width;
    });

    return result + '</svg>';
}

function renderBoxPlot(spec) {
    const all = spec.data.flatMap(([, stats]) =>
        [stats.minimum, stats.maximum, stats.q1, stats.q3]);

    const min = Math.min(...all);
    const span = Math.max(...all) - min || 1;

    const scale = value => 330 - (value - min) / span * 250;

    let result = svgHeader(spec.title);

    spec.data.forEach(([category, stats], index) => {
        const x = 220 + index * 160;

        result += `<line x1="${x}" x2="${x}" y1="${scale(stats.maximum)}"
y2="${scale(stats.minimum)}" stroke="#333"/>
<rect x="${x - 35}" y="${scale(stats.q3)}" width="70"
height="${scale(stats.q1) - scale(stats.q3)}"
fill="#75b9be" stroke="#333"/>
<line x1="${x - 35}" x2="${x + 35}"
y1="${scale(stats.median)}" y2="${scale(stats.median)}"
stroke="#d62828" stroke-width="3"/>
<text x="${x}" y="370" text-anchor="middle">
${escapeHtml(category)}</text>`;

        for (const outlier of stats.outliers) {
            result += `<circle cx="${x}" cy="${scale(outlier)}"
r="3" fill="#d62828"/>`;
        }
    });

    return result + '</svg>';
}

const RENDERERS = Object.freeze({
    bar: renderBar,
    line: renderLine,
    scatter: renderScatter,
    map: renderMap,
    heatmap: renderHeatmap,
    treemap: renderTreemap,
    boxplot: renderBoxPlot
});

// --------------------------------------------------
// 6. ASYNCHRONOUS REPORT SERVICE
// --------------------------------------------------

async function generateReport(state, outputFile) {
    const sections = Object.entries(state.visualizations)
        .map(([name, specification]) => {
            const renderer = RENDERERS[specification.type];

            if (!renderer) {
                throw new Error(`Unsupported visualization: ${name}`);
            }

            return `<section><h2>${escapeHtml(name)}</h2>
${renderer(specification)}</section>`;
        }).join('\n');

    const document = `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Visualization Analytics</title>
<style>
body{font-family:Arial;background:#f3f5f7;margin:25px}
section{background:white;padding:15px;margin:18px 0;border-radius:8px}
svg{width:100%;max-width:900px;height:auto}
</style>
</head>
<body>
<h1>Tableau Visualization Dashboard</h1>
<pre>${escapeHtml(JSON.stringify(state.summary, null, 2))}</pre>
${sections}
</body>
</html>`;

    const destination = path.resolve(outputFile);
    const temporary = `${destination}.${crypto.randomUUID()}.tmp`;

    try {
        await fs.writeFile(temporary, document, {
            encoding: 'utf8',
            flag: 'wx',
            mode: 0o600
        });

        await fs.rename(temporary, destination);
        return destination;
    } catch (error) {
        await fs.unlink(temporary).catch(() => {});
        throw error;
    }
}

// --------------------------------------------------
// 7. TESTS AND EXECUTION
// --------------------------------------------------

async function main() {
    const records = generateDataset();
    const analytics = new AnalyticsService(records);
    const dashboard = new Dashboard(analytics);

    dashboard.on('filterChanged', state => {
        console.log('Dashboard state updated:', state.version);
    });

    const completeState = dashboard.updateFilters({});

    assert(records.length === 180, 'Unexpected dataset size.');
    assert(completeState.summary.count === 180, 'Incorrect record count.');
    assert(Object.keys(completeState.visualizations).length === 7,
        'Missing visualization.');

    const filtered = dashboard.updateFilters({
        region: 'North',
        category: 'Technology'
    });

    assert(filtered.summary.count === 12, 'Filter failed.');

    const reportState = dashboard.updateFilters({});
    const reportPath = await generateReport(
        reportState,
        'tableau_dashboard.html'
    );

    console.log('\nAnalytics:', reportState.summary);
    console.log('Visualization types:', Object.keys(RENDERERS));
    console.log('Report:', reportPath);
    console.log('All tests passed.');
}

main().catch(error => {
    console.error('Application failure:', error.message);
    process.exitCode = 1;
});
