#!/usr/bin/env python3
"""
Experimentation and A/B Testing
Control vs Treatment, Randomization, Sample Size,
Statistical Significance and Practical Significance.

Python 3 standard library only.
"""

import argparse
import hashlib
import math
import sys


def normal_cdf(x):
    return 0.5 * math.erfc(-x / math.sqrt(2.0))


def inverse_normal(p):
    """Acklam's approximation to the inverse standard normal CDF."""
    if not 0.0 < p < 1.0:
        raise ValueError("Probability must be between 0 and 1.")

    a = [-39.69683028665376, 220.9460984245205,
         -275.9285104469687, 138.3577518672690,
         -30.66479806614716, 2.506628277459239]
    b = [-54.47609879822406, 161.5858368580409,
         -155.6989798598866, 66.80131188771972,
         -13.28068155288572]
    c = [-0.007784894002430293, -0.3223964580411365,
         -2.400758277161838, -2.549732539343734,
         4.374664141464968, 2.938163982698783]
    d = [0.007784695709041462, 0.3224671290700398,
         2.445134137142996, 3.754408661907416]

    low, high = 0.02425, 0.97575

    if p < low:
        q = math.sqrt(-2 * math.log(p))
        return (((((c[0]*q+c[1])*q+c[2])*q+c[3])*q+c[4])*q+c[5]) / \
               ((((d[0]*q+d[1])*q+d[2])*q+d[3])*q+1)

    if p > high:
        q = math.sqrt(-2 * math.log(1-p))
        return -(((((c[0]*q+c[1])*q+c[2])*q+c[3])*q+c[4])*q+c[5]) / \
                ((((d[0]*q+d[1])*q+d[2])*q+d[3])*q+1)

    q = p - 0.5
    r = q*q
    return (((((a[0]*r+a[1])*r+a[2])*r+a[3])*r+a[4])*r+a[5])*q / \
           (((((b[0]*r+b[1])*r+b[2])*r+b[3])*r+b[4])*r+1)


def calculate_sample_size(baseline, mde, alpha, power):
    """Calculate approximate equal sample size per group."""
    treatment = baseline + mde

    if treatment >= 1:
        raise ValueError("Baseline plus MDE must be below 1.")

    pooled = (baseline + treatment) / 2
    z_alpha = inverse_normal(1 - alpha / 2)
    z_power = inverse_normal(power)

    numerator = (
        z_alpha * math.sqrt(2 * pooled * (1 - pooled))
        + z_power * math.sqrt(
            baseline * (1 - baseline)
            + treatment * (1 - treatment)
        )
    ) ** 2

    return math.ceil(numerator / (mde ** 2))


def randomize(user_id, seed, treatment_ratio=0.5):
    """Deterministic, reproducible assignment using SHA-256."""
    if not 0 < treatment_ratio < 1:
        raise ValueError("Treatment ratio must be between 0 and 1.")

    value = f"{seed}:{user_id}".encode("utf-8")
    digest = hashlib.sha256(value).digest()
    number = int.from_bytes(digest[:8], "big") / (2**64)

    return "treatment" if number < treatment_ratio else "control"


def analyze(control_n, control_conversions,
            treatment_n, treatment_conversions, alpha, mde):

    if min(control_n, treatment_n) <= 0:
        raise ValueError("Group sizes must be positive.")

    if not (0 <= control_conversions <= control_n):
        raise ValueError("Invalid control conversions.")

    if not (0 <= treatment_conversions <= treatment_n):
        raise ValueError("Invalid treatment conversions.")

    if not 0 < alpha < 1:
        raise ValueError("Alpha must be between 0 and 1.")

    if mde <= 0:
        raise ValueError("MDE must be positive.")

    p1 = control_conversions / control_n
    p2 = treatment_conversions / treatment_n
    difference = p2 - p1

    pooled = (
        control_conversions + treatment_conversions
    ) / (control_n + treatment_n)

    standard_error = math.sqrt(
        pooled * (1 - pooled) *
        (1 / control_n + 1 / treatment_n)
    )

    if standard_error == 0:
        z_score = 0.0 if difference == 0 else math.copysign(
            math.inf, difference
        )
        p_value = 1.0 if difference == 0 else 0.0
    else:
        z_score = difference / standard_error
        p_value = 2 * (1 - normal_cdf(abs(z_score)))

    unpooled_se = math.sqrt(
        p1 * (1-p1) / control_n
        + p2 * (1-p2) / treatment_n
    )

    margin = inverse_normal(1-alpha/2) * unpooled_se
    ci_low = difference - margin
    ci_high = difference + margin

    relative_lift = difference / p1 if p1 > 0 else None

    statistically_significant = p_value < alpha
    practically_significant = difference >= mde

    return {
        "control_rate": p1,
        "treatment_rate": p2,
        "absolute_lift": difference,
        "relative_lift": relative_lift,
        "z_score": z_score,
        "p_value": p_value,
        "confidence_interval": (ci_low, ci_high),
        "statistically_significant": statistically_significant,
        "practically_significant": practically_significant,
        "successful_experiment": (
            statistically_significant and practically_significant
        )
    }


def main():
    parser = argparse.ArgumentParser(
        description="A/B testing statistical analysis."
    )

    parser.add_argument("--control-n", type=int, default=10000)
    parser.add_argument("--control-conversions", type=int, default=1000)
    parser.add_argument("--treatment-n", type=int, default=10000)
    parser.add_argument("--treatment-conversions", type=int, default=1150)
    parser.add_argument("--baseline", type=float, default=0.10)
    parser.add_argument("--mde", type=float, default=0.01)
    parser.add_argument("--alpha", type=float, default=0.05)
    parser.add_argument("--power", type=float, default=0.80)
    parser.add_argument("--seed", default="experiment-2026")
    parser.add_argument("--user-id", default="user-001")

    args = parser.parse_args()

    try:
        if not 0 < args.baseline < 1:
            raise ValueError("Baseline must be between 0 and 1.")

        if not 0 < args.power < 1:
            raise ValueError("Power must be between 0 and 1.")

        required = calculate_sample_size(
            args.baseline, args.mde, args.alpha, args.power
        )

        result = analyze(
            args.control_n,
            args.control_conversions,
            args.treatment_n,
            args.treatment_conversions,
            args.alpha,
            args.mde
        )

        print("\n========== A/B TESTING REPORT ==========")
        print(f"Control sample size:       {args.control_n}")
        print(f"Treatment sample size:     {args.treatment_n}")
        print(f"Control conversion rate:   {result['control_rate']:.4%}")
        print(f"Treatment conversion rate: {result['treatment_rate']:.4%}")
        print(f"Absolute lift:             {result['absolute_lift']:.4%}")

        if result["relative_lift"] is not None:
            print(f"Relative lift:             {result['relative_lift']:.2%}")
        else:
            print("Relative lift:             Undefined (zero baseline)")

        print(f"Z-score:                   {result['z_score']:.4f}")
        print(f"P-value:                   {result['p_value']:.6f}")

        low, high = result["confidence_interval"]
        print(f"95% confidence interval:   [{low:.4%}, {high:.4%}]")

        print(f"Statistically significant: {result['statistically_significant']}")
        print(f"Practically significant:   {result['practically_significant']}")
        print(f"Successful experiment:     {result['successful_experiment']}")

        print("\n========== SAMPLE SIZE PLANNING ==========")
        print(f"Baseline conversion rate: {args.baseline:.2%}")
        print(f"Minimum detectable effect: {args.mde:.2%}")
        print(f"Significance level:        {args.alpha:.2%}")
        print(f"Statistical power:         {args.power:.2%}")
        print(f"Required sample per arm:   {required:,}")
        print(f"Required total sample:     {required * 2:,}")

        print("\n========== RANDOMIZATION ==========")
        print(f"User ID:                   {args.user_id}")
        print(f"Seed:                      {args.seed}")
        print(f"Assigned group:            "
              f"{randomize(args.user_id, args.seed)}")

    except (ValueError, OverflowError) as error:
        print(f"Error: {error}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
