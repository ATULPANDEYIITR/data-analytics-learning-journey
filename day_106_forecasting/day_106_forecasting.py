#!/usr/bin/env python3
"""
Time Series Forecasting:
- Simple Moving Average (SMA)
- Weighted Moving Average (WMA)
- Simple Exponential Smoothing (SES)
- ARIMA(1, 1, 1) fundamentals
- Forecast evaluation: MAE, MSE, RMSE, MAPE

Dependencies: Python 3 standard library only.
"""

from __future__ import annotations

import argparse
import json
import math
import statistics
import sys
from typing import Sequence


def validate_series(values: Sequence[float], minimum: int = 3) -> list[float]:
    if len(values) < minimum:
        raise ValueError(f"At least {minimum} observations are required.")

    result = [float(value) for value in values]

    if not all(math.isfinite(value) for value in result):
        raise ValueError("Time series must contain finite numbers.")

    return result


def moving_average(data: Sequence[float], window: int) -> float:
    if not 1 <= window <= len(data):
        raise ValueError("Window must be between 1 and series length.")

    return statistics.fmean(data[-window:])


def weighted_moving_average(
    data: Sequence[float],
    weights: Sequence[float]
) -> float:
    if not weights or len(weights) > len(data):
        raise ValueError("Invalid weight configuration.")

    if any(not math.isfinite(w) or w < 0 for w in weights):
        raise ValueError("Weights must be finite and non-negative.")

    total = sum(weights)
    if total <= 0:
        raise ValueError("At least one weight must be positive.")

    observations = data[-len(weights):]

    return sum(x * w for x, w in zip(observations, weights)) / total


def simple_exponential_smoothing(
    data: Sequence[float],
    alpha: float
) -> tuple[float, list[float]]:
    if not 0 < alpha <= 1:
        raise ValueError("Alpha must be in (0, 1].")

    level = data[0]
    fitted = [level]

    for observation in data[1:]:
        level = alpha * observation + (1 - alpha) * level
        fitted.append(level)

    return level, fitted


def arima_111(
    data: Sequence[float],
    forecast_periods: int,
    learning_rate: float = 0.01,
    iterations: int = 1500
) -> dict:
    """
    Simplified conditional least-squares ARIMA(1,1,1).

    Model:
        Δy[t] = c + phi * Δy[t-1] + epsilon[t]
        epsilon[t] = Δy[t] - c - phi*Δy[t-1]

    Parameters are estimated using gradient descent.
    This is an educational ARIMA approximation, not a full
    maximum-likelihood implementation.
    """

    if len(data) < 8:
        raise ValueError("ARIMA(1,1,1) requires at least 8 observations.")

    if forecast_periods < 1:
        raise ValueError("Forecast horizon must be positive.")

    if iterations < 1 or not 0 < learning_rate <= 0.1:
        raise ValueError("Invalid optimization configuration.")

    differences = [
        data[i] - data[i - 1]
        for i in range(1, len(data))
    ]

    mean_difference = statistics.fmean(differences)
    scale = statistics.pstdev(differences)

    if scale < 1e-12:
        scale = 1.0

    normalized = [x / scale for x in differences]

    intercept = statistics.fmean(normalized)
    phi = 0.0
    theta = 0.0

    # Conditional residual calculation.
    def calculate_loss(c: float, p: float, t: float):
        residuals = [0.0] * len(normalized)
        loss = 0.0

        for i in range(1, len(normalized)):
            residual = (
                normalized[i]
                - c
                - p * normalized[i - 1]
                - t * residuals[i - 1]
            )
            residuals[i] = residual
            loss += residual * residual

        return loss / max(1, len(normalized) - 1), residuals

    for _ in range(iterations):
        loss, residuals = calculate_loss(intercept, phi, theta)

        gc = 0.0
        gp = 0.0
        gt = 0.0

        for i in range(1, len(normalized)):
            error = residuals[i]
            previous_error = residuals[i - 1]

            gc += -2 * error
            gp += -2 * error * normalized[i - 1]
            gt += -2 * error * previous_error

        count = len(normalized) - 1

        intercept -= learning_rate * gc / count
        phi -= learning_rate * gp / count
        theta -= learning_rate * gt / count

        # Restrict parameters to stable educational bounds.
        phi = max(-0.95, min(0.95, phi))
        theta = max(-0.95, min(0.95, theta))

    _, residuals = calculate_loss(intercept, phi, theta)

    last_difference = normalized[-1]
    last_residual = residuals[-1]
    last_value = data[-1]

    forecasts = []

    for _ in range(forecast_periods):
        next_difference = (
            intercept
            + phi * last_difference
            + theta * last_residual
        )

        last_value += next_difference * scale
        forecasts.append(last_value)

        last_difference = next_difference
        last_residual = 0.0

    return {
        "forecasts": forecasts,
        "intercept": intercept * scale,
        "phi": phi,
        "theta": theta,
        "normalized_mse": calculate_loss(intercept, phi, theta)[0]
    }


def evaluate_forecast(
    actual: Sequence[float],
    predicted: Sequence[float]
) -> dict:
    if len(actual) != len(predicted) or not actual:
        raise ValueError("Actual and predicted arrays must have equal non-zero lengths.")

    errors = [a - p for a, p in zip(actual, predicted)]

    mae = statistics.fmean(abs(e) for e in errors)
    mse = statistics.fmean(e * e for e in errors)
    rmse = math.sqrt(mse)

    percentage_errors = [
        abs(e / a) * 100
        for a, e in zip(actual, errors)
        if a != 0
    ]

    mape = (
        statistics.fmean(percentage_errors)
        if percentage_errors
        else None
    )

    return {
        "MAE": mae,
        "MSE": mse,
        "RMSE": rmse,
        "MAPE_percent": mape,
        "evaluated_observations": len(actual),
        "mape_observations": len(percentage_errors)
    }


def run_demo() -> dict:
    data = validate_series([
        120, 125, 123, 130, 135, 132, 140,
        145, 143, 150, 155, 153, 160, 165,
        163, 170, 175, 173, 180, 185
    ])

    sma = moving_average(data, 4)

    wma = weighted_moving_average(
        data,
        [1, 2, 3, 4]
    )

    ses_level, ses_fitted = simple_exponential_smoothing(
        data,
        alpha=0.3
    )

    arima_result = arima_111(data, 5)

    actual = data[-5:]
    predicted = ses_fitted[-5:]

    evaluation = evaluate_forecast(actual, predicted)

    return {
        "observations": len(data),
        "simple_moving_average": sma,
        "weighted_moving_average": wma,
        "exponential_smoothing_level": ses_level,
        "arima_1_1_1": arima_result,
        "evaluation": evaluation
    }


def main():
    parser = argparse.ArgumentParser(
        description="Time series forecasting fundamentals."
    )

    parser.add_argument(
        "--values",
        type=str,
        help="Comma-separated numeric time series."
    )

    parser.add_argument(
        "--horizon",
        type=int,
        default=5
    )

    args = parser.parse_args()

    try:
        if args.horizon < 1:
            raise ValueError("Forecast horizon must be positive.")

        if args.values:
            raw_values = [float(x.strip()) for x in args.values.split(",")]
            data = validate_series(raw_values)

            result = {
                "SMA": moving_average(data, min(3, len(data))),
                "WMA": weighted_moving_average(data, [1, 2, 3][-min(3, len(data)):]),
                "SES": simple_exponential_smoothing(data, 0.3)[0],
                "ARIMA": arima_111(data, args.horizon)
            }
        else:
            result = run_demo()

        print(json.dumps(result, indent=4, allow_nan=False))

    except (ValueError, OverflowError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
