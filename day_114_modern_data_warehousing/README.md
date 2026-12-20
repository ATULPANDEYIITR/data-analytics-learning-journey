# Modern Data Warehousing

## 1. Project Overview

Day 114 introduces modern analytical warehouse design using five implementations: Python, JavaScript, C++17, Java 17, and PostgreSQL. The central exercise models a customer-region change over time and assigns each order fact to the customer dimension version valid at the time of that order.

## 2. Learning Objective

Design analytical warehouse structures around fact-table grain, conformed dimensions, surrogate keys, and slowly changing dimensions. Distinguish operational transaction design from analytical query design.

## 3. Problem Statement

Operational applications are designed for transactions, while analysts need stable structures for historical questions and repeatable aggregations. A modern warehouse separates measurable events from descriptive context and preserves the history required to interpret old facts correctly.

The application examples replay ordered customer-region events. When a customer's region changes, the previous dimension version is closed and a new version is opened. Each order fact is then associated with the customer version that was valid at the time of the order. SQL creates a star-schema example with a Type 2 customer dimension.

## 4. Core Concepts

### 4.1 Concept 1

OLTP systems optimize reliable, concurrent transactions and frequently normalize data. OLAP systems optimize analytical scans, aggregations, and historical comparisons.

### 4.2 Concept 2

A star schema contains a central fact table connected to descriptive dimensions. The fact table stores measurable events; dimensions provide the context used to filter and group those events.

### 4.3 Concept 3

Fact grain must be declared before a table is designed. For example, one row per completed order is different from one row per order line or one row per daily customer summary.

### 4.4 Concept 4

Surrogate keys identify dimension versions independently of changing business identifiers. Natural keys identify the real-world entity in source systems.

### 4.5 Concept 5

Slowly Changing Dimension Type 2 preserves history by creating a new dimension row when selected attributes change. Effective-start, effective-end, and current-row fields make the history queryable.

## 5. Example Data and Grain

The fact grain is **one row per order**. Each record contains an order identifier, customer business key, region at the time of the order, order value, and change sequence. Customer 501 moves from region 1 to region 2 in the sample.

The customer dimension uses a surrogate key for each historical version. The fact table stores that key, so later dimension updates do not rewrite the historical meaning of an earlier transaction.

## 6. Slowly Changing Dimension Type 2

When a tracked customer attribute changes:

1. Find the current dimension row using the natural customer identifier.
2. Close the old row by setting its effective-end date.
3. Mark the old row as not current.
4. Insert a new row with a new surrogate key and the changed attributes.
5. Resolve incoming facts to the dimension version valid at the fact event date.

The example uses a simple event sequence in the four application programs and effective dates in PostgreSQL. A production warehouse should use real event timestamps and explicitly define date-boundary semantics.

## 7. Schema Design

The SQL script creates `dim_customer` and `fact_order`. The partial unique index prevents more than one current customer dimension version per natural customer key. The fact table has a foreign key to the dimension surrogate key and checks that order values are non-negative.

The query groups fact values by the historical region stored in the matching dimension version. This is different from joining every historical fact to the customer's current record.

## 8. How to Run

**Python:** `python day_114_modern_data_warehousing.py`

**JavaScript:** `node day_114_modern_data_warehousing.js`

**C++17:**
```bash
g++ -std=c++17 -O2 -Wall -Wextra -pedantic day_114_modern_data_warehousing.cpp -o day_114
./day_114
```

**Java 17:**
```bash
javac day_114_modern_data_warehousing.java
java Day114ModernDataWarehousing
```

**PostgreSQL:**
```bash
psql -d your_database -v ON_ERROR_STOP=1 -f day_114_modern_data_warehousing.sql
```

## 9. Interpretation

A historical order should report under the region that was valid when the order occurred, not necessarily the customer's current region. This is why the fact table stores the dimension surrogate key for the correct historical version.

## 10. Validation and Limitations

The demonstration uses region as the tracked attribute and integer sequence values as an easy-to-read event timeline. A production warehouse must define late-arriving dimensions, timezone and date semantics, backfills, source-system key changes, and retention rules.

Check that each fact resolves to exactly one dimension version, effective periods do not overlap for the same business key, and each natural key has exactly one current row. Also check late-arriving facts, late-arriving dimensions, source key reuse, and historical corrections.

## 11. Further Experiments

Add a calendar dimension, product and channel dimensions, role-playing date keys, incremental dimension loads, late-arriving facts, and reconciliation against source-system totals.

Add product and date dimensions, define a factless event fact table, compare star and snowflake schemas, and implement a repeatable incremental Type 2 load with transaction-safe updates.

## 12. Files

- `day_114_modern_data_warehousing.py`: Python Type 2 versioning and historical fact resolution.
- `day_114_modern_data_warehousing.js`: JavaScript implementation.
- `day_114_modern_data_warehousing.cpp`: C++17 implementation.
- `day_114_modern_data_warehousing.java`: Java 17 implementation.
- `day_114_modern_data_warehousing.sql`: PostgreSQL dimensional schema, Type 2 history, and fact queries.
- `README.md`: Warehouse design guide and execution instructions.
