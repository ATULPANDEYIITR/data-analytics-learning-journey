"use strict";

/**
 * Advanced Forecasting
 * SARIMA concepts, additive trend and seasonality,
 * forecast intervals, rolling backtesting,
 * and hierarchical reconciliation.
 *
 * Runtime: Node.js 18+
 * Dependencies: None
 */

const fs = require("node:fs");

class AdvancedForecaster {
    constructor({
        seasonalPeriod = 12,
        alpha = 0.25,
        beta = 0.08,
        gamma = 0.15,
        intervalZ = 1.96
    } = {}) {
        if (!Number.isInteger(seasonalPeriod) || seasonalPeriod < 2) {
            throw new Error("Seasonal period must be at least 2.");
        }

        if (!(alpha > 0 && alpha <= 1)) {
            throw new Error("Alpha must be in (0, 1].");
        }

        if (!(beta >= 0 && beta <= 1)) {
            throw new Error("Beta must be in [0, 1].");
        }

        if (!(gamma >= 0 && gamma <= 1)) {
            throw new Error("Gamma must be in [0, 1].");
        }

        if (!(intervalZ > 0)) {
            throw new Error("Interval multiplier must be positive.");
        }

        this.seasonalPeriod = seasonalPeriod;
        this.alpha = alpha;
        this.beta = beta;
        this.gamma = gamma;
        this.intervalZ = intervalZ;
    }

    validateSeries(values) {
        if (!Array.isArray(values) || values.length === 0) {
            throw new Error("Series cannot be empty.");
        }

        return values.map(value => {
            const number = Number(value);

            if (!Number.isFinite(number)) {
                throw new Error("All observations must be finite.");
            }

            return number;
        });
    }

    difference(values, order = 1) {
        if (!Number.isInteger(order) || order < 0) {
            throw new Error("Invalid differencing order.");
        }

        let result = [...values];

        for (let j = 0; j < order; j++) {
            result = result.slice(1).map(
                (value, i) => value - result[i]
            );
        }

        return result;
    }

    inverseDifference(original, differences) {
        if (!original.length) {
            throw new Error("Original series cannot be empty.");
        }

        let last = original[original.length - 1];

        return differences.map(value => {
            last += value;
            return last;
        });
    }

    mean(values) {
        if (!values.length) {
            throw new Error("Cannot calculate mean of empty array.");
        }

        return values.reduce((sum, value) => sum + value, 0)
            / values.length;
    }

    variance(values) {
        if (values.length < 2) {
            return 0;
        }

        const average = this.mean(values);

        return values.reduce(
            (sum, value) => sum + (value - average) ** 2,
            0
        ) / (values.length - 1);
    }

    prophetStyleForecast(values, horizon) {
        const series = this.validateSeries(values);

        if (!Number.isInteger(horizon) || horizon <= 0) {
            throw new Error("Horizon must be a positive integer.");
        }

        if (series.length < 4) {
            throw new Error("At least four observations are required.");
        }

        const n = series.length;
        const xMean = (n - 1) / 2;
        const yMean = this.mean(series);

        let numerator = 0;
        let denominator = 0;

        for (let i = 0; i < n; i++) {
            numerator += (i - xMean) * (series[i] - yMean);
            denominator += (i - xMean) ** 2;
        }

        const slope = numerator / denominator;
        const intercept = yMean - slope * xMean;

        const residuals = series.map(
            (value, i) => value - (intercept + slope * i)
        );

        const seasonal = Array(this.seasonalPeriod).fill(0);
        const counts = Array(this.seasonalPeriod).fill(0);

        residuals.forEach((value, i) => {
            const phase = i % this.seasonalPeriod;
            seasonal[phase] += value;
            counts[phase]++;
        });

        for (let i = 0; i < seasonal.length; i++) {
            if (counts[i] > 0) {
                seasonal[i] /= counts[i];
            }
        }

        const seasonalMean = this.mean(seasonal);

        for (let i = 0; i < seasonal.length; i++) {
            seasonal[i] -= seasonalMean;
        }

        return Array.from({ length: horizon }, (_, step) => {
            const index = n + step;
            return intercept
                + slope * index
                + seasonal[index % this.seasonalPeriod];
        });
    }

    sarimaConceptForecast(
        values,
        horizon,
        {
            p = 1,
            d = 0,
            q = 1,
            P = 1,
            D = 0,
            Q = 1
        } = {}
    ) {
        const series = this.validateSeries(values);

        if (!Number.isInteger(horizon) || horizon <= 0) {
            throw new Error("Invalid forecast horizon.");
        }

        if (![p, d, q, P, D, Q].every(
            value => Number.isInteger(value) && value >= 0
        )) {
            throw new Error("Model orders must be nonnegative integers.");
        }

        if (d !== 0 || D !== 0) {
            throw new Error(
                "Integrated SARIMA demonstration requires d=0 and D=0."
            );
        }

        if (series.length < this.seasonalPeriod) {
            throw new Error("Insufficient seasonal observations.");
        }

        const recent = series.slice(-12);
        const averageChange = recent.length > 1
            ? (recent[recent.length - 1] - recent[0])
                / (recent.length - 1)
            : 0;

        const residuals = series.slice(1).map(
            (value, i) => value - series[i]
        );

        const correction = q + Q > 0
            ? this.mean(residuals.slice(-Math.max(1, q + Q))) * 0.1
            : 0;

        let current = series[series.length - 1];

        return Array.from({ length: horizon }, (_, step) => {
            const seasonalAdjustment = P > 0
                ? 0.1 * (
                    series[series.length - this.seasonalPeriod]
                    - current
                )
                : 0;

            current += averageChange + seasonalAdjustment;

            if (q + Q > 0) {
                current += correction * Math.pow(0.5, step);
            }

            return current;
        });
    }

    forecastWithIntervals(values, horizon) {
        const series = this.validateSeries(values);
        const predictions = this.prophetStyleForecast(
            series,
            horizon
        );

        const residuals = [];

        for (let i = 1; i < series.length; i++) {
            residuals.push(
                series[i] - this.mean(series.slice(0, i))
            );
        }

        const sigma = Math.max(
            Math.sqrt(this.variance(residuals)),
            1e-9
        );

        return predictions.map((forecast, index) => {
            const step = index + 1;
            const margin = this.intervalZ * sigma * Math.sqrt(step);

            return {
                period: series.length + step,
                actual: null,
                forecast,
                lower: forecast - margin,
                upper: forecast + margin
            };
        });
    }

    metrics(actual, predicted) {
        if (
            !Array.isArray(actual)
            || !Array.isArray(predicted)
            || actual.length === 0
            || actual.length !== predicted.length
        ) {
            throw new Error("Metric inputs must have equal nonzero lengths.");
        }

        const errors = actual.map((value, i) => {
            if (!Number.isFinite(value) || !Number.isFinite(predicted[i])) {
                throw new Error("Metric inputs must be finite.");
            }
            return value - predicted[i];
        });

        const mae = this.mean(errors.map(Math.abs));

        const rmse = Math.sqrt(
            this.mean(errors.map(error => error ** 2))
        );

        const percentageErrors = actual
            .map((value, i) => Math.abs(value) > 1e-12
                ? Math.abs(errors[i] / value) * 100
                : null
            )
            .filter(value => value !== null);

        return {
            MAE: mae,
            RMSE: rmse,
            MAPE_percent: percentageErrors.length
                ? this.mean(percentageErrors)
                : null,
            Bias: this.mean(errors)
        };
    }

    backtest(values, initialTrainSize, horizon = 1, step = 1) {
        const series = this.validateSeries(values);

        if (
            !Number.isInteger(initialTrainSize)
            || initialTrainSize < 4
            || !Number.isInteger(horizon)
            || horizon <= 0
            || !Number.isInteger(step)
            || step <= 0
        ) {
            throw new Error("Invalid backtesting configuration.");
        }

        if (initialTrainSize + horizon > series.length) {
            throw new Error("Insufficient observations for backtesting.");
        }

        const actualAll = [];
        const predictedAll = [];
        const folds = [];

        for (
            let origin = initialTrainSize;
            origin + horizon <= series.length;
            origin += step
        ) {
            const training = series.slice(0, origin);
            const actual = series.slice(origin, origin + horizon);

            const forecast = this.prophetStyleForecast(
                training,
                horizon
            );

            actualAll.push(...actual);
            predictedAll.push(...forecast);

            folds.push({
                origin,
                actual,
                forecast,
                metrics: this.metrics(actual, forecast)
            });
        }

        return {
            aggregateMetrics: this.metrics(
                actualAll,
                predictedAll
            ),
            observationsEvaluated: actualAll.length,
            folds
        };
    }

    hierarchicalForecast(bottomLevel, hierarchy) {
        const result = {};

        for (const [name, value] of Object.entries(bottomLevel)) {
            const number = Number(value);

            if (!Number.isFinite(number)) {
                throw new Error("Hierarchical forecasts must be finite.");
            }

            result[name] = number;
        }

        const pending = { ...hierarchy };

        while (Object.keys(pending).length) {
            let progress = false;

            for (const [parent, children] of Object.entries(pending)) {
                if (!Array.isArray(children) || children.length === 0) {
                    throw new Error(`Invalid children for ${parent}.`);
                }

                if (Object.hasOwn(result, parent)) {
                    throw new Error(`Duplicate hierarchy node: ${parent}`);
                }

                if (children.every(child => Object.hasOwn(result, child))) {
                    result[parent] = children.reduce(
                        (sum, child) => sum + result[child],
                        0
                    );

                    delete pending[parent];
                    progress = true;
                }
            }

            if (!progress) {
                throw new Error(
                    "Invalid hierarchy: unresolved nodes or cycles."
                );
            }
        }

        return result;
    }
}

function generateSampleData(periods = 72, seed = 42) {
    let state = seed >>> 0;

    function random() {
        state = (1664525 * state + 1013904223) >>> 0;
        return state / 4294967296;
    }

    function gaussian() {
        const u1 = Math.max(random(), 1e-12);
        const u2 = random();

        return Math.sqrt(-2 * Math.log(u1))
            * Math.cos(2 * Math.PI * u2);
    }

    return Array.from({ length: periods }, (_, i) =>
        100
        + 1.5 * i
        + 15 * Math.sin(2 * Math.PI * i / 12)
        + gaussian() * 3
    );
}

function loadCsvColumn(filePath, columnName) {
    const content = fs.readFileSync(filePath, "utf8");
    const lines = content.trim().split(/\r?\n/);

    if (lines.length < 2) {
        throw new Error("CSV must contain a header and data.");
    }

    const headers = lines[0].split(",").map(value => value.trim());
    const index = headers.indexOf(columnName);

    if (index === -1) {
        throw new Error(`Missing CSV column: ${columnName}`);
    }

    return lines.slice(1).map((line, rowIndex) => {
        const fields = line.split(",");

        if (fields.length !== headers.length) {
            throw new Error(`Invalid CSV row: ${rowIndex + 2}`);
        }

        const value = Number(fields[index]);

        if (!Number.isFinite(value)) {
            throw new Error(`Invalid numeric value on row ${rowIndex + 2}`);
        }

        return value;
    });
}

function main() {
    try {
        const args = process.argv.slice(2);

        const options = {
            input: null,
            column: "value",
            horizon: 12,
            seasonalPeriod: 12,
            trainSize: 48
        };

        for (let i = 0; i < args.length; i++) {
            switch (args[i]) {
                case "--input":
                    options.input = args[++i];
                    break;
                case "--column":
                    options.column = args[++i];
                    break;
                case "--horizon":
                    options.horizon = Number(args[++i]);
                    break;
                case "--seasonal-period":
                    options.seasonalPeriod = Number(args[++i]);
                    break;
                case "--train-size":
                    options.trainSize = Number(args[++i]);
                    break;
                default:
                    throw new Error(`Unknown argument: ${args[i]}`);
            }
        }

        const values = options.input
            ? loadCsvColumn(options.input, options.column)
            : generateSampleData();

        const model = new AdvancedForecaster({
            seasonalPeriod: options.seasonalPeriod
        });

        const forecast = model.forecastWithIntervals(
            values,
            options.horizon
        );

        const backtesting = options.trainSize + 1 <= values.length
            ? model.backtest(values, options.trainSize)
            : null;

        const hierarchy = model.hierarchicalForecast(
            {
                North: 120,
                South: 150,
                East: 90,
                West: 110
            },
            {
                Domestic: ["North", "South"],
                International: ["East", "West"],
                Total: ["Domestic", "International"]
            }
        );

        console.log(JSON.stringify({
            model: "Prophet-style additive baseline",
            observations: values.length,
            forecast,
            backtesting,
            hierarchicalForecast: hierarchy
        }, null, 2));

    } catch (error) {
        console.error("Error:", error.message);
        process.exitCode = 1;
    }
}

if (require.main === module) {
    main();
}

module.exports = { AdvancedForecaster, generateSampleData };
