# Tableau Calculations: Table Calculations, LOD Expressions, Parameters, and Sets

## 1. Project Overview

This project implements a relational sales analytics environment demonstrating four important Tableau calculation mechanisms:

- Table calculations
- Level of Detail (LOD) expressions
- Parameters
- Sets

The implementations use Python, JavaScript, C++17, Java 17, and PostgreSQL to demonstrate analytical calculations, data aggregation, calculation scope, dynamic user inputs, and set membership.

The domain is a retail sales dataset containing orders, customers, regions, categories, segments, sales, profit, and quantities.

The implementations are deliberately separated by engineering purpose:

| Implementation | Primary purpose |
|---|---|
| Python | Analytical simulation and calculation validation |
| JavaScript | Event-driven analytics and dynamic parameter changes |
| C++17 | Efficient analytical computation and domain modeling |
| Java 17 | Enterprise-oriented analytical services and immutable domain types |
| PostgreSQL | Relational analytical model and reusable database calculations |

## 2. Dataset and Analytical Grain

The sample dataset contains twelve orders distributed across four regions:

- East
- West
- North
- South

Each order has a unique order identifier, order date, customer, region, category, subcategory, segment, sales amount, profit amount, and quantity.

The distinction between data grain and visualization grain is essential.

**Data grain** identifies what one source record represents.

In this implementation, one record represents one order.

**Visualization grain** identifies the dimensions used to display aggregated results.

For example:

| Visualization | Analytical grain |
|---|---|
| Sales by Region | Region |
| Sales by Customer | Customer |
| Sales by Category | Category |
| Sales by Region and Category | Region + Category |
| Monthly Sales | Month |

Changing visualization grain can change the result of an ordinary aggregate. LOD expressions provide more explicit control over calculation grain.

## 3. Table Calculations

### 3.1 Definition

A table calculation operates on values that have already been aggregated for a visualization.

It uses the resulting rows and their arrangement to calculate additional analytical values.

For example:

`RUNNING_SUM(SUM([Sales]))`

The first operation aggregates sales. The second operation calculates a cumulative value across the ordered result.

Table calculations depend on:

- Addressing dimensions
- Partitioning dimensions
- Sort order
- Calculation direction
- Available marks in the visualization

### 3.2 Addressing and Partitioning

Addressing determines the direction in which the calculation moves through the visualization.

Partitioning determines the groups within which the calculation is independently evaluated.

Consider a visualization containing Region and Category.

A running calculation can operate:

- Across all regions
- Independently within each region
- Across categories within each region
- Across regions within each category

The selected addressing and partitioning configuration determines the result.

A change in sorting can therefore change a running total or rank without changing the underlying source records.

### 3.3 Implemented Table Calculations

| Calculation | Tableau expression | Purpose |
|---|---|---|
| Running total | `RUNNING_SUM(SUM([Sales]))` | Cumulative aggregation |
| Percent of total | `SUM([Sales]) / TOTAL(SUM([Sales]))` | Contribution to partition total |
| Rank | `RANK(SUM([Sales]))` | Competition ranking |
| Dense rank | `RANK_DENSE(SUM([Sales]))` | Ranking without gaps |
| Moving average | `WINDOW_AVG(SUM([Sales]), -2, 0)` | Three-position moving average |
| Previous value | `LOOKUP(SUM([Sales]), -1)` | Access previous position |
| Next value | `LOOKUP(SUM([Sales]), 1)` | Access next position |
| Window sum | `WINDOW_SUM(SUM([Sales]), -2, 0)` | Aggregate a defined window |

### 3.4 Running Total

A running total accumulates values in the selected addressing order.

For regional sales:

| Region | Sales | Running Total |
|---|---:|---:|
| East | 3,600 | 3,600 |
| North | 3,450 | 7,050 |
| South | 7,650 | 14,700 |
| West | 3,700 | 18,400 |

The result depends on the chosen order.

A different sorting arrangement produces a different sequence of cumulative values, even though the final grand total remains unchanged.

### 3.5 Percent of Total

The percent-of-total calculation expresses an aggregated value as a proportion of its calculation partition.

The expression is:

`SUM([Sales]) / TOTAL(SUM([Sales]))`

For example, South contributes approximately 41.58% of total sales.

The denominator depends on the partition configuration. It can represent the entire visualization or a smaller analytical partition.

### 3.6 Ranking

Competition ranking assigns equal values the same rank and leaves gaps after ties.

Example:

| Customer | Sales | Rank |
|---|---:|---:|
| A | 1,000 | 1 |
| B | 1,000 | 1 |
| C | 800 | 3 |
| D | 500 | 4 |

Dense ranking would assign C rank 2 rather than rank 3.

The distinction is important when interpreting rankings in dashboards.

### 3.7 Moving Average

A moving average evaluates a defined window of observations.

For a three-position moving average:

`WINDOW_AVG(SUM([Sales]), -2, 0)`

The first positions use smaller windows when fewer historical observations are available.

The implementation uses a trailing window and does not invent missing observations.

### 3.8 LOOKUP

`LOOKUP(SUM([Sales]), -1)`

Retrieves the previous value in the addressing order.

`LOOKUP(SUM([Sales]), 1)`

Retrieves the next value.

An unavailable position returns a null result.

LOOKUP is particularly useful for period comparisons and sequential calculations.

## 4. Level of Detail Expressions

### 4.1 Definition

Level of Detail expressions control the dimensional granularity at which a calculation is evaluated.

They are different from table calculations.

A table calculation works on aggregated values available in the visualization.

An LOD expression specifies a calculation grain in relation to the source data and the view.

The three principal LOD types implemented are FIXED, INCLUDE, and EXCLUDE.

### 4.2 FIXED

Syntax:

`{ FIXED [Region] : SUM([Sales]) }`

FIXED calculates sales independently at the explicitly declared dimensional level.

The implementation also includes:

`{ FIXED [Customer ID] : SUM([Sales]) }`

And:

`{ FIXED [Customer ID] : AVG([Sales]) }`

The customer-level calculations remain defined at customer grain even if the visualization displays another dimension.

In Tableau, FIXED expressions generally ignore ordinary dimension filters unless those filters are promoted to context or otherwise affect the calculation's source domain. Data-source filters and extract filters also affect the available records.

This distinction is important when dashboard filters appear to change the visualization but not a FIXED result.

### 4.3 INCLUDE

Syntax:

`{ INCLUDE [Region] : SUM([Sales]) }`

INCLUDE adds a dimension to the visualization's existing level of detail for the expression.

Consider a visualization displaying Category.

INCLUDE Region evaluates the expression at:

`Region + Category`

The resulting finer-grain values are then aggregated to the visualization grain.

The implementation uses an intermediate Region + Category aggregation before returning category-level results.

INCLUDE is useful when a calculation needs finer detail than the displayed visualization.

### 4.4 EXCLUDE

Syntax:

`{ EXCLUDE [Region] : SUM([Sales]) }`

EXCLUDE removes a dimension from the visualization's existing level of detail for the expression.

Consider a visualization displaying Region and Category.

EXCLUDE Region calculates at Category level.

This permits a regional visualization to display category totals calculated independently of its regional dimension.

EXCLUDE is useful when an analytical comparison requires a coarser calculation grain than the visualization.

### 4.5 LOD Comparison

| Property | FIXED | INCLUDE | EXCLUDE |
|---|---|---|---|
| Dimensional behavior | Explicit dimensions | Adds dimensions | Removes dimensions |
| Relationship to view | Independent of view dimensions | Uses view grain plus declared dimensions | Uses view grain minus declared dimensions |
| Main purpose | Stable calculation grain | Finer-grain calculation | Coarser-grain calculation |
| Typical use | Customer lifetime sales | Regional customer averages | Overall category comparison |

The three expressions are not interchangeable.

Their results depend on the dimensions specified and the current visualization grain.

### 4.6 Filter Order Considerations

Tableau's order of operations influences the records available to calculations.

Important stages include:

1. Extract filters
2. Data-source filters
3. Context filters
4. FIXED LOD calculations
5. Dimension filters
6. INCLUDE and EXCLUDE LOD calculations
7. Measure filters
8. Table calculations
9. Table-calculation filters

This sequence is a conceptual guide to the major interactions, not an exhaustive list of every Tableau processing stage.

A practical distinction is that FIXED calculations are evaluated before ordinary dimension filters, while INCLUDE and EXCLUDE calculations are evaluated after dimension filters.

Table calculations operate after the visualization's aggregated results have been formed.

## 5. Parameters

### 5.1 Definition

A parameter is a user-controlled value that can influence calculations, filters, reference lines, thresholds, or other analytical behavior.

Unlike a normal dimension filter, a parameter is not inherently connected to a data field.

A parameter becomes analytically useful when referenced by a calculation or another Tableau feature.

### 5.2 Implemented Parameters

| Parameter | Type | Initial value | Purpose |
|---|---|---:|---|
| Minimum Sales | Numeric | 500 | Establish minimum sales threshold |
| Top N | Integer | 3 | Select number of leading regions |
| Selected Region | String | All | Control regional filtering |
| Profit Target | Numeric | 200 | Evaluate profitability threshold |

### 5.3 Parameter-Driven Calculations

A minimum-sales parameter can be used in:

`[Sales] >= [Minimum Sales Parameter]`

A regional parameter can be used in:

`[Selected Region Parameter] = "All" OR [Region] = [Selected Region Parameter]`

A top-N parameter can control a ranking calculation:

`RANK(SUM([Sales])) <= [Top N Parameter]`

A profitability parameter can support:

`IF SUM([Profit]) >= [Profit Target Parameter] THEN "Target Met" ELSE "Below Target" END`

### 5.4 Parameter Validation

The implementations enforce:

- Non-negative numeric thresholds
- Integer top-N values
- A maximum top-N limit
- Valid region selections
- Explicit rejection of unknown parameters

The JavaScript implementation also emits parameter-change events.

This allows dependent analytical reports to be recalculated when a parameter changes.

### 5.5 Parameters Versus Filters

| Feature | Parameter | Filter |
|---|---|---|
| Purpose | Supplies a user-controlled value | Restricts available data |
| Direct connection to a field | No inherent connection | Connected to a field |
| Typical use | Thresholds and analytical controls | Selecting records |
| Dynamic behavior | Requires an expression or feature using it | Directly controls data visibility |

A parameter can control a filter calculation, but the two mechanisms remain conceptually distinct.

## 6. Sets

### 6.1 Definition

A set represents a subset of members belonging to a dimension.

For example, a customer set can identify:

- High-value customers
- Corporate customers
- Profitable customers
- Customers exceeding a selected sales threshold

Set membership is generally evaluated as IN or OUT.

### 6.2 Static Sets

A static set contains explicitly selected members.

The implementations define:

`High Value Customers = {C01, C05, C08}`

Membership remains unchanged until the set is edited or replaced.

### 6.3 Dynamic Sets

A dynamic set determines membership through a condition.

The profitable-customer implementation evaluates customer profitability against a configurable threshold.

A simplified Tableau-style condition is:

`SUM([Profit]) >= [Profit Target Parameter]`

The actual set definition and calculation scope must be configured consistently with the intended customer-level aggregation.

Dynamic sets are useful when membership should respond to changing data.

### 6.4 Set Operations

The implementations support three set operations.

**Union**

Returns members present in either set.

`High Value Customers UNION Corporate Customers`

**Intersection**

Returns members present in both sets.

`High Value Customers INTERSECTION Corporate Customers`

**Difference**

Returns members present in the first set but not the second.

`High Value Customers EXCEPT Corporate Customers`

### 6.5 Combined Sets

Combined sets allow multiple sets to be evaluated together.

They support analytical questions such as:

- Which high-value customers are also corporate customers?
- Which customers are high-value but not corporate?
- Which customers belong to either group?

### 6.6 Sets Versus Parameters and Filters

| Feature | Set | Parameter | Filter |
|---|---|---|---|
| Main function | Defines member groups | Supplies a control value | Restricts data |
| Membership | IN or OUT | Not inherently membership-based | Includes or excludes records |
| Multiple members | Yes | Depends on parameter type | Depends on filter configuration |
| Set operations | Yes | No inherent set operations | Not equivalent to set algebra |

## 7. Relationship Between the Four Mechanisms

These four Tableau mechanisms solve different analytical problems.

| Mechanism | Analytical question |
|---|---|
| Table Calculation | How does an aggregated result change across the displayed marks? |
| FIXED LOD | What is the result at an explicitly declared dimensional level? |
| INCLUDE LOD | What is the result when additional dimensions are introduced? |
| EXCLUDE LOD | What is the result when visualization dimensions are removed? |
| Parameter | What changes when a user supplies a different control value? |
| Set | Which dimension members belong to a defined analytical group? |

A combined analytical workflow can use all four.

For example:

1. FIXED calculates lifetime sales for each customer.
2. A set identifies customers exceeding a profitability threshold.
3. A parameter determines the required profit threshold.
4. A table calculation ranks the resulting customer sales across the visualization.

The calculations have different evaluation scopes even when they contribute to the same dashboard.

## 8. Python Implementation

The Python implementation is an independent analytical simulation.

Its primary components are:

| Component | Responsibility |
|---|---|
| Sale | Immutable order record |
| Parameter | Validated analytical input |
| ParameterManager | Central parameter management |
| AnalyticalSet | Static membership and set algebra |
| DynamicSet | Predicate-based membership |
| AnalyticsEngine | Aggregation, LOD, and table calculations |

The script uses:

- Dataclasses
- Enumerations
- Decimal arithmetic
- Dictionaries
- Sets
- List comprehensions
- Higher-order functions
- Assertions
- Exception handling

Decimal arithmetic is used for financial values to avoid relying on binary floating-point representation for currency calculations.

The moving-average implementation uses a bounded window. The competition-ranking implementation preserves gaps after tied values.

The script also demonstrates zero-total handling, invalid parameter rejection, customer-level aggregation, and parameter-driven filtering.

## 9. JavaScript Implementation

The JavaScript implementation uses an event-driven architecture.

Its major components are:

| Component | Responsibility |
|---|---|
| Aggregator | Grouped analytical calculations |
| TableCalculations | Sequential and window calculations |
| LODEngine | Explicit dimensional grouping |
| ParameterStore | Validated state management |
| AnalyticalSet | Set operations |
| TableauAnalyticsApplication | Report coordination |

The parameter store extends Node.js EventEmitter.

When a parameter changes, it emits a structured event containing the parameter name, previous value, and current value.

The application listens for those events and can recalculate its analytical report.

The asynchronous reporting method uses the Node.js event loop and Promise-based execution.

Maps are used for keyed aggregation, while Sets enforce unique membership.

The implementation also provides validation errors and deterministic calculation tests.

## 10. C++17 Implementation

The C++17 implementation emphasizes domain modeling and computational efficiency.

Its principal classes are:

- AggregationEngine
- TableCalculationEngine
- LODEngine
- ParameterStore
- AnalyticalSet
- AnalyticsApplication

STL containers are selected according to their operational characteristics.

| Structure | Purpose |
|---|---|
| `vector` | Ordered analytical records |
| `map` | Sorted grouped aggregation |
| `set` | Unique set membership |
| `unordered_set` | Efficient identifier validation |
| `pair` | Key-value ranking data |

The moving-average implementation maintains a rolling sum instead of recalculating the complete window at each position.

For n observations and a window of size w, this gives O(n) computation rather than repeatedly summing up to w observations.

The ranking implementation uses sorting and preserves competition-ranking behavior.

The program requires no third-party libraries.

## 11. Java 17 Implementation

The Java implementation models an enterprise-oriented analytical service.

Its principal domain types are:

- Sale
- Region
- Segment
- RankedValue
- Report

Java records represent immutable order and report data.

The service architecture separates responsibilities.

| Service | Responsibility |
|---|---|
| DatasetValidator | Validates source records |
| ParameterService | Maintains analytical controls |
| AggregationService | Performs grouped aggregations |
| TableCalculationService | Performs table calculations |
| LODService | Implements dimensional aggregation |
| SetService | Evaluates customer membership |
| AnalyticsService | Coordinates reporting |

BigDecimal is used for monetary calculations.

Immutable collections reduce unintended changes to analytical source data.

The parameter service rejects invalid threshold and top-N values.

The report service combines regional aggregation, ranking, running totals, percentage contribution, customer-level LOD calculations, and set intersection.

## 12. PostgreSQL Implementation

The PostgreSQL implementation provides a relational analytical model.

### 12.1 Relational Structure

The database contains:

| Table | Purpose |
|---|---|
| customers | Customer identity and segment |
| regions | Geographic dimensions |
| categories | Product categories |
| sales | Transaction-level measures |
| analysis_parameters | Configurable analytical inputs |
| analytical_sets | Set definitions |
| set_members | Customer membership |

The sales table references customers, regions, and categories through foreign keys.

Check constraints prevent negative sales and invalid quantities.

Unique constraints prevent duplicate order identifiers.

### 12.2 Window Functions

PostgreSQL window functions provide database-level equivalents for many table calculations.

| Analytical requirement | PostgreSQL function |
|---|---|
| Running total | `SUM() OVER()` |
| Ranking | `RANK() OVER()` |
| Dense ranking | `DENSE_RANK() OVER()` |
| Previous value | `LAG()` |
| Next value | `LEAD()` |
| Moving average | `AVG() OVER()` |
| Percent of total | Aggregated value divided by window total |

The `PARTITION BY` clause establishes calculation partitions.

The `ORDER BY` clause establishes addressing order.

The window frame defines which rows participate in the current calculation.

For example:

`ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW`

represents a cumulative window from the first row through the current row.

### 12.3 LOD Through SQL Aggregation

The database uses grouped queries and intermediate CTEs to reproduce the intended dimensional behavior of LOD expressions.

FIXED is represented by an explicit grouping at the declared dimension.

INCLUDE uses an intermediate finer-grain grouping followed by aggregation at the visualization grain.

EXCLUDE groups at a coarser grain by omitting the selected dimension.

These are relational equivalents of the intended analytical grain, not literal implementations of Tableau's complete calculation engine or filter-order behavior.

### 12.4 Parameter Storage

The `analysis_parameters` table stores parameter names, types, values, and modification timestamps.

JSONB provides a structured value representation.

A trigger validates numeric thresholds, top-N limits, and region selections.

The update procedure provides a reusable parameter-management interface.

In a production environment, parameter updates should be restricted through database roles and application authorization.

### 12.5 Set Membership

The database separates set definitions from set membership.

The `analytical_sets` table identifies each set.

The `set_members` table stores customer membership.

The database uses:

- `UNION`
- `INTERSECT`
- `EXCEPT`

to demonstrate set operations.

A stored procedure refreshes the dynamic profitable-customer set based on the current profit threshold.

This is a materialized membership approach. Its results remain unchanged until the refresh procedure executes again.

## 13. Calculation Validation and Edge Cases

The implementations address several important calculation conditions.

| Condition | Handling |
|---|---|
| Empty dataset | Reject invalid analytical input |
| Duplicate order ID | Reject duplicate source records |
| Negative sales | Reject invalid transaction values |
| Zero total sales | Return zero percentages |
| Tied ranking values | Preserve competition ranks |
| Missing previous row | Return null or equivalent boundary value |
| Invalid moving-average window | Reject non-positive windows |
| Invalid parameter | Reject the update |
| Unknown dimension | Reject unsupported LOD dimension |
| Empty set intersection | Return an empty set |
| Insufficient observations | Use available observations for initial moving averages |

The moving-average implementations use trailing observations. They do not interpret missing dates as zero-valued sales.

The examples also use a small dataset for transparent verification. Production systems require additional treatment of missing records, late-arriving transactions, time zones, currency conversions, and data-quality exceptions.

## 14. Performance and Complexity

The main algorithmic characteristics are:

| Operation | Typical complexity |
|---|---|
| Grouped aggregation | O(n) average with hash-based maps |
| Sorting | O(n log n) |
| Competition ranking | O(n log n) |
| Running total | O(n) |
| Prefix-based moving average | O(n) |
| Bounded rolling average | O(n) |
| Set membership | O(1) average with hash sets |
| Ordered set operations | O(a + b) for sorted sets |
| Database grouping | Depends on row count, indexes, and execution plan |

Here, n represents the number of observations, while a and b represent the sizes of two sets.

Database performance depends on cardinality, indexing, data distribution, query plans, and available memory.

A logical SQL view does not automatically materialize its results.

For frequently reused large aggregations, materialized views or pre-aggregated tables may be appropriate.

Tableau performance also depends on whether calculations are performed at the database level, during extract processing, or after aggregation as table calculations.

## 15. Practical Analytical Workflow

The implemented components support the following workflow:

    Source Transactions
           |
           v
    Data Validation
           |
           v
    Dimensional Aggregation
           |
           v
    LOD Evaluation
           |
           v
    Parameter-Based Analysis
           |
           v
    Set Membership Evaluation
           |
           v
    Table Calculations
           |
           v
    Analytical Report

The order shown represents a conceptual analytical workflow. It is not a universal execution-order specification for Tableau.

In Tableau, the actual order depends on the order of operations, calculation type, filters, and visualization configuration.

## 16. Important Limitations

These implementations reproduce important calculation concepts but are not replacements for Tableau Desktop or Tableau Server.

In particular:

- The examples do not render worksheets or dashboards.
- Tableau's complete order of operations is not implemented.
- The LOD implementations model dimensional grouping rather than every Tableau filter interaction.
- The JavaScript engine uses in-memory sample records.
- The C++ and Java applications are standalone analytical programs.
- The PostgreSQL views reproduce relational analytical behavior rather than Tableau's complete visualization semantics.
- Tableau-specific table calculation addressing and partition configuration must still be configured in the actual workbook.
- The sample dataset is intentionally limited and does not establish statistical or commercial conclusions.

These distinctions matter when translating analytical requirements between Tableau, application code, and SQL.

## 17. Execution

### Python

Run the Python source file with Python 3.10 or later.

The implementation uses only the standard library.

### JavaScript

Run the JavaScript source file with Node.js 18 or later.

No npm packages are required.

### C++17

Compile with a C++17-compatible compiler.

The implementation uses only the C++ standard library.

### Java 17

Compile and run the public class `TableauCalculationsEnterprise`.

The implementation requires Java 17 and no third-party dependencies.

### PostgreSQL

Execute the SQL script using a PostgreSQL 15 or later database account with permission to create schemas, tables, functions, procedures, and triggers.

The script creates the `tableau_analytics` schema and its analytical objects.

The sample data uses fixed order identifiers, and insert statements are designed to avoid duplicate sample records on repeated execution.

The parameter update and reporting operations demonstrate database-level analytical state management.
