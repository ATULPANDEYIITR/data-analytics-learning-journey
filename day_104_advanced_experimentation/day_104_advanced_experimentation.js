"use strict";

/*
 * Time Series Analytics Engine
 * Runtime: Node.js 18+
 *
 * CSV format:
 * timestamp,value
 * 2026-01-01,120
 * 2026-01-02,125
 *
 * Usage:
 * node time_series.js input.csv --period 7 --lag 2
 */

const fs = require("node:fs");
const path = require("node:path");

function parseArguments(args) {
    const options = {
        input: null,
        period: 0,
        lag: 1,
        output: null
    };

    for (let i = 0; i < args.length; i++) {
        const arg = args[i];

        if (arg === "--period" || arg === "--lag" || arg === "--output") {
            if (!args[i + 1]) {
                throw new Error(`Missing value for ${arg}`);
            }

            const value = args[++i];

            if (arg === "--period") {
                options.period = Number(value);
            } else if (arg === "--lag") {
                options.lag = Number(value);
            } else {
                options.output = value;
            }
        } else if (arg.startsWith("--")) {
            throw new Error(`Unknown argument: ${arg}`);
        } else if (options.input === null) {
            options.input = arg;
        } else {
            throw new Error(`Unexpected argument: ${arg}`);
        }
    }

    if (!options.input) {
        throw new Error(
            "Usage: node time_series.js input.csv [--period N] [--lag N] [--output file]"
        );
    }

    if (!Number.isInteger(options.period) || options.period < 0) {
        throw new Error("Period must be a non-negative integer.");
    }

    if (!Number.isInteger(options.lag) || options.lag < 1) {
        throw new Error("Lag must be a positive integer.");
    }

    return options;
}

function parseCSVLine(line) {
    const result = [];
    let current = "";
    let quoted = false;

    for (let i = 0; i < line.length; i++) {
        const char = line[i];

        if (char === '"') {
            if (quoted && line[i + 1] === '"') {
                current += '"';
                i++;
            } else {
                quoted = !quoted;
            }
        } else if (char === "," && !quoted) {
            result.push(current.trim());
            current = "";
        } else {
            current += char;
        }
    }

    if (quoted) {
        throw new Error("Unclosed quoted CSV field.");
    }

    result.push(current.trim());
    return result;
}

function loadSeries(filename) {
    const absolutePath = path.resolve(filename);

    if (!fs.existsSync(absolutePath)) {
        throw new Error(`File not found: ${absolutePath}`);
    }

    const content = fs.readFileSync(absolutePath, "utf8")
        .replace(/^\uFEFF/, "");

    const lines = content.split(/\r?\n/).filter(line => line.trim() !== "");

    if (lines.length < 5) {
        throw new Error("CSV must contain a header and at least four observations.");
    }

    const headers = parseCSVLine(lines[0]);

    const timestampColumn = headers.indexOf("timestamp");
    const valueColumn = headers.indexOf("value");

    if (timestampColumn < 0 || valueColumn < 0) {
        throw new Error("CSV requires timestamp and value columns.");
    }

    const timestamps = [];
    const values = [];

    for (let i = 1; i < lines.length; i++) {
        const row = parseCSVLine(lines[i]);

        if (row.length !== headers.length) {
            throw new Error(`Invalid CSV structure at line ${i + 1}.`);
        }

        const timestamp = row[timestampColumn];
        const value = Number(row[valueColumn]);

        if (!timestamp) {
            throw new Error(`Missing timestamp at line ${i + 1}.`);
        }

        if (!Number.isFinite(value)) {
            throw new Error(`Invalid numeric value at line ${i + 1}.`);
        }

        if (
            timestamps.length > 0 &&
            timestamp <= timestamps[timestamps.length - 1]
        ) {
            throw new Error("Timestamps must be strictly increasing.");
        }

        timestamps.push(timestamp);
        values.push(value);
    }

    return { timestamps, values };
}

function average(values) {
    return values.length === 0
        ? 0
        : values.reduce((sum, value) => sum + value, 0) / values.length;
}

function variance(values) {
    if (values.length < 2) return 0;

    const avg = average(values);

    return values.reduce(
        (sum, value) => sum + (value - avg) ** 2,
        0
    ) / (values.length - 1);
}

function autocorrelation(values, lag) {
    if (lag < 1 || lag >= values.length) {
        throw new Error("Invalid autocorrelation lag.");
    }

    const avg = average(values);

    const denominator = values.reduce(
        (sum, value) => sum + (value - avg) ** 2,
        0
    );

    if (denominator === 0) return 0;

    let numerator = 0;

    for (let i = lag; i < values.length; i++) {
        numerator +=
            (values[i] - avg) * (values[i - lag] - avg);
    }

    return numerator / denominator;
}

function calculateTrend(values) {
    const n = values.length;
    const xMean = (n - 1) / 2;
    const yMean = average(values);

    let numerator = 0;
    let denominator = 0;

    for (let i = 0; i < n; i++) {
        numerator += (i - xMean) * (values[i] - yMean);
        denominator += (i - xMean) ** 2;
    }

    const slope = numerator / denominator;
    const intercept = yMean - slope * xMean;

    const fitted = values.map(
        (_, i) => intercept + slope * i
    );

    return {
        slope,
        intercept,
        fitted,
        direction: slope > 0
            ? "increasing"
            : slope < 0
                ? "decreasing"
                : "flat"
    };
}

function calculateSeasonality(residuals, period) {
    const groups = Array.from(
        { length: period },
        () => []
    );

    residuals.forEach((value, index) => {
        groups[index % period].push(value);
    });

    const seasonal = groups.map(average);
    const adjustment = average(seasonal);

    return seasonal.map(value => value - adjustment);
}

function analyzeStationarity(values) {
    const differences = [];

    for (let i = 1; i < values.length; i++) {
        differences.push(values[i] - values[i - 1]);
    }

    const midpoint = Math.floor(differences.length / 2);

    const first = differences.slice(0, midpoint);
    const second = differences.slice(midpoint);

    const firstMean = average(first);
    const secondMean = average(second);

    const firstVariance = variance(first);
    const secondVariance = variance(second);

    const scale = Math.max(
        Math.sqrt(firstVariance),
        Math.sqrt(secondVariance),
        1e-12
    );

    const meanStable = Math.abs(firstMean - secondMean) <= 0.5 * scale;

    const ratio = firstVariance > 0
        ? secondVariance / firstVariance
        : secondVariance === 0 ? 1 : null;

    const varianceStable =
        ratio !== null && ratio >= 0.5 && ratio <= 2;

    return {
        method: "first-difference split-half heuristic",
        first_half_mean: firstMean,
        second_half_mean: secondMean,
        first_half_variance: firstVariance,
        second_half_variance: secondVariance,
        variance_ratio: ratio,
        mean_stable: meanStable,
        variance_stable: varianceStable,
        likely_stationary_differences: meanStable && varianceStable,
        warning: "Heuristic only; not a formal ADF or KPSS test."
    };
}

function analyze(timestamps, values, period, lag) {
    const n = values.length;

    if (n < 4) {
        throw new Error("At least four observations are required.");
    }

    if (period === 1 || period > Math.floor(n / 2)) {
        throw new Error("Period must be zero or between 2 and n/2.");
    }

    if (lag >= n) {
        throw new Error("Lag must be smaller than the observation count.");
    }

    const trend = calculateTrend(values);

    const detrended = values.map(
        (value, i) => value - trend.fitted[i]
    );

    const seasonal = period >= 2
        ? calculateSeasonality(detrended, period)
        : [];

    const seasonalComponent = values.map(
        (_, i) => period >= 2 ? seasonal[i % period] : 0
    );

    const remainder = values.map(
        (value, i) =>
            value - trend.fitted[i] - seasonalComponent[i]
    );

    const reconstructionError = Math.max(
        ...values.map((value, i) =>
            Math.abs(
                value -
                trend.fitted[i] -
                seasonalComponent[i] -
                remainder[i]
            )
        )
    );

    return {
        observations: n,
        date_range: {
            start: timestamps[0],
            end: timestamps[n - 1]
        },
        descriptive_statistics: {
            mean: average(values),
            variance: variance(values),
            standard_deviation: Math.sqrt(variance(values)),
            minimum: Math.min(...values),
            maximum: Math.max(...values)
        },
        trend: {
            slope_per_observation: trend.slope,
            intercept: trend.intercept,
            direction: trend.direction,
            fitted_values: trend.fitted
        },
        seasonality: {
            period,
            seasonal_indices: seasonal,
            status: period >= 2 ? "calculated" : "disabled"
        },
        cycles: {
            lag_1_autocorrelation: autocorrelation(detrended, 1),
            lag_requested_autocorrelation: autocorrelation(detrended, lag),
            interpretation:
                "Autocorrelation indicates persistence or alternating behavior.",
            limitation:
                "Autocorrelation alone cannot establish a reliable cycle period."
        },
        stationarity: analyzeStationarity(values),
        autocorrelation: {
            [`lag_${lag}`]: autocorrelation(values, lag),
            detrended_lag_1: autocorrelation(detrended, 1)
        },
        decomposition: {
            method: "additive linear-trend decomposition",
            trend: trend.fitted,
            seasonal: seasonalComponent,
            remainder,
            reconstruction_error: reconstructionError
        }
    };
}

function main() {
    try {
        const options = parseArguments(process.argv.slice(2));

        const { timestamps, values } = loadSeries(options.input);

        const result = analyze(
            timestamps,
            values,
            options.period,
            options.lag
        );

        const output = JSON.stringify(result, null, 2) + "\n";

        if (options.output) {
            fs.writeFileSync(
                path.resolve(options.output),
                output,
                { encoding: "utf8", flag: "w" }
            );
        } else {
            process.stdout.write(output);
        }
    } catch (error) {
        console.error(`Error: ${error.message}`);
        process.exitCode = 1;
    }
}

if (require.main === module) {
    main();
}

module.exports = {
    average,
    variance,
    autocorrelation,
    calculateTrend,
    calculateSeasonality,
    analyzeStationarity,
    analyze
};
