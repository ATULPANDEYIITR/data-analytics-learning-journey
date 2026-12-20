# End-to-End Analytics Capstone II

## 1. Project Overview

Day 119 is the second stage of the end-to-end capstone. It adds statistical comparison, uncertainty estimation, predictive thinking, KPI definition, and executive communication to the dataset prepared in Capstone I.

## 2. Learning Objective

Complete the analytical phase of the capstone by comparing an experiment, estimating uncertainty, building a simple predictive diagnostic, defining KPIs, and translating statistical evidence into an executive narrative.

## 3. Business Question

Assume a team tested a customer engagement change and wants to know whether the treatment group generated a higher revenue outcome than the control group. The analysis must distinguish a measured difference from proof that the intervention caused the difference.

The scripts separate control and treatment outcomes, calculate group means, the treatment-minus-control difference, a standard error, and a 95% normal-approximation interval. The SQL example reports group size and standard deviation before calculating the same difference. The result is framed as a teaching estimate, not a production experiment claim.

## 4. Core Concepts

### 4.1 Concept 1

Randomized experiments compare a treatment group with a control group. Assignment should be random, eligibility rules should be stable, and outcomes should be measured over a predeclared window.

### 4.2 Concept 2

The null hypothesis usually states that the treatment does not change the selected outcome. The alternative states that a difference exists in the direction or form specified before analysis.

### 4.3 Concept 3

The difference in group means is an effect estimate. A confidence interval communicates sampling uncertainty and should be interpreted with the study design and assumptions.

### 4.4 Concept 4

Statistical significance is not practical significance. A small effect can be statistically detectable in a large sample but still be too small to matter commercially.

### 4.5 Concept 5

Predictive models estimate outcomes for new observations; experiments estimate the effect of a treatment under the randomization design. Prediction and causal inference answer different questions.

### 4.6 Concept 6

Executive storytelling connects the decision, population, metric definition, method, result, uncertainty, limitations, and recommended next action. A chart should not hide the denominator or evaluation window.

## 5. Dataset and Data Dictionary

The sample contains 12 subject records.

| Field | Meaning |
|---|---|
| `subject_id` | Stable experiment participant identifier. |
| `pretest_score` | Pre-experiment numeric measure used for baseline balance inspection. |
| `tenure_months` | Customer tenure. |
| `outcome_revenue` | Numeric outcome measured during the chosen window. |
| `experiment_variant` | 0 = control; 1 = treatment. |

The sample is synthetic and does not establish a real treatment effect.

## 6. Experiment Analysis

The application examples calculate the control and treatment means, sample variances, standard error for independent groups, and an approximate 95% interval using 1.96 standard errors.

The SQL script reports group sizes, baseline pretest means, outcome means, standard deviations, the difference in means, and the confidence interval. It uses a normal approximation for teaching. A small-sample analysis should use an appropriate t distribution or randomization-based method.

## 7. Decision Framework

A responsible decision should consider:
- Whether assignment was randomized and the sample-ratio check passed.
- Whether the primary metric and analysis window were specified before reading outcomes.
- Whether groups are balanced on relevant pre-treatment variables.
- Whether missing outcomes, exclusions, and multiple comparisons were handled transparently.
- Whether the estimated effect is commercially meaningful and guardrail metrics remain acceptable.
- Whether the result is robust to reasonable analysis choices.

A p-value is not the probability that the null hypothesis is true. A confidence interval is not a guarantee that the true effect lies within the interval for this particular study.

## 8. How to Run

**Python:** `python day_119_end_to_end_analytics_capstone_II.py`

**JavaScript:** `node day_119_end_to_end_analytics_capstone_II.js`

**C++17:**
```bash
g++ -std=c++17 -O2 -Wall -Wextra -pedantic day_119_end_to_end_analytics_capstone_II.cpp -o day_119
./day_119
```

**Java 17:**
```bash
javac day_119_end_to_end_analytics_capstone_II.java
java Day119EndToEndAnalyticsCapstoneII
```

**PostgreSQL:**
```bash
psql -d your_database -v ON_ERROR_STOP=1 -f day_119_end_to_end_analytics_capstone_II.sql
```

## 9. Interpretation

A positive difference means the treatment group's average outcome is higher in this sample. The interval describes uncertainty under a simple independent-group approximation. Before making a rollout decision, verify randomization, sample size, balance, missing outcomes, guardrail metrics, and the pre-registered analysis plan.

## 10. Limitations and Further Work

The sample is synthetic and very small. The interval uses a 1.96 normal multiplier rather than a small-sample t critical value, and the exercise does not perform power analysis, variance reduction, multiple-testing correction, or sequential monitoring. It should not be used as evidence of a real treatment effect.

Define a primary metric and guardrails, run a prospective power calculation, inspect sample-ratio mismatch and covariate balance, use Welch's t-test or randomization inference, adjust for multiple comparisons, and prepare a concise executive decision memo.

## 11. Executive Storytelling Template

A concise executive narrative should state the decision, the eligible population, the metric and denominator, the method, the treatment-control estimate, the uncertainty interval, guardrail results, important limitations, and the recommended next step. Present the estimate and uncertainty together; do not show a percentage lift without its baseline and sample size.

## 12. Files

- `day_119_end_to_end_analytics_capstone_II.py`: Python group comparison and uncertainty.
- `day_119_end_to_end_analytics_capstone_II.js`: JavaScript implementation.
- `day_119_end_to_end_analytics_capstone_II.cpp`: C++17 implementation.
- `day_119_end_to_end_analytics_capstone_II.java`: Java 17 implementation.
- `day_119_end_to_end_analytics_capstone_II.sql`: PostgreSQL experimental group summaries and confidence interval.
- `README.md`: Capstone II statistical workflow and executive interpretation.
