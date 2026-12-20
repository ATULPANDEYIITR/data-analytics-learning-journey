# Advanced Analytics Engineering Project

## 1. Project Overview

Day 117 builds a small but complete analytics engineering project. The workflow preserves raw orders, applies staging rules, creates a customer dimension and order fact, publishes a regional mart, and checks the resulting data.

## 2. Learning Objective

Build an end-to-end analytics engineering project that moves raw order records through validation and standardization into customer, fact, and regional reporting models with executable quality tests.

## 3. Business Scenario

A management team needs a consistent view of net order performance by region. The source contains customer and region identifiers, order amount, and a validity flag. The exercise transforms these records into an analytical structure that can be reused by reporting tools.

The example deduplicates order IDs, rejects records that fail the validity flag or amount rule, creates a customer dimension and accepted fact records, and publishes a regional mart with revenue, order count, and distinct customers. It asserts that fact totals reconcile to the mart.

## 4. Core Concepts

### 4.1 Concept 1

A complete analytics engineering project begins with a documented source contract and declared record grain. For this exercise, the source grain is one row per order.

### 4.2 Concept 2

Staging models standardize field names, types, and accepted records while preserving source identifiers for traceability.

### 4.3 Concept 3

Dimension models provide reusable descriptive context, while fact models store measurable events at a declared grain. Surrogate keys and relationship constraints protect joins.

### 4.4 Concept 4

Mart models aggregate facts for a specific business question. Metrics such as net revenue and average order value must have agreed filters, time windows, and currency treatment.

### 4.5 Concept 5

Data tests should cover unique keys, not-null values, accepted states, referential integrity, non-negative amounts, and reconciliation between source, staging, and mart layers.

### 4.6 Concept 6

Documentation and lineage explain how raw fields become business measures. Incremental processing and CI make the models repeatable and safer to change.

## 5. Data Model

**Raw grain:** one row per source order.

**Customer dimension grain:** one row per customer in this simplified Type 1 dimension.

**Order fact grain:** one row per accepted order. It stores the customer surrogate key, region code, and net amount.

**Regional mart grain:** one row per region. It contains order count, distinct customer count, net revenue, and average order value.

This explicit grain prevents a later join from unintentionally multiplying revenue.

## 6. Project Workflow

1. Load the raw source records and retain their identifiers.
2. Deduplicate order IDs.
3. Apply validity and amount rules in staging.
4. Create or update the customer dimension.
5. Resolve accepted orders to the customer dimension.
6. Aggregate facts into the regional mart.
7. Run uniqueness, referential-integrity, accepted-value, and reconciliation tests.
8. Document the metric definition and lineage.

The application programs implement the transformations in memory. PostgreSQL creates the corresponding relational structures and views.

## 7. Quality Tests

The SQL and application examples check source uniqueness, accepted rows, positive or non-negative amounts, customer dimension relationships, and the equality of staging, fact, and mart revenue totals. A production build should also test freshness, schema changes, source row counts, late corrections, and business-specific rules.

## 8. How to Run

**Python:** `python day_117_advanced_analytics_engineering_project.py`

**JavaScript:** `node day_117_advanced_analytics_engineering_project.js`

**C++17:**
```bash
g++ -std=c++17 -O2 -Wall -Wextra -pedantic day_117_advanced_analytics_engineering_project.cpp -o day_117
./day_117
```

**Java 17:**
```bash
javac day_117_advanced_analytics_engineering_project.java
java Day117AdvancedAnalyticsEngineeringProject
```

**PostgreSQL:**
```bash
psql -d your_database -v ON_ERROR_STOP=1 -f day_117_advanced_analytics_engineering_project.sql
```

## 9. Interpretation

The regional mart supports a basic management view, but it is only trustworthy after the team agrees on valid-order rules, reporting date, currency, refunds, cancellations, and whether the metric is gross or net revenue.

## 10. Limitations and Further Work

The project runs in memory in application languages and uses a small static dataset. It is a learning model of a dbt project, not a production orchestration system. It does not implement CDC, late corrections, privacy policies, or warehouse-specific incremental strategies.

Implement the models as dbt staging, intermediate, dimension, and mart models; add sources.yml freshness rules, schema tests, documentation, snapshots, CI, and incremental builds.

## 11. Files

- `day_117_advanced_analytics_engineering_project.py`: Python pipeline and validation.
- `day_117_advanced_analytics_engineering_project.js`: JavaScript pipeline.
- `day_117_advanced_analytics_engineering_project.cpp`: C++17 pipeline.
- `day_117_advanced_analytics_engineering_project.java`: Java 17 pipeline.
- `day_117_advanced_analytics_engineering_project.sql`: PostgreSQL raw, staging, dimension, fact, mart, and tests.
- `README.md`: Project architecture, grain, workflow, and validation guide.
