# Advanced Experimentation Analysis Toolkit

## 1. Problem Statement

Advanced experimentation involves more than comparing the average outcomes of two groups.

When organizations run multiple A/B tests, repeatedly inspect experimental results, or analyze noisy behavioral data, ordinary statistical testing can produce misleading conclusions.

This project implements a multi-language experimentation analysis toolkit covering five important areas:

1. Multiple testing and false-positive control.
2. Sequential testing and repeated significance checks.
3. CUPED (Controlled-experiment Using Pre-Experiment Data).
4. Statistical power analysis and sample-size estimation.
5. Experiment pitfalls and data-quality validation.

The same underlying statistical workflow is independently implemented in Python, JavaScript, C++17, Java 17, and PostgreSQL.

## 2. Objectives

The toolkit aims to:

- Estimate the treatment effect.
- Compare control and treatment groups.
- Calculate standard errors and p-values.
- Reduce variance using pre-experiment measurements.
- Control false positives across multiple experiments.
- Account conservatively for planned interim analyses.
- Estimate required sample sizes.
- Detect common experimental data problems.

## 3. Input Data Structure

All implementations use the same CSV structure.

Required columns:

| Column | Data type | Description |
|---|---|---|
| experiment | String | Experiment identifier |
| look | Integer | Interim analysis number |
| variant | String | control or treatment |
| outcome | Numeric | Measured experimental outcome |
| pre_period | Numeric or empty | Pre-treatment covariate |

Example:

    experiment,look,variant,outcome,pre_period
    checkout,1,control,10.2,9.8
    checkout,1,control,10.5,10.0
    checkout,1,control,9.9,9.5
    checkout,1,control,10.7,10.2
    checkout,1,treatment,11.4,10.1
    checkout,1,treatment,11.8,10.3
    checkout,1,treatment,11.2,9.9
    checkout,1,treatment,12.0,10.5

The example is a small demonstration dataset, not sufficient evidence for a production experiment.

All implementations expect simple comma-separated fields without embedded commas or quoted multiline fields.

## 4. Statistical Methods

### 4.1 Welch's Two-Sample t-Test

The treatment effect is:

\[
\Delta = \bar X_T-\bar X_C
\]

Where:

- \(\bar X_T\) is the treatment-group mean.
- \(\bar X_C\) is the control-group mean.

The standard error is:

\[
SE =
\sqrt{
\frac{s_T^2}{n_T}
+
\frac{s_C^2}{n_C}
}
\]

Welch's test is used because it does not require equal population variances.

The approximate degrees of freedom are calculated using the Welch-Satterthwaite equation:

\[
df =
\frac{
\left(\frac{s_T^2}{n_T}+\frac{s_C^2}{n_C}\right)^2
}{
\frac{(s_T^2/n_T)^2}{n_T-1}
+
\frac{(s_C^2/n_C)^2}{n_C-1}
}
\]

The implementation calculates a two-sided p-value using the regularized incomplete beta function.

### 4.2 Multiple Testing

Testing multiple hypotheses increases the probability of false positives.

For example, conducting 20 independent tests at a significance level of 0.05 creates a substantial chance of obtaining at least one false-positive result.

The toolkit implements the Holm-Bonferroni procedure.

First, order the p-values:

\[
p_{(1)} \leq p_{(2)} \leq \cdots \leq p_{(m)}
\]

Calculate:

\[
p_{(i),adjusted}
=
\min(1,(m-i+1)p_{(i)})
\]

The final adjusted values are made monotonically nondecreasing.

Holm correction controls the family-wise error rate and is generally less conservative than ordinary Bonferroni correction.

### 4.3 Sequential Testing

Repeatedly examining experimental results creates an additional statistical problem.

An experimenter might:

1. Start an experiment.
2. Examine its results.
3. Continue collecting observations.
4. Examine the results again.
5. Stop when statistical significance appears.

Repeated unadjusted testing increases false-positive risk.

The toolkit implements conservative Bonferroni correction across planned interim looks:

\[
p_{sequential}
=
\min(1,L \times p)
\]

Where \(L\) is the planned number of interim looks.

This is a simple family-wise correction, not an alpha-spending group-sequential design.

More advanced sequential methods include:

- O'Brien-Fleming boundaries.
- Pocock boundaries.
- Lan-DeMets alpha spending.
- Always-valid p-values.
- Confidence sequences.

These methods should be considered when frequent monitoring or early stopping is required.

### 4.4 CUPED

CUPED reduces experimental variance using information collected before treatment assignment.

The adjusted outcome is:

\[
Y_{CUPED}
=
Y-\theta(X-\bar X)
\]

Where:

- \(Y\) is the observed outcome.
- \(X\) is the pre-experiment covariate.
- \(\bar X\) is its overall mean.
- \(\theta\) is the adjustment coefficient.

The coefficient is:

\[
\theta =
\frac{\operatorname{Cov}(Y,X)}
{\operatorname{Var}(X)}
\]

The adjusted outcomes are then used for treatment-effect estimation.

The theoretical variance relationship is:

\[
\operatorname{Var}(Y_{CUPED})
=
\operatorname{Var}(Y)(1-\rho^2)
\]

Under the corresponding population linear-projection assumptions, where \(\rho\) is the correlation between the outcome and covariate.

CUPED works best when the pre-experiment covariate strongly predicts the outcome.

Important requirements:

- Covariates must be measured before treatment.
- Treatment assignment must remain valid.
- Covariate availability must be checked.
- Treatment-affected variables must not be used as pre-treatment covariates.

If pre-period observations are missing, the implementations fall back to unadjusted outcomes.

### 4.5 Power Analysis

Statistical power is the probability of detecting a specified effect when that effect truly exists.

\[
Power=1-\beta
\]

Where \(\beta\) is the Type II error probability.

For a two-sided, equally allocated, independent two-group experiment, an approximate sample size per group is:

\[
n =
\frac{
2\sigma^2
(Z_{1-\alpha/2}+Z_{1-\beta})^2
}{
\delta^2
}
\]

Where:

- \(\sigma\) is the assumed outcome standard deviation.
- \(\delta\) is the minimum detectable effect.
- \(\alpha\) is the significance level.
- \(1-\beta\) is the target power.

The toolkit uses a normal approximation.

For sequential experiments, the calculation divides alpha by the planned number of looks before calculating the required sample size.

For multiple experiments, a separate multiplicity adjustment may also be necessary. The provided sample-size calculation does not combine Holm's data-dependent adjustment with the power calculation.

## 5. Experiment Pitfalls

The toolkit provides basic warnings for common issues.

| Pitfall | Potential consequence |
|---|---|
| Multiple uncorrected tests | Increased false-positive risk |
| Repeated unadjusted significance checks | Inflated Type I error |
| Insufficient sample size | Low statistical power |
| Missing pre-period measurements | Reduced CUPED applicability |
| Unequal group sizes | Potential allocation or implementation problems |
| Incorrect randomization | Biased treatment-effect estimates |
| Sample-ratio mismatch | Possible assignment or instrumentation failure |
| Peeking and early stopping | Invalid ordinary fixed-horizon inference |
| Post-treatment covariates | Biased adjustment |
| Novelty effects | Misleading short-term results |
| Seasonality | Confounded comparisons |
| Interference between participants | Violation of independent-treatment assumptions |
| Metric selection after observing results | Researcher degrees of freedom |

A warning is a diagnostic, not proof that an experiment is invalid.

## 6. Implementation Details

### Python

File: `advanced_experimentation.py`

Implementation characteristics:

- Python 3.
- Standard-library-only implementation.
- Dataclasses for structured observations and results.
- Dictionary-based experiment grouping.
- Welch's t-test.
- Regularized incomplete beta calculation.
- CUPED adjustment.
- Holm correction.
- Power analysis.
- Command-line argument validation.

### JavaScript

File: `advanced_experimentation.js`

Implementation characteristics:

- Node.js.
- Native file-system API.
- ES6 data structures.
- Map-based experiment grouping.
- Explicit statistical helper functions.
- Native error handling.
- Independent CUPED and multiple-testing implementation.

### C++17

File: `advanced_experimentation.cpp`

Implementation characteristics:

- Standard C++17.
- STL containers and algorithms.
- Strongly typed statistical structures.
- Efficient grouped data processing.
- Explicit exception handling.
- Numerical calculations using standard mathematical functions.

### Java 17

File: `AdvancedExperimentation.java`

Implementation characteristics:

- Java 17.
- Records for observation and statistical result structures.
- Streams for aggregation.
- TreeMap for deterministic experiment ordering.
- BufferedReader for file processing.
- Explicit input validation.
- Exception-based failure handling.

### PostgreSQL

File: `advanced_experimentation.sql`

Implementation characteristics:

- PostgreSQL 14 or later.
- Relational experiment and observation tables.
- Foreign-key constraints.
- Unique participant-look constraints.
- Statistical helper functions.
- Analysis views.
- CUPED calculations.
- Holm-adjusted reporting.
- Sample-size calculations.
- Quality diagnostics.

The SQL implementation performs analysis inside the database rather than exporting observations to another language.

## 7. Execution Instructions

### 7.1 Python

Requirements:

- Python 3.9 or later.

Run:

    python advanced_experimentation.py --input experiment_data.csv

With custom parameters:

    python advanced_experimentation.py --input experiment_data.csv --alpha 0.05 --power 0.90 --mde 0.5 --sigma 5 --looks 3

### 7.2 JavaScript

Requirements:

- Node.js 18 or later.

Run:

    node advanced_experimentation.js --input experiment_data.csv

Custom analysis:

    node advanced_experimentation.js --input experiment_data.csv --alpha 0.05 --power 0.90 --mde 0.5 --sigma 5 --looks 3

### 7.3 C++17

Requirements:

- GCC, Clang, or another C++17-compatible compiler.

Compile:

    g++ -std=c++17 -O2 -Wall -Wextra -pedantic advanced_experimentation.cpp -o experiment

Run:

    ./experiment --input experiment_data.csv

Custom analysis:

    ./experiment --input experiment_data.csv --alpha 0.05 --power 0.90 --mde 0.5 --sigma 5 --looks 3

On Windows PowerShell:

    g++ -std=c++17 -O2 -Wall -Wextra -pedantic advanced_experimentation.cpp -o experiment.exe

    .\experiment.exe --input experiment_data.csv --alpha 0.05 --power 0.90 --mde 0.5 --sigma 5 --looks 3

### 7.4 Java 17

Requirements:

- JDK 17.

Compile:

    javac AdvancedExperimentation.java

Run:

    java AdvancedExperimentation --input experiment_data.csv

Custom analysis:

    java AdvancedExperimentation --input experiment_data.csv --alpha 0.05 --power 0.90 --mde 0.5 --sigma 5 --looks 3

### 7.5 PostgreSQL

Requirements:

- PostgreSQL 14 or later.
- Permission to create a schema and functions.

Execute:

    psql -U postgres -d experimentation_db -f advanced_experimentation.sql

The SQL script creates the schema, tables, statistical functions, views, and demonstration data.

Retrieve the experiment analysis:

    SELECT *
    FROM experimentation.experiment_analysis;

Retrieve experiment-quality diagnostics:

    SELECT *
    FROM experimentation.experiment_quality;

Retrieve power calculations:

    SELECT *
    FROM experimentation.experiment_power_analysis;

## 8. Output Interpretation

The report contains:

| Field | Meaning |
|---|---|
| Control n | Number of control observations |
| Treatment n | Number of treatment observations |
| Control mean | Adjusted or unadjusted control average |
| Treatment mean | Adjusted or unadjusted treatment average |
| Treatment effect | Treatment mean minus control mean |
| Standard error | Estimated uncertainty of the effect |
| Sequential p-value | P-value adjusted for planned interim looks |
| Holm-adjusted p-value | Multiple-testing-adjusted p-value |
| CUPED theta | Covariate adjustment coefficient |
| Variance reduction | Estimated reduction in outcome variance |
| Significant | Whether the adjusted p-value is below alpha |

Interpretation:

- Positive treatment effect: treatment outcome is higher.
- Negative treatment effect: treatment outcome is lower.
- Adjusted p-value below alpha: statistically significant under the implemented correction procedure.
- Large CUPED variance reduction: the pre-treatment covariate provides useful predictive information.
- Low power: the experiment may fail to detect an effect of the specified size.

Statistical significance does not establish practical significance. Always evaluate effect size, uncertainty, business impact, and metric direction.

## 9. Complexity Analysis

Let:

- \(N\) = total observations.
- \(K\) = number of experiments.
- \(M\) = number of experiments included in multiple-testing correction.
- \(L\) = number of planned interim looks.

| Operation | Time complexity |
|---|---|
| CSV parsing | \(O(N)\) |
| Experiment grouping | \(O(N)\) expected with hash-based grouping |
| Latest-look selection | \(O(N)\) |
| Group statistics | \(O(N)\) |
| CUPED calculation | \(O(N)\) |
| Welch test per experiment | \(O(1)\) after aggregation |
| Holm correction | \(O(M\log M)\) |
| Power calculation | \(O(1)\) |
| Overall analysis | \(O(N+M\log M)\) |

Space complexity:

\[
O(N+M)
\]

The toolkit retains observations in memory for its CSV-based implementations.

The PostgreSQL implementation uses relational storage and indexes to support larger datasets and repeated analysis.

## 10. Validation and Security

The implementations validate:

- Required input columns.
- Experiment identifiers.
- Variant names.
- Positive interim-look numbers.
- Finite outcome values.
- Finite pre-treatment covariates.
- Minimum sample sizes.
- Probability parameters.
- Positive minimum detectable effects.
- Positive standard deviations.
- Positive planned look counts.

Additional production considerations:

1. Restrict access to participant-level experimental data.
2. Avoid exposing personally identifiable information.
3. Use pseudonymous participant identifiers.
4. Maintain immutable experiment assignment records.
5. Store experiment configuration and analysis timestamps.
6. Validate randomization and sample-ratio consistency.
7. Separate exploratory analysis from confirmatory analysis.
8. Record every interim analysis.
9. Pre-register primary and secondary metrics.
10. Audit changes to statistical assumptions.

The example CSV parser supports simple CSV fields, not the full quoted-field CSV specification. Production ingestion should use a standards-compliant CSV parser.

## 11. Important Technical Limitations

The implementations intentionally use conservative, transparent statistical methods.

They do not implement:

- O'Brien-Fleming or Pocock stopping boundaries.
- Lan-DeMets alpha-spending schedules.
- Always-valid inference.
- Cluster-randomized experiment analysis.
- Bayesian experimentation.
- Non-inferiority testing.
- Equivalence testing.
- Stratified randomization adjustment.
- Bootstrap confidence intervals.
- Missing-outcome imputation.
- Sample-ratio mismatch statistical tests.
- Heterogeneous treatment-effect estimation.

The normal-approximation sample-size calculation is not a replacement for a design-specific power simulation.

The sequential adjustment and Holm adjustment are applied at different levels: planned looks within each experiment, followed by multiplicity correction across experiments. The resulting procedure is conservative under the stated assumptions.

The SQL CUPED variance calculation uses a pooled adjusted variance estimate. For heterogeneous group variances, a production implementation should calculate treatment-specific adjusted variances.

## 12. Recommended Testing Strategy

Before using the toolkit for actual experiments, test the following cases:

1. Identical treatment and control distributions.
2. Large positive treatment effects.
3. Large negative treatment effects.
4. Unequal group sizes.
5. Unequal group variances.
6. Missing pre-treatment covariates.
7. Constant pre-treatment covariates.
8. Zero-variance outcomes.
9. Multiple experiments with different p-values.
10. Multiple planned interim looks.
11. Insufficient observations.
12. Invalid experiment labels.
13. Non-finite numerical values.
14. Extreme but valid alpha and power parameters.
15. Repeated participant identifiers within a look.

Cross-language verification should compare treatment effects, standard errors, raw p-values, adjusted p-values, CUPED coefficients, and sample-size estimates using identical datasets and parameter settings.

Small numerical differences can arise from floating-point calculations and approximation methods.

## 13. Learning Outcomes

Completing this project provides practical experience with:

- Experimental design.
- Hypothesis testing.
- Type I and Type II errors.
- Family-wise error rate.
- Holm-Bonferroni correction.
- Sequential experimentation.
- CUPED variance reduction.
- Welch's t-test.
- Statistical power.
- Minimum detectable effects.
- Sample-size estimation.
- Data-quality validation.
- Statistical implementation across five programming environments.
- Database-based statistical analytics.

## 14. Project Conclusion

This project demonstrates an integrated advanced experimentation workflow across Python, JavaScript, C++17, Java 17, and PostgreSQL.

Its central purpose is to improve experimental reliability by addressing false positives, repeated testing, variance reduction, statistical power, and data-quality risks.

The toolkit is suitable for educational experimentation, reproducible statistical exercises, and further development into a production A/B testing platform.
