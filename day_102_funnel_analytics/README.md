# Funnel Analytics

## 1. Domain and analytical model

Funnel analytics measures how users progress through an ordered sequence of business events. It identifies where users stop progressing, calculates conversion rates, and measures the time required to reach a business outcome.

The implementations use an e-commerce acquisition scenario:

| Position | Funnel stage | Business meaning |
|---:|---|---|
| 0 | Visit | User visits the website |
| 1 | Signup | User creates an account |
| 2 | Activation | User performs a meaningful initial action |
| 3 | Add to cart | User adds a product to the cart |
| 4 | Checkout | User enters the checkout process |
| 5 | Purchase | User completes a transaction |

The funnel is an ordered analytical model. It is not simply a count of unrelated events.

A user who visits and subsequently purchases without completing signup, activation, add-to-cart, and checkout does not qualify as a completed sequential conversion.

## 2. Core terminology

### Funnel

An ordered collection of business stages representing a user journey.

### Funnel stage

A measurable step within the journey. Each stage has a unique position and an associated event type.

### Unique users

The number of distinct users entering the funnel. Repeated visits or duplicate event deliveries do not increase this count.

### Stage conversion rate

The percentage of users reaching a stage relative to users reaching the immediately preceding stage.

\[
CR_i = \frac{U_i}{U_{i-1}}\times100
\]

For the first stage, the denominator is the total number of users included in the analysis.

### Drop-off rate

The percentage of users who reach one stage but do not reach the next qualifying stage.

\[
DR_i = \frac{U_{i-1}-U_i}{U_{i-1}}\times100
\]

### Overall conversion rate

The percentage of initial users who complete the final funnel stage.

\[
CR_{overall} =
\frac{U_{final}}{U_{initial}}\times100
\]

### Bottleneck

The stage associated with the greatest measured drop-off rate.

A bottleneck is an analytical signal, not proof of the cause of user abandonment. Product defects, pricing, usability, technical failures, acquisition quality, and measurement errors can produce similar patterns.

### Conversion window

The maximum permitted duration between the first qualifying event and the final qualifying event.

### Cohort

A group of users sharing a common characteristic, such as acquisition month.

### Attribution

The process of associating a user's conversion with an acquisition source or campaign.

## 3. Analytical workflow

The implementations follow this processing sequence:

    Raw Events
         |
         v
    Event Validation
         |
         v
    Duplicate Detection
         |
         v
    User-Level Grouping
         |
         v
    Timestamp Ordering
         |
         v
    Sequential Stage Evaluation
         |
         v
    Conversion Calculations
         |
         +------------------+
         |                  |
         v                  v
    Drop-off Analysis   Conversion Time
         |                  |
         v                  |
    Bottleneck Detection   |
         |                  |
         +---------+--------+
                   |
                   v
           Analytical Reports

The distinction between raw events and qualifying progression is important.

Raw events represent recorded user activity. Qualifying progression represents the stages that a user completed in the required order.

A user can generate multiple events at a stage, but only the earliest valid event after the previous qualifying stage is used for progression.

## 4. Sequential progression rules

The implementations apply the following rules:

1. Funnel stages must have a defined order.
2. A user must complete the first stage before qualifying for subsequent stages.
3. Each qualifying event must occur after the previous qualifying event.
4. Duplicate event identifiers must not create additional users or progression.
5. Events outside the configured conversion window do not qualify.
6. A user who fails to reach a stage remains in the last successfully completed stage.
7. An empty dataset produces zero conversion rather than a division error.

For example:

| User | Recorded progression | Result |
|---|---|---|
| U001 | Visit → Signup → Activation → Cart → Checkout → Purchase | Converted |
| U002 | Visit → Signup → Activation → Cart → Checkout → Purchase | Converted |
| U003 | Visit → Signup → Activation → Checkout | Stops at activation |
| U004 | Visit → Signup → Activation | Stops at activation |
| U005 | Visit → Signup | Stops at signup |
| U008 | Visit | Stops at visit |

U003's checkout event does not qualify because the required add-to-cart stage was not completed.

This prevents out-of-order activity from producing misleading sequential conversion measurements.

## 5. Conversion and drop-off calculations

The demonstration contains ten unique users.

The expected stage counts are:

| Stage | Qualifying users | Previous-stage users |
|---|---:|---:|
| Visit | 10 | 10 |
| Signup | 9 | 10 |
| Activation | 8 | 9 |
| Add to cart | 6 | 8 |
| Checkout | 5 | 6 |
| Purchase | 4 | 5 |

The resulting conversion rates are:

| Stage | Conversion rate | Drop-off rate |
|---|---:|---:|
| Visit | 100.00% | 0.00% |
| Signup | 90.00% | 10.00% |
| Activation | 88.89% | 11.11% |
| Add to cart | 75.00% | 25.00% |
| Checkout | 83.33% | 16.67% |
| Purchase | 80.00% | 20.00% |

The overall conversion rate is:

\[
\frac{4}{10}\times100=40\%
\]

The add-to-cart stage has the highest stage-level drop-off rate at 25%.

This makes it the primary measured bottleneck in the demonstration.

The distinction between stage conversion and overall conversion matters. A stage can have a relatively high conversion rate while the cumulative number of users reaching it is low because of earlier losses.

## 6. Python implementation

The Python implementation models the funnel as a configurable analytics engine.

### Main components

| Component | Responsibility |
|---|---|
| `EventType` | Defines the business stages |
| `FunnelStage` | Defines stage names and positions |
| `AnalyticsEvent` | Represents an immutable event |
| `StageMetric` | Stores stage-level measurements |
| `FunnelReport` | Represents the final report |
| `FunnelAnalytics` | Handles ingestion and analytical processing |

### Data structures

- Dictionaries provide event storage and user grouping.
- Lists preserve ordered stage progression.
- Sets and uniqueness checks validate stage definitions.
- Dataclasses provide structured event and report objects.
- Enums prevent inconsistent event-stage values.

### Important mechanisms

The `add_event` method implements idempotent ingestion using event identifiers.

An identical repeated event is ignored. Reusing an event identifier with different content produces a validation error.

The `_user_events` method groups events by user and orders them by timestamp.

The `_qualified_users` method evaluates sequential progression. It maintains a cursor through each user's ordered event list, avoiding repeated full scans for every stage.

The `analyze` method calculates:

- Unique users.
- Qualifying users per stage.
- Stage conversion rates.
- Stage drop-off rates.
- Dropped-user counts.
- Overall conversion.
- Average conversion time.
- Median conversion time.
- Bottleneck stage.

The `analyze_by_dimension` method separates performance by acquisition source or campaign using first-touch attribution.

### File handling

The report is serialized to JSON.

A temporary file is written before replacing the destination file. This reduces the risk of leaving a partially written report after an interrupted write.

### Complexity

For \(E\) events and \(U\) users:

- Event insertion: expected \(O(1)\) dictionary lookup.
- Grouping: \(O(E)\).
- Ordering: approximately \(O(E\log E)\) across user event groups.
- Sequential progression: \(O(E)\) after sorting.
- Report generation: \(O(E+U)\), excluding sorting.

The implementation is suitable for analytical demonstrations and moderate in-memory datasets. Large event histories require database-backed aggregation or partitioned processing.

## 7. JavaScript implementation

The JavaScript implementation uses an event-driven architecture with asynchronous reporting.

### Main components

| Component | Responsibility |
|---|---|
| `FunnelEngine` | Controls ingestion and analysis |
| `EventEmitter` | Publishes ingestion events |
| `Map` | Stores unique event identifiers |
| `Set` | Tracks distinct users |
| `Promise` | Supports asynchronous processing |
| `fs/promises` | Handles asynchronous report storage |

### Event-driven processing

The engine emits `event:ingested` after accepting an event.

Consumers can subscribe to this event to trigger additional processing, such as purchase notifications, operational metrics, or downstream analytics.

Duplicate events do not emit another ingestion notification.

### Asynchronous batch ingestion

The `ingestBatch` method processes events in bounded chunks.

This prevents a large input batch from being processed as one unbounded operation. The concurrency parameter controls chunk size, although the in-memory ingestion itself remains sequential.

### Policy evaluation

The engine supports first-touch attribution through the earliest user event.

The acquisition source or campaign can be analyzed independently. The segmentation method constructs isolated analytical subsets so that one segment cannot change another segment's user counts.

### Report persistence

The reporting method:

1. Calculates the analytical report.
2. Creates the destination directory.
3. Writes a uniquely named temporary file.
4. Renames the temporary file to the final destination.
5. Removes the temporary file after failure.

The implementation uses Node.js standard-library modules and does not require npm dependencies.

## 8. C++17 implementation

The C++ implementation emphasizes explicit domain modeling, deterministic processing, and efficient data structures.

### Main components

| Component | Responsibility |
|---|---|
| `Stage` | Strongly typed stage enumeration |
| `Event` | Event domain structure |
| `StageMetric` | Stage measurement structure |
| `FunnelReport` | Report structure |
| `FunnelAnalytics` | Analytics engine |
| `ValidationError` | Input and domain validation |

### Engineering decisions

`unordered_map` stores events using event identifiers and provides expected constant-time lookup.

`vector` stores ordered stages and event histories.

`map` provides deterministic ordering for source-level reports.

`set` checks uniqueness of configured stages and user partitions.

`optional` represents measurements that cannot be calculated, such as conversion time when no user completes the funnel.

The analytics engine separates ingestion, grouping, sequential qualification, calculation, and reporting.

### State management

The engine retains accepted events in memory.

The event identifier is the idempotency key. Identical duplicates return without changing state, while conflicting identifiers are rejected.

The conversion window is represented in minutes for straightforward timestamp comparison.

### Performance characteristics

For \(E\) events and \(U\) users:

- Hash-based event lookup: expected \(O(1)\).
- User grouping: expected \(O(E)\).
- Event ordering: \(O(E\log E)\) in the general case.
- Sequential progression: \(O(E)\) after ordering.
- Stage aggregation: \(O(U \times S)\), where \(S\) is the number of configured stages.

The implementation avoids external libraries and is suitable for deterministic offline analytics.

## 9. Java 17 implementation

The Java implementation represents an enterprise-oriented analytics service.

### Domain types

Java records represent immutable events, reports, stage metrics, and segment metrics.

Enums define stage names, attribution models, and ingestion results.

The `FunnelConfiguration` class validates stage ordering and conversion-window requirements before analytics processing begins.

### Service architecture

The `FunnelService` is responsible for:

- Event ingestion.
- Duplicate detection.
- Batch validation.
- User grouping.
- Sequential progression.
- Stage metric calculation.
- Conversion-time analysis.
- Source-level attribution.

The service uses synchronized ingestion and reporting methods to prevent concurrent access from observing partially updated in-memory state.

### Attribution policies

The implementation uses an `AttributionPolicy` interface.

Two concrete implementations are provided:

| Policy | Attribution rule |
|---|---|
| `FirstTouchPolicy` | Uses the source of the earliest recorded event |
| `LastTouchPolicy` | Uses the source of the latest recorded event |

These are different business interpretations of acquisition credit.

The policy interface allows attribution behavior to be changed without modifying the core progression algorithm.

### Batch integrity

Batch ingestion validates all events before modifying shared state.

This avoids partially accepting a batch when a later event fails validation.

### Immutable reporting

The report record copies its metric list using `List.copyOf`.

This prevents callers from changing the report's stage measurements after calculation.

The implementation uses Java streams for sorting segment reports and calculating averages, while explicit loops handle sequential progression.

## 10. PostgreSQL implementation

The PostgreSQL implementation provides persistent relational storage and database-side analytics.

### Database schema

All objects are contained within the `funnel_analytics` schema.

| Table | Purpose |
|---|---|
| `funnels` | Funnel definitions and configuration |
| `funnel_stages` | Ordered stages |
| `users` | User and acquisition information |
| `events` | Raw event records |
| `ingestion_audit` | Event processing history |

### Data integrity

Primary keys uniquely identify records.

Foreign keys enforce relationships between funnels, stages, users, and events.

Unique constraints protect:

- Funnel names.
- Stage positions within a funnel.
- Stage names within a funnel.
- External user identifiers.
- Event idempotency keys.

Check constraints enforce valid conversion windows, nonempty attribution values, and valid JSON payloads.

The `validate_event_stage` trigger ensures that an event references a stage belonging to its specified funnel.

It also prevents new event ingestion into draft or archived funnels.

### Idempotent ingestion

The `ingest_event` function uses an idempotency key and PostgreSQL's `ON CONFLICT` mechanism.

Its behavior is:

| Condition | Result |
|---|---|
| New valid event | Accepted |
| Identical repeated event | Duplicate |
| Same key with different content | Rejected with an exception |
| Invalid stage or inactive funnel | Rejected |
| Invalid payload | Rejected |

This prevents repeated delivery from inflating event counts.

### Recursive progression

The `get_funnel_progress` function uses a recursive CTE.

The initial query identifies each user's first qualifying stage.

The recursive query searches for the earliest valid event belonging to the next stage.

The `LATERAL` subquery limits each progression step to one qualifying event.

This produces a sequential user-level progression dataset.

### Reporting views

| View | Purpose |
|---|---|
| `v_funnel_stage_metrics` | Stage-level conversion and drop-off |
| `v_funnel_summary` | Overall conversion |
| `v_funnel_conversion_time` | Completed conversion duration |
| `v_monthly_cohort_conversion` | Monthly cohort performance |

The `identify_bottleneck` function identifies the stage with the highest drop-off rate.

The `refresh_funnel_report` procedure demonstrates operational report execution.

### Indexing

The implementation includes:

- A composite funnel, user, timestamp index.
- A stage and timestamp index.
- An event-receipt timestamp index.
- A GIN index for JSONB payload analysis.

These indexes support common retrieval and filtering patterns.

Index selection must be reviewed against actual query plans and workload size. Additional indexes increase storage consumption and write overhead.

### Transactions

The demonstration creates its schema and sample records within a transaction.

The validation example uses a savepoint to isolate an expected failure.

The ingestion function relies on transaction rollback when it raises an exception. Applications should handle database errors at transaction boundaries and should not treat a rejected event as successfully committed.

## 11. Attribution and segmentation

Funnel performance can differ considerably across acquisition sources and campaigns.

For example, organic visitors and advertising visitors may have different purchase conversion rates.

The demonstration includes two attribution interpretations:

- First-touch: assigns credit to the earliest recorded acquisition source.
- Last-touch: assigns credit to the latest recorded acquisition source.

The SQL demonstration also stores acquisition source and campaign at user registration.

Acquisition attribution and event-source attribution are not interchangeable. The former describes user acquisition metadata; the latter describes the source attached to an individual event.

A production analytics system should define its attribution policy explicitly and maintain consistent identity resolution.

## 12. Cohort analysis

A cohort groups users based on a shared characteristic.

The SQL implementation uses the user's registration month as the cohort identifier.

Cohort reporting supports comparisons between groups acquired during different periods.

For example:

| Cohort | Users | Converted users | Conversion |
|---|---:|---:|---:|
| December 2026 | 10 | 4 | 40% |

A cohort report should distinguish acquisition date from conversion date.

It should also account for incomplete observation periods. A recently acquired cohort may appear to convert less frequently simply because its users have had less time to complete the journey.

## 13. Bottleneck interpretation

A high drop-off rate identifies where further investigation may be valuable.

It does not independently establish causality.

A useful investigation separates possible causes into categories:

| Category | Example |
|---|---|
| User experience | Confusing checkout interface |
| Product | Unclear product information |
| Commercial | Unexpected delivery charges |
| Technical | Payment failure |
| Acquisition | Low-intent advertising traffic |
| Measurement | Missing or duplicated events |

A bottleneck investigation should compare stage-level measurements with technical logs, user segments, device categories, and relevant business changes.

A high drop-off percentage with a small user population should not automatically receive higher priority than a smaller percentage affecting a substantially larger population.

## 14. Validation and failure handling

The implementations address several common data-quality problems.

| Failure condition | Handling |
|---|---|
| Missing user identifier | Reject event |
| Missing event identifier | Reject event |
| Unknown stage | Reject event |
| Duplicate event identifier | Ignore identical delivery |
| Conflicting duplicate identifier | Raise validation error |
| Missing timestamp | Reject event |
| Invalid timestamp | Reject event |
| Out-of-order progression | Exclude invalid progression |
| Conversion-window violation | Stop qualification |
| Empty dataset | Return zero conversion |
| No completed conversions | Return unavailable conversion-time statistics |
| File-writing failure | Remove temporary report file |
| Invalid database relationship | Enforce foreign key or trigger |
| Conflicting database ingestion | Roll back transaction |

These checks protect the reliability of calculated conversion rates.

## 15. Security and production considerations

### Event identity

External user identifiers should be pseudonymous wherever possible.

Direct personal identifiers should not be placed in analytics event payloads without a documented requirement and appropriate access controls.

### Event ingestion

Production ingestion endpoints should authenticate event producers, validate request sizes, apply rate limits, and reject malformed payloads.

Idempotency keys should be generated consistently by the event-producing system.

### Database access

Application roles should receive only the permissions required for their tasks.

Raw event records, user identifiers, and attribution data should have controlled access.

### Data retention

Event retention should follow documented business and legal requirements.

Retention policies should account for user deletion requests and downstream reporting dependencies.

### Data quality

Production pipelines should monitor:

- Missing stages.
- Invalid timestamps.
- Duplicate event rates.
- Late-arriving events.
- Unusually large event volumes.
- Unexpected conversion changes.
- Source attribution changes.
- Event schema changes.

### Scalability

The in-memory implementations are reference analytical engines.

Large-scale deployment may require:

- Time-based event partitioning.
- Incremental aggregation.
- Materialized reporting tables.
- Batch processing.
- Late-event correction.
- Data warehouse storage.
- Distributed event ingestion.

The SQL recursive progression query is appropriate for demonstrating relational progression logic. For very large datasets, repeatedly evaluating recursive progression across all historical events may be expensive. Incremental user-stage state and pre-aggregated reporting tables can reduce repeated computation.

## 16. Implementation comparison

| Capability | Python | JavaScript | C++17 | Java 17 | PostgreSQL |
|---|---|---|---|---|---|
| Event ingestion | Yes | Yes | Yes | Yes | Yes |
| Deduplication | Yes | Yes | Yes | Yes | Yes |
| Sequential progression | Yes | Yes | Yes | Yes | Yes |
| Stage conversion | Yes | Yes | Yes | Yes | Yes |
| Drop-off analysis | Yes | Yes | Yes | Yes | Yes |
| Bottleneck detection | Yes | Yes | Yes | Yes | Yes |
| Conversion time | Yes | Yes | Yes | Yes | Yes |
| Segmentation | Source and campaign | Source and campaign | Source | Source | Acquisition source and campaign |
| Attribution policies | First touch | First touch | First touch | First and last touch | Stored acquisition attribution |
| Persistent storage | JSON | JSON | In-memory | In-memory | Relational tables |
| Asynchronous processing | No | Yes | No | No | Transactional SQL |

## 17. Execution and expected behavior

| File | Runtime | Execution |
|---|---|---|
| Python | Python 3.10+ | `python funnel_analytics.py` |
| JavaScript | Node.js 18+ | `node funnel_analytics.js` |
| C++17 | C++17 compiler | `g++ -std=c++17 -O2 funnel_analytics.cpp -o funnel_analytics` |
| Java | Java 17 | `javac FunnelAnalytics.java` followed by `java FunnelAnalytics` |
| PostgreSQL | PostgreSQL 15+ | Execute the SQL file using `psql` |

The five implementations use the same ten-user demonstration scenario and sequential conversion rules.

Expected analytical results:

- Initial unique users: 10.
- Signup users: 9.
- Activation users: 8.
- Add-to-cart users: 6.
- Checkout users: 5.
- Purchase users: 4.
- Overall conversion: 40%.
- Highest stage-level drop-off: Add to cart, 25%.

The Python, JavaScript, C++17, and Java 17 implementations include executable assertions for the principal calculations.

The PostgreSQL implementation demonstrates relational integrity, transactional ingestion, sequential progression, and database-side reporting.
