"use strict";

/*
 * Time Series Forecasting
 * Moving Averages, Exponential Smoothing,
 * ARIMA(1,1,1) fundamentals and evaluation.
 *
 * Runtime: Node.js 18+
 */

function validateSeries(data, minimum = 3) {
    if (!Array.isArray(data) || data.length < minimum) {
        throw new Error(`At least ${minimum} observations are required.`);
    }

    const values = data.map(Number);

    if (!values.every(Number.isFinite)) {
        throw new Error("All observations must be finite numbers.");
    }

    return values;
}

function mean(values) {
    return values.reduce((sum, value) => sum + value, 0) / values.length;
}

function movingAverage(data, window) {
    if (!Number.isInteger(window) || window < 1 || window > data.length) {
        throw new Error("Invalid moving average window.");
    }

    return mean(data.slice(-window));
}

function weightedMovingAverage(data, weights) {
    if (!Array.isArray(weights) ||
        weights.length === 0 ||
        weights.length > data.length) {
        throw new Error("Invalid weights.");
    }

    if (!weights.every(w => Number.isFinite(w) && w >= 0)) {
        throw new Error("Weights must be finite and non-negative.");
    }

    const totalWeight = weights.reduce((a, b) => a + b, 0);

    if (totalWeight <= 0) {
        throw new Error("At least one weight must be positive.");
    }

    const observations = data.slice(-weights.length);

    return observations.reduce(
        (sum, value, index) => sum + value * weights[index],
        0
    ) / totalWeight;
}

function exponentialSmoothing(data, alpha) {
    if (!Number.isFinite(alpha) || alpha <= 0 || alpha > 1) {
        throw new Error("Alpha must be in (0, 1].");
    }

    let level = data[0];
    const fitted = [level];

    for (let i = 1; i < data.length; i++) {
        level = alpha * data[i] + (1 - alpha) * level;
        fitted.push(level);
    }

    return { level, fitted };
}

function arima111(data, horizon, learningRate = 0.01, iterations = 1500) {
    if (data.length < 8) {
        throw new Error("ARIMA requires at least 8 observations.");
    }

    if (!Number.isInteger(horizon) || horizon < 1) {
        throw new Error("Forecast horizon must be positive.");
    }

    if (!(learningRate > 0 && learningRate <= 0.1) ||
        !Number.isInteger(iterations) || iterations < 1) {
        throw new Error("Invalid optimization parameters.");
    }

    const differences = [];

    for (let i = 1; i < data.length; i++) {
        differences.push(data[i] - data[i - 1]);
    }

    const scale = Math.sqrt(
        differences.reduce(
            (sum, value) => sum + value * value,
            0
        ) / differences.length
    ) || 1;

    const normalized = differences.map(x => x / scale);

    let c = mean(normalized);
    let phi = 0;
    let theta = 0;

    function calculateLoss(intercept, ar, ma) {
        const residuals = new Array(normalized.length).fill(0);
        let loss = 0;

        for (let i = 1; i < normalized.length; i++) {
            residuals[i] =
                normalized[i] -
                intercept -
                ar * normalized[i - 1] -
                ma * residuals[i - 1];

            loss += residuals[i] ** 2;
        }

        return {
            loss: loss / (normalized.length - 1),
            residuals
        };
    }

    for (let iteration = 0; iteration < iterations; iteration++) {
        const { residuals } = calculateLoss(c, phi, theta);

        let gc = 0;
        let gp = 0;
        let gt = 0;

        for (let i = 1; i < normalized.length; i++) {
            const error = residuals[i];

            gc -= 2 * error;
            gp -= 2 * error * normalized[i - 1];
            gt -= 2 * error * residuals[i - 1];
        }

        const count = normalized.length - 1;

        c -= learningRate * gc / count;
        phi -= learningRate * gp / count;
        theta -= learningRate * gt / count;

        phi = Math.max(-0.95, Math.min(0.95, phi));
        theta = Math.max(-0.95, Math.min(0.95, theta));
    }

    const { residuals, loss } = calculateLoss(c, phi, theta);

    let previousDifference = normalized.at(-1);
    let previousError = residuals.at(-1);
    let lastValue = data.at(-1);

    const forecasts = [];

    for (let i = 0; i < horizon; i++) {
        const nextDifference =
            c +
            phi * previousDifference +
            theta * previousError;

        lastValue += nextDifference * scale;

        forecasts.push(lastValue);

        previousDifference = nextDifference;
        previousError = 0;
    }

    return {
        forecasts,
        intercept: c * scale,
        phi,
        theta,
        normalizedMSE: loss
    };
}

function evaluateForecast(actual, predicted) {
    if (!Array.isArray(actual) ||
        !Array.isArray(predicted) ||
        actual.length === 0 ||
        actual.length !== predicted.length) {
        throw new Error("Actual and predicted arrays must have equal non-zero lengths.");
    }

    if (![...actual, ...predicted].every(Number.isFinite)) {
        throw new Error("Evaluation values must be finite.");
    }

    const errors = actual.map((value, i) => value - predicted[i]);

    const mae = mean(errors.map(Math.abs));
    const mse = mean(errors.map(error => error ** 2));
    const rmse = Math.sqrt(mse);

    const percentageErrors = actual
        .map((value, i) => value === 0
            ? null
            : Math.abs(errors[i] / value) * 100)
        .filter(value => value !== null);

    const mape = percentageErrors.length
        ? mean(percentageErrors)
        : null;

    return {
        MAE: mae,
        MSE: mse,
        RMSE: rmse,
        MAPE_percent: mape,
        observations: actual.length
    };
}

function main() {
    try {
        const data = validateSeries([
            120, 125, 123, 130, 135,
            132, 140, 145, 143, 150,
            155, 153, 160, 165, 163,
            170, 175, 173, 180, 185
        ]);

        const sma = movingAverage(data, 4);

        const wma = weightedMovingAverage(
            data,
            [1, 2, 3, 4]
        );

        const ses = exponentialSmoothing(data, 0.3);

        const arima = arima111(data, 5);

        const evaluation = evaluateForecast(
            data.slice(-5),
            ses.fitted.slice(-5)
        );

        console.log(JSON.stringify({
            observations: data.length,
            simpleMovingAverage: sma,
            weightedMovingAverage: wma,
            exponentialSmoothing: ses,
            arima111: arima,
            evaluation
        }, null, 4));

    } catch (error) {
        console.error(`Error: ${error.message}`);
        process.exitCode = 1;
    }
}

if (require.main === module) {
    main();
}

module.exports = {
    validateSeries,
    movingAverage,
    weightedMovingAverage,
    exponentialSmoothing,
    arima111,
    evaluateForecast
};
