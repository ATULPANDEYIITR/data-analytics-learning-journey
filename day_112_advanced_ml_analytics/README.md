# Advanced ML Analytics

## 1. Project Overview

Day 112 introduces advanced machine-learning analytics: ensemble methods, feature importance, residual diagnostics, and model explanations. The four application-language examples fit and compare two decision stumps. PostgreSQL provides model diagnostics and simple regression comparators.

## 2. Learning Objective

Understand ensemble learning, feature importance, and local explanations by combining simple decision stumps and comparing model error with a baseline.

## 3. Problem Statement

A single model can be unstable or fail to capture useful non-linear relationships. Ensemble methods combine multiple learners, while feature-importance and explanation methods help analysts inspect which inputs influence predictions. These tools help evaluate models, but they do not automatically establish causality.

The scripts fit two small regression stumps on different features, average their predictions, compare MAE with a mean baseline, and calculate a simple permutation-style importance diagnostic. The code is deliberately transparent so that split thresholds, leaf means, and residual error can be inspected.

## 4. Core Concepts

### 4.1 Concept 1

A decision tree partitions feature space into regions and predicts from the observations in each region. A decision stump is a tree with one split.

### 4.2 Concept 2

Random forests reduce the variance of individual trees by averaging many trees trained on different bootstrap samples and feature subsets.

### 4.3 Concept 3

Gradient boosting builds an additive model sequentially. Each new learner focuses on residual error left by the current ensemble.

### 4.4 Concept 4

Feature importance is model-dependent. Permutation importance estimates how much performance changes when a feature's information is disrupted.

### 4.5 Concept 5

SHAP values explain a prediction by allocating differences from a baseline to features under a defined cooperative-game attribution method. A simple feature-replacement contribution is useful for teaching but is not a mathematically complete SHAP calculation.

## 5. Dataset

The sample has 12 synthetic observations with the following fields:

| Column | Meaning |
|---|---|
| `id` | Observation identifier. |
| `tenure_months` | Customer tenure in months. |
| `usage_score` | Numeric measure of product engagement. |
| `profit` | Numeric target used in the regression example. |
| `acquisition_channel_code` | Category code used for segment-level diagnostics. |

## 6. Ensemble Demonstration

The application programs fit two depth-one regression trees. Each stump selects a midpoint split on one feature and predicts the mean target in each leaf. The ensemble averages the predictions. This is a deliberately small teaching ensemble, not a full random forest or boosted tree implementation.

A mean-only predictor is included as a baseline. Mean absolute error is calculated on the same records for this diagnostic demonstration. In a model-selection workflow, tune on validation data and report final performance on a separate test set.

## 7. Feature Importance and Explanation

Permutation importance asks how much a selected metric worsens when the values of one feature are disrupted. A large metric increase suggests the fitted model relied on that feature for this sample. Correlated predictors can share or mask importance, so interpret the result with care.

SHAP is a separate attribution framework. It estimates feature contributions relative to a baseline under a defined coalition-value function. The simple permutation diagnostic in this project is not SHAP and should not be described as an exact SHAP value.

## 8. How to Run

**Python**
```bash
python day_112_advanced_ml_analytics.py
```

**JavaScript**
```bash
node day_112_advanced_ml_analytics.js
```

**C++17**
```bash
g++ -std=c++17 -O2 -Wall -Wextra -pedantic day_112_advanced_ml_analytics.cpp -o day_112
./day_112
```

**Java 17**
```bash
javac day_112_advanced_ml_analytics.java
java Day112AdvancedMLAnalytics
```

**PostgreSQL**
```bash
psql -d your_database -v ON_ERROR_STOP=1 -f day_112_advanced_ml_analytics.sql
```

## 9. Interpretation

An ensemble can improve stability when its component learners make different errors. A feature with higher permutation importance matters more to this fitted model on this sample, not necessarily more in the real-world causal process.

A useful explanation should be stable, consistent with the model's behaviour, and communicated with its scope. Feature importance does not show what would happen if a business team intervened on that feature.

## 10. Limitations and Validation

The demonstration uses two stumps rather than a full random forest or XGBoost implementation. It has no bootstrap forest, regularized boosting, missing-value routing, hyperparameter search, or exact SHAP computation. Install and validate Scikit-learn/XGBoost for production work.

Validate on a sufficiently large holdout sample. Inspect error by time and segment, compare to transparent baselines, and document training data, model version, features, objective, and known limitations.

## 11. Further Experiments

Add bootstrap sampling, random feature subsets, out-of-bag evaluation, gradient-boosted residual learners, partial dependence, exact or approximate SHAP, and temporal out-of-sample validation.

## 12. Files

- `day_112_advanced_ml_analytics.py`: Python ensemble and permutation-style diagnostic.
- `day_112_advanced_ml_analytics.js`: JavaScript implementation.
- `day_112_advanced_ml_analytics.cpp`: C++17 implementation.
- `day_112_advanced_ml_analytics.java`: Java 17 implementation.
- `day_112_advanced_ml_analytics.sql`: PostgreSQL regression diagnostics.
- `README.md`: Explanations, dataset, execution guide, interpretation, and limitations.
