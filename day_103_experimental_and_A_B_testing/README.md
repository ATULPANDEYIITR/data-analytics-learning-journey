# Experimentation and A/B Testing

## 1. Project Overview

This project implements an independent experimentation and A/B testing engine using six technologies:

1. Python 3
2. JavaScript (Node.js)
3. C++17
4. Java 17
5. PostgreSQL
6. README documentation

The objective is to evaluate whether a treatment produces a measurable improvement over a control group.

The implementations cover:

- Control and treatment group comparison.
- Randomized participant allocation.
- Conversion rate measurement.
- Absolute and relative improvement.
- Statistical significance.
- Practical significance.
- Minimum detectable effect (MDE).
- Sample size estimation.
- Confidence intervals.
- Experiment decision reporting.

Each implementation performs its calculations independently.

## 2. Problem Statement

Suppose an organization wants to test a redesigned checkout page.

The existing checkout page is the control group.

The redesigned checkout page is the treatment group.

Participants are randomly assigned to one of the two groups.

The experiment measures whether the redesigned checkout page improves the conversion rate.

Example dataset:

| Metric | Control | Treatment |
|---|---:|---:|
| Participants | 10,000 | 10,000 |
| Conversions | 1,000 | 1,150 |
| Conversion rate | 10% | 11.5% |

The experiment must answer five questions:

1. Did the treatment improve conversion?
2. Is the observed improvement statistically significant?
3. Is the improvement practically meaningful?
4. Was the experiment sufficiently powered?
5. Was the sample size adequate?

## 3. Mathematical Foundation

### 3.1 Conversion Rate

The conversion rate is:

\[
CR = \frac{\text{Conversions}}{\text{Participants}}
\]

Control conversion rate:

\[
p_1 = \frac{x_1}{n_1}
\]

Treatment conversion rate:

\[
p_2 = \frac{x_2}{n_2}
\]

Where:

- \(x_1\): Control conversions.
- \(x_2\): Treatment conversions.
- \(n_1\): Control participants.
- \(n_2\): Treatment participants.

### 3.2 Absolute Lift

\[
Lift_{absolute}=p_2-p_1
\]

Example:

\[
11.5\%-10\%=1.5\%
\]

The treatment improves conversion by 1.5 percentage points.

### 3.3 Relative Lift

\[
Lift_{relative}=\frac{p_2-p_1}{p_1}
\]

For the example:

\[
\frac{0.115-0.10}{0.10}=15\%
\]

The treatment produces a relative improvement of 15%.

### 3.4 Statistical Significance

The implementations use a two-sided pooled two-proportion Z-test.

The pooled conversion rate is:

\[
p=\frac{x_1+x_2}{n_1+n_2}
\]

The standard error under the null hypothesis is:

\[
SE=\sqrt{p(1-p)
\left(\frac{1}{n_1}+\frac{1}{n_2}\right)}
\]

The Z-statistic is:

\[
Z=\frac{p_2-p_1}{SE}
\]

The two-sided p-value is:

\[
P=2(1-\Phi(|Z|))
\]

Where \(\Phi\) represents the standard normal cumulative distribution function.

The default significance level is:

\[
\alpha=0.05
\]

Decision:

- P-value below 0.05: statistically significant.
- P-value equal to or above 0.05: not statistically significant.

Statistical significance does not establish that an improvement is commercially valuable.

### 3.5 Confidence Interval

The implementations calculate an approximate unpooled 95% confidence interval for the difference between conversion rates.

\[
CI=(p_2-p_1)\pm Z_{\alpha/2}
\sqrt{
\frac{p_1(1-p_1)}{n_1}
+
\frac{p_2(1-p_2)}{n_2}
}
\]

The default confidence level is 95%.

### 3.6 Practical Significance

Practical significance evaluates whether the improvement is large enough to matter operationally or financially.

For example:

- Minimum detectable effect: 1 percentage point.
- Observed improvement: 1.5 percentage points.

The treatment passes the practical significance threshold.

The project considers an experiment successful only when both conditions are satisfied:

1. Statistical significance.
2. Practical significance.

This is a simplified decision rule. Real-world decisions should also consider costs, revenue, customer experience, implementation risks, and long-term effects.

## 4. Sample Size Calculation

Sample size estimation uses the normal approximation for comparing two independent proportions with equal allocation.

The treatment conversion rate assumed for planning is:

\[
p_2=p_1+\delta
\]

Where:

- \(p_1\): Baseline conversion rate.
- \(\delta\): Minimum detectable absolute effect.

The pooled planning rate is:

\[
\bar p=\frac{p_1+p_2}{2}
\]

The approximate sample size per group is:

\[
n=
\frac{
\left[
Z_{1-\alpha/2}
\sqrt{2\bar p(1-\bar p)}
+
Z_{1-\beta}
\sqrt{p_1(1-p_1)+p_2(1-p_2)}
\right]^2
}{
(p_2-p_1)^2
}
\]

Where:

- \(\alpha\): Significance level.
- \(1-\beta\): Statistical power.
- \(\delta\): Minimum detectable absolute effect.

Default planning assumptions:

| Parameter | Value |
|---|---:|
| Baseline conversion | 10% |
| Minimum detectable effect | 1 percentage point |
| Significance level | 5% |
| Statistical power | 80% |
| Allocation | 50% / 50% |

The result is rounded up to the next whole participant.

This is an approximate planning method. Production studies should consider exact or simulation-based power calculations, allocation imbalance, clustering, attrition, and multiple testing where applicable.

## 5. Randomization

Randomization reduces systematic differences between control and treatment groups.

Each implementation includes a deterministic participant assignment function.

The assignment is based on:

- Participant identifier.
- Experiment seed.
- Treatment allocation ratio.

The same identifier and seed produce the same assignment within each implementation.

The Python, JavaScript, C++, Java, and SQL implementations use different hash mechanisms, so their assignments are not guaranteed to match each other.

Important implementation considerations:

- Use a stable participant identifier.
- Keep the assignment seed unchanged throughout an experiment.
- Prevent participants from switching groups.
- Assign participants before measuring outcomes.
- Avoid assigning the same participant multiple times.
- Use independent assignment namespaces for separate experiments.
- Use server-side assignment rather than trusting client-provided variants.

The hash-based allocation helpers are intended for reproducible experimentation, not security-sensitive authentication or authorization.

For large production experiments, consider a centralized assignment service, persistent assignment records, and allocation monitoring.

## 6. Implementation Details

### 6.1 Python

File: `ab_testing.py`

Features:

- Standard-library-only implementation.
- Command-line argument parsing.
- SHA-256-based participant assignment.
- Normal distribution calculations.
- Inverse normal approximation.
- Sample size calculation.
- Two-proportion hypothesis testing.
- Confidence interval estimation.
- Input validation and error handling.

Run:

    python ab_testing.py

Custom execution:

    python ab_testing.py --control-n 10000 --control-conversions 1000 --treatment-n 10000 --treatment-conversions 1150 --baseline 0.10 --mde 0.01 --alpha 0.05 --power 0.80

### 6.2 JavaScript

File: `ab_testing.js`

Features:

- Native Node.js implementation.
- Built-in cryptographic hashing.
- BigInt support for hash processing.
- Command-line argument parsing.
- Statistical functions.
- Sample size estimation.
- Validation and exception handling.

Run:

    node ab_testing.js

Custom execution:

    node ab_testing.js --control-n 10000 --control-conversions 1000 --treatment-n 10000 --treatment-conversions 1150 --baseline 0.10 --mde 0.01 --alpha 0.05 --power 0.80

### 6.3 C++17

File: `ab_testing.cpp`

Features:

- Strongly typed statistical structures.
- Standard mathematical library.
- SHA-style deterministic allocation alternative using FNV-1a.
- Inverse normal approximation.
- Efficient arithmetic.
- Command-line parsing.
- Exception-based validation.

Compile:

    g++ -std=c++17 -O2 -Wall -Wextra -pedantic ab_testing.cpp -o ab_testing

Run:

    ./ab_testing

On Windows:

    g++ -std=c++17 -O2 -Wall -Wextra -pedantic ab_testing.cpp -o ab_testing.exe

    .\ab_testing.exe

### 6.4 Java 17

File: `ABTesting.java`

Features:

- Java 17 compatibility.
- Object-oriented statistical result structure.
- Built-in SHA-256 hashing.
- Strong numeric validation.
- Statistical calculations.
- Sample size planning.
- Exception handling.

Compile:

    javac ABTesting.java

Run:

    java ABTesting

Custom execution:

    java ABTesting --control-n 10000 --control-conversions 1000 --treatment-n 10000 --treatment-conversions 1150 --baseline 0.10 --mde 0.01 --alpha 0.05 --power 0.80

### 6.5 PostgreSQL

File: `ab_testing.sql`

Features:

- Experiment configuration.
- Participant registration.
- Deterministic assignment.
- Conversion event storage.
- Database constraints.
- Referential integrity.
- Unique participant assignments.
- Sample size calculation.
- Statistical analysis.
- Confidence intervals.
- Experiment decision reporting.

Requirements:

- PostgreSQL 14 or later.
- `pgcrypto` extension.
- Permission to create the extension and schema.

Execute:

    psql -U postgres -d experimentation_db -f ab_testing.sql

Create a database:

    createdb -U postgres experimentation_db

The SQL script creates the `experimentation` schema and its tables and functions.

Example experiment:

    INSERT INTO experimentation.experiments (
        experiment_name,
        baseline_rate,
        minimum_detectable_effect,
        significance_level,
        statistical_power,
        treatment_ratio,
        randomization_seed
    )
    VALUES (
        'Checkout Optimization',
        0.10,
        0.01,
        0.05,
        0.80,
        0.50,
        'experiment-2026'
    )
    RETURNING experiment_id;

Register participants:

    SELECT experimentation.register_participant(1, 'user-001');

    SELECT experimentation.register_participant(1, 'user-002');

Record conversion outcomes:

    SELECT experimentation.record_conversion(
        1, 'user-001', TRUE
    );

    SELECT experimentation.record_conversion(
        1, 'user-002', FALSE
    );

Calculate sample size:

    SELECT experimentation.calculate_sample_size(
        0.10, 0.01, 0.05, 0.80
    );

Analyze the experiment:

    SELECT *
    FROM experimentation.analyze_experiment(1);

The SQL implementation stores one conversion outcome per participant. Participants without a recorded conversion outcome are counted as non-converters in the analysis. Only use this approach after the experiment's observation window has closed and outcomes are sufficiently mature.

## 7. Input Validation and Error Handling

All implementations validate the following:

| Validation | Requirement |
|---|---|
| Control sample size | Greater than zero |
| Treatment sample size | Greater than zero |
| Control conversions | Between zero and control sample size |
| Treatment conversions | Between zero and treatment sample size |
| Baseline conversion | Greater than zero and below one |
| MDE | Positive |
| Alpha | Between zero and one |
| Statistical power | Between zero and one |
| Treatment allocation | Greater than zero and below one |
| Participant identifier | Non-empty |
| Sample size arithmetic | Overflow protection where applicable |

Special cases include:

- Zero conversions.
- All participants converting.
- Zero baseline conversion for relative lift.
- Identical conversion rates.
- Invalid sample sizes.
- Invalid probability parameters.
- Missing command-line values.
- Missing experiment records.
- Duplicate participant registration.

The implementations handle zero pooled standard error separately.

## 8. Experiment Decision Framework

The result is evaluated using two independent conditions.

| Statistical significance | Practical significance | Interpretation |
|---|---|---|
| Yes | Yes | Evidence supports a meaningful improvement |
| Yes | No | Detectable but insufficient improvement |
| No | Yes | Potentially meaningful effect without sufficient evidence |
| No | No | No demonstrated improvement |

A statistically significant negative effect should be treated as a potential treatment failure, even when the absolute difference exceeds the MDE in magnitude.

The decision logic in this project specifically requires a positive improvement at least as large as the MDE.

## 9. Complexity Analysis

Let:

- \(N\) represent the number of participants.
- \(1\) represent the number of aggregate statistical calculations.

| Operation | Time complexity | Space complexity |
|---|---|---|
| Conversion rate | O(1) | O(1) |
| Absolute lift | O(1) | O(1) |
| Relative lift | O(1) | O(1) |
| Z-test | O(1) | O(1) |
| Confidence interval | O(1) | O(1) |
| Sample size calculation | O(1) | O(1) |
| Individual hash assignment | O(L) | O(L) |
| Participant registration | Database-dependent | O(1) per participant |
| Aggregate SQL analysis | O(N) without suitable indexing | O(1) additional calculation space |

Here, L is the length of the participant identifier and seed.

The mathematical calculations use constant time because they operate on aggregate statistics rather than iterating over individual observations.

## 10. Security and Reliability Considerations

Production experimentation should include:

1. Server-side participant assignment.
2. Access-controlled experiment configuration.
3. Immutable experiment identifiers and assignment records.
4. Database transactions.
5. Unique participant constraints.
6. Protected conversion event ingestion.
7. Input validation.
8. Audit logging.
9. Monitoring for sample ratio mismatch.
10. Protection against duplicate conversion events.
11. Experiment exposure tracking.
12. Defined observation windows.
13. Privacy-aware participant identifiers.
14. Appropriate data retention controls.

The database implementation uses constraints and foreign keys to protect data consistency.

The statistical implementations do not establish whether randomization was implemented correctly in the actual production system. Allocation balance and participant characteristics must be monitored separately.

## 11. Important Statistical Limitations

These implementations provide a foundational A/B testing engine, not a complete statistical experimentation platform.

Important limitations:

- The Z-test assumes independent observations.
- The sample size calculation assumes equal allocation.
- The sample size formula uses a normal approximation.
- The confidence interval is an approximate Wald interval.
- Repeated significance checking can inflate false-positive rates.
- Multiple simultaneous comparisons require appropriate correction.
- Conversion outcomes must be observed over comparable time windows.
- Missing outcomes must not automatically be interpreted as failures.
- The implementations do not correct for clustering or repeated observations.
- Hash-based assignment does not replace randomization quality audits.
- Statistical significance does not establish causality when experiment design is compromised.

For production research, consider:

- Fisher's exact test for small samples.
- Wilson confidence intervals.
- Bayesian experimentation.
- Sequential testing with predefined stopping rules.
- CUPED for variance reduction.
- Stratified randomization.
- Multiple-hypothesis correction.
- Heterogeneous treatment effect analysis.
- Sample ratio mismatch detection.

## 12. Testing Strategy

Recommended validation cases:

| Test | Expected behavior |
|---|---|
| Equal group conversion rates | No significant difference |
| Higher treatment conversion | Positive absolute lift |
| Lower treatment conversion | Negative absolute lift |
| Very small sample | Limited statistical power |
| Zero conversions in both groups | No difference |
| All conversions in both groups | No difference |
| Invalid conversion count | Validation error |
| Zero sample size | Validation error |
| Invalid alpha | Validation error |
| Invalid MDE | Validation error |
| Same participant and seed | Stable assignment |
| Different experiment seed | Assignment may change |
| Duplicate participant registration | Existing assignment retained |

## 13. Technical Learning Outcomes

This experiment demonstrates practical application of:

- Experimental design.
- Randomized controlled experiments.
- Hypothesis testing.
- Probability distributions.
- Statistical inference.
- Conversion analytics.
- Sample size planning.
- Statistical power.
- Effect size measurement.
- Confidence intervals.
- Practical significance.
- Deterministic participant assignment.
- Database constraints.
- Cross-language algorithm implementation.

## 14. Final Deliverables

| File | Technology | Purpose |
|---|---|---|
| ab_testing.py | Python 3 | Statistical experiment analysis |
| ab_testing.js | Node.js | JavaScript implementation |
| ab_testing.cpp | C++17 | Compiled statistical implementation |
| ABTesting.java | Java 17 | Object-oriented implementation |
| ab_testing.sql | PostgreSQL | Experiment database and analysis |
| README.md | Markdown | Documentation and execution guide |

All five implementations independently solve the core A/B testing problem using their respective language features and standard libraries or PostgreSQL facilities.
