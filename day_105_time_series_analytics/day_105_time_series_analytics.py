#!/usr/bin/env python3
"""
Advanced Experimentation Analysis Toolkit

Features:
- Welch's two-sample t-test
- Multiple-testing correction using Holm-Bonferroni
- Sequential-testing correction using Bonferroni alpha spending
- CUPED variance reduction
- Statistical power analysis and sample-size estimation
- Experiment data-quality and pitfall detection

Input CSV:
experiment,look,variant,outcome,pre_period
checkout,1,control,10.2,9.8
checkout,1,treatment,11.4,10.1

Dependencies: Python 3 standard library only.
"""

from __future__ import annotations

import argparse
import csv
import math
import statistics
import sys
from collections import defaultdict
from dataclasses import dataclass
from pathlib import Path


@dataclass
class Observation:
    experiment: str
    look: int
    variant: str
    outcome: float
    pre_period: float | None


@dataclass
class ExperimentResult:
    name: str
    control_n: int
    treatment_n: int
    control_mean: float
    treatment_mean: float
    effect: float
    standard_error: float
    p_value: float
    adjusted_p: float = 1.0
    cuped_theta: float = 0.0
    variance_reduction: float = 0.0
    warnings: list[str] | None = None


def validate_probability(value: float, name: str) -> None:
    if not 0 < value < 1:
        raise ValueError(f"{name} must be between 0 and 1.")


def load_data(path: Path) -> list[Observation]:
    observations = []

    with path.open("r", newline="", encoding="utf-8-sig") as file:
        reader = csv.DictReader(file)

        required = {"experiment", "look", "variant", "outcome", "pre_period"}
        if not reader.fieldnames or not required.issubset(reader.fieldnames):
            raise ValueError(f"CSV must contain columns: {sorted(required)}")

        for line, row in enumerate(reader, start=2):
            try:
                experiment = row["experiment"].strip()
                variant = row["variant"].strip().lower()

                if not experiment:
                    raise ValueError("Empty experiment name.")

                if variant not in {"control", "treatment"}:
                    raise ValueError("Variant must be control or treatment.")

                look = int(row["look"])
                outcome = float(row["outcome"])
                pre = (
                    float(row["pre_period"])
                    if row["pre_period"].strip()
                    else None
                )

                if look < 1:
                    raise ValueError("Look must be positive.")

                if not math.isfinite(outcome):
                    raise ValueError("Outcome must be finite.")

                if pre is not None and not math.isfinite(pre):
                    raise ValueError("Pre-period value must be finite.")

                observations.append(
                    Observation(experiment, look, variant, outcome, pre)
                )

            except (ValueError, TypeError, KeyError) as exc:
                raise ValueError(f"Invalid CSV row {line}: {exc}") from exc

    if not observations:
        raise ValueError("The input file contains no observations.")

    return observations


def normal_cdf(value: float) -> float:
    return 0.5 * math.erfc(-value / math.sqrt(2.0))


def normal_quantile(p: float) -> float:
    """Acklam approximation to the inverse standard normal CDF."""
    if not 0 < p < 1:
        raise ValueError("Probability must be between zero and one.")

    a = [
        -39.6968302866538, 220.946098424521,
        -275.928510447, 138.357751867,
        -30.6647980661, 2.50662827746
    ]
    b = [
        -54.4760987982, 161.585836858,
        -155.69897986, 66.8013118877,
        -13.2806815529
    ]
    c = [
        -0.00778489400243, -0.322396458041,
        -2.40075827716, -2.54973253934,
        4.37466414146, 2.9381639827
    ]
    d = [
        0.00778469570904, 0.322467129070,
        2.44513413714, 3.75440866191
    ]

    low = 0.02425
    high = 1 - low

    if p < low:
        q = math.sqrt(-2 * math.log(p))
        return (
            (((((c[0]*q+c[1])*q+c[2])*q+c[3])*q+c[4])*q+c[5])
            / ((((d[0]*q+d[1])*q+d[2])*q+d[3])*q+1)
        )

    if p > high:
        return -normal_quantile(1 - p)

    q = p - 0.5
    r = q * q

    return (
        (((((a[0]*r+a[1])*r+a[2])*r+a[3])*r+a[4])*r+a[5])*q
        / (((((b[0]*r+b[1])*r+b[2])*r+b[3])*r+b[4])*r+1)
    )


def welch_test(x: list[float], y: list[float]) -> tuple[float, float, float]:
    """Return difference, standard error and approximate two-sided p-value."""
    if len(x) < 2 or len(y) < 2:
        raise ValueError("Each variant requires at least two observations.")

    mx, my = statistics.mean(x), statistics.mean(y)
    vx, vy = statistics.variance(x), statistics.variance(y)

    se_squared = vx / len(x) + vy / len(y)

    if se_squared == 0:
        if mx == my:
            return my - mx, 0.0, 1.0
        return my - mx, 0.0, 0.0

    se = math.sqrt(se_squared)

    # Welch-Satterthwaite degrees of freedom.
    numerator = se_squared ** 2
    denominator = (
        (vx / len(x)) ** 2 / (len(x) - 1)
        + (vy / len(y)) ** 2 / (len(y) - 1)
    )

    df = numerator / denominator if denominator > 0 else float("inf")

    # Student's t distribution using its regularized incomplete beta.
    def betacf(a: float, b: float, xval: float) -> float:
        qab, qap, qam = a + b, a + 1, a - 1
        cval = 1.0
        dval = 1.0 - qab * xval / qap
        dval = 1e-300 if abs(dval) < 1e-300 else dval
        dval = 1.0 / dval
        h = dval

        for m in range(1, 201):
            m2 = 2 * m
            aa = m * (b - m) * xval / (
                (qam + m2) * (a + m2)
            )
            dval = 1 + aa * dval
            dval = 1e-300 if abs(dval) < 1e-300 else dval
            cval = 1 + aa / cval
            cval = 1e-300 if abs(cval) < 1e-300 else cval
            dval = 1 / dval
            h *= dval * cval

            aa = -(a + m) * (qab + m) * xval / (
                (a + m2) * (qap + m2)
            )
            dval = 1 + aa * dval
            dval = 1e-300 if abs(dval) < 1e-300 else dval
            cval = 1 + aa / cval
            cval = 1e-300 if abs(cval) < 1e-300 else cval
            dval = 1 / dval
            delta = dval * cval
            h *= delta

            if abs(delta - 1) < 3e-14:
                break

        return h

    def regularized_beta(xval: float, a: float, b: float) -> float:
        if xval <= 0:
            return 0.0
        if xval >= 1:
            return 1.0

        log_bt = (
            math.lgamma(a + b)
            - math.lgamma(a)
            - math.lgamma(b)
            + a * math.log(xval)
            + b * math.log1p(-xval)
        )
        bt = math.exp(log_bt)

        if xval < (a + 1) / (a + b + 2):
            return bt * betacf(a, b, xval) / a

        return 1 - bt * betacf(b, a, 1 - xval) / b

    t_stat = abs(my - mx) / se
    p_value = (
        regularized_beta(df / (df + t_stat ** 2), df / 2, 0.5)
        if math.isfinite(df)
        else math.erfc(t_stat / math.sqrt(2))
    )

    return my - mx, se, min(1.0, max(0.0, p_value))


def cuped_adjust(
    control: list[Observation],
    treatment: list[Observation]
) -> tuple[list[float], list[float], float, float]:
    """Adjust outcomes using a shared pre-experiment covariate."""
    all_rows = control + treatment

    if any(row.pre_period is None for row in all_rows):
        return (
            [r.outcome for r in control],
            [r.outcome for r in treatment],
            0.0,
            0.0
        )

    outcomes = [r.outcome for r in all_rows]
    covariates = [r.pre_period for r in all_rows]

    mean_pre = statistics.mean(covariates)
    mean_outcome = statistics.mean(outcomes)

    variance_pre = statistics.variance(covariates)

    if variance_pre == 0:
        return outcomes[:len(control)], outcomes[len(control):], 0.0, 0.0

    covariance = statistics.mean(
        (x - mean_pre) * (y - mean_outcome)
        for x, y in zip(covariates, outcomes)
    )

    theta = covariance / variance_pre

    adjusted = [
        row.outcome - theta * (row.pre_period - mean_pre)
        for row in all_rows
    ]

    original_variance = statistics.variance(outcomes)
    adjusted_variance = statistics.variance(adjusted)

    reduction = (
        max(0.0, 1 - adjusted_variance / original_variance)
        if original_variance > 0 else 0.0
    )

    return (
        adjusted[:len(control)],
        adjusted[len(control):],
        theta,
        reduction
    )


def holm_correction(results: list[ExperimentResult]) -> None:
    """Apply Holm-Bonferroni correction to sequentially adjusted p-values."""
    ordered = sorted(results, key=lambda result: result.p_value)
    total = len(ordered)
    previous = 0.0

    for index, result in enumerate(ordered):
        adjusted = min(
            1.0,
            (total - index) * result.p_value
        )
        previous = max(previous, adjusted)
        result.adjusted_p = previous


def analyze(
    observations: list[Observation],
    looks: int
) -> list[ExperimentResult]:
    experiments = defaultdict(list)

    for row in observations:
        experiments[row.experiment].append(row)

    results = []

    for name, rows in sorted(experiments.items()):
        latest_look = max(row.look for row in rows)
        rows = [row for row in rows if row.look == latest_look]

        control = [r for r in rows if r.variant == "control"]
        treatment = [r for r in rows if r.variant == "treatment"]

        if len(control) < 2 or len(treatment) < 2:
            print(
                f"WARNING: {name}: insufficient observations at latest look.",
                file=sys.stderr
            )
            continue

        warnings = []

        if latest_look > looks:
            warnings.append("Observed look exceeds planned number of looks.")

        if latest_look < looks:
            warnings.append("Analysis performed before all planned looks.")

        if any(r.pre_period is None for r in rows):
            warnings.append("Missing pre-period data; CUPED unavailable.")

        if len(control) != len(treatment):
            warnings.append("Unequal group sizes.")

        cx, tx, theta, reduction = cuped_adjust(control, treatment)

        effect, se, p = welch_test(cx, tx)

        # Conservative Bonferroni spending across planned interim looks.
        sequential_p = min(1.0, p * looks)

        results.append(
            ExperimentResult(
                name=name,
                control_n=len(control),
                treatment_n=len(treatment),
                control_mean=statistics.mean(cx),
                treatment_mean=statistics.mean(tx),
                effect=effect,
                standard_error=se,
                p_value=sequential_p,
                cuped_theta=theta,
                variance_reduction=reduction,
                warnings=warnings
            )
        )

    holm_correction(results)
    return results


def sample_size_per_group(
    sigma: float,
    mde: float,
    alpha: float,
    power: float,
    looks: int
) -> int:
    """Approximate equal-sized two-arm sample size using normal quantiles."""
    if sigma <= 0 or mde <= 0:
        raise ValueError("Standard deviation and MDE must be positive.")

    validate_probability(alpha, "Alpha")
    validate_probability(power, "Power")

    if looks < 1:
        raise ValueError("Number of looks must be positive.")

    adjusted_alpha = alpha / looks

    z_alpha = normal_quantile(1 - adjusted_alpha / 2)
    z_power = normal_quantile(power)

    n = (
        2 * sigma ** 2 * (z_alpha + z_power) ** 2
        / mde ** 2
    )

    return math.ceil(n)


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Advanced experimentation analysis toolkit."
    )

    parser.add_argument("--input", required=True, type=Path)
    parser.add_argument("--alpha", type=float, default=0.05)
    parser.add_argument("--power", type=float, default=0.80)
    parser.add_argument("--mde", type=float, default=1.0)
    parser.add_argument("--sigma", type=float, default=5.0)
    parser.add_argument("--looks", type=int, default=1)

    args = parser.parse_args()

    try:
        validate_probability(args.alpha, "Alpha")
        validate_probability(args.power, "Power")

        if args.looks < 1:
            raise ValueError("Looks must be positive.")

        observations = load_data(args.input)
        results = analyze(observations, args.looks)

        print("\nADVANCED EXPERIMENTATION REPORT")
        print("=" * 100)

        if not results:
            print("No experiments could be analyzed.")
        else:
            for result in results:
                significant = result.adjusted_p < args.alpha

                print(f"\nExperiment: {result.name}")
                print(f"Control n: {result.control_n}")
                print(f"Treatment n: {result.treatment_n}")
                print(f"Control mean: {result.control_mean:.6f}")
                print(f"Treatment mean: {result.treatment_mean:.6f}")
                print(f"Treatment effect: {result.effect:.6f}")
                print(f"Standard error: {result.standard_error:.6f}")
                print(f"Sequentially adjusted p-value: {result.p_value:.6f}")
                print(f"Holm-adjusted p-value: {result.adjusted_p:.6f}")
                print(f"CUPED theta: {result.cuped_theta:.6f}")
                print(f"CUPED variance reduction: {result.variance_reduction:.2%}")
                print(f"Significant at alpha={args.alpha}: {significant}")

                for warning in result.warnings or []:
                    print(f"WARNING: {warning}")

        required = sample_size_per_group(
            args.sigma,
            args.mde,
            args.alpha,
            args.power,
            args.looks
        )

        print("\nPOWER ANALYSIS")
        print("-" * 50)
        print(f"Minimum detectable effect: {args.mde}")
        print(f"Assumed standard deviation: {args.sigma}")
        print(f"Target power: {args.power:.2%}")
        print(f"Family alpha: {args.alpha}")
        print(f"Planned looks: {args.looks}")
        print(f"Required sample size per group: {required}")
        print(f"Total required sample size: {2 * required}")

        print("\nIMPORTANT STATISTICAL LIMITATIONS")
        print("- Bonferroni sequential correction is conservative.")
        print("- Holm correction controls family-wise error across experiments.")
        print("- CUPED assumes a pre-treatment covariate.")
        print("- Power calculation uses a normal approximation.")
        print("- This program does not establish causal validity or randomization.")

        return 0

    except (OSError, ValueError, ArithmeticError) as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
