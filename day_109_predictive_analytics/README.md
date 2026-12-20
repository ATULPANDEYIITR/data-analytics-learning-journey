# Predictive Analytics

## 1. Project Overview

Day 109 develops a practical understanding of **predictive analytics** through five independent implementations:

1. Python 3
2. JavaScript (Node.js)
3. C++17
4. Java 17
5. PostgreSQL

The examples use the same deterministic teaching dataset and implement the core calculations with language-standard features. This makes it possible to compare the logic across languages without requiring external packages or cloud services.

## 2. Learning Objective

Build a leakage-aware predictive workflow that creates usable features, preserves time order, establishes a baseline, evaluates a holdout period, and uses rolling-origin validation.

## 3. Problem Statement

The script treats the records as a time-ordered sales series. It fits a least-squares trend using the earlier periods, compares it with a training-mean baseline on the final periods, and performs expanding-window one-step backtesting. SQL uses window ordering and regression aggregates to illustrate the same separation.

The exercise is designed to make the analytical process visible: define the question, understand the data, choose a method, validate assumptions, calculate results, and communicate the meaning and limitations of those results.

## 4. Core Concepts

### 4.1 Predictive analytics estimates an unknown or future outcome from available information

Predictive analytics estimates an unknown or future outcome from available information. The target must be defined before feature selection.

### 4.2 Feature engineering converts raw fields into model-ready predictors

Feature engineering converts raw fields into model-ready predictors. Lagged values, ratios, calendar variables, and domain-derived measures are common examples.

### 4.3 A chronological split is appropriate when future observations must be predicted from the past

A chronological split is appropriate when future observations must be predicted from the past. Random splitting can leak future patterns into training.

### 4.4 Cross-validation estimates variability across multiple training/evaluation windows

Cross-validation estimates variability across multiple training/evaluation windows. For time series, use expanding or rolling windows rather than arbitrary shuffled folds.

### 4.5 Data leakage occurs when information unavailable at prediction time influences training or evaluation

Data leakage occurs when information unavailable at prediction time influences training or evaluation. Fit scaling, imputation, feature selection, and encoding only on training data.

## 5. Sample Dataset and Data Dictionary

The example contains 12 deterministic records. No external data download is required.

| Column | Meaning |
|---|---|
| `id` | Stable observation identifier. |
| `feature_x` | period_index. |
| `feature_z` | campaign_spend. |
| `target_value` | sales. |
| `group_code` | region_code. |

The source code comments and SQL table use the same column order. The numeric layout is intentional: it allows the same illustrative dataset to be represented consistently in all five languages.

## 6. Implementation Walkthrough

The script treats the records as a time-ordered sales series. It fits a least-squares trend using the earlier periods, compares it with a training-mean baseline on the final periods, and performs expanding-window one-step backtesting. SQL uses window ordering and regression aggregates to illustrate the same separation.

The implementations include input checks for empty samples, insufficient observations, constant predictors, and invalid binary targets where those conditions apply. Numerical calculations use deterministic examples so that output changes only when the data or parameters are changed.

### 6.1 Python

The Python version is the most direct place to inspect the algorithm and modify the sample. It uses the standard library and separates reusable calculations from the executable workflow.

### 6.2 JavaScript

The Node.js version follows the same data contract. It uses arrays and small functions, validates inputs before fitting, and prints comparable diagnostics.

### 6.3 C++17

The C++ version uses fixed-size records, standard containers, explicit validation, and numerical helper functions. Compile with warnings enabled to catch accidental conversions or unused code.

### 6.4 Java 17

The Java version uses primitive arrays and standard collections. The class is package-private so the source can be compiled using the repository's lowercase filename.

### 6.5 PostgreSQL

The SQL version creates an isolated schema named for this day, stores the example observations with constraints, and uses common table expressions and analytical functions to expose the query workflow. SQL-only approximations are clearly labelled where the database does not train the same model as the application code.

## 7. How to Run

Run commands from this directory.

**Python**

```bash
python day_109_predictive_analytics.py
```

**JavaScript**

```bash
node day_109_predictive_analytics.js
```

**C++17**

```bash
g++ -std=c++17 -O2 -Wall -Wextra -pedantic day_109_predictive_analytics.cpp -o day_109
./day_109
```

On Windows PowerShell, run the compiled program as ` .\\day_109.exe ` after compilation.

**Java 17**

```bash
javac day_109_predictive_analytics.java
java Day109PredictiveAnalytics
```

**PostgreSQL**

```bash
psql -d your_database -v ON_ERROR_STOP=1 -f day_109_predictive_analytics.sql
```

Replace `your_database` with a database that you control. The script creates its own schema and does not modify the repository's earlier day schemas.

## 8. Reading the Results

Compare model MAE with baseline MAE. A model that does not beat the baseline is not useful merely because its code runs. Examine errors by period and business segment before deployment.

Use the printed metrics as diagnostics, not as a substitute for understanding the data-generating process. Compare each model with a baseline and inspect individual errors before describing a result to a stakeholder.

## 9. Validation and Edge Cases

Before adapting the exercise, check that:

- The observation identifier is stable and unique at the intended grain.
- Numeric fields contain finite values and units are consistent.
- The target definition and observation window are explicit.
- Training and evaluation records are separated correctly.
- Missing, duplicated, invalid, and extreme observations are handled deliberately.
- Metrics are calculated on the correct evaluation population.
- SQL joins do not multiply rows or change the intended grain.

The sample is intentionally small. A passing program demonstrates that the implementation executes; it does not certify a model or data pipeline for production.

## 10. Limitations and Responsible Use

This is a compact trend baseline, not a full feature-rich forecasting system. It does not estimate causal effects, handle structural breaks, or guarantee stationary errors. The time index is a simple predictor; richer models require careful feature availability and backtesting.

Protect customer and business data, restrict access to the minimum required, document feature availability at prediction time, and communicate uncertainty. Do not convert a statistical score into an automatic high-impact decision without review, monitoring, and a documented appeal or correction process.

## 11. Further Experiments

Add lagged sales and rolling statistics, use a separate validation period for model selection, report MAE/RMSE/sMAPE, compare seasonal-naive forecasts, and monitor error after deployment.

## 12. Key Takeaways

- A useful analytical workflow begins with a clearly defined question and a defensible data contract.
- Model or query results must be evaluated against a meaningful baseline.
- The method's assumptions and limitations are part of the result, not optional footnotes.
- Reproducibility, validation, and clear communication are essential for dependable analytics.

## 13. Files in This Day

| File | Purpose |
|---|---|
| `day_109_predictive_analytics.py` | Python implementation. |
| `day_109_predictive_analytics.js` | JavaScript implementation. |
| `day_109_predictive_analytics.cpp` | C++17 implementation. |
| `day_109_predictive_analytics.java` | Java 17 implementation. |
| `day_109_predictive_analytics.sql` | PostgreSQL implementation and analytical queries. |
| `README.md` | Concepts, data dictionary, execution guide, interpretation, validation, and limitations. |
