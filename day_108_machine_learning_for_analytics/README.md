# Machine Learning for Analytics

## 1. Project Overview

Day 108 develops a practical understanding of **machine learning for analytics** through five independent implementations:

1. Python 3
2. JavaScript (Node.js)
3. C++17
4. Java 17
5. PostgreSQL

The examples use the same deterministic teaching dataset and implement the core calculations with language-standard features. This makes it possible to compare the logic across languages without requiring external packages or cloud services.

## 2. Learning Objective

Use labelled observations to distinguish supervised regression and classification from unsupervised clustering. Build simple models, reserve unseen observations for evaluation, and interpret results as decision support rather than automatic truth.

## 3. Problem Statement

The example fits a one-feature least-squares regression on the earlier observations, evaluates the last observations, derives a transparent classification threshold, and runs deterministic K-Means on two features. The same records are used to show that supervised and unsupervised tasks answer different questions.

The exercise is designed to make the analytical process visible: define the question, understand the data, choose a method, validate assumptions, calculate results, and communicate the meaning and limitations of those results.

## 4. Core Concepts

### 4.1 Supervised learning learns a mapping from input features to a known target

Supervised learning learns a mapping from input features to a known target. Regression predicts a numeric quantity; classification predicts a category or probability.

### 4.2 Unsupervised learning searches for structure when no target label is supplied

Unsupervised learning searches for structure when no target label is supplied. K-Means groups observations by feature similarity.

### 4.3 A train/test split estimates how a model behaves on observations that were not used to fit it

A train/test split estimates how a model behaves on observations that were not used to fit it. Preprocessing statistics must be learned from the training subset only.

### 4.4 Regression metrics such as MAE describe numeric error

Regression metrics such as MAE describe numeric error. Classification metrics such as accuracy must be interpreted alongside class balance and the cost of false positives and false negatives.

### 4.5 A baseline is necessary: a complex model should be compared with a simple, transparent alternative

A baseline is necessary: a complex model should be compared with a simple, transparent alternative.

## 5. Sample Dataset and Data Dictionary

The example contains 10 deterministic records. No external data download is required.

| Column | Meaning |
|---|---|
| `id` | Stable observation identifier. |
| `feature_x` | study_hours. |
| `feature_z` | practice_sessions. |
| `target_value` | assessment_score. |
| `group_code` | cohort_code. |

The source code comments and SQL table use the same column order. The numeric layout is intentional: it allows the same illustrative dataset to be represented consistently in all five languages.

## 6. Implementation Walkthrough

The example fits a one-feature least-squares regression on the earlier observations, evaluates the last observations, derives a transparent classification threshold, and runs deterministic K-Means on two features. The same records are used to show that supervised and unsupervised tasks answer different questions.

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
python day_108_machine_learning_for_analytics.py
```

**JavaScript**

```bash
node day_108_machine_learning_for_analytics.js
```

**C++17**

```bash
g++ -std=c++17 -O2 -Wall -Wextra -pedantic day_108_machine_learning_for_analytics.cpp -o day_108
./day_108
```

On Windows PowerShell, run the compiled program as ` .\\day_108.exe ` after compilation.

**Java 17**

```bash
javac day_108_machine_learning_for_analytics.java
java Day108MachineLearningForAnalytics
```

**PostgreSQL**

```bash
psql -d your_database -v ON_ERROR_STOP=1 -f day_108_machine_learning_for_analytics.sql
```

Replace `your_database` with a database that you control. The script creates its own schema and does not modify the repository's earlier day schemas.

## 8. Reading the Results

A low holdout MAE indicates that the fitted relationship predicts the small holdout set reasonably well; it does not prove that the relationship will generalize to another population. Clusters are descriptions of feature similarity, not naturally occurring customer types.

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

The dataset is deliberately small and synthetic. The regression is univariate, the classification threshold is illustrative, and K-Means is sensitive to scale and initialization. The standard-library implementations expose the mechanics; a production workflow should use Scikit-learn pipelines, stratified validation where appropriate, scaling, hyperparameter tuning, and drift checks.

Protect customer and business data, restrict access to the minimum required, document feature availability at prediction time, and communicate uncertainty. Do not convert a statistical score into an automatic high-impact decision without review, monitoring, and a documented appeal or correction process.

## 11. Further Experiments

Add more predictors, compare linear and tree-based baselines, use a stratified split for classification, scale features using training-only statistics, calculate precision/recall/F1, and persist a versioned model card.

## 12. Key Takeaways

- A useful analytical workflow begins with a clearly defined question and a defensible data contract.
- Model or query results must be evaluated against a meaningful baseline.
- The method's assumptions and limitations are part of the result, not optional footnotes.
- Reproducibility, validation, and clear communication are essential for dependable analytics.

## 13. Files in This Day

| File | Purpose |
|---|---|
| `day_108_machine_learning_for_analytics.py` | Python implementation. |
| `day_108_machine_learning_for_analytics.js` | JavaScript implementation. |
| `day_108_machine_learning_for_analytics.cpp` | C++17 implementation. |
| `day_108_machine_learning_for_analytics.java` | Java 17 implementation. |
| `day_108_machine_learning_for_analytics.sql` | PostgreSQL implementation and analytical queries. |
| `README.md` | Concepts, data dictionary, execution guide, interpretation, validation, and limitations. |
