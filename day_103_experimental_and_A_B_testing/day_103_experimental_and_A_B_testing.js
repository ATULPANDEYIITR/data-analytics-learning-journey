#!/usr/bin/env node
"use strict";

/*
 * Experimentation and A/B Testing
 * Independent Node.js implementation.
 * No external dependencies.
 */

const crypto = require("node:crypto");

function validateProbability(value, name) {
    if (!Number.isFinite(value) || value <= 0 || value >= 1) {
        throw new Error(`${name} must be between 0 and 1.`);
    }
}

function normalCDF(x) {
    return 0.5 * (1 + erf(x / Math.SQRT2));
}

function erf(x) {
    const sign = Math.sign(x);
    x = Math.abs(x);

    const t = 1 / (1 + 0.3275911 * x);
    const coefficients = [
        0.254829592, -0.284496736,
        1.421413741, -1.453152027, 1.061405429
    ];

    const polynomial =
        (((((coefficients[4] * t + coefficients[3]) * t
        + coefficients[2]) * t + coefficients[1]) * t
        + coefficients[0]) * t);

    return sign * (1 - polynomial * Math.exp(-x * x));
}

function inverseNormal(p) {
    validateProbability(p, "Probability");

    const a = [
        -39.69683028665376, 220.9460984245205,
        -275.9285104469687, 138.357751867269,
        -30.66479806614716, 2.506628277459239
    ];

    const b = [
        -54.47609879822406, 161.5858368580409,
        -155.6989798598866, 66.80131188771972,
        -13.28068155288572
    ];

    const c = [
        -0.007784894002430293, -0.3223964580411365,
        -2.400758277161838, -2.549732539343734,
        4.374664141464968, 2.938163982698783
    ];

    const d = [
        0.007784695709041462, 0.3224671290700398,
        2.445134137142996, 3.754408661907416
    ];

    if (p < 0.02425) {
        const q = Math.sqrt(-2 * Math.log(p));
        return (((((c[0]*q+c[1])*q+c[2])*q+c[3])*q+c[4])*q+c[5]) /
            ((((d[0]*q+d[1])*q+d[2])*q+d[3])*q+1);
    }

    if (p > 0.97575) {
        const q = Math.sqrt(-2 * Math.log(1-p));
        return -(((((c[0]*q+c[1])*q+c[2])*q+c[3])*q+c[4])*q+c[5]) /
            ((((d[0]*q+d[1])*q+d[2])*q+d[3])*q+1);
    }

    const q = p - 0.5;
    const r = q * q;

    return (((((a[0]*r+a[1])*r+a[2])*r+a[3])*r+a[4])*r+a[5])*q /
        (((((b[0]*r+b[1])*r+b[2])*r+b[3])*r+b[4])*r+1);
}

function calculateSampleSize(baseline, mde, alpha, power) {
    validateProbability(baseline, "Baseline");
    validateProbability(alpha, "Alpha");
    validateProbability(power, "Power");

    if (!Number.isFinite(mde) || mde <= 0 || baseline + mde >= 1) {
        throw new Error("MDE must be positive and baseline + MDE must be below 1.");
    }

    const treatment = baseline + mde;
    const pooled = (baseline + treatment) / 2;

    const za = inverseNormal(1 - alpha / 2);
    const zp = inverseNormal(power);

    const numerator = Math.pow(
        za * Math.sqrt(2 * pooled * (1 - pooled)) +
        zp * Math.sqrt(
            baseline * (1 - baseline) +
            treatment * (1 - treatment)
        ), 2
    );

    return Math.ceil(numerator / (mde * mde));
}

function randomize(userId, seed, treatmentRatio = 0.5) {
    if (!userId || typeof userId !== "string") {
        throw new Error("User ID must be a non-empty string.");
    }

    if (!Number.isFinite(treatmentRatio) ||
        treatmentRatio <= 0 || treatmentRatio >= 1) {
        throw new Error("Treatment ratio must be between 0 and 1.");
    }

    const digest = crypto.createHash("sha256")
        .update(`${seed}:${userId}`, "utf8")
        .digest();

    const randomValue = digest.readBigUInt64BE(0);
    const threshold = BigInt(Math.floor(treatmentRatio * 1e9));

    return randomValue % 1000000000n < threshold
        ? "treatment" : "control";
}

function analyze(cn, cc, tn, tc, alpha, mde) {
    if (![cn, cc, tn, tc].every(Number.isSafeInteger)) {
        throw new Error("Sample sizes and conversions must be safe integers.");
    }

    if (cn <= 0 || tn <= 0 || cc < 0 || cc > cn || tc < 0 || tc > tn) {
        throw new Error("Invalid sample sizes or conversion counts.");
    }

    validateProbability(alpha, "Alpha");

    if (!Number.isFinite(mde) || mde <= 0) {
        throw new Error("MDE must be positive.");
    }

    const p1 = cc / cn;
    const p2 = tc / tn;
    const difference = p2 - p1;

    const pooled = (cc + tc) / (cn + tn);
    const se = Math.sqrt(pooled * (1 - pooled) * (1 / cn + 1 / tn));

    let z;
    let pValue;

    if (se === 0) {
        z = difference === 0 ? 0 : Math.sign(difference) * Infinity;
        pValue = difference === 0 ? 1 : 0;
    } else {
        z = difference / se;
        pValue = Math.min(1, 2 * (1 - normalCDF(Math.abs(z))));
    }

    const unpooledSE = Math.sqrt(
        p1 * (1-p1) / cn + p2 * (1-p2) / tn
    );

    const margin = inverseNormal(1-alpha/2) * unpooledSE;

    return {
        controlRate: p1,
        treatmentRate: p2,
        absoluteLift: difference,
        relativeLift: p1 > 0 ? difference / p1 : null,
        zScore: z,
        pValue,
        confidenceInterval: [
            difference - margin,
            difference + margin
        ],
        statisticallySignificant: pValue < alpha,
        practicallySignificant: difference >= mde,
        successfulExperiment: pValue < alpha && difference >= mde
    };
}

function parseArguments(args) {
    const defaults = {
        "control-n": 10000,
        "control-conversions": 1000,
        "treatment-n": 10000,
        "treatment-conversions": 1150,
        "baseline": 0.10,
        "mde": 0.01,
        "alpha": 0.05,
        "power": 0.80,
        "seed": "experiment-2026",
        "user-id": "user-001"
    };

    for (let i = 0; i < args.length; i++) {
        if (!args[i].startsWith("--")) {
            throw new Error(`Unexpected argument: ${args[i]}`);
        }

        const key = args[i].slice(2);
        if (!(key in defaults)) {
            throw new Error(`Unknown argument: ${args[i]}`);
        }

        if (i + 1 >= args.length || args[i+1].startsWith("--")) {
            throw new Error(`Missing value for ${args[i]}`);
        }

        defaults[key] = args[++i];
    }

    for (const key of Object.keys(defaults)) {
        if (typeof defaults[key] === "number") {
            defaults[key] = Number(defaults[key]);
            if (!Number.isFinite(defaults[key])) {
                throw new Error(`Invalid numeric argument: ${key}`);
            }
        }
    }

    return defaults;
}

function main() {
    const args = parseArguments(process.argv.slice(2));

    const result = analyze(
        args["control-n"],
        args["control-conversions"],
        args["treatment-n"],
        args["treatment-conversions"],
        args.alpha,
        args.mde
    );

    const sampleSize = calculateSampleSize(
        args.baseline, args.mde, args.alpha, args.power
    );

    const pct = value => `${(value * 100).toFixed(4)}%`;

    console.log("\n========== A/B TESTING REPORT ==========");
    console.log(`Control sample size:       ${args["control-n"]}`);
    console.log(`Treatment sample size:     ${args["treatment-n"]}`);
    console.log(`Control conversion rate:   ${pct(result.controlRate)}`);
    console.log(`Treatment conversion rate: ${pct(result.treatmentRate)}`);
    console.log(`Absolute lift:             ${pct(result.absoluteLift)}`);
    console.log(`Relative lift:              ${
        result.relativeLift === null ? "Undefined" : pct(result.relativeLift)
    }`);
    console.log(`Z-score:                   ${result.zScore}`);
    console.log(`P-value:                   ${result.pValue.toFixed(6)}`);
    console.log(`Confidence interval:       [${pct(result.confidenceInterval[0])}, ${pct(result.confidenceInterval[1])}]`);
    console.log(`Statistically significant: ${result.statisticallySignificant}`);
    console.log(`Practically significant:   ${result.practicallySignificant}`);
    console.log(`Successful experiment:     ${result.successfulExperiment}`);

    console.log("\n========== SAMPLE SIZE PLANNING ==========");
    console.log(`Required per group:        ${sampleSize}`);
    console.log(`Required total:            ${sampleSize * 2}`);

    console.log("\n========== RANDOMIZATION ==========");
    console.log(`User ID:                   ${args["user-id"]}`);
    console.log(`Assigned group:            ${randomize(args["user-id"], args.seed)}`);
}

try {
    main();
} catch (error) {
    console.error(`Error: ${error.message}`);
    process.exitCode = 1;
}
