# Extreme Advanced Analytics Capstone

## 1. Project Overview

Day 120 is the final project in the 120-day Data Analytics Learning Journey. It combines business framing, data preparation, dimensional thinking, descriptive and predictive analytics, segmentation, forecasting, governance, and executive communication into one reproducible reference capstone.

The five implementations are Python 3, JavaScript (Node.js), C++17, Java 17, and PostgreSQL. The application-language programs use standard libraries to expose the core calculations. A real production version would use managed data services and specialist libraries such as Pandas, NumPy, SciPy, Statsmodels, Scikit-learn, dbt, and Power BI.

## 2. Business Objective

Integrate the full analytics lifecycle into one reproducible capstone: business framing, data quality, transformations, warehouse-style metrics, statistical and predictive analysis, segmentation, forecasting, governance, and executive recommendations.

Assume a subscription business needs a concise customer-health view that reports revenue and churn, groups customers by engagement, prioritizes accounts for review, and provides a simple next-period planning estimate.

## 3. End-to-End Architecture

`Source snapshot → quality gate → curated customer model → KPI layer → churn model / segmentation / forecast → management dashboard → monitored action`

The pipeline must have clear ownership at each layer. The source snapshot records the observation date, the curated model preserves the intended customer grain, and the semantic layer defines metrics consistently for downstream reports.

## 4. Core Concepts

### 4.1 Concept 1

A capstone is an integrated decision-support product, not a collection of disconnected scripts. Every output should trace back to a business question, source field, transformation, and validation rule.

### 4.2 Concept 2

Data engineering establishes the repeatable path from raw records to curated analytical tables. The data model must declare grain, key relationships, lineage, refresh expectations, and quality tests.

### 4.3 Concept 3

Descriptive analytics explains what happened through measures such as active customers, revenue, average revenue, and churn rate. Metric definitions need consistent denominators and reporting periods.

### 4.4 Concept 4

Predictive analytics estimates future or unknown outcomes. A churn probability must be evaluated on a holdout population and does not prove that a retention action will prevent churn.

### 4.5 Concept 5

Segmentation summarizes patterns among customers, while forecasting estimates a future numeric value. Both methods depend on feature quality, time boundaries, and validation against simple baselines.

### 4.6 Concept 6

Statistical evidence and model metrics should be converted into a business narrative that identifies the decision, expected value, uncertainty, operational constraints, and monitoring plan.

### 4.7 Concept 7

Governance and deployment controls include least-privilege access, privacy, documentation, reproducible versions, auditability, fairness review, rollback, and monitoring for data and model drift.

## 5. Dataset and Data Dictionary

The sample contains 12 customer snapshots.

| Field | Meaning |
|---|---|
| `customer_id` | Stable customer identifier. |
| `tenure_months` | Customer tenure at snapshot time. |
| `monthly_sessions` | Usage sessions in the reporting month. |
| `monthly_revenue` | Revenue during the reporting month in one assumed currency. |
| `churn_label` | 1 = churn event in the defined label window; 0 = no churn event. |

In a production dataset, the label window and feature observation window must not overlap in a way that leaks future information.

## 6. Integrated Workflow

1. **Business framing:** define the decision, population, target, reporting period, stakeholders, and success metrics.
2. **Ingestion:** acquire source records with provenance and access approvals.
3. **Quality gate:** check unique keys, finite values, valid ranges, freshness, and accepted categories.
4. **Data modelling:** preserve customer-level grain and document key relationships and metric definitions.
5. **Descriptive analytics:** calculate customer count, monthly revenue, average revenue, and churn rate.
6. **Predictive analytics:** train and evaluate a churn model using a time-appropriate split.
7. **Segmentation:** group customers using selected behavioral features and profile each group.
8. **Forecasting:** compare a simple trend baseline with seasonality-aware alternatives using backtesting.
9. **Communication:** show definitions, denominators, uncertainty, model performance, limitations, and recommended next actions.
10. **Monitoring:** track data freshness, model drift, prediction calibration, and business outcomes after deployment.

The integrated examples validate customer snapshots, calculate revenue and churn KPIs, fit a logistic churn-risk model using tenure and sessions, form simple K-Means behaviour groups, and estimate a one-step revenue trend. PostgreSQL creates a curated customer snapshot, a semantic KPI query, illustrative risk scoring, and regression diagnostics.

## 7. Metrics and Models

The descriptive KPI layer reports customer count, total monthly revenue, average monthly revenue, churned customer count, and churn rate. The churn model uses tenure and sessions as features and returns a probability estimate. K-Means demonstrates behavior-based grouping. A simple least-squares line estimates a next-tenure revenue scenario.

The SQL view uses illustrative fixed scoring coefficients to show the structure of a scoring query. It does not train a logistic model. The application-language programs fit logistic regression by gradient descent. Neither result is a production-ready score until it has been validated on representative out-of-sample data.

## 8. How to Run

**Python**
```bash
python day_120_extreme_advanced_analytics_capstone.py
```

**JavaScript**
```bash
node day_120_extreme_advanced_analytics_capstone.js
```

**C++17**
```bash
g++ -std=c++17 -O2 -Wall -Wextra -pedantic day_120_extreme_advanced_analytics_capstone.cpp -o day_120
./day_120
```

**Java 17**
```bash
javac day_120_extreme_advanced_analytics_capstone.java
java Day120ExtremeAdvancedAnalyticsCapstone
```

**PostgreSQL**
```bash
psql -d your_database -v ON_ERROR_STOP=1 -f day_120_extreme_advanced_analytics_capstone.sql
```

## 9. Executive Readout

The output demonstrates how operational data, descriptive KPIs, predictive risk scores, segments, and a forecast can be combined for a management review. A high-risk customer is a candidate for further investigation, not an automatic contact decision. A forecast is a baseline scenario and should be compared with seasonal and business-driver models.

A management readout should answer:
- What decision is required and who owns it?
- What population and time window are included?
- How are revenue and churn defined?
- What is the current KPI baseline?
- How well does the churn model perform on unseen data?
- What do the segments represent and how stable are they?
- What uncertainty surrounds the forecast?
- Which actions are recommended, what are their expected costs, and how will outcomes be measured?

## 10. Governance, Validation, and Monitoring

The dataset is synthetic and extremely small. The program uses a from-scratch logistic model, unscaled K-Means features, and a univariate linear trend. It does not implement a production warehouse, calibrated model, time-series backtest, dashboard service, privacy control plane, or causal retention-effect estimate.

Before production, add access controls, privacy checks, data-retention rules, audit trails, reproducible model versions, drift monitoring, rollback procedures, human review, and documented ownership. Validate model calibration, subgroup error rates, and the impact of interventions.

## 11. Further Work

Replace the sample with governed datasets, build dbt models and a dimensional warehouse, validate ML with temporal splits and calibration, use seasonal forecast backtesting, publish a Power BI semantic model, automate quality and drift monitoring, and prepare a documented executive readout.

A complete portfolio submission should include the problem statement, stakeholder requirements, source inventory, data dictionary, architecture diagram, SQL models, data tests, modelling report, KPI definitions, dashboard screenshots, executive presentation, and monitoring plan.

## 12. Files

- `day_120_extreme_advanced_analytics_capstone.py`: integrated Python quality, KPI, churn, segmentation, and trend workflow.
- `day_120_extreme_advanced_analytics_capstone.js`: JavaScript implementation.
- `day_120_extreme_advanced_analytics_capstone.cpp`: C++17 implementation.
- `day_120_extreme_advanced_analytics_capstone.java`: Java 17 implementation.
- `day_120_extreme_advanced_analytics_capstone.sql`: PostgreSQL curated view, KPI layer, churn scoring, trend diagnostics, and quality report.
- `README.md`: Full capstone specification, architecture, data dictionary, execution, interpretation, and governance.
