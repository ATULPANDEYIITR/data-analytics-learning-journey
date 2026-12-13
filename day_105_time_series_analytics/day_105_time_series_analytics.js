#!/usr/bin/env node
"use strict";

/*
 * Advanced Experimentation Analysis Toolkit
 * Node.js standard library only.
 *
 * Implements:
 * - Welch's independent two-sample t-test
 * - Holm-Bonferroni multiple-testing correction
 * - Bonferroni sequential-testing correction
 * - CUPED variance reduction
 * - Power analysis
 * - Experiment quality validation
 *
 * CSV:
 * experiment,look,variant,outcome,pre_period
 */

const fs = require("node:fs");

function parseArguments(argv) {
    const config = {
        input: null,
        alpha: 0.05,
        power: 0.80,
        mde: 1.0,
        sigma: 5.0,
        looks: 1
    };

    const allowed = new Set([
        "--input", "--alpha", "--power",
        "--mde", "--sigma", "--looks"
    ]);

    for (let i = 0; i < argv.length; i++) {
        const key = argv[i];

        if (!allowed.has(key) || i + 1 >= argv.length) {
            throw new Error(`Invalid argument: ${key}`);
        }

        const value = argv[++i];

        if (key === "--input") {
            config.input = value;
        } else {
            const parsed = Number(value);

            if (!Number.isFinite(parsed)) {
                throw new Error(`Invalid numeric value for ${key}`);
            }

            config[key.slice(2)] = parsed;
        }
    }

    if (!config.input) {
        throw new Error("Usage: node experiment.js --input data.csv");
    }

    validateProbability(config.alpha, "Alpha");
    validateProbability(config.power, "Power");

    if (config.looks < 1 || !Number.isInteger(config.looks)) {
        throw new Error("Looks must be a positive integer.");
    }

    if (config.mde <= 0 || config.sigma <= 0) {
        throw new Error("MDE and sigma must be positive.");
    }

    return config;
}

function validateProbability(value, name) {
    if (!(value > 0 && value < 1)) {
        throw new Error(`${name} must be between 0 and 1.`);
    }
}

function parseCSV(content) {
    const lines = content.replace(/^\uFEFF/, "")
        .split(/\r?\n/)
        .filter(line => line.trim() !== "");

    if (lines.length < 2) {
        throw new Error("CSV must contain a header and observations.");
    }

    const headers = lines[0].split(",").map(x => x.trim());

    const required = [
        "experiment", "look", "variant", "outcome", "pre_period"
    ];

    for (const name of required) {
        if (!headers.includes(name)) {
            throw new Error(`Missing required column: ${name}`);
        }
    }

    const index = Object.fromEntries(
        headers.map((name, i) => [name, i])
    );

    return lines.slice(1).map((line, offset) => {
        const fields = line.split(",");

        if (fields.length !== headers.length) {
            throw new Error(`Invalid CSV row ${offset + 2}.`);
        }

        const experiment = fields[index.experiment].trim();
        const variant = fields[index.variant].trim().toLowerCase();
        const look = Number(fields[index.look]);
        const outcome = Number(fields[index.outcome]);
        const preText = fields[index.pre_period].trim();
        const pre = preText === "" ? null : Number(preText);

        if (!experiment) {
            throw new Error(`Empty experiment name at row ${offset + 2}.`);
        }

        if (!["control", "treatment"].includes(variant)) {
            throw new Error(`Invalid variant at row ${offset + 2}.`);
        }

        if (!Number.isInteger(look) || look < 1) {
            throw new Error(`Invalid look at row ${offset + 2}.`);
        }

        if (!Number.isFinite(outcome)) {
            throw new Error(`Invalid outcome at row ${offset + 2}.`);
        }

        if (pre !== null && !Number.isFinite(pre)) {
            throw new Error(`Invalid pre-period value at row ${offset + 2}.`);
        }

        return { experiment, look, variant, outcome, pre };
    });
}

function mean(values) {
    if (values.length === 0) {
        throw new Error("Cannot calculate mean of an empty array.");
    }

    return values.reduce((a, b) => a + b, 0) / values.length;
}

function variance(values) {
    if (values.length < 2) {
        throw new Error("At least two values are required for variance.");
    }

    const m = mean(values);

    return values.reduce(
        (sum, x) => sum + (x - m) ** 2,
        0
    ) / (values.length - 1);
}

function normalCDF(x) {
    const sign = x < 0 ? -1 : 1;
    const z = Math.abs(x) / Math.sqrt(2);
    const t = 1 / (1 + 0.3275911 * z);

    const a1 = 0.254829592;
    const a2 = -0.284496736;
    const a3 = 1.421413741;
    const a4 = -1.453152027;
    const a5 = 1.061405429;

    const erf = 1 - (
        (((((a5 * t + a4) * t + a3) * t + a2) * t + a1) * t)
        * Math.exp(-z * z)
    );

    return 0.5 * (1 + sign * erf);
}

function normalQuantile(p) {
    if (!(p > 0 && p < 1)) {
        throw new Error("Probability must be between zero and one.");
    }

    const a = [
        -39.6968302866538, 220.946098424521,
        -275.928510447, 138.357751867,
        -30.6647980661, 2.50662827746
    ];

    const b = [
        -54.4760987982, 161.585836858,
        -155.69897986, 66.8013118877,
        -13.2806815529
    ];

    const c = [
        -0.00778489400243, -0.322396458041,
        -2.40075827716, -2.54973253934,
        4.37466414146, 2.9381639827
    ];

    const d = [
        0.00778469570904, 0.322467129070,
        2.44513413714, 3.75440866191
    ];

    const low = 0.02425;
    const high = 1 - low;

    if (p < low) {
        const q = Math.sqrt(-2 * Math.log(p));

        return (((((c[0] * q + c[1]) * q + c[2]) * q
            + c[3]) * q + c[4]) * q + c[5]) /
            ((((d[0] * q + d[1]) * q + d[2]) * q
            + d[3]) * q + 1);
    }

    if (p > high) {
        return -normalQuantile(1 - p);
    }

    const q = p - 0.5;
    const r = q * q;

    return (((((a[0] * r + a[1]) * r + a[2]) * r
        + a[3]) * r + a[4]) * r + a[5]) * q /
        (((((b[0] * r + b[1]) * r + b[2]) * r
        + b[3]) * r + b[4]) * r + 1);
}

function regularizedBeta(x, a, b) {
    if (x <= 0) return 0;
    if (x >= 1) return 1;

    const logBeta = (
        Math.lgamma ? Math.lgamma(a) : logGamma(a)
    );

    function logGamma(z) {
        const coefficients = [
            676.5203681218851, -1259.1392167224028,
            771.3234287776531, -176.6150291621406,
            12.507343278686905, -0.13857109526572012,
            9.984369578019572e-6, 1.5056327351493116e-7
        ];

        if (z < 0.5) {
            return Math.log(Math.PI)
                - Math.log(Math.sin(Math.PI * z))
                - logGamma(1 - z);
        }

        z -= 1;
        let value = 0.9999999999998099;

        coefficients.forEach((coefficient, i) => {
            value += coefficient / (z + i + 1);
        });

        const t = z + 7.5;

        return 0.5 * Math.log(2 * Math.PI)
            + (z + 0.5) * Math.log(t) - t + Math.log(value);
    }

    const bt = Math.exp(
        logGamma(a + b) - logGamma(a) - logGamma(b)
        + a * Math.log(x) + b * Math.log1p(-x)
    );

    function betaFraction(aa, bb, xx) {
        const qab = aa + bb;
        const qap = aa + 1;
        const qam = aa - 1;

        let c = 1;
        let d = 1 - qab * xx / qap;

        if (Math.abs(d) < 1e-300) d = 1e-300;

        d = 1 / d;
        let h = d;

        for (let m = 1; m <= 200; m++) {
            const m2 = 2 * m;

            let term = m * (bb - m) * xx /
                ((qam + m2) * (aa + m2));

            d = 1 + term * d;
            if (Math.abs(d) < 1e-300) d = 1e-300;

            c = 1 + term / c;
            if (Math.abs(c) < 1e-300) c = 1e-300;

            d = 1 / d;
            h *= d * c;

            term = -(aa + m) * (qab + m) * xx /
                ((aa + m2) * (qap + m2));

            d = 1 + term * d;
            if (Math.abs(d) < 1e-300) d = 1e-300;

            c = 1 + term / c;
            if (Math.abs(c) < 1e-300) c = 1e-300;

            d = 1 / d;

            const delta = d * c;
            h *= delta;

            if (Math.abs(delta - 1) < 3e-14) break;
        }

        return h;
    }

    if (x < (a + 1) / (a + b + 2)) {
        return bt * betaFraction(a, b, x) / a;
    }

    return 1 - bt * betaFraction(b, a, 1 - x) / b;
}

function welchTest(control, treatment) {
    if (control.length < 2 || treatment.length < 2) {
        throw new Error("Each group requires at least two observations.");
    }

    const mx = mean(control);
    const my = mean(treatment);
    const vx = variance(control);
    const vy = variance(treatment);

    const seSquared = vx / control.length + vy / treatment.length;
    const effect = my - mx;

    if (seSquared === 0) {
        return {
            effect,
            se: 0,
            p: effect === 0 ? 1 : 0
        };
    }

    const se = Math.sqrt(seSquared);

    const numerator = seSquared ** 2;
    const denominator =
        (vx / control.length) ** 2 / (control.length - 1)
        + (vy / treatment.length) ** 2 / (treatment.length - 1);

    const df = numerator / denominator;
    const t = Math.abs(effect) / se;

    const p = regularizedBeta(
        df / (df + t * t),
        df / 2,
        0.5
    );

    return { effect, se, p: Math.min(1, Math.max(0, p)) };
}

function cuped(control, treatment) {
    const rows = [...control, ...treatment];

    if (rows.some(row => row.pre === null)) {
        return {
            control: control.map(r => r.outcome),
            treatment: treatment.map(r => r.outcome),
            theta: 0,
            reduction: 0
        };
    }

    const outcomes = rows.map(r => r.outcome);
    const pre = rows.map(r => r.pre);

    const preMean = mean(pre);
    const outcomeMean = mean(outcomes);
    const preVariance = variance(pre);

    if (preVariance === 0) {
        return {
            control: control.map(r => r.outcome),
            treatment: treatment.map(r => r.outcome),
            theta: 0,
            reduction: 0
        };
    }

    const covariance = rows.reduce(
        (sum, row) =>
            sum + (row.pre - preMean) * (row.outcome - outcomeMean),
        0
    ) / rows.length;

    const theta = covariance / preVariance;

    const adjusted = rows.map(
        row => row.outcome - theta * (row.pre - preMean)
    );

    const originalVariance = variance(outcomes);
    const adjustedVariance = variance(adjusted);

    const reduction = originalVariance > 0
        ? Math.max(0, 1 - adjustedVariance / originalVariance)
        : 0;

    return {
        control: adjusted.slice(0, control.length),
        treatment: adjusted.slice(control.length),
        theta,
        reduction
    };
}

function holmCorrection(results) {
    const ordered = [...results].sort((a, b) => a.p - b.p);

    let previous = 0;

    ordered.forEach((result, index) => {
        const adjusted = Math.min(
            1,
            (ordered.length - index) * result.p
        );

        previous = Math.max(previous, adjusted);
        result.adjustedP = previous;
    });
}

function analyze(observations, looks) {
    const groups = new Map();

    for (const row of observations) {
        if (!groups.has(row.experiment)) {
            groups.set(row.experiment, []);
        }

        groups.get(row.experiment).push(row);
    }

    const results = [];

    for (const [name, rows] of [...groups.entries()].sort()) {
        const latestLook = Math.max(...rows.map(r => r.look));
        const current = rows.filter(r => r.look === latestLook);

        const control = current.filter(r => r.variant === "control");
        const treatment = current.filter(r => r.variant === "treatment");

        if (control.length < 2 || treatment.length < 2) {
            console.error(`WARNING: ${name}: insufficient observations.`);
            continue;
        }

        const adjusted = cuped(control, treatment);

        const test = welchTest(
            adjusted.control,
            adjusted.treatment
        );

        const warnings = [];

        if (latestLook > looks) {
            warnings.push("Observed look exceeds planned looks.");
        }

        if (latestLook < looks) {
            warnings.push("Fewer than planned interim looks completed.");
        }

        if (current.some(r => r.pre === null)) {
            warnings.push("CUPED unavailable because pre-period data is missing.");
        }

        if (control.length !== treatment.length) {
            warnings.push("Unequal group sizes.");
        }

        results.push({
            name,
            controlN: control.length,
            treatmentN: treatment.length,
            controlMean: mean(adjusted.control),
            treatmentMean: mean(adjusted.treatment),
            effect: test.effect,
            se: test.se,
            p: Math.min(1, test.p * looks),
            theta: adjusted.theta,
            reduction: adjusted.reduction,
            warnings
        });
    }

    holmCorrection(results);
    return results;
}

function requiredSampleSize(sigma, mde, alpha, power, looks) {
    const adjustedAlpha = alpha / looks;
    const zAlpha = normalQuantile(1 - adjustedAlpha / 2);
    const zPower = normalQuantile(power);

    return Math.ceil(
        2 * sigma ** 2 * (zAlpha + zPower) ** 2 / mde ** 2
    );
}

function main() {
    try {
        const config = parseArguments(process.argv.slice(2));

        const content = fs.readFileSync(config.input, "utf8");
        const observations = parseCSV(content);

        const results = analyze(observations, config.looks);

        console.log("\nADVANCED EXPERIMENTATION REPORT");
        console.log("=".repeat(75));

        for (const result of results) {
            console.log(`\nExperiment: ${result.name}`);
            console.log(`Control sample size: ${result.controlN}`);
            console.log(`Treatment sample size: ${result.treatmentN}`);
            console.log(`Control mean: ${result.controlMean.toFixed(6)}`);
            console.log(`Treatment mean: ${result.treatmentMean.toFixed(6)}`);
            console.log(`Treatment effect: ${result.effect.toFixed(6)}`);
            console.log(`Standard error: ${result.se.toFixed(6)}`);
            console.log(`Sequential p-value: ${result.p.toFixed(6)}`);
            console.log(`Holm-adjusted p-value: ${result.adjustedP.toFixed(6)}`);
            console.log(`CUPED theta: ${result.theta.toFixed(6)}`);
            console.log(`Variance reduction: ${(100 * result.reduction).toFixed(2)}%`);
            console.log(`Significant: ${result.adjustedP < config.alpha}`);

            result.warnings.forEach(
                warning => console.log(`WARNING: ${warning}`)
            );
        }

        const n = requiredSampleSize(
            config.sigma,
            config.mde,
            config.alpha,
            config.power,
            config.looks
        );

        console.log("\nPOWER ANALYSIS");
        console.log(`MDE: ${config.mde}`);
        console.log(`Standard deviation: ${config.sigma}`);
        console.log(`Target power: ${config.power}`);
        console.log(`Family alpha: ${config.alpha}`);
        console.log(`Planned looks: ${config.looks}`);
        console.log(`Required sample per group: ${n}`);
        console.log(`Total sample size: ${2 * n}`);

        console.log("\nTECHNICAL NOTES");
        console.log("- Sequential correction uses conservative Bonferroni spending.");
        console.log("- Holm correction controls family-wise error across experiments.");
        console.log("- CUPED requires a valid pre-treatment covariate.");
        console.log("- Power analysis uses a normal approximation.");
        console.log("- Valid randomization and causal identification remain necessary.");

    } catch (error) {
        console.error(`ERROR: ${error.message}`);
        process.exitCode = 1;
    }
}

main();
