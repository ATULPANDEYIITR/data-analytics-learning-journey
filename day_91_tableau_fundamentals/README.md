# Tableau Fundamentals: Analytical Workbooks, Worksheets, Dashboards and Stories

## 1. Introduction

Tableau is a business intelligence and data visualization platform used to explore structured data, perform analytical calculations, communicate findings and distribute interactive reports.

Its fundamental analytical structure consists of:

- Data sources
- Fields
- Dimensions
- Measures
- Worksheets
- Dashboards
- Stories

These components have different responsibilities.

| Component | Primary responsibility |
|---|---|
| Data source | Supplies structured data |
| Field | Represents an attribute or analytical value |
| Dimension | Organizes data into categories |
| Measure | Represents values suitable for analysis |
| Worksheet | Creates an individual analytical view |
| Dashboard | Combines multiple analytical views |
| Story | Organizes analytical views into a sequence |

The five implementations use a common retail-sales scenario to demonstrate these concepts through executable analytical models.

## 2. Tableau Interface

The Tableau Desktop interface provides the environment for connecting to data, constructing visualizations and organizing analytical workbooks.

Its major areas include:

| Interface area | Purpose |
|---|---|
| Data Source page | Connects to and prepares data |
| Data pane | Displays dimensions and measures |
| Worksheet area | Constructs an individual visualization |
| Rows shelf | Determines fields displayed along rows |
| Columns shelf | Determines fields displayed along columns |
| Marks card | Controls visual representation |
| Filters shelf | Restricts the records included in a view |
| Pages shelf | Divides a view into sequential subsets |
| Show Me | Suggests visualization types |
| Dashboard workspace | Combines worksheets into a coordinated layout |
| Story workspace | Arranges analytical points into a narrative |

The five programs model the underlying analytical operations rather than attempting to reproduce the graphical Tableau interface.

The Python and JavaScript implementations model workbook components directly. C++ emphasizes aggregation and state management. Java models an enterprise-oriented analytical service. PostgreSQL represents the relational structures underlying an analytical workflow.

## 3. Data Sources and Data Preparation

A data source provides the records and metadata used by analytical views.

Tableau supports connections to relational databases, spreadsheets, text files, cloud services and other data systems.

Two broad connection approaches are important:

**Live connection**

Queries are executed against the underlying data source. Results reflect the source's current state, subject to query and caching behavior.

**Extract connection**

A prepared snapshot of data is stored for analytical access. Extracts can improve query performance and support analysis when the original source is not continuously accessible.

The example dataset represents retail transactions.

| Field | Example | Analytical role |
|---|---|---|
| OrderID | O001 | Dimension |
| Region | East | Dimension |
| Category | Technology | Dimension |
| Segment | Corporate | Dimension |
| OrderDate | 2026-01-05 | Dimension |
| Sales | 1200.00 | Measure |
| Profit | 240.00 | Measure |
| Quantity | 4 | Measure |
| Discount | 0.10 | Measure |

The dataset contains ten orders across four geographic regions and three product categories.

The programs validate numerical values, field definitions, identifiers and analytical operations before processing records.

The PostgreSQL implementation additionally enforces database-level integrity through primary keys, foreign keys, unique constraints and check constraints.

## 4. Dimensions and Measures

Dimensions and measures are fundamental Tableau field classifications.

### 4.1 Dimensions

A dimension describes an attribute used to classify, group, filter or segment data.

Examples include:

- Region
- Product category
- Customer segment
- Order identifier
- Order date

Dimensions commonly appear as categorical headers in a visualization.

For example, Region groups transactions into East, West, North and South.

### 4.2 Measures

A measure represents a numerical value that can be analyzed through aggregation.

Examples include:

- Sales
- Profit
- Quantity
- Discount
- Profit margin

A measure can be aggregated using operations such as SUM, AVG, MIN, MAX and COUNT.

For example:

`SUM(Sales)`

calculates total sales across the selected records.

### 4.3 Important distinction

A dimension is not necessarily textual, and a measure is not necessarily continuous.

For example:

- OrderDate can function as a dimension.
- Quantity is numerical but can be treated as discrete.
- Sales is numerical and is commonly treated as continuous.
- A numerical identifier may be a dimension rather than a measure.

The analytical role depends on how a field is used, not merely on its underlying data type.

### 4.4 Discrete and continuous fields

Discrete and continuous describe how Tableau represents field values in a view.

| Property | Discrete | Continuous |
|---|---|---|
| Representation | Individual categories | Numeric or date range |
| Typical appearance | Headers | Axes |
| Example | Region | Sales |
| Typical use | Grouping | Scales and trends |

The distinction is independent of the dimension-versus-measure distinction.

The Python and JavaScript programs explicitly store field roles and continuity metadata. The C++ and Java programs represent these properties through field definitions.

## 5. Aggregation and Calculated Fields

Aggregation converts multiple records into analytical results.

Common aggregation functions include:

| Aggregation | Meaning |
|---|---|
| SUM | Adds values |
| AVG | Calculates arithmetic mean |
| MIN | Returns minimum |
| MAX | Returns maximum |
| COUNT | Counts values |
| COUNTD | Counts distinct values |

For example, regional sales are calculated as:

`SUM(Sales) GROUP BY Region`

The expected regional results are:

| Region | Total sales |
|---|---:|
| East | 4,410 |
| West | 3,010 |
| North | 1,350 |
| South | 2,480 |
| **Total** | **11,250** |

### 5.1 Calculated fields

Calculated fields derive new values from existing fields.

A profit-margin calculation is:

`Profit / Sales`

A sales classification can be defined using conditional logic:

- High: Sales greater than or equal to 1,500
- Medium: Sales greater than or equal to 700 and below 1,500
- Low: Sales below 700

The Python and JavaScript programs create these fields dynamically. The C++ and Java implementations calculate profit margin through their domain models. PostgreSQL exposes the calculations through the `v_sales_analysis` view.

### 5.2 Row-level and aggregate calculations

A row-level profit margin is calculated separately for each transaction.

An average row-level margin is:

`AVG(Profit / Sales)`

A weighted margin is:

`SUM(Profit) / SUM(Sales)`

These expressions are not equivalent.

The weighted calculation gives greater influence to transactions with larger sales values. The average row-level calculation gives each qualifying transaction equal weight.

Selecting the correct calculation is important when constructing business performance reports.

## 6. Worksheets

A worksheet is an individual analytical view.

It typically contains:

- A selected data source
- One or more dimensions
- One or more measures
- An aggregation
- A visualization type
- Optional filters
- Formatting and analytical settings

The implementations create three worksheets.

| Worksheet | Dimension | Measure | Aggregation | Visualization |
|---|---|---|---|---|
| Regional Sales | Region | Sales | SUM | Bar |
| Category Profit | Category | Profit | SUM | Bar |
| Regional Profit Margin | Region | ProfitMargin | AVG | Table |

### 6.1 Bar charts

Bar charts compare numerical values across categories.

The Regional Sales worksheet uses Region as its category and total Sales as its numerical value.

This makes differences between geographic regions easy to identify.

### 6.2 Line charts

Line charts are useful for showing changes over ordered values, particularly time.

A monthly sales analysis can use:

- OrderDate as the horizontal axis
- SUM(Sales) as the vertical measure

The PostgreSQL implementation includes monthly aggregation using `DATE_TRUNC`.

### 6.3 Pie charts

Pie charts represent the proportional contribution of categories to a total.

They are most useful when the number of categories is limited and their relative contributions are meaningful.

### 6.4 Scatter plots

Scatter plots display the relationship between two numerical measures.

For example:

- Sales on the horizontal axis
- Profit on the vertical axis

Each mark can represent an order or another analytical entity.

### 6.5 Text tables

Text tables display aggregated values in a tabular format.

They are useful when exact numerical values are more important than visual comparison.

The implementations use text-table specifications for profit-margin analysis.

## 7. Filters and Interactive Analysis

Filters restrict the records included in an analytical view.

A filter can operate on dimensions, measures, dates or other supported field types.

The sample dashboard applies:

`Segment = Corporate`

The resulting regional sales are:

| Region | Corporate sales |
|---|---:|
| West | 850 |
| South | 2,100 |
| North | 920 |
| East | 2,450 |

A dashboard-level filter can influence multiple worksheets simultaneously.

The JavaScript implementation uses Node.js EventEmitter to publish filter-change and rendering events.

The Python implementation combines worksheet-specific and dashboard-level conditions.

The C++ implementation maintains a dashboard filter collection.

The Java implementation uses a dedicated FilterPolicy object and immutable filter snapshots during evaluation.

The SQL implementation stores filter configuration in `dashboard_filters` and evaluates supported filters through `dashboard_sales`.

A production dashboard should also distinguish between:

- Worksheet filters
- Dashboard filters
- Data-source filters
- Context filters
- User-specific security restrictions

These mechanisms operate at different levels and should not be treated as interchangeable.

## 8. Dashboards

A dashboard combines multiple worksheets into one analytical workspace.

A typical executive dashboard might contain:

- Regional sales comparison
- Category profitability
- Profit-margin analysis
- Date and region filters
- Key performance indicators

The sample dashboard is called Executive Sales Dashboard.

Its conceptual layout is:

    +--------------------------------------------+
    |       EXECUTIVE SALES DASHBOARD            |
    +--------------------------------------------+
    |       Regional Sales                       |
    +----------------------+---------------------+
    | Category Profit      | Profit Margin       |
    +----------------------+---------------------+
    |       Shared Segment Filter                |
    +--------------------------------------------+

### 8.1 Dashboard composition

Dashboards are not simply collections of independent charts.

Their design should consider:

- Visual hierarchy
- Consistent numerical formatting
- Shared filters
- Available screen space
- Chart readability
- Relevant analytical context
- User interaction

The PostgreSQL model represents dashboard composition using `dashboard_worksheets`.

Each worksheet has a display order and layout ratios.

### 8.2 Dashboard interactions

Dashboard actions can connect analytical views.

Examples include:

- Selecting a region to filter another chart.
- Selecting a category to highlight corresponding transactions.
- Using a date filter to update multiple views.
- Navigating to a detailed worksheet.

The implementations demonstrate shared filtering. They do not implement the full graphical selection and highlighting engine of Tableau.

## 9. Stories

A Tableau story presents a sequence of analytical points.

Each point can contain a worksheet or dashboard and communicate a particular observation.

The example story is Retail Business Performance.

Its sequence is:

    Story: Retail Business Performance
                  |
                  v
          Regional Sales
                  |
                  v
          Category Profitability
                  |
                  v
          Regional Profit Margin
                  |
                  v
          Business Interpretation

A useful story has a logical progression.

For example:

1. Examine geographic sales performance.
2. Identify profitable and loss-making categories.
3. Compare regional profit margins.
4. Explain the business implications of the findings.

A story is different from a dashboard.

A dashboard combines multiple views for simultaneous analysis. A story organizes analytical points into a sequence.

The Python, JavaScript, C++ and Java implementations represent story points as structured objects. PostgreSQL stores story sequences using `stories` and `story_points`.

## 10. Workbook Architecture

The complete analytical relationship is:

    Data Source
         |
         v
    Field Metadata
         |
         +----------------------+
         |                      |
         v                      v
     Dimensions              Measures
         |                      |
         +----------+-----------+
                    |
                    v
                Worksheet
                    |
                    v
                Dashboard
                    |
                    v
                  Story

The distinction between the components is important.

| Component | Stores or manages |
|---|---|
| Data source | Records and connection metadata |
| Field definitions | Analytical classification |
| Worksheet | Individual view configuration |
| Dashboard | Worksheet composition and shared filters |
| Story | Ordered analytical observations |

A workbook coordinates these components into a reusable analytical document.

## 11. Implementation Architecture

The five source files provide different perspectives on the same analytical workflow.

### 11.1 Python

Python emphasizes analytical modeling and straightforward data processing.

Implemented mechanisms:

- `FieldDefinition` dataclass for field metadata.
- `DataSource` for records and validation.
- `Aggregation` enum for analytical operations.
- Dictionaries and lists for grouped records.
- Calculated fields for profit margin and sales classification.
- `Worksheet` for visualization specifications.
- `Dashboard` for shared filters.
- `Story` for sequential analysis.
- CSV export for regional sales.

The script uses standard-library modules, avoiding third-party dependencies.

Run using Python 3.10 or later.

The script creates `tableau_regional_sales.csv` in its working directory.

### 11.2 JavaScript

JavaScript emphasizes event-driven dashboard behavior.

Implemented mechanisms:

- Private class fields for data-source encapsulation.
- `Map` for field metadata and filter state.
- `Set` for distinct-value aggregation.
- `EventEmitter` for dashboard events.
- Promises and asynchronous data refresh.
- Worksheet rendering and dashboard composition.
- Story-point sequencing.
- CSV export through Node.js filesystem operations.

Important events include:

| Event | Meaning |
|---|---|
| filterChanged | A dashboard filter changed |
| filtersCleared | Dashboard filters were removed |
| dashboardRendered | Dashboard rendering completed |
| dataRefreshed | Replacement data was validated and loaded |

Run using Node.js 18 or later.

The program creates `tableau_regional_sales.csv`.

### 11.3 C++17

C++ emphasizes explicit domain modeling, efficient aggregation and validation.

Implemented mechanisms:

- Enumerations for roles and aggregation types.
- Structures for field metadata and sales records.
- `DataSource` for record management.
- STL maps for grouped numerical values.
- STL sets for distinct counts.
- `Worksheet` for analytical results.
- `Dashboard` for shared filtering.
- `Story` for ordered observations.
- Exceptions for invalid operations.

The implementation uses ordered maps for predictable categorical output.

The aggregation process groups records in approximately O(n log k) time, where n is the number of records and k is the number of distinct groups.

Run using a C++17-compatible compiler.

### 11.4 Java 17

Java emphasizes enterprise-oriented service boundaries and explicit analytical state.

Implemented mechanisms:

- Records for immutable domain values.
- Enums for analytical classifications.
- `DataSource` for data management.
- `WorksheetConfiguration` for view specifications.
- `WorksheetState` for lifecycle tracking.
- `FilterPolicy` for dashboard restrictions.
- `Dashboard` for analytical composition.
- `StoryPoint` for immutable narrative entries.
- Custom exceptions for invalid operations.
- Streams and collectors for grouped aggregation.

The worksheet lifecycle is:

    CREATED
       |
       v
    RENDERED

    CREATED
       |
       v
     FAILED

The implementation uses immutable result collections to prevent external modifications to completed analytical results.

Run using Java 17.

### 11.5 PostgreSQL

PostgreSQL provides a persistent relational model.

The schema contains:

| Table or view | Responsibility |
|---|---|
| data_sources | Source registration |
| field_definitions | Dimensions and measures |
| sales_orders | Transaction-level facts |
| worksheets | Worksheet configuration |
| dashboards | Dashboard metadata |
| dashboard_worksheets | Worksheet placement |
| dashboard_filters | Dashboard filter definitions |
| stories | Story metadata |
| story_points | Story sequence |
| v_sales_analysis | Calculated analytical fields |
| mv_regional_sales | Precomputed regional results |

The implementation demonstrates:

- Identity primary keys
- Foreign-key relationships
- Unique constraints
- Check constraints
- Indexes
- Views
- Materialized views
- PL/pgSQL functions
- Procedures
- Triggers
- Transactions
- Grouped queries
- Data-quality checks

The materialized view provides a precomputed regional aggregation. It must be refreshed when the underlying data changes.

The worksheet trigger ensures that the selected dimension and measure belong to the same data source and have appropriate field roles.

The database script can be executed using PostgreSQL 14 or later.

## 12. Important Analytical Distinctions

Several concepts are related but must remain separate.

| Concepts | Distinction |
|---|---|
| Dimension vs measure | Classification versus numerical analytical value |
| Discrete vs continuous | Individual values versus continuous analytical scale |
| Worksheet vs dashboard | Individual analytical view versus combined workspace |
| Dashboard vs story | Simultaneous analysis versus sequential presentation |
| Data source vs extract | Connection to data versus stored analytical snapshot |
| Row-level calculation vs aggregate calculation | Individual record computation versus grouped computation |
| COUNT vs COUNTD | Number of values versus number of distinct values |

These distinctions influence visualization design, aggregation accuracy and dashboard interpretation.

## 13. Data Quality and Failure Handling

Reliable visualizations depend on reliable source data.

The implementations address several common failure conditions.

| Failure condition | Handling |
|---|---|
| Unknown field | Reject the operation |
| Incorrect data type | Reject the record |
| Duplicate order identifier | Reject the record |
| Invalid discount | Reject the record |
| Negative sales | Reject the record |
| Invalid aggregation field | Reject the worksheet operation |
| Missing numerical values | Exclude them from the relevant aggregation |
| Invalid dashboard filter | Reject the filter |
| Invalid calculated field | Reject the calculated-field operation |
| Missing story information | Reject the story point |

A negative profit value is deliberately allowed.

It represents a genuine business condition rather than an invalid transaction.

Similarly, a zero sales value is not prohibited by the domain model, although the profit-margin calculation must avoid division by zero.

## 14. Performance Considerations

Analytical performance depends on data volume, query complexity, data-source design and visualization complexity.

Important considerations include:

- Filter data before performing unnecessary aggregations.
- Aggregate at the required analytical grain.
- Avoid unnecessary high-cardinality dimensions.
- Use indexes for frequently filtered database fields.
- Use materialized views for repeatedly requested aggregations.
- Refresh extracts and materialized views according to data freshness requirements.
- Avoid excessive marks in complex visualizations.
- Limit unnecessary worksheet duplication.
- Use database query plans to identify expensive operations.

The SQL implementation includes indexes on region, category, segment, date and commonly combined filter fields.

The C++ implementation uses ordered maps for grouping. The Python and JavaScript implementations use dictionaries and maps for category-based aggregation.

The Java implementation uses grouped collectors and immutable analytical results.

## 15. Security and Governance

Analytical access should reflect the user's responsibilities and data permissions.

Important controls include:

- Restrict access to confidential data sources.
- Separate data-source permissions from workbook permissions.
- Apply row-level restrictions when users have different access rights.
- Protect sensitive fields.
- Use authenticated database connections.
- Avoid exposing unrestricted SQL expressions through user-controlled calculated fields.
- Apply least-privilege database roles.
- Monitor extract refresh failures.
- Validate externally supplied filter values.

A dashboard filter is not automatically a security boundary.

For example, hiding records through a dashboard filter does not prevent an authorized user from accessing the same underlying records through another permitted route.

Database permissions and appropriate row-level security are necessary for enforcement.

## 16. Limitations of the Implementations

These programs are educational analytical models, not replacements for Tableau Desktop or Tableau Server.

| Capability | Implemented | Limitation |
|---|---|---|
| Field classification | Yes | Simplified metadata model |
| Dimension aggregation | Yes | Limited analytical functions |
| Measure aggregation | Yes | No full Tableau calculation engine |
| Calculated fields | Yes | Restricted expressions |
| Worksheet configuration | Yes | No graphical rendering engine |
| Bar and line specifications | Yes | No native chart rendering |
| Dashboard composition | Yes | Simplified layout model |
| Interactive filters | Yes | Limited to categorical equality filtering |
| Stories | Yes | No Tableau presentation interface |
| Live database connections | No | PostgreSQL is modeled separately |
| Tableau extracts | No | No native extract format |
| Tableau workbook files | No | No TWB or TWBX generation |
| Tableau Server publishing | No | No publishing integration |

The implementations focus on the analytical concepts and data structures behind Tableau Fundamentals.

## 17. Practical Analytical Interpretation

The retail dataset demonstrates how the components work together.

Regional aggregation identifies geographic sales differences.

Category aggregation identifies where profits are generated or lost.

Profit-margin calculations provide a profitability measure that can be compared between regions.

Dashboard filters allow analysis of specific customer segments.

Stories organize these findings into a coherent business presentation.

The resulting analytical workflow is:

    Connect Data
         |
         v
    Validate Fields
         |
         v
    Classify Dimensions and Measures
         |
         v
    Create Calculated Fields
         |
         v
    Build Worksheets
         |
         v
    Apply Aggregations and Filters
         |
         v
    Compose Dashboard
         |
         v
    Organize Story Points
         |
         v
    Interpret Business Results

This workflow represents the relationship between Tableau's fundamental interface elements and the analytical operations that support business intelligence.
