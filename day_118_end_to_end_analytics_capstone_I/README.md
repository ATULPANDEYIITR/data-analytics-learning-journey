# End-to-End Analytics Capstone I

## 1. Project Overview

Day 118 is the first stage of the end-to-end analytics capstone. It converts a business question into measurable requirements, documents the data structure, preserves raw records, applies explicit cleaning rules, and produces exploratory summaries.

## 2. Learning Objective

Translate a business problem into analytical requirements, acquire and model a small dataset, clean invalid records, and produce an exploratory profile that can support the statistical and predictive work in Capstone II.

## 3. Business Scenario and Stakeholders

Assume a retail management team wants to understand sales performance across regions and prepare a reliable analytical dataset for deeper statistical and predictive analysis.

Typical stakeholders include:
- A business sponsor who owns the decision and expected outcome.
- Regional managers who need comparable performance measures.
- Data owners who explain source fields and operational rules.
- Analysts who build and validate the dataset.
- BI users who consume the published summaries.

The exact business question should be written as a decision, such as identifying regions where sales performance needs investigation, rather than a vague request to create a dashboard.

## 4. Core Concepts

### 4.1 Concept 1

A useful capstone starts with a decision, not with a chart. Define the business question, decision owner, population, time period, success criteria, and constraints.

### 4.2 Concept 2

Stakeholder requirements distinguish what users need to decide from what they want to see. Convert requests into measurable definitions, dimensions, filters, and expected refresh frequency.

### 4.3 Concept 3

Data acquisition identifies authoritative sources, access conditions, data ownership, extraction windows, and the meaning of each field. Record provenance and assumptions.

### 4.4 Concept 4

Data modelling defines keys and grain before tables are joined. A customer-level record cannot be safely joined to an order-line table without accounting for the change in grain.

### 4.5 Concept 5

Data cleaning handles duplicates, missing values, invalid ranges, inconsistent categories, units, and impossible combinations. Preserve rejected records and reasons for audit.

### 4.6 Concept 6

Exploratory data analysis summarizes distributions, missingness, outliers, relationships, and segment differences. EDA generates questions; it does not by itself establish causality.

## 5. Dataset and Data Dictionary

The sample contains 12 customer sales observations.

| Field | Meaning |
|---|---|
| `customer_id` | Customer identifier and row key in this sample. |
| `units` | Units purchased in the represented period. |
| `unit_price` | Price per unit in one assumed currency. |
| `revenue` | Revenue amount supplied by the source. |
| `region_code` | Reporting region identifier. |

The raw table is retained as the source record. The staging view accepts rows only when units and unit price are positive and revenue is non-negative. The rules are illustrative and should be reviewed with data owners.

## 6. Capstone I Workflow

The application examples profile the raw records, reject rows with non-positive units or unit price and negative revenue, then calculate customer counts, revenue summaries, and a simple units-to-revenue relationship by region. The SQL script retains the raw table and creates a cleaned view so exclusions are traceable.

A reproducible analysis should record its source, extraction date, schema version, row count, cleaning rules, rejected-record count, data dictionary, and transformation code. Keep raw, staged, and analysis-ready data logically separate.

## 7. Exploratory Analysis

The examples calculate record counts, revenue range and mean, regional revenue, units sold, and the correlation between units and revenue. Review distributions and outliers before modelling. A relationship between two variables does not prove that one causes the other.

## 8. How to Run

**Python:** `python day_118_end_to_end_analytics_capstone_I.py`

**JavaScript:** `node day_118_end_to_end_analytics_capstone_I.js`

**C++17:**
```bash
g++ -std=c++17 -O2 -Wall -Wextra -pedantic day_118_end_to_end_analytics_capstone_I.cpp -o day_118
./day_118
```

**Java 17:**
```bash
javac day_118_end_to_end_analytics_capstone_I.java
java Day118EndToEndAnalyticsCapstoneI
```

**PostgreSQL:**
```bash
psql -d your_database -v ON_ERROR_STOP=1 -f day_118_end_to_end_analytics_capstone_I.sql
```

## 9. Interpretation

The output describes the sample after explicit validity rules. Before presenting a business finding, confirm currency, tax/refund treatment, customer identity resolution, reporting period, and whether the sample is representative.

## 10. Limitations and Further Work

The data is synthetic and cross-sectional. It has no real source-system provenance, timestamps, currency field, or missing-value token. The simple validity rules are illustrative and should be agreed with data owners rather than copied blindly.

Create a stakeholder requirement matrix, add source-system metadata and event dates, profile missingness and outliers with domain rules, document a data model, and prepare a reproducible notebook/report for Capstone II.

## 11. Files

- `day_118_end_to_end_analytics_capstone_I.py`: Python profiling and data cleaning.
- `day_118_end_to_end_analytics_capstone_I.js`: JavaScript profiling and data cleaning.
- `day_118_end_to_end_analytics_capstone_I.cpp`: C++17 profiling and data cleaning.
- `day_118_end_to_end_analytics_capstone_I.java`: Java 17 profiling and data cleaning.
- `day_118_end_to_end_analytics_capstone_I.sql`: PostgreSQL raw data, cleaned view, quality profile, and EDA.
- `README.md`: Capstone brief, stakeholder context, data dictionary, and validation guide.
