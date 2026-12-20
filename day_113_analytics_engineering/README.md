# Analytics Engineering

## 1. Project Overview

Day 113 introduces analytics engineering through an ELT workflow implemented in Python, JavaScript, C++17, Java 17, and PostgreSQL. The example turns operational orders into a regional revenue mart and makes data tests part of the transformation.

## 2. Learning Objective

Understand ELT versus ETL, layered transformations, reusable SQL models, data tests, and documentation. Build a small pipeline that converts raw operational orders into a trusted regional analytics mart.

## 3. Problem Statement

Analysts often inherit raw data that is technically available but not ready for reliable reporting. Analytics engineering creates reusable, tested, documented models between operational sources and business-facing reports.

The implementation deduplicates incoming order IDs, retains settled positive-value orders, groups them by region, and calculates order count, revenue, and average order value. The SQL script models raw, staging, and mart layers and includes explicit quality checks.

## 4. Core Concepts

### 4.1 Concept 1

ETL extracts, transforms, and then loads data into the target. ELT loads raw data first and performs transformations in the warehouse, using its storage and compute engine.

### 4.2 Concept 2

Analytics engineering organizes transformations into layers. Raw or source data is preserved, staging standardizes and validates fields, intermediate models apply business rules, and marts expose business-ready metrics.

### 4.3 Concept 3

Grain defines what one row represents. A fact table at order-line grain must not be joined to a customer-level table in a way that duplicates sales.

### 4.4 Concept 4

Data tests turn assumptions into executable checks. Common tests include not-null, unique, accepted-values, relationships, and reconciliation checks.

### 4.5 Concept 5

Reusable SQL models and clear documentation make business logic discoverable. A metric should have one documented definition rather than slightly different calculations in every dashboard.

## 5. Dataset and Grain

The sample has 12 raw order rows. The source fields are:

| Field | Meaning |
|---|---|
| `order_id` | Unique order key and raw-table grain. |
| `customer_id` | Customer who placed the order. |
| `region_code` | Reporting region. |
| `net_amount` | Net order value in a single assumed currency. |
| `settled_flag` | 1 means settled; 0 means excluded from the revenue mart. |

The regional mart has one row per region. Its `settled_orders` is a count of accepted orders, `net_revenue` is their amount sum, and `average_order_value` is revenue divided by accepted order count.

## 6. Transformation Layers

- **Raw:** retain source fields and ingestion metadata; enforce a stable source key.
- **Staging:** standardize data types, names, and business filters while preserving traceability to the raw record.
- **Intermediate:** apply reusable business transformations and joins.
- **Mart:** publish a clearly grained, business-facing model.

The SQL file uses raw and staging views and creates a regional mart view. The four application programs reproduce deduplication, acceptance rules, aggregation, and assertions in memory.

## 7. Data Tests

The exercise checks uniqueness, accepted-value rules, positive revenue, and reconciliation between staging and mart totals. A mature project should also include not-null tests, foreign-key relationships, freshness expectations, accepted categories, and tests that protect business-specific metric definitions.

## 8. How to Run

**Python:** `python day_113_analytics_engineering.py`

**JavaScript:** `node day_113_analytics_engineering.js`

**C++17:**
```bash
g++ -std=c++17 -O2 -Wall -Wextra -pedantic day_113_analytics_engineering.cpp -o day_113
./day_113
```

**Java 17:**
```bash
javac day_113_analytics_engineering.java
java Day113AnalyticsEngineering
```

**PostgreSQL:**
```bash
psql -d your_database -v ON_ERROR_STOP=1 -f day_113_analytics_engineering.sql
```

## 9. Interpretation

The mart is suitable for regional revenue reporting only after its grain, settlement rule, currency, and reporting date are agreed. Rejected rows are not silently erased; they should be measured and made available for investigation.

A rejected record should remain discoverable with a reason code or quarantine path. A mart should be treated as trusted only when the tests and reconciliation checks pass.

## 10. Limitations and Further Work

This local exercise simulates dbt-style transformations without requiring dbt or a warehouse service. It does not implement orchestration, incremental snapshots, schema contracts, or deployment environments. The example duplicate is handled by a primary key and conflict policy.

Move SQL views into dbt models, add schema and relationship tests, document column lineage, implement incremental models, add CI checks, and compare source totals with mart totals.

The next practical step is to reproduce the same layers in dbt, store transformations in version control, and run data tests automatically in CI before publishing a model.

## 11. Files

- `day_113_analytics_engineering.py`: Python ELT example.
- `day_113_analytics_engineering.js`: JavaScript ELT example.
- `day_113_analytics_engineering.cpp`: C++17 ELT example.
- `day_113_analytics_engineering.java`: Java 17 ELT example.
- `day_113_analytics_engineering.sql`: PostgreSQL raw, staging, mart, and reconciliation queries.
- `README.md`: Concepts, grain, tests, execution, and limitations.
