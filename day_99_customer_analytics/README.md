# Customer Analytics Platform

## 1. Domain Overview

Customer Analytics is the systematic examination of customer behavior, purchasing activity, retention, revenue generation, and financial contribution.

The platform implements five connected analytical areas:

| Analytical area | Primary objective | Main measures |
|---|---|---|
| Customer Lifetime Value | Estimate the economic value of a customer over time | CLV, retention, contribution margin |
| RFM Analysis | Understand purchasing behavior | Recency, frequency, monetary value |
| Churn Analysis | Identify customers at risk of leaving | Inactivity, churn risk, retention |
| Customer Segmentation | Group customers by behavioral characteristics | RFM scores, segment membership |
| Customer Profitability | Measure the financial contribution of individual customers | Revenue, operating costs, acquisition cost, net profit |

The five implementations use the same underlying business scenario while applying different engineering approaches.

- Python provides a structured analytical processing engine.
- JavaScript implements an event-driven analytics application.
- C++17 implements a performance-oriented customer analytics engine.
- Java 17 provides an enterprise-oriented domain and service architecture.
- PostgreSQL provides persistent relational storage, integrity enforcement, analytical functions, and reporting.

## 2. Customer Analytics Domain Model

The central business relationship is:

Customer
    |
    +-- Acquisition
    |
    +-- Transactions
    |       |
    |       +-- Transaction Items
    |               |
    |               +-- Products
    |
    +-- Service Costs
    |
    +-- RFM Assessment
    |
    +-- Customer Segment
    |
    +-- Churn Assessment
    |
    +-- Lifetime Value
    |
    +-- Profitability
    |
    +-- Retention Status

Each analytical result represents a different aspect of customer behavior. They should not be treated as interchangeable measures.

For example, a customer can have high historical revenue but low predicted lifetime value because of declining retention. Another customer can have low current revenue but high growth potential because of recent acquisition and increasing purchase frequency.

The platform separates transaction facts, customer master information, analytical policies, and calculated results.

## 3. Customer Lifetime Value

### 3.1 Definition

Customer Lifetime Value estimates the economic contribution expected from a customer over a defined future period.

CLV supports:

- Customer acquisition decisions.
- Retention investment decisions.
- Customer profitability comparisons.
- Marketing expenditure allocation.
- Long-term revenue forecasting.
- Customer portfolio valuation.

Historical revenue alone is not CLV. Historical revenue records past purchases, whereas CLV estimates future economic contribution.

### 3.2 Discounted CLV

The implementations use a retention-weighted discounted contribution model.

\[
CLV=\sum_{t=1}^{T}
\frac{M_t \times S_t}{(1+d)^t}
\]

Where:

- \(M_t\) = expected annual contribution margin.
- \(S_t\) = probability of surviving as a customer until period \(t\).
- \(d\) = annual discount rate.
- \(T\) = forecast horizon.

Under a constant annual retention assumption:

\[
S_t=r^t
\]

Therefore:

\[
CLV=\sum_{t=1}^{T}
\frac{M \times r^t}{(1+d)^t}
\]

Where \(r\) represents annual retention probability.

### 3.3 Calculation Example

Assume:

| Parameter | Value |
|---|---:|
| Annual contribution margin | 1,000 |
| Annual retention probability | 0.80 |
| Discount rate | 0.10 |
| Forecast horizon | 5 years |

The expected contribution decreases as the probability of retaining the customer decreases.

Each future contribution is discounted before being included in CLV.

### 3.4 Implementation Decisions

Python uses `Decimal` for financial calculations and validates the forecast horizon and retention rate.

JavaScript uses numeric calculations and explicit validation before performing discounted forecasting.

C++17 uses double-precision arithmetic and separates CLV calculation from customer profitability.

Java 17 uses `BigDecimal` with explicit rounding rules for financial precision.

PostgreSQL implements `calculate_customer_clv()` as an immutable database function.

### 3.5 Limitations

The implemented CLV model assumes:

- Constant annual retention.
- A defined annual contribution margin.
- A fixed discount rate.
- A bounded forecasting horizon.
- No explicit customer expansion or contraction model.

It does not represent a fully calibrated probabilistic customer valuation model.

A production CLV model should consider changing purchase behavior, product adoption, pricing, service costs, cross-selling, refunds, and customer-specific retention patterns.

## 4. RFM Analysis

### 4.1 Definition

RFM is a behavioral segmentation technique based on three purchasing characteristics.

| Measure | Definition | Interpretation |
|---|---|---|
| Recency | Days since the most recent purchase | How recently the customer purchased |
| Frequency | Number of completed transactions | How frequently the customer purchases |
| Monetary | Total purchase revenue | How much the customer spends |

RFM helps identify behavioral differences without requiring a complex predictive model.

### 4.2 Recency

\[
R = D_{\text{analysis}}-D_{\text{last purchase}}
\]

A smaller recency value represents more recent purchasing activity.

A customer who purchased two days ago has greater recency performance than a customer whose last purchase occurred several months earlier.

### 4.3 Frequency

\[
F=\text{Count of completed transactions}
\]

Frequency measures transaction occurrence, not the number of individual products purchased.

Ten units purchased in one transaction represent one transaction for the implemented frequency calculation.

### 4.4 Monetary Value

\[
M=\sum_{i=1}^{n}Revenue_i
\]

Monetary value represents accumulated completed transaction revenue.

It is not equivalent to net profit because product costs, service costs, and acquisition expenses are not deducted.

### 4.5 RFM Scoring

Each dimension receives a score between 1 and 5.

- Recency uses reverse ordering because lower inactivity is preferable.
- Frequency uses ascending ordering because more transactions are preferable.
- Monetary value uses ascending ordering because greater spending is preferable.

The combined score is:

\[
RFMScore=100R+10F+M
\]

For example:

\[
R=5,\quad F=4,\quad M=5
\]

\[
RFMScore=545
\]

The implementation assigns equal values the same score.

The Python, JavaScript, C++, and Java implementations use deterministic ordinal scoring over distinct values. PostgreSQL uses window functions and percentile ranking. Their exact scores may differ because their ranking algorithms are not identical.

### 4.6 Customer Segmentation

The implementations support the following behavioral categories.

| Segment | Behavioral interpretation |
|---|---|
| Champions | Recent, frequent, high-spending customers |
| Loyal Customers | Customers with strong repeat-purchase behavior |
| Potential Loyalists | Recent customers showing developing loyalty |
| New Customers | Recently acquired purchasing customers |
| At Risk | Previously engaged customers showing inactivity |
| Cannot Lose Them | Historically valuable customers with declining activity |
| Hibernating | Customers exceeding the inactivity threshold |
| Promising | Recently active customers with developing purchase behavior |
| Needs Attention | Customers requiring further behavioral investigation |

Segmentation rules are hierarchical. The first matching rule determines the assigned segment.

A customer without transactions receives an inactivity-based classification rather than being treated as an active customer.

## 5. Churn Analysis

### 5.1 Definition

Customer churn occurs when a customer stops purchasing or otherwise terminates an established commercial relationship.

Churn analysis identifies customers whose observed behavior indicates an increased risk of departure.

The distinction between inactivity and actual churn is important.

A customer may not purchase for several months because of seasonal demand, contract renewal cycles, or product replacement intervals. Such inactivity does not automatically establish that the relationship has ended.

### 5.2 Implemented Risk Model

The implementations use a transparent rule-based heuristic.

For customers with previous transactions:

\[
P_{\text{churn}}=
\min(0.99,\ 0.10+I+F)
\]

Where:

\[
I=\min\left(0.70,\frac{Recency}{2D}\right)
\]

And the frequency adjustment is:

\[
F=
\begin{cases}
0.20 & \text{if frequency}=1\\
0.10 & \text{if frequency}=2\\
0 & \text{otherwise}
\end{cases}
\]

Here, \(D\) is the configured inactivity threshold.

Customers without purchases receive a separate high-risk value.

### 5.3 Churn Categories

| Probability | Classification |
|---|---|
| Below 0.40 | Low |
| 0.40 to below 0.70 | Medium |
| 0.70 or above | High |

These thresholds are configurable in the Java and PostgreSQL implementations.

The resulting value is a heuristic risk indicator. It is not a statistically calibrated probability.

### 5.4 Operational Interpretation

- Low-risk customers generally require routine engagement.
- Medium-risk customers may require behavioral investigation.
- High-risk customers may qualify for retention campaigns.
- Customers with no purchase history require acquisition or onboarding analysis rather than conventional repeat-purchase retention analysis.

The model should not automatically trigger expensive discounts without considering customer profitability and expected retention benefit.

## 6. Customer Profitability

### 6.1 Revenue

Revenue represents the value of completed customer transactions after discounts.

\[
Revenue=\sum TransactionRevenue
\]

### 6.2 Product Cost

Product cost represents the direct cost of goods or services supplied to the customer.

\[
COGS=\sum Quantity_i \times UnitCost_i
\]

### 6.3 Service Cost

Service cost captures expenses attributable to customer support, account management, or other customer-specific operational activities.

### 6.4 Gross Profit

\[
GrossProfit=Revenue-COGS-ServiceCost
\]

### 6.5 Net Customer Profit

\[
NetProfit=GrossProfit-AcquisitionCost
\]

Acquisition cost is deducted once at the customer level.

This is a simplified customer contribution measure, not a complete accounting profit calculation. Shared corporate overhead, taxes, financing costs, and other indirect expenses are not included.

### 6.6 Profit Margin

\[
ProfitMargin=
\frac{GrossProfit}{Revenue}\times100
\]

When revenue is zero, the implementations return zero rather than attempting division by zero.

### 6.7 Average Order Value

\[
AOV=
\frac{TotalRevenue}{TransactionCount}
\]

Customers without completed transactions receive an AOV of zero.

### 6.8 Business Interpretation

Revenue and profitability can produce different customer rankings.

For example, a customer generating substantial revenue may also require significant service expenditure. A smaller customer may provide a higher net contribution because servicing costs are lower.

Consequently, revenue-based segmentation should not independently determine customer investment decisions.

## 7. Acquisition Cohort Analysis

A cohort is a group of customers sharing a defined acquisition characteristic.

The implementations use acquisition month as the principal cohort dimension.

For example:

| Customer | Acquisition date | Cohort |
|---|---|---|
| C001 | January 2025 | January 2025 |
| C002 | March 2025 | March 2025 |
| C003 | June 2025 | June 2025 |
| C004 | January 2026 | January 2026 |

Cohort analysis helps compare customer groups acquired during different periods.

The implemented metrics include:

- Acquired customer count.
- Total cohort revenue.
- Revenue per acquired customer.
- Acquisition-channel comparisons.

Revenue per acquired customer is calculated as:

\[
RevenuePerCustomer=
\frac{CohortRevenue}{AcquiredCustomers}
\]

This measure does not establish customer retention by itself.

A complete cohort-retention analysis would additionally compare the number of customers purchasing in successive periods against the original cohort size.

## 8. Python Implementation

### 8.1 Architecture

The Python application uses an object-oriented analytical engine.

| Component | Responsibility |
|---|---|
| `Customer` | Customer identity and acquisition information |
| `Transaction` | Transaction-level financial information |
| `RFMResult` | Behavioral assessment |
| `CustomerMetrics` | Profitability and churn results |
| `CustomerAnalytics` | Analytical processing and reporting |

### 8.2 Technical Mechanisms

The implementation uses:

- Dataclasses for structured domain objects.
- Enums for controlled segment and churn classifications.
- Dictionaries for customer and transaction indexing.
- Sets and collections for aggregation.
- `Decimal` for financial calculations.
- Exceptions for input validation.
- CSV for profitability export.
- JSON for analytical report export.
- Assertions for reconciliation checks.

Transactions are indexed by customer during initialization.

This avoids repeatedly scanning the entire transaction collection for every customer.

If there are \(C\) customers and \(T\) transactions, initial indexing requires approximately \(O(T)\) work.

Sorting customer transaction histories requires additional processing based on the distribution of transactions across customers.

### 8.3 Output Files

The application creates:

- `customer_analytics_output/customer_analytics_report.json`
- `customer_analytics_output/customer_profitability.csv`

The JSON output contains customer-level RFM, profitability, CLV, churn, cohort, and segment information.

The CSV output supports further financial analysis.

## 9. JavaScript Implementation

### 9.1 Event-Driven Architecture

The JavaScript implementation uses Node.js and `EventEmitter`.

Its main components are:

| Component | Responsibility |
|---|---|
| `Customer` | Validated customer object |
| `Transaction` | Validated transaction object |
| `CustomerRepository` | Customer and transaction storage |
| `AnalyticsPolicy` | Analytics configuration |
| `CustomerAnalyticsEngine` | Analytical calculations |
| `AnalyticsApplication` | Application execution and persistence |

### 9.2 Event Processing

The engine publishes two significant events:

- `rfm:calculated`
- `report:generated`

This separates analytical computation from application-level notification.

Other application components can subscribe to these events without changing the underlying calculation logic.

### 9.3 Asynchronous File Handling

The application uses asynchronous Node.js file operations.

Report persistence follows this sequence:

1. Create the output directory.
2. Serialize the analytical report.
3. Write the report to a temporary file.
4. Rename the temporary file to the final report path.

The temporary-file approach reduces the likelihood of exposing a partially written report under the final filename.

It is not a complete crash-safe database transaction and does not replace durable transactional storage.

### 9.4 Data Structures

`Map` provides customer and transaction lookup.

Arrays hold individual customer transaction histories.

`Object.freeze()` protects individual domain objects against ordinary property modification.

The repository validates duplicate identifiers and transaction references before accepting new records.

## 10. C++17 Implementation

### 10.1 Engineering Design

The C++ implementation emphasizes explicit domain structures, efficient containers, and analytical separation.

| Component | Responsibility |
|---|---|
| `Customer` | Customer master data |
| `Transaction` | Transaction data |
| `RFM` | Behavioral metrics |
| `CustomerProfitability` | Financial assessment |
| `GovernancePolicy` | Analytical thresholds |
| `CustomerRepository` | Customer and transaction storage |
| `CustomerGovernanceEngine` | Analytical calculations |

### 10.2 STL Usage

The implementation uses:

- `unordered_map` for customer indexing.
- `vector` for transaction histories.
- `map` for ordered analytical reporting.
- `set` for duplicate transaction identification.
- `sort` and `unique` for distinct-value scoring.
- `lower_bound` for ordered score lookup.
- `accumulate` for revenue reconciliation.
- `max_element` for recent transaction selection.

### 10.3 Performance Characteristics

Customer indexing provides average constant-time lookup.

Transaction insertion is average constant time for identifier membership checks, excluding container growth.

Sorting each customer's transactions is unnecessary for the supplied analytical calculations because the most recent transaction is selected with `max_element`.

RFM scoring sorts distinct values. The overall scoring workload is approximately \(O(C\log C)\) after transaction aggregation.

The engine returns profitability records ordered by net profit.

### 10.4 Numeric Precision

The implementation uses `double` for its analytical calculations.

For financial applications requiring exact decimal arithmetic, integer minor currency units or an appropriate decimal arithmetic library should replace binary floating-point financial calculations.

The supplied program validates numerical inputs and checks aggregate revenue within a defined tolerance.

## 11. Java 17 Implementation

### 11.1 Enterprise Architecture

The Java implementation separates domain modeling, persistence responsibilities, analytical services, policy evaluation, and reporting.

| Component | Responsibility |
|---|---|
| `Customer` | Immutable customer record |
| `Transaction` | Immutable transaction record |
| `AnalyticsPolicy` | Validated analytics configuration |
| `CustomerRepository` | Customer and transaction persistence abstraction |
| `CustomerScoringPolicy` | Segment classification contract |
| `DefaultScoringPolicy` | Default segmentation rules |
| `CustomerAnalyticsService` | CLV, RFM, churn, and profitability |
| `ReportingService` | Enterprise reporting |

### 11.2 Records and Immutable Data

Java records provide concise immutable domain types.

The repository controls insertion and validates transaction relationships.

The service layer receives a scoring-policy interface rather than hardcoding all classification decisions into repository operations.

This separation makes scoring behavior easier to replace without changing customer storage.

### 11.3 Financial Calculations

`BigDecimal` provides explicit decimal arithmetic.

`MathContext` controls calculation precision.

`RoundingMode.HALF_UP` provides an explicit rounding strategy.

The implementation avoids using binary floating-point values for customer financial calculations.

### 11.4 Stream Processing

Java streams support:

- Customer report generation.
- Transaction revenue aggregation.
- Cohort grouping.
- Profitability sorting.
- Customer-level metric transformation.

The repository returns immutable collection snapshots where appropriate.

The supplied implementation is an in-memory enterprise-oriented model, not a production database integration.

## 12. PostgreSQL Database Architecture

### 12.1 Relational Schema

The PostgreSQL implementation separates transactional and analytical information.

| Table | Purpose |
|---|---|
| `customers` | Customer master information |
| `products` | Product and standard cost information |
| `customer_transactions` | Transaction headers |
| `transaction_items` | Product-level transaction details |
| `customer_service_costs` | Customer service expenses |
| `analytics_policy` | Configurable analytical policies |
| `analytics_jobs` | Analytics execution history |
| `customer_rfm` | RFM snapshots |
| `customer_churn` | Churn assessments |
| `customer_lifetime_values` | CLV calculations |
| `customer_profitability` | Financial results |

### 12.2 Referential Integrity

Primary keys identify individual records.

Foreign keys preserve relationships between customers, transactions, products, and analytical snapshots.

Unique constraints prevent duplicate external customer and transaction identifiers.

Check constraints reject invalid financial values and out-of-range scores.

The transaction-date trigger prevents transactions from preceding customer acquisition.

### 12.3 Analytical Snapshots

Analytical results are associated with an analytics job.

This design allows multiple assessments of the same customer over different analysis dates.

A historical snapshot can therefore be retained rather than overwritten by every subsequent analytical execution.

The `job_id` field connects each RFM, churn, CLV, and profitability result to the corresponding execution.

### 12.4 Window Functions

The analytics procedure uses PostgreSQL window functions to calculate behavioral ranking.

`PERCENT_RANK()` determines the relative position of customer observations.

The resulting scores are constrained to the range of 1 through 5.

This allows customer scoring to be performed within the database rather than requiring every transaction to be exported to an external processing application.

### 12.5 Common Table Expressions

The analytics procedure uses CTEs to separate raw customer behavior from the scoring operation.

The first stage calculates:

- Recency.
- Frequency.
- Monetary value.

The second stage derives RFM scores.

The final stage applies customer classification rules.

This separation makes the analytical calculation easier to inspect and maintain.

### 12.6 Views

`transaction_financials` consolidates transaction headers and transaction details.

`customer_financial_summary` aggregates customer revenue, product cost, service cost, gross profit, and net profit.

Views reduce repeated query complexity and establish consistent financial calculation logic.

### 12.7 Stored Functions and Procedures

The database includes:

| Function or procedure | Purpose |
|---|---|
| `calculate_customer_clv()` | Discounted customer contribution forecasting |
| `estimate_customer_churn()` | Rule-based churn estimation |
| `classify_customer_segment()` | RFM segment classification |
| `run_customer_analytics()` | Complete analytical snapshot generation |
| `get_customer_analytics_report()` | Reusable customer analytics reporting |

The main procedure processes customer analytics as a database transaction.

If a statement fails, the calling transaction can be rolled back rather than retaining an incomplete set of analytical snapshots.

### 12.8 Indexing

Indexes support common analytical access patterns.

Examples include:

- Customer acquisition date.
- Customer transaction date.
- Transaction-to-item relationships.
- RFM segment retrieval.
- Customer churn classification.
- Customer CLV ranking.
- Customer profitability ranking.

The indexes are designed around filtering, joins, and ordering operations.

Additional indexes should be introduced only after examining actual execution plans and workload characteristics.

## 13. Sample Business Scenario

The implementations use seven customers and ten completed transactions.

The analysis date is 8 December 2026.

| Customer | Acquisition date | Transactions | Behavioral situation |
|---|---|---:|---|
| C001 | 10 January 2025 | 3 | High-value repeat purchaser |
| C002 | 15 March 2025 | 2 | Recent repeat purchaser |
| C003 | 20 June 2025 | 2 | Inactive customer |
| C004 | 5 January 2026 | 1 | Recent purchaser |
| C005 | 1 July 2026 | 1 | Recent purchaser |
| C006 | 1 September 2026 | 1 | Older recent-period activity |
| C007 | 1 October 2026 | 0 | Acquired but not converted |

### 13.1 Financial Reconciliation

The sample transaction revenues are:

| Transaction | Revenue |
|---|---:|
| T001 | 1,200 |
| T002 | 1,500 |
| T003 | 1,800 |
| T004 | 900 |
| T005 | 1,100 |
| T006 | 700 |
| T007 | 800 |
| T008 | 500 |
| T009 | 600 |
| T010 | 450 |
| **Total** | **9,550** |

The source implementations validate the total revenue against 9,550.

The PostgreSQL transaction details also reconcile to this amount.

### 13.2 Analytical Interpretation

C001 demonstrates high historical purchasing activity and recent engagement.

C002 demonstrates repeat purchasing and recent activity.

C003 demonstrates a declining relationship because the last recorded transaction is outside the 90-day inactivity threshold.

C007 has no purchase history and requires acquisition-conversion analysis rather than ordinary repeat-customer retention treatment.

These examples illustrate why customer analytics requires multiple measures instead of relying exclusively on revenue.

## 14. Data Validation and Security

### 14.1 Data Validation

All implementations validate essential customer and transaction information.

Controls include:

- Unique customer identifiers.
- Unique transaction identifiers.
- Valid acquisition dates.
- Valid transaction dates.
- Existing customer references.
- Non-negative monetary amounts.
- Valid retention rates.
- Valid discount rates.
- Valid inactivity thresholds.
- Bounded forecast periods.
- Financial reconciliation.

### 14.2 Financial Integrity

Financial values should use decimal-compatible representations.

Python uses `Decimal`.

Java uses `BigDecimal`.

PostgreSQL uses `NUMERIC`.

The C++ implementation uses `double` for demonstration and identifies its financial precision limitation.

JavaScript uses standard JavaScript numbers and rounds displayed monetary values to two decimal places. This is not a substitute for decimal-safe accounting arithmetic in a production financial system.

### 14.3 Customer Data Protection

Customer information can contain personal data.

Production deployments should implement:

- Role-based access control.
- Least-privilege database permissions.
- Encryption in transit.
- Encryption at rest.
- Secure credential management.
- Restricted analytical exports.
- Data retention controls.
- Access auditing.
- Data minimization.
- Privacy-aware customer identifiers.

The sample records use fictional customers and example email addresses.

The analytical exports avoid unnecessary customer personal information.

### 14.4 Access Separation

A production implementation should distinguish:

| Role | Responsibility |
|---|---|
| Data Engineer | Transaction ingestion and data quality |
| Data Analyst | Analytical processing and reporting |
| Marketing Analyst | Segmentation and retention analysis |
| Finance Analyst | Profitability and CLV validation |
| Database Administrator | Schema, permissions, and performance |
| Compliance Officer | Privacy and data-governance oversight |

Analytical users should not automatically receive permission to modify source transaction records.

## 15. Edge Cases and Failure Handling

| Condition | Expected behavior |
|---|---|
| Customer has no transactions | Zero monetary value and frequency |
| Customer has never purchased | High rule-based churn indicator |
| Customer has zero revenue | Profit margin and AOV return zero |
| Customer has negative acquisition cost | Reject input |
| Customer has a duplicate transaction ID | Reject insertion |
| Transaction predates acquisition | Reject insertion |
| Transaction belongs to an unknown customer | Reject insertion |
| Retention rate exceeds one | Reject CLV calculation |
| Negative discount rate | Reject calculation |
| Invalid forecast period | Reject calculation |
| Customer has negative net profit | Preserve the negative result |
| Transaction has zero revenue | Preserve valid zero-value transaction |
| Database analytics procedure fails | Roll back the execution transaction |

## 16. Performance and Scalability

### 16.1 Processing Complexity

Let:

- \(C\) represent the number of customers.
- \(T\) represent the number of transactions.
- \(K\) represent the number of distinct RFM values.

The major operations have approximate complexities:

| Operation | Expected complexity |
|---|---|
| Customer indexing | \(O(C)\) |
| Transaction indexing | \(O(T)\) |
| Transaction aggregation | \(O(T)\) |
| RFM ranking | \(O(C\log C)\) |
| Customer CLV forecasting | \(O(CY)\) |
| Customer profitability | \(O(T+C)\) |
| Customer report sorting | \(O(C\log C)\) |

Here, \(Y\) is the CLV forecasting horizon.

### 16.2 Scaling Considerations

For larger deployments:

- Process transactions incrementally.
- Partition transaction data by date where justified.
- Maintain customer-level aggregates.
- Use materialized views for frequently accessed summaries.
- Store analytical snapshots by execution date.
- Separate operational and analytical workloads.
- Use batch processing for historical recalculation.
- Monitor query execution plans.
- Avoid unnecessary indexes on frequently updated tables.

### 16.3 Model Governance

Changes to inactivity thresholds, discount rates, churn thresholds, or segmentation rules can change analytical outputs.

These parameters should be versioned.

Historical analytical results should retain the policy identifier used during their calculation.

The PostgreSQL implementation links every analytics job to its policy record.

## 17. Technical Limitations

The implementations are deliberately bounded analytical systems.

| Area | Current limitation |
|---|---|
| CLV | Constant annual retention and contribution assumptions |
| Churn | Rule-based heuristic rather than trained predictive modeling |
| RFM | Relative scoring depends on the analyzed customer population |
| Segmentation | Fixed hierarchical classification rules |
| Profitability | Simplified customer-level cost allocation |
| Cohort analysis | Acquisition-month revenue rather than complete period-by-period retention |
| Python persistence | Local JSON and CSV output |
| JavaScript persistence | Local filesystem report |
| C++ persistence | In-memory analytical execution |
| Java persistence | In-memory repository |
| PostgreSQL | Relational implementation without external ingestion integration |

The four programming-language implementations are independent programs. They do not share runtime storage or communicate with each other.

The PostgreSQL implementation provides the persistent relational model and stored analytical processing.

The numerical outputs of different languages may differ slightly because their financial representations and RFM ranking mechanisms are not identical.

## 18. Execution Requirements

| Deliverable | Runtime | External dependencies |
|---|---|---|
| Python | Python 3.10+ | None |
| JavaScript | Node.js 18+ | None |
| C++17 | C++17 compiler | None |
| Java | Java 17 | None |
| PostgreSQL | PostgreSQL 15+ | None |

### Python

Save the Python implementation as `customer_analytics.py`.

Execute it with Python 3.

It generates the JSON and CSV reports in `customer_analytics_output`.

### JavaScript

Save the JavaScript implementation as `customer_analytics.js`.

Execute it with Node.js.

It generates the JSON report in `customer_analytics_output`.

### C++17

Save the C++ implementation as `customer_analytics.cpp`.

Compile with a C++17-compatible compiler.

Execute the resulting program to display the analytical report.

### Java 17

Save the Java implementation as `CustomerAnalyticsEnterprise.java`.

Compile and execute the public class using Java 17.

### PostgreSQL

Save the SQL implementation as `customer_analytics.sql`.

Execute it against a PostgreSQL database using a role with schema, table, function, procedure, and type creation privileges.

The script creates the `customer_analytics` schema and its analytical objects.

It includes sample records, an analytics execution, reporting queries, and financial reconciliation.

The supplied SQL is intended for a fresh demonstration schema. Repeated execution against an existing populated schema requires a deliberate migration or reset procedure.

## 19. Analytical Terminology

| Term | Meaning |
|---|---|
| Acquisition Cost | Expense associated with acquiring a customer |
| Average Order Value | Average revenue per transaction |
| Churn | Loss or discontinuation of an established customer relationship |
| Cohort | Group of customers sharing an acquisition characteristic |
| Contribution Margin | Revenue remaining after applicable variable costs |
| Customer Lifetime Value | Discounted expected future customer contribution |
| Customer Profitability | Financial contribution attributable to a customer |
| Discount Rate | Rate used to convert future financial contributions into present value |
| Frequency | Number of completed customer transactions |
| Gross Profit | Revenue less applicable product and service costs |
| Monetary Value | Total historical customer transaction revenue |
| Net Customer Profit | Gross profit less customer acquisition cost |
| Recency | Number of days since the most recent purchase |
| Retention Rate | Proportion of customers expected to remain over a defined period |
| RFM | Recency, Frequency, Monetary analysis |
| Segmentation | Classification of customers into meaningful groups |

## 20. Relationship Between the Analytical Dimensions

The five analytical dimensions answer different business questions.

| Business question | Analytical method |
|---|---|
| How much future economic value may a customer generate? | CLV |
| How recently and frequently does a customer purchase? | RFM |
| Which customers may discontinue their relationship? | Churn analysis |
| Which customers exhibit similar purchasing behavior? | Segmentation |
| Which customers contribute the greatest financial value? | Profitability |

Their relationship can be represented as:

Customer Transactions
        |
        +-- RFM Analysis
        |       |
        |       +-- Customer Segments
        |
        +-- Churn Assessment
        |       |
        |       +-- Retention Risk
        |
        +-- Financial Aggregation
        |       |
        |       +-- Customer Profitability
        |       |
        |       +-- Contribution Margin
        |
        +-- Retention Forecast
                |
                +-- Customer Lifetime Value

Together, these dimensions provide a structured view of customer behavior, financial contribution, and future relationship value. 
