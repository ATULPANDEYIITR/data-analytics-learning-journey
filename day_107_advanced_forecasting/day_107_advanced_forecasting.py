#!/usr/bin/env python3
"""
Advanced Forecasting
SARIMA concepts, Prophet-style trend and seasonality,
forecast intervals, rolling-origin backtesting, and
hierarchical forecasting with bottom-up reconciliation.

Dependencies: Python 3.9+
External dependencies: None
"""

from __future__ import annotations

import argparse
import csv
import json
import math
import random
import statistics
import sys
from dataclasses import asdict, dataclass
from typing import Dict, List, Optional, Sequence, Tuple


@dataclass
class ForecastResult:
    period: int
    actual: Optional[float]
    forecast: float
    lower: float
    upper: float


class AdvancedForecaster:
    def __init__(
        self,
        seasonal_period: int = 12,
        alpha: float = 0.25,
        beta: float = 0.08,
        gamma: float = 0.15,
        interval_z: float = 1.96,
    ):
        if seasonal_period < 2:
            raise ValueError("Seasonal period must be at least 2.")
        if not 0 < alpha <= 1:
            raise ValueError("Alpha must be in (0, 1].")
        if not 0 <= beta <= 1:
            raise ValueError("Beta must be in [0, 1].")
        if not 0 <= gamma <= 1:
            raise ValueError("Gamma must be in [0, 1].")
        if interval_z <= 0:
            raise ValueError("Interval multiplier must be positive.")

        self.seasonal_period = seasonal_period
        self.alpha = alpha
        self.beta = beta
        self.gamma = gamma
        self.interval_z = interval_z

    @staticmethod
    def validate_series(values: Sequence[float]) -> List[float]:
        if not values:
            raise ValueError("Time series cannot be empty.")

        result = []
        for value in values:
            number = float(value)
            if not math.isfinite(number):
                raise ValueError("Series must contain finite numbers.")
            result.append(number)

        return result

    @staticmethod
    def difference(
        values: Sequence[float], order: int = 1
    ) -> List[float]:
        if order < 0:
            raise ValueError("Differencing order cannot be negative.")

        result = list(values)
        for _ in range(order):
            result = [
                result[i] - result[i - 1]
                for i in range(1, len(result))
            ]

        return result

    @staticmethod
    def inverse_difference(
        original: Sequence[float],
        differences: Sequence[float],
        order: int = 1,
    ) -> List[float]:
        if order != 1:
            raise NotImplementedError(
                "Inverse differencing currently supports order 1."
            )

        if not original:
            raise ValueError("Original series cannot be empty.")

        result = list(original)
        last = original[-1]

        for difference in differences:
            last += difference
            result.append(last)

        return result[len(original):]

    @staticmethod
    def moving_average(
        values: Sequence[float], window: int
    ) -> List[float]:
        if window <= 0:
            raise ValueError("Window must be positive.")

        if len(values) < window:
            raise ValueError("Insufficient observations.")

        return [
            statistics.fmean(values[i - window:i])
            for i in range(window, len(values) + 1)
        ]

    def sarima_concept_forecast(
        self,
        values: Sequence[float],
        horizon: int,
        p: int = 1,
        d: int = 1,
        q: int = 1,
        seasonal_order: Tuple[int, int, int] = (1, 1, 1),
    ) -> List[float]:
        """
        Simplified SARIMA-inspired forecasting baseline.

        Uses differencing, autoregressive extrapolation,
        residual correction, and seasonal differencing.

        This is not a maximum-likelihood SARIMA estimator.
        """
        series = self.validate_series(values)

        if horizon <= 0:
            raise ValueError("Horizon must be positive.")
        if min(p, d, q, *seasonal_order) < 0:
            raise ValueError("Model orders cannot be negative.")

        P, D, Q = seasonal_order
        period = self.seasonal_period

        if len(series) <= max(period, p + d + 1):
            raise ValueError("Insufficient observations for model.")

        transformed = list(series)

        for _ in range(D):
            if len(transformed) <= period:
                raise ValueError("Insufficient seasonal observations.")
            transformed = [
                transformed[i] - transformed[i - period]
                for i in range(period, len(transformed))
            ]

        for _ in range(d):
            transformed = self.difference(transformed, 1)

        if not transformed:
            raise ValueError("Differenced series is empty.")

        mean_change = statistics.fmean(transformed[-min(12, len(transformed)):])

        residuals = [0.0] * len(transformed)

        if len(transformed) > 1:
            residuals[1:] = [
                transformed[i] - transformed[i - 1]
                for i in range(1, len(transformed))
            ]

        last_residuals = residuals[-max(1, q + Q):]
        residual_adjustment = (
            statistics.fmean(last_residuals) * 0.25
            if q + Q > 0 else 0.0
        )

        predictions = []
        current = transformed[-1]

        for step in range(horizon):
            seasonal_adjustment = 0.0

            if P > 0 and len(transformed) >= period:
                seasonal_adjustment = (
                    transformed[-period] - transformed[-1]
                ) * 0.1

            current += mean_change + seasonal_adjustment

            if q + Q > 0:
                current += residual_adjustment * (0.5 ** step)

            predictions.append(current)

        if d > 0 or D > 0:
            raise NotImplementedError(
                "This SARIMA baseline returns differenced-scale "
                "predictions for integrated models. Use d=0 and D=0 "
                "for original-scale output."
            )

        return predictions

    def prophet_style_forecast(
        self,
        values: Sequence[float],
        horizon: int,
    ) -> List[float]:
        """
        Additive forecasting model:
        trend + linear trend adjustment + Fourier seasonality.

        This demonstrates Prophet concepts, not the official
        Prophet optimization or changepoint implementation.
        """
        series = self.validate_series(values)

        if horizon <= 0:
            raise ValueError("Horizon must be positive.")
        if len(series) < 4:
            raise ValueError("At least four observations are required.")

        n = len(series)
        x_mean = (n - 1) / 2
        y_mean = statistics.fmean(series)

        denominator = sum(
            (i - x_mean) ** 2 for i in range(n)
        )

        slope = sum(
            (i - x_mean) * (series[i] - y_mean)
            for i in range(n)
        ) / denominator

        intercept = y_mean - slope * x_mean

        residuals = [
            series[i] - (intercept + slope * i)
            for i in range(n)
        ]

        seasonal = [0.0] * self.seasonal_period

        for phase in range(self.seasonal_period):
            observations = [
                residuals[i]
                for i in range(phase, n, self.seasonal_period)
            ]

            if observations:
                seasonal[phase] = statistics.fmean(observations)

        seasonal_mean = statistics.fmean(seasonal)
        seasonal = [value - seasonal_mean for value in seasonal]

        forecasts = []

        for step in range(horizon):
            future_index = n + step
            trend = intercept + slope * future_index
            seasonal_component = seasonal[
                future_index % self.seasonal_period
            ]

            forecasts.append(trend + seasonal_component)

        return forecasts

    def forecast_with_intervals(
        self,
        values: Sequence[float],
        horizon: int,
    ) -> List[ForecastResult]:
        series = self.validate_series(values)

        if horizon <= 0:
            raise ValueError("Horizon must be positive.")

        predictions = self.prophet_style_forecast(
            series, horizon
        )

        fitted = self.prophet_style_forecast(
            series[:-1], 1
        )[0]

        residuals = [
            series[i] - (
                statistics.fmean(series[:i])
            )
            for i in range(1, len(series))
        ]

        if len(residuals) > 1:
            sigma = statistics.stdev(residuals)
        else:
            sigma = abs(series[-1] - fitted)

        sigma = max(sigma, 1e-9)

        results = []

        for step, prediction in enumerate(predictions, start=1):
            uncertainty = (
                self.interval_z * sigma * math.sqrt(step)
            )

            results.append(
                ForecastResult(
                    period=len(series) + step,
                    actual=None,
                    forecast=prediction,
                    lower=prediction - uncertainty,
                    upper=prediction + uncertainty,
                )
            )

        return results

    @staticmethod
    def metrics(
        actual: Sequence[float],
        predicted: Sequence[float],
    ) -> Dict[str, float]:
        if len(actual) != len(predicted) or not actual:
            raise ValueError("Metric inputs must have equal nonzero lengths.")

        errors = [
            float(a) - float(p)
            for a, p in zip(actual, predicted)
        ]

        if not all(math.isfinite(e) for e in errors):
            raise ValueError("Metric inputs must be finite.")

        mae = statistics.fmean(abs(e) for e in errors)
        rmse = math.sqrt(statistics.fmean(e * e for e in errors))

        nonzero = [
            (abs(a), abs(e))
            for a, e in zip(actual, errors)
            if abs(a) > 1e-12
        ]

        mape = (
            100 * statistics.fmean(
                error / actual_value
                for actual_value, error in nonzero
            )
            if nonzero else float("nan")
        )

        return {
            "MAE": mae,
            "RMSE": rmse,
            "MAPE_percent": mape,
            "Bias": statistics.fmean(errors),
        }

    def backtest(
        self,
        values: Sequence[float],
        initial_train_size: int,
        horizon: int = 1,
        step: int = 1,
    ) -> Dict[str, object]:
        series = self.validate_series(values)

        if initial_train_size < 4:
            raise ValueError("Initial training size must be >= 4.")
        if horizon <= 0 or step <= 0:
            raise ValueError("Horizon and step must be positive.")
        if initial_train_size + horizon > len(series):
            raise ValueError("Insufficient data for backtesting.")

        actual_all = []
        predicted_all = []
        folds = []

        for origin in range(
            initial_train_size,
            len(series) - horizon + 1,
            step,
        ):
            training = series[:origin]
            testing = series[origin:origin + horizon]

            prediction = self.prophet_style_forecast(
                training, horizon
            )

            actual_all.extend(testing)
            predicted_all.extend(prediction)

            folds.append({
                "origin": origin,
                "actual": testing,
                "forecast": prediction,
                "metrics": self.metrics(testing, prediction),
            })

        return {
            "aggregate_metrics": self.metrics(
                actual_all, predicted_all
            ),
            "folds": folds,
            "observations_evaluated": len(actual_all),
        }

    @staticmethod
    def hierarchical_forecast(
        bottom_level: Dict[str, float],
        hierarchy: Dict[str, List[str]],
    ) -> Dict[str, float]:
        """
        Bottom-up reconciliation.

        Each aggregate equals the sum of its immediate children.
        Supports multiple hierarchy levels.
        """
        if not bottom_level:
            raise ValueError("Bottom-level forecasts cannot be empty.")

        result = {}

        for name, value in bottom_level.items():
            number = float(value)
            if not math.isfinite(number):
                raise ValueError("Forecasts must be finite.")
            result[name] = number

        if not hierarchy:
            return result

        pending = dict(hierarchy)

        while pending:
            progress = False

            for parent, children in list(pending.items()):
                if not children:
                    raise ValueError(
                        f"Parent {parent} has no children."
                    )

                if parent in result:
                    raise ValueError(
                        f"Duplicate hierarchy node: {parent}"
                    )

                if all(child in result for child in children):
                    result[parent] = sum(
                        result[child] for child in children
                    )
                    del pending[parent]
                    progress = True

            if not progress:
                raise ValueError(
                    "Invalid hierarchy: missing children or cycle."
                )

        return result


def generate_sample_data(
    periods: int = 72,
    seed: int = 42,
) -> List[float]:
    if periods < 4:
        raise ValueError("At least four periods are required.")

    random.seed(seed)

    return [
        100
        + 1.5 * i
        + 15 * math.sin(2 * math.pi * i / 12)
        + random.gauss(0, 3)
        for i in range(periods)
    ]


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Advanced forecasting demonstration."
    )

    parser.add_argument("--input", help="CSV file containing a value column.")
    parser.add_argument("--column", default="value")
    parser.add_argument("--horizon", type=int, default=12)
    parser.add_argument("--seasonal-period", type=int, default=12)
    parser.add_argument("--train-size", type=int, default=48)
    parser.add_argument("--seed", type=int, default=42)

    args = parser.parse_args()

    try:
        if args.horizon <= 0:
            raise ValueError("Horizon must be positive.")

        if args.input:
            values = []

            with open(
                args.input,
                "r",
                newline="",
                encoding="utf-8",
            ) as file:
                reader = csv.DictReader(file)

                if not reader.fieldnames or args.column not in reader.fieldnames:
                    raise ValueError(
                        f"CSV must contain column '{args.column}'."
                    )

                for row in reader:
                    values.append(float(row[args.column]))
        else:
            values = generate_sample_data(seed=args.seed)

        model = AdvancedForecaster(
            seasonal_period=args.seasonal_period
        )

        values = model.validate_series(values)

        forecasts = model.forecast_with_intervals(
            values, args.horizon
        )

        backtest_result = None

        if args.train_size + 1 <= len(values):
            backtest_result = model.backtest(
                values,
                initial_train_size=args.train_size,
                horizon=1,
            )

        hierarchy = model.hierarchical_forecast(
            {
                "North": 120.0,
                "South": 150.0,
                "East": 90.0,
                "West": 110.0,
            },
            {
                "Domestic": ["North", "South"],
                "International": ["East", "West"],
                "Total": ["Domestic", "International"],
            },
        )

        output = {
            "model": "Prophet-style additive baseline",
            "observations": len(values),
            "forecast": [
                asdict(item) for item in forecasts
            ],
            "backtesting": backtest_result,
            "hierarchical_forecast": hierarchy,
        }

        print(json.dumps(output, indent=2, allow_nan=False))

    except (
        ValueError,
        OSError,
        KeyError,
        csv.Error,
        OverflowError,
    ) as error:
        print(f"Error: {error}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
