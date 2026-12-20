# Data Pipelines for Analysts

## 1. Project Overview

Day 115 builds a small incremental data pipeline in Python, JavaScript, C++17, Java 17, and PostgreSQL. The exercise focuses on reliable ingestion and repeatable processing rather than on a particular orchestration product.

## 2. Learning Objective

Build a dependable analyst-facing ingestion pipeline with batch processing, validation, deduplication, incremental watermarks, idempotent retries, and clear failure accounting.

## 3. Pipeline Problem

Analytical systems regularly ingest source records from applications, APIs, exported files, and event streams. A pipeline must handle partial failures, repeated delivery, invalid records, and restarts without losing or duplicating business data.

The examples ingest records in small batches, validate non-negative amounts, deduplicate by event ID, update the watermark only after a batch is accepted, and replay a completed batch to demonstrate idempotency. PostgreSQL uses a primary key and ON CONFLICT DO NOTHING for safe duplicate delivery.

## 4. Core Concepts

### 4.1 Concept 1

A pipeline moves data from a source to a destination through ingestion, validation, transformation, and publication. Each stage should have an explicit input and output contract.

### 4.2 Concept 2

Batch ingestion processes a bounded collection of records at a time. Batches make resource usage, retries, and operational progress easier to reason about.

### 4.3 Concept 3

A watermark records the greatest source position successfully processed. A restart can continue from that position, but only if late-arriving data and source ordering are handled correctly.

### 4.4 Concept 4

Idempotency means repeating the same operation does not create duplicate business effects. Stable event keys and database uniqueness constraints are common safeguards.

### 4.5 Concept 5

Retries should be limited to transient failures and should use bounded attempts and backoff. Invalid records should be quarantined with reasons rather than repeatedly retried.

### 4.6 Concept 6

Observability requires run identifiers, row counts, checkpoint values, elapsed time, rejected records, retry counts, and alerts for freshness or volume anomalies.

## 5. Dataset

The sample contains 12 events.

| Field | Meaning |
|---|---|
| `event_id` | Stable unique event key. |
| `event_time_index` | Increasing source-time index. |
| `customer_id` | Customer associated with the event. |
| `amount` | Non-negative event amount. |
| `batch_number` | Source batch label. |

## 6. Pipeline Steps

1. Read a bounded batch from the source.
2. Validate required fields and numeric ranges.
3. Deduplicate using the stable event identifier.
4. Write accepted rows to the target.
5. Record rejected rows and reasons.
6. Advance the watermark only after the target write succeeds.
7. Emit batch statistics and freshness information.
8. Replay a completed batch to confirm idempotency.

The application examples use an in-memory map keyed by `event_id`. The SQL example uses a primary key and conflict handling to make repeated event delivery safe.

## 7. Checkpoints and Failure Handling

The checkpoint represents progress, not merely the last record fetched. It must only move after successful publication. If a batch has multiple writes, wrap the data write and checkpoint update in one database transaction.

An integer ID is sufficient for this ordered teaching dataset. A production cursor may need a compound value, such as `(event_timestamp, event_id)`, to distinguish records with identical timestamps. Plan for late events, backfills, API pagination, schema changes, and source deletions.

## 8. How to Run

**Python:** `python day_115_data_pipelines_for_analysts.py`

**JavaScript:** `node day_115_data_pipelines_for_analysts.js`

**C++17:**
```bash
g++ -std=c++17 -O2 -Wall -Wextra -pedantic day_115_data_pipelines_for_analysts.cpp -o day_115
./day_115
```

**Java 17:**
```bash
javac day_115_data_pipelines_for_analysts.java
java Day115DataPipelinesForAnalysts
```

**PostgreSQL:**
```bash
psql -d your_database -v ON_ERROR_STOP=1 -f day_115_data_pipelines_for_analysts.sql
```

## 9. Interpretation

A successful run is not just a completed loop. Confirm that every source record is either loaded or rejected with a reason, that the checkpoint reflects committed data, and that replaying a batch does not change totals.

## 10. Operational Checks and Limitations

The sample simulates a source in memory and uses an integer event ID as a watermark. Real sources may deliver late events, change schema, paginate inconsistently, throttle requests, or fail midway through a transaction. A timestamp-only watermark can miss records that share a timestamp.

Record run ID, source and target counts, accepted and rejected rows, duplicate counts, watermark before and after, runtime, and error details. Alert on freshness delays and unexpected volume changes.

## 11. Further Experiments

Add a composite cursor such as timestamp plus event ID, retry with exponential backoff, quarantine invalid records, persist pipeline-run metadata, reconcile source and target counts, and schedule the job with an orchestrator.

## 12. Files

- `day_115_data_pipelines_for_analysts.py`: Python batch ingestion and replay.
- `day_115_data_pipelines_for_analysts.js`: Node.js pipeline.
- `day_115_data_pipelines_for_analysts.cpp`: C++17 pipeline.
- `day_115_data_pipelines_for_analysts.java`: Java 17 pipeline.
- `day_115_data_pipelines_for_analysts.sql`: PostgreSQL event table, checkpoint, and idempotent insert.
- `README.md`: Concepts, workflow, checkpoint design, operations, and limitations.
