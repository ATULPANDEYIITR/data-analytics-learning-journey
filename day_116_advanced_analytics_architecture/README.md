# Advanced Analytics Architecture

## 1. Project Overview

Day 116 studies advanced analytics architecture through a lineage graph connecting source ingestion, raw storage, curated storage, a warehouse, a semantic model, BI consumption, and reverse ETL. The same graph is validated in four programming languages and stored as metadata in PostgreSQL.

## 2. Learning Objective

Understand how data sources, lake and lakehouse storage, warehouses, semantic models, BI, reverse ETL, governance, lineage, and observability fit together in an enterprise analytics architecture.

## 3. Architecture Problem

A modern analytics platform is more than a database or a dashboard. It is a set of governed services and data products that move data from operational systems into trusted analytical structures and expose consistent metrics to approved consumers.

The four application programs validate and topologically order a sample lineage graph from source ingestion through raw and curated storage, warehouse, semantic model, and BI. They also calculate simple source-to-curated row retention diagnostics. PostgreSQL stores nodes and directed edges, then uses a recursive query to display lineage.

## 4. Core Concepts

### 4.1 Concept 1

A data lake stores data in its original or lightly processed form and can hold structured, semi-structured, and unstructured files. It needs cataloguing, access controls, and lifecycle policies to remain usable.

### 4.2 Concept 2

A lakehouse combines low-cost flexible storage with management capabilities such as schema enforcement, transactions, and table metadata. It does not remove the need for modelling and governance.

### 4.3 Concept 3

A warehouse organizes governed data for analytical queries. Dimensional models and curated tables provide stable business concepts to downstream consumers.

### 4.4 Concept 4

A semantic layer defines shared metrics, dimensions, relationships, and access rules. It reduces inconsistent KPI calculations across dashboards and applications.

### 4.5 Concept 5

Data lineage records where an asset came from and which transformations depend on it. A directed acyclic graph helps identify upstream dependencies and downstream impact.

### 4.6 Concept 6

Governance includes ownership, classification, access control, retention, quality expectations, metadata, and auditability. Observability checks freshness, volume, schema, and distribution changes.

### 4.7 Concept 7

Reverse ETL moves trusted analytical outputs back into operational tools. It should use purpose limitation, access controls, and safe update semantics.

## 5. Reference Architecture

The sample path is:

`Source systems → ingestion → raw lake → curated lake → warehouse → semantic model → BI`

A separate reverse-ETL path sends selected, governed analytical outputs back to an operational system. Governance and observability apply across every layer rather than being a final step.

## 6. Lineage and Dependency Validation

The application examples use a directed graph. Each edge means that one data asset depends on another. A topological ordering is possible only when the graph is acyclic. Detecting an invalid node or cycle before publishing a change prevents ambiguous dependencies.

PostgreSQL stores the same structure in `lineage_nodes` and `lineage_edges`. A recursive common table expression walks downstream dependencies from the source. The result can support impact analysis when an upstream schema or transformation changes.

## 7. Data Governance and Observability

Classification codes in the sample are placeholders for documented policy levels. A real catalogue should define owners, stewards, permitted purposes, access groups, retention schedules, encryption requirements, data quality rules, and audit events.

The asset-health table reports source rows, curated rows, and a quality percentage. These are useful signals but not a complete quality model. Add freshness, schema changes, null rates, duplicate rates, volume deviation, and business reconciliation.

## 8. How to Run

**Python:** `python day_116_advanced_analytics_architecture.py`

**JavaScript:** `node day_116_advanced_analytics_architecture.js`

**C++17:**
```bash
g++ -std=c++17 -O2 -Wall -Wextra -pedantic day_116_advanced_analytics_architecture.cpp -o day_116
./day_116
```

**Java 17:**
```bash
javac day_116_advanced_analytics_architecture.java
java Day116AdvancedAnalyticsArchitecture
```

**PostgreSQL:**
```bash
psql -d your_database -v ON_ERROR_STOP=1 -f day_116_advanced_analytics_architecture.sql
```

## 9. Interpretation

A lineage path makes upstream ownership and downstream impact visible. Row-retention and quality percentages are operational indicators, not complete quality scores. A semantic KPI should have a named owner, documented formula, grain, freshness expectation, and access policy.

## 10. Limitations and Further Work

The graph and asset metrics are synthetic. A production architecture needs real metadata connectors, schema registry, catalog integration, authentication, authorization, encryption, audit logs, orchestration, cost controls, and recovery procedures. A graph can be acyclic at the model level while runtime data dependencies still fail.

Add column-level lineage, policy tags, data contracts, role-based access, freshness SLAs, lineage impact analysis, semantic metric definitions, and automated pipeline health alerts.

## 11. Files

- `day_116_advanced_analytics_architecture.py`: Python lineage graph validation and asset health.
- `day_116_advanced_analytics_architecture.js`: JavaScript graph validation.
- `day_116_advanced_analytics_architecture.cpp`: C++17 graph validation.
- `day_116_advanced_analytics_architecture.java`: Java 17 graph validation.
- `day_116_advanced_analytics_architecture.sql`: PostgreSQL metadata catalogue, recursive lineage, and health view.
- `README.md`: Reference architecture and implementation guide.
