# Customer Churn Modeling

## 1. Project Overview

Day 110 develops a churn-risk modelling workflow through five independent implementations: Python 3, JavaScript (Node.js), C++17, Java 17, and PostgreSQL. The application-language versions implement logistic regression with batch gradient descent using only standard libraries. The SQL version demonstrates scoring, decision thresholds, and evaluation queries.

## 2. Learning Objective

Estimate customer churn probability from usage and service-friction signals. Train a logistic model, turn probabilities into decisions using an explicit threshold, and inspect confusion-matrix metrics.

## 3. Problem Statement

Customer churn modelling estimates the probability that a customer will stop using a product or service during a defined future period. The business goal is usually to prioritize retention analysis or outreach, not to label customers permanently.

The scripts fit logistic regression by gradient descent on normalized session and support-ticket features. They print probabilities and compute confusion-matrix metrics at a 0.50 threshold. A production implementation should split data by customer and prediction time before fitting.

## 4. Core Concepts

### 4.1 Concept 1

Churn is a target event that must have a consistent observation window and definition. A customer should not be labelled as churned using information from after the prediction date.

### 4.2 Concept 2

Logistic regression models a probability through the sigmoid function: p = 1 / (1 + exp(-z)). Its output is not a guarantee that a customer will churn.

### 4.3 Concept 3

Feature scaling improves numerical stability for gradient-based optimization. Scaling parameters must be fitted on training data only.

### 4.4 Concept 4

A confusion matrix separates true positives, true negatives, false positives, and false negatives. Precision measures the reliability of alerts; recall measures how many churners are found.

### 4.5 Concept 5

The decision threshold reflects intervention capacity and the relative cost of missed churn versus unnecessary contact. Evaluate calibration and business lift before operational use.

## 5. Dataset and Data Dictionary

The deterministic sample contains 12 customers.

| Field | Description |
|---|---|
| `id` | Stable customer identifier. |
| `monthly_sessions` | Usage sessions in the observation window. |
| `support_tickets` | Support requests in the observation window. |
| `churn_label` | Target: 1 means churn, 0 means retained. |
| `plan_code` | Numeric plan category used for grouping, not as a learned feature. |

The prediction timestamp and target horizon must be defined in a real system. Features must be available at that timestamp.

## 6. Modelling Workflow

1. Define churn and the observation window.
2. Validate customer identifiers and feature values.
3. Create a time-aware train, validation, and test split.
4. Fit logistic regression using training data only.
5. Generate probability scores for customers not used in fitting.
6. Select a threshold using business costs and retention capacity.
7. Evaluate precision, recall, F1, PR-AUC, calibration, and lift.
8. Review model stability and monitor drift after deployment.

### Logistic regression

The model estimates:

`p(churn=1|x)=1/(1+e^{-z})`

where `z = b0 + b1*x1 + b2*x2`. The sigmoid maps any real-valued score to a number between zero and one. Gradient descent updates coefficients to reduce binary cross-entropy. The sample normalizes the two numeric features by their maximum absolute values.

### Confusion matrix

True positives are churners correctly flagged. False positives are retained customers flagged for outreach. False negatives are churners missed by the model. True negatives are retained customers correctly left unflagged.

Precision is `TP/(TP+FP)`; recall is `TP/(TP+FN)`; F1 is the harmonic mean of precision and recall. These metrics are meaningful only when the evaluation population reflects the intended deployment setting.

## 7. How to Run

Run commands from this directory.

**Python**
```bash
python day_110_customer_churn_modeling.py
```

**JavaScript**
```bash
node day_110_customer_churn_modeling.js
```

**C++17**
```bash
g++ -std=c++17 -O2 -Wall -Wextra -pedantic day_110_customer_churn_modeling.cpp -o day_110
./day_110
```
On Windows PowerShell, run `.` followed by the compiled executable name, for example `.`day_110.exe.

**Java 17**
```bash
javac day_110_customer_churn_modeling.java
java Day110CustomerChurnModeling
```

**PostgreSQL**
```bash
psql -d your_database -v ON_ERROR_STOP=1 -f day_110_customer_churn_modeling.sql
```

## 8. Interpretation

A high predicted probability is a prioritization signal, not a reason to assume an individual will leave. Compare precision, recall, and expected retention value at several thresholds. Do not judge the model from accuracy alone when churn is rare.

Do not choose a threshold solely to maximize accuracy. Estimate the expected value of an intervention, the cost of contacting a customer who would have stayed, and the cost of missing a customer who will churn.

## 9. Validation and Limitations

The sample is small and synthetic. Gradient descent is educational, the 0.50 threshold is arbitrary, and there is no calibration, class weighting, temporal validation, or causal estimate of campaign impact. No customer-level sensitive attributes are included.

Before production use, test for target leakage, duplicate customers, missingness, probability calibration, class imbalance, temporal drift, and different error rates across relevant groups. Treat model explanations as diagnostics, not causal evidence.

## 10. Further Experiments

Define a 30-day prediction horizon, add customer-level temporal splits, calculate ROC-AUC/PR-AUC and calibration, tune thresholds against retention economics, and monitor fairness and drift.

## 11. Files

- `day_110_customer_churn_modeling.py`: Python logistic regression and model evaluation.
- `day_110_customer_churn_modeling.js`: Node.js implementation.
- `day_110_customer_churn_modeling.cpp`: C++17 implementation.
- `day_110_customer_churn_modeling.java`: Java 17 implementation.
- `day_110_customer_churn_modeling.sql`: PostgreSQL schema, scoring view, threshold review, and evaluation queries.
- `README.md`: Concepts, modelling workflow, execution, interpretation, and limitations.
