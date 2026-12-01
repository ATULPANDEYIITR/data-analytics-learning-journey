# Tableau Data Preparation: Connections, Joins, Relationships, Unions, Extracts, and Calculated Fields

## 1. Domain Overview

Tableau data preparation transforms data from one or more sources into a structure suitable for analysis and visualization.

A Tableau data model involves several distinct mechanisms:

| Mechanism | Purpose | Main operation |
|---|---|---|
| Data connection | Access an external source | Establish a source connection |
| Physical join | Combine columns horizontally | Match records using join keys |
| Logical relationship | Define associations between logical tables | Preserve independent table structures |
| Union | Append records vertically | Combine compatible schemas |
| Extract | Store a local snapshot of source data | Materialize and refresh data |
| Calculated field | Derive analytical values | Evaluate expressions |

These mechanisms address different preparation requirements. A join changes the physical row structure, a relationship describes how logical tables interact, a union increases the number of rows, and an extract changes how data is stored and accessed.

## 2. Data Connections

A data connection establishes access to an external data source.

Typical sources include:

- PostgreSQL and other relational databases
- Microsoft Excel workbooks
- CSV files
- JSON files
- Cloud-hosted databases
- Other supported analytical sources

### Live connections

A live connection queries the underlying source when Tableau requests data.

Characteristics:

- Data is accessed from the original source.
- Results can reflect current source information.
- Query performance depends on the source system and network.
- Database availability affects analytical availability.
- Query execution and database permissions remain important.

### Extract connections

An extract stores a snapshot of source data for subsequent analytical operations.

Characteristics:

- Data is stored separately from the original source.
- Queries can use the stored extract rather than repeatedly accessing the source.
- Extract creation and refresh consume resources.
- Data freshness depends on the refresh process.
- Extracts can support work when continuous access to the original source is unnecessary.

A live connection and an extract are not different join types. They describe alternative data-access and storage approaches.

### Implementation

The Python implementation uses `DataConnector` to register and retrieve validated sources.

The JavaScript implementation uses `ConnectionManager`, which extends Node.js `EventEmitter`. Connection and disconnection events provide an event-driven view of connection lifecycle management.

The C++ implementation uses `ConnectionRegistry` and stores connection metadata in an `unordered_map`.

The Java implementation separates connection management into `ConnectionService` and represents connection metadata using immutable records.

The PostgreSQL implementation uses:

- `data_sources`
- `source_columns`
- `connection_mode`
- `connection_status`

These tables represent connection configuration and metadata rather than implementing external database drivers.

## 3. Physical Joins

A physical join combines two tables into a single row structure by matching records using specified keys.

Consider the following customer table:

| customer_id | customer_name | region |
|---:|---|---|
| 1 | Aarav | North |
| 2 | Diya | South |
| 3 | Kabir | West |
| 4 | Meera | East |

And a sales table:

| order_id | customer_id | sales |
|---:|---:|---:|
| 101 | 1 | 12000 |
| 102 | 2 | 8500 |
| 103 | 5 | 7000 |

### Join types

| Join | Result |
|---|---|
| INNER | Only matching records |
| LEFT | Every left-side record and matching right-side records |
| RIGHT | Every right-side record and matching left-side records |
| FULL | All records from both sides |

A LEFT JOIN retains order 103 even though customer 5 does not exist in the customer table. The customer-related columns become NULL.

### Duplicate-key behavior

If one customer has multiple matching records in the right-side table, a physical join can multiply the number of output rows.

For example:

- One sales record matches three customer-detail records.
- The resulting join contains three rows for that sales record.

This can inflate aggregate measures such as sales and quantities.

Before joining, examine:

- Key uniqueness
- Missing keys
- Duplicate records
- Data types
- Null values
- Expected relationship cardinality

### Implementation

The Python `join_data()` function supports four join types using a dictionary-based index.

The JavaScript `physicalJoin()` function uses a `Map` to index right-side records and a `Set` to track matched records.

The C++ implementation uses an `unordered_map` for customer lookup.

The Java `JoinService` uses `Collectors.toMap()` to create a customer index.

The PostgreSQL view `v_sales_with_customers` implements a LEFT JOIN.

For the provided scenario, the join preserves unmatched sales records and identifies missing customer information.

## 4. Logical Relationships

A relationship defines how separate logical tables are associated without immediately combining them into one physical table.

The relationship model retains independent logical tables and allows Tableau to determine how to combine data when a visualization requires fields from multiple tables.

### Relationship cardinality

| Cardinality | Meaning |
|---|---|
| One-to-one | One record corresponds to one record |
| One-to-many | One record corresponds to multiple records |
| Many-to-one | Multiple records correspond to one record |
| Many-to-many | Multiple records can correspond to multiple records |

### Referential integrity

Referential integrity describes whether records on one side have corresponding records on the other side.

For example, sales may contain customer ID 5 even though the customer table contains only IDs 1 through 4.

This represents an unmatched sales key.

### Relationships versus joins

| Property | Relationship | Physical join |
|---|---|---|
| Data model | Separate logical tables | Combined physical table |
| Matching | Context-dependent query behavior | Explicit join condition |
| Row multiplication | Depends on query and relationship behavior | Can occur directly in joined output |
| Table structure | Preserved logically | Combined physically |
| Main purpose | Model associations | Combine records |

Relationships should not be treated as merely another spelling of a join.

The appropriate choice depends on the analytical requirements, table grain, key uniqueness, and expected aggregation behavior.

### Implementation

The Python `Relationship` class stores relationship metadata. `analyze_relationship()` compares distinct key sets.

The JavaScript `analyzeRelationship()` method uses sets to identify matching and unmatched keys.

The C++ `relationshipAnalysis()` method performs the same analysis using ordered sets.

The Java `RelationshipService` separates relationship evaluation from physical joining.

PostgreSQL stores relationship definitions in `data_relationships`.

The relationship-analysis function evaluates the distinct customer keys in sales and customer records.

## 5. Unions

A union combines tables vertically by appending records.

Unlike a join, which combines columns, a union combines rows.

Example:

**Sales 2025**

| order_id | customer_id | sales |
|---:|---:|---:|
| 101 | 1 | 12000 |
| 102 | 2 | 8500 |

**Sales 2026**

| order_id | customer_id | sales |
|---:|---:|---:|
| 201 | 3 | 18000 |
| 202 | 2 | 9000 |

**Combined result**

| order_id | customer_id | sales |
|---:|---:|---:|
| 101 | 1 | 12000 |
| 102 | 2 | 8500 |
| 201 | 3 | 18000 |
| 202 | 2 | 9000 |

### Union requirements

The source tables should have compatible structures.

Important considerations include:

- Matching column names
- Compatible data types
- Missing columns
- Duplicate records
- Column alignment
- Consistent business definitions

A union does not automatically guarantee unique business records.

`UNION ALL` retains duplicate rows, while SQL `UNION` removes duplicate complete rows.

### Implementation

Python uses `union_data()` to append records after schema validation.

JavaScript uses `unionTables()` and `flatMap()`.

C++ uses vector insertion and validates duplicate order identifiers.

Java uses `UnionService` and returns an immutable list.

PostgreSQL defines `v_all_sales` using `UNION ALL` and adds a year identifier to distinguish the source periods.

The year identifier is important because the original source tables contain different reporting periods.

## 6. Extracts and Refresh Management

An extract is a stored representation of prepared data.

It separates analytical access from continuous querying of the original source.

### Extract lifecycle

The typical lifecycle is:

Source connection
    |
    v
Data retrieval
    |
    v
Data validation
    |
    v
Extract creation
    |
    v
Stored analytical data
    |
    v
Scheduled or manual refresh
    |
    v
Updated extract

### Full and incremental refresh

A full refresh rebuilds the extract from the source data.

An incremental refresh adds or updates eligible records according to the configured incremental refresh strategy and supported source behavior.

Incremental refresh is useful when the source contains large datasets and the selected incremental key supports reliable processing.

It requires careful treatment of:

- Late-arriving records
- Updated historical records
- Deleted source records
- Incorrect incremental keys
- Duplicate records
- Refresh failures

An incremental refresh should not be assumed to capture every historical modification automatically.

### Extract versus source data

An extract is a stored analytical representation, not necessarily a complete replica of the original database.

Its contents depend on:

- Selected tables
- Filters
- Extract configuration
- Refresh strategy
- Permissions
- Source availability

### Implementation

Python provides an `Extract` dataclass with save, load, and refresh operations. JSON is used as the demonstration storage format.

JavaScript provides `ExtractManager`, which uses asynchronous file operations and atomic file replacement.

C++ represents extract metadata and lifecycle status. Its extract implementation is intentionally an in-memory demonstration rather than a persistent Tableau extract file.

Java provides `ExtractService` and immutable `ExtractMetadata` records.

PostgreSQL uses:

- `extracts`
- `extract_refresh_history`
- `record_extract_refresh()`
- `trg_extract_refresh_history`

The database trigger records row-count or status changes.

The SQL example demonstrates transactional updates of extract metadata. It does not generate a native Tableau `.hyper` file.

## 7. Calculated Fields

Calculated fields create new analytical values from existing fields and expressions.

They can support classification, mathematical calculations, conditional logic, date processing, and aggregation.

### Row-level calculations

A row-level calculation evaluates individual records.

Example:

`Sales Per Unit = Sales / Quantity`

For sales of 12,000 and quantity of 3:

`Sales Per Unit = 4,000`

Division by zero must be handled explicitly.

A safe expression is:

`Sales / NULLIF(Quantity, 0)`

This produces NULL when quantity is zero.

### Conditional calculations

A sales classification can use:

`IF Sales >= 10000 THEN "High" ELSE "Standard" END`

This assigns a category to each record.

### Aggregate calculations

An aggregate calculation evaluates a group of records.

For example:

`SUM(Sales)`

The result depends on the dimensions used to define the analytical group.

### Table calculations

Table calculations operate on the results of a visualization's query and depend on its layout, addressing, and partitioning.

Examples include:

- Running totals
- Percent of total
- Moving averages
- Rank calculations

These differ from ordinary row-level calculations because they depend on the arrangement of the returned analytical results.

### Implementation

The Python `CalculationEngine` registers named callable expressions and evaluates them against records.

The JavaScript `CalculatedFieldEngine` uses a `Map` of calculation functions and produces enriched objects.

The C++ implementation computes sales per unit and sales categories while constructing prepared records.

The Java implementation uses a generic `CalculatedField<T>` interface and `FieldDefinition<T>` class.

PostgreSQL defines calculation metadata in `calculated_fields` and implements calculated expressions through `v_calculated_sales`.

The database stores calculation definitions as metadata. It does not dynamically execute arbitrary stored expression text.

## 8. Data Quality and Validation

Data preparation requires validation before analytical use.

The implementations examine several common quality conditions.

| Quality dimension | Validation |
|---|---|
| Completeness | Missing or null values |
| Uniqueness | Duplicate identifiers |
| Referential integrity | Unmatched relationship keys |
| Validity | Incorrect data types or invalid values |
| Consistency | Incompatible source schemas |
| Accuracy | Business-rule violations |
| Freshness | Extract refresh status |

The sample workflow deliberately includes one unmatched customer identifier.

This is a useful failure case because the sales record remains valid as a transaction while its customer relationship cannot be resolved.

The correct response depends on the analytical requirement. Removing the record automatically would conceal the data-quality issue.

### Data-quality workflow

Source validation
    |
    v
Schema verification
    |
    v
Key verification
    |
    v
Join and relationship evaluation
    |
    v
Calculated-field validation
    |
    v
Aggregation checks
    |
    v
Extract generation

## 9. Implementation Architecture

The five implementations use different programming approaches to model the same analytical preparation domain.

| File | Main engineering approach | Important structures |
|---|---|---|
| Python | Data preparation simulation | Dataclasses, dictionaries, functions, exceptions |
| JavaScript | Event-driven preparation engine | EventEmitter, Maps, Sets, Promises |
| C++17 | Efficient in-memory processing | Structs, unordered maps, vectors, optional |
| Java 17 | Enterprise service architecture | Records, interfaces, generics, service classes |
| PostgreSQL | Relational preparation and reporting | Tables, views, triggers, functions, indexes |

### Python architecture

The Python implementation uses standard-library functionality.

Important components:

- `DataSource` validates source records.
- `DataConnector` manages source registrations.
- `join_data()` implements physical joins.
- `Relationship` models logical associations.
- `union_data()` performs vertical combination.
- `CalculationEngine` evaluates derived fields.
- `Extract` manages stored JSON snapshots.

### JavaScript architecture

The JavaScript implementation uses asynchronous operations for extract management.

Its event-driven connection manager provides notifications when sources are registered or disconnected.

Private class fields restrict direct access to internal connection and calculation registries.

The extract manager uses temporary files before replacing stored extract files. This reduces the risk of exposing partially written output.

### C++17 architecture

The C++ implementation emphasizes typed domain structures and efficient in-memory lookup.

`unordered_map` provides average constant-time customer lookup.

`vector` supports sequential data storage and union operations.

`optional` represents missing customer records and undefined calculated values without inventing replacement values.

### Java 17 architecture

The Java implementation uses domain records for immutable business entities.

Service responsibilities are separated:

- `ConnectionService`
- `RelationshipService`
- `JoinService`
- `UnionService`
- `CalculationService`
- `ExtractService`
- `AggregationService`

`PreparationWorkflow` enforces permitted state transitions.

Generic calculation definitions allow different calculated result types without using untyped expression storage.

### PostgreSQL architecture

The SQL implementation models preparation metadata and sample business records.

Important objects include:

- `data_sources`
- `source_columns`
- `data_relationships`
- `join_definitions`
- `union_definitions`
- `union_members`
- `extracts`
- `extract_refresh_history`
- `calculated_fields`
- `preparation_workflows`
- `data_quality_results`

The views provide reusable analytical structures, while triggers enforce selected workflow and extract-history rules.

## 10. Workflow State Management

The Java and PostgreSQL implementations explicitly model preparation lifecycle states.

| State | Meaning |
|---|---|
| INITIALIZED | Workflow registered |
| CONNECTED | Required data sources connected |
| PREPARED | Data combination and calculations completed |
| VALIDATED | Quality checks completed |
| EXTRACTED | Extract metadata successfully created |
| FAILED | Preparation process failed |

The valid transition sequence is:

`INITIALIZED → CONNECTED → PREPARED → VALIDATED → EXTRACTED`

A failure can occur from any active state.

An already completed or failed workflow cannot transition back through the same state machine.

This prevents invalid workflow transitions from being treated as successful preparation.

## 11. Performance Considerations

Data preparation performance depends on source size, key distribution, data types, query execution, and storage strategy.

| Operation | Implementation strategy | Expected complexity |
|---|---|---|
| Connection lookup | Hash-based registry | Average O(1) |
| Indexed join | Hash index on join key | Average O(n + m + output) |
| Relationship analysis | Set intersection | Average O(n + m) |
| Union | Sequential append | O(n + m) |
| Calculated fields | Per-record evaluation | O(n × k) |
| Regional aggregation | Hash-based grouping | Average O(n) |
| Sorted SQL reporting | Indexed filtering and grouping | Data-dependent |

Here, `n` and `m` represent input row counts and `k` represents the number of calculated fields.

Important operational considerations:

- Avoid unnecessary joins.
- Validate join cardinality before aggregation.
- Index frequently used relational keys.
- Avoid repeatedly loading large sources into application memory.
- Select an appropriate extract refresh strategy.
- Filter source records when appropriate.
- Monitor query execution and extract size.
- Avoid unnecessary calculated-field duplication.

The in-memory examples are educational simulations and are not substitutes for distributed processing or Tableau's native query execution.

## 12. Security and Reliability

Data connections and extracts can expose sensitive business information.

Important controls include:

- Least-privilege database accounts.
- Read-only access where data modification is unnecessary.
- Secure credential storage.
- Encryption during data transfer.
- Restricted extract storage permissions.
- Access controls for exported data.
- Audit records for refresh operations.
- Validation of external source schemas.
- Safe handling of failed connections.
- Monitoring of stale extracts.

Calculated expressions should be controlled and validated. Arbitrary user-supplied expressions should not be executed as application code or concatenated directly into SQL statements.

Extract files require the same access controls as the underlying information when they contain equivalent sensitive records.

## 13. Limitations of the Demonstrations

The implementations model data preparation concepts but do not implement the Tableau application or its complete internal execution engine.

| Area | Demonstration limitation |
|---|---|
| Connections | Uses sample in-memory records or connection metadata |
| Physical joins | Implements common relational join semantics |
| Relationships | Evaluates key associations, not Tableau's complete query-planning behavior |
| Unions | Uses strict schema validation in the examples |
| Extracts | Uses JSON or metadata, not native Hyper storage |
| Calculated fields | Implements selected row-level expressions |
| Aggregations | Uses conventional grouping rather than complete Tableau visualization semantics |
| Refresh | Demonstrates lifecycle management, not Tableau scheduling infrastructure |

The examples also do not reproduce Tableau-specific features such as complete level-of-detail expressions, table-calculation addressing, data blending, published data-source permissions, or all supported connector behaviors.

## 14. Integrated Analytical Scenario

The implementations use a sales analytics scenario containing customers and annual sales records.

The preparation sequence is:

1. Establish connections to customer and annual sales sources.
2. Validate source structures and identifiers.
3. Examine the customer-to-sales relationship.
4. Physically join sales with customer details when a combined row structure is required.
5. Union annual sales records into a common dataset.
6. Calculate sales per unit and sales categories.
7. identify unmatched customer records.
8. Aggregate sales by region.
9. Create extract metadata or a stored demonstration extract.
10. Validate workflow completion and report data quality.

The scenario deliberately contains an unmatched customer identifier to demonstrate why referential-integrity analysis must precede unrestricted aggregation.

The essential distinction remains:

- Connections provide access to data.
- Joins physically combine records.
- Relationships define logical associations.
- Unions append records.
- Extracts store analytical snapshots.
- Calculated fields derive analytical values.

Together, these mechanisms form the data preparation foundation for reliable Tableau analysis.
