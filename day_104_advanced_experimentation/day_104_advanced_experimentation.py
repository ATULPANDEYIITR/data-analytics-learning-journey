#!/usr/bin/env python3
"""Time Series Analytics: trend, seasonality, cycles, stationarity,
autocorrelation, and additive decomposition.

Input CSV format:
timestamp,value
2026-01-01,120
2026-01-02,125
"""

import argparse
import csv
import json
import math
import statistics
import sys
from collections import defaultdict
from pathlib import Path


def load_series(filename):
    path = Path(filename)

    if not path.is_file():
        raise FileNotFoundError(f"Input file not found: {filename}")

    observations = []
    timestamps = []
    values = []

    with path.open("r", newline="", encoding="utf-8-sig") as file:
        reader = csv.DictReader(file)

        if not reader.fieldnames or not {"timestamp", "value"}.issubset(
            reader.fieldnames
        ):
            raise ValueError("CSV must contain timestamp and value columns.")

        for row_number, row in enumerate(reader, start=2):
            timestamp = (row.get("timestamp") or "").strip()

            if not timestamp:
                raise ValueError(f"Missing timestamp at row {row_number}.")

            try:
                value = float(row["value"])
            except (ValueError, TypeError):
                raise ValueError(f"Invalid numeric value at row {row_number}.")

            if not math.isfinite(value):
                raise ValueError(f"Non-finite value at row {row_number}.")

            if timestamps and timestamp <= timestamps[-1]:
                raise ValueError(
                    f"Timestamps must be strictly increasing: row {row_number}."
                )

            timestamps.append(timestamp)
            values.append(value)

    if len(values) < 4:
        raise ValueError("At least four observations are required.")

    return timestamps, values


def mean(values):
    return statistics.fmean(values) if values else 0.0


def variance(values):
    return statistics.variance(values) if len(values) > 1 else 0.0


def autocorrelation(values, lag=1):
    if lag <= 0 or lag >= len(values):
        raise ValueError("Lag must be between 1 and n-1.")

    average = mean(values)
    denominator = sum((x - average) ** 2 for x in values)

    if denominator == 0:
        return 0.0

    numerator = sum(
        (values[i] - average) * (values[i - lag] - average)
        for i in range(lag, len(values))
    )

    return numerator / denominator


def linear_trend(values):
    n = len(values)
    x_mean = (n - 1) / 2
    y_mean = mean(values)

    denominator = sum((i - x_mean) ** 2 for i in range(n))

    slope = sum(
        (i - x_mean) * (values[i] - y_mean)
        for i in range(n)
    ) / denominator

    intercept = y_mean - slope * x_mean

    fitted = [intercept + slope * i for i in range(n)]

    return {
        "slope": slope,
        "intercept": intercept,
        "fitted": fitted,
        "direction": (
            "increasing" if slope > 0
            else "decreasing" if slope < 0
            else "flat"
        )
    }


def calculate_seasonality(residuals, period):
    groups = defaultdict(list)

    for index, value in enumerate(residuals):
        groups[index % period].append(value)

    seasonal = {
        phase: mean(groups[phase])
        for phase in range(period)
    }

    # Center seasonal effects so their sum is zero.
    adjustment = mean(list(seasonal.values()))

    seasonal = {
        phase: value - adjustment
        for phase, value in seasonal.items()
    }

    return seasonal


def stationarity_analysis(values):
    differences = [
        values[i] - values[i - 1]
        for i in range(1, len(values))
    ]

    midpoint = len(differences) // 2

    first = differences[:midpoint]
    second = differences[midpoint:]

    first_mean = mean(first)
    second_mean = mean(second)

    first_variance = variance(first)
    second_variance = variance(second)

    mean_shift = abs(first_mean - second_mean)

    scale = max(
        math.sqrt(first_variance),
        math.sqrt(second_variance),
        1e-12
    )

    variance_ratio = (
        second_variance / first_variance
        if first_variance > 0
        else (1.0 if second_variance == 0 else float("inf"))
    )

    mean_stable = mean_shift <= 0.5 * scale
    variance_stable = (
        0.5 <= variance_ratio <= 2.0
        if math.isfinite(variance_ratio)
        else False
    )

    return {
        "method": "first-difference split-half heuristic",
        "first_half_mean": first_mean,
        "second_half_mean": second_mean,
        "first_half_variance": first_variance,
        "second_half_variance": second_variance,
        "variance_ratio": (
            variance_ratio if math.isfinite(variance_ratio) else None
        ),
        "mean_stable": mean_stable,
        "variance_stable": variance_stable,
        "likely_stationary_differences": mean_stable and variance_stable,
        "warning": "Heuristic only; not a formal ADF or KPSS test."
    }


def analyze(timestamps, values, period, lag):
    n = len(values)

    if period < 0 or period > n // 2:
        raise ValueError("Period must be zero or no greater than n/2.")

    if period == 1:
        raise ValueError("Seasonal period must be zero or at least 2.")

    if lag <= 0 or lag >= n:
        raise ValueError("Invalid autocorrelation lag.")

    trend = linear_trend(values)

    detrended = [
        values[i] - trend["fitted"][i]
        for i in range(n)
    ]

    if period >= 2:
        seasonal = calculate_seasonality(detrended, period)

        seasonal_component = [
            seasonal[i % period]
            for i in range(n)
        ]
    else:
        seasonal = {}
        seasonal_component = [0.0] * n

    remainder = [
        values[i] - trend["fitted"][i] - seasonal_component[i]
        for i in range(n)
    ]

    reconstruction = [
        trend["fitted"][i] + seasonal_component[i] + remainder[i]
        for i in range(n)
    ]

    cycles = {
        "lag_1_autocorrelation": autocorrelation(detrended, 1),
        "lag_requested_autocorrelation": autocorrelation(detrended, lag),
        "interpretation": (
            "Positive autocorrelation indicates persistence; "
            "negative autocorrelation indicates alternating behavior."
        ),
        "limitation": (
            "Autocorrelation suggests cyclic behavior but does not "
            "establish a reliable cycle period."
        )
    }

    return {
        "observations": n,
        "date_range": {
            "start": timestamps[0],
            "end": timestamps[-1]
        },
        "descriptive_statistics": {
            "mean": mean(values),
            "variance": variance(values),
            "standard_deviation": math.sqrt(variance(values)),
            "minimum": min(values),
            "maximum": max(values)
        },
        "trend": {
            "slope_per_observation": trend["slope"],
            "intercept": trend["intercept"],
            "direction": trend["direction"],
            "fitted_values": trend["fitted"]
        },
        "seasonality": {
            "period": period,
            "seasonal_indices": seasonal,
            "status": "calculated" if period >= 2 else "disabled"
        },
        "cycles": cycles,
        "stationarity": stationarity_analysis(values),
        "autocorrelation": {
            f"lag_{lag}": autocorrelation(values, lag),
            "detrended_lag_1": autocorrelation(detrended, 1)
        },
        "decomposition": {
            "method": "additive linear-trend decomposition",
            "trend": trend["fitted"],
            "seasonal": seasonal_component,
            "remainder": remainder,
            "reconstruction_error": max(
                abs(values[i] - reconstruction[i])
                for i in range(n)
            )
        }
    }


def main():
    parser = argparse.ArgumentParser(
        description="Time Series Analytics Engine"
    )

    parser.add_argument("input", help="Input CSV file")
    parser.add_argument(
        "--period",
        type=int,
        default=0,
        help="Seasonal period; 0 disables seasonality"
    )
    parser.add_argument(
        "--lag",
        type=int,
        default=1,
        help="Autocorrelation lag"
    )
    parser.add_argument(
        "--output",
        help="Optional JSON output file"
    )

    args = parser.parse_args()

    try:
        timestamps, values = load_series(args.input)

        result = analyze(
            timestamps,
            values,
            args.period,
            args.lag
        )

        output = json.dumps(result, indent=2, allow_nan=False)

        if args.output:
            Path(args.output).write_text(
                output + "\n",
                encoding="utf-8"
            )
        else:
            print(output)

    except (ValueError, OSError) as error:
        print(f"Error: {error}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
