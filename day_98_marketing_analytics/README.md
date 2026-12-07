# Marketing Analytics: Campaign Performance, Attribution and Customer Segmentation

## 1. Project Scope

This project implements a marketing analytics system across five programming and database environments.

It evaluates advertising campaigns, measures customer acquisition efficiency, examines conversion funnels, compares marketing channels, attributes conversions to customer interactions, and classifies customers according to purchasing behaviour.

The implementations use a common business scenario: an organization operates Search, Social, Email, Display and Affiliate campaigns.

The system measures:

- Customer Acquisition Cost (CAC)
- Return on Advertising Spend (ROAS)
- Click-Through Rate (CTR)
- Conversion Rate
- Cost Per Click (CPC)
- Cost Per Acquisition (CPA)
- Marketing revenue and profit
- First-touch, last-touch and linear attribution
- Customer segmentation
- Campaign efficiency and budget utilization

The implementations are independent executable programs. They share domain concepts but use different architectural approaches.

## 2. Marketing Analytics Fundamentals

### 2.1 Campaign measurement

A marketing campaign represents a planned collection of promotional activities with a defined channel, budget, objective and execution period.

Campaign performance is measured through impressions, clicks, conversions, expenditure and revenue.

The conversion funnel is:

Impressions
    |
    v
Clicks
    |
    v
Conversions
    |
    v
Revenue

Each stage measures a different aspect of marketing performance.

### 2.2 Click-Through Rate

CTR measures the percentage of impressions that result in clicks.

Formula:

CTR = (Clicks / Impressions) × 100

Example:

- Impressions: 100,000
- Clicks: 8,000
- CTR: 8%

A higher CTR indicates that a larger proportion of exposed users interact with the advertisement. It does not independently establish campaign profitability or customer quality.

### 2.3 Conversion Rate

Conversion Rate measures the percentage of clicks that produce conversions.

Formula:

Conversion Rate = (Conversions / Clicks) × 100

Example:

- Clicks: 8,000
- Conversions: 480
- Conversion Rate: 6%

CTR measures interaction with an advertisement, whereas conversion rate measures the effectiveness of the subsequent conversion process.

### 2.4 Customer Acquisition Cost

CAC estimates the expenditure required to acquire a customer.

Formula:

CAC = Acquisition Expenditure / New Customers Acquired

Example:

- Acquisition expenditure: ₹100,000
- New customers: 200
- CAC: ₹500

CAC must use expenditure and genuinely new customers from compatible periods and acquisition scopes.

The example implementations use campaign conversions as an illustrative acquisition proxy. In an operational business, repeat purchases must not be counted as new customer acquisitions.

Blended CAC includes the complete acquisition expenditure across the selected channels. Channel-level CAC requires reliable channel attribution and deduplicated new-customer counts.

### 2.5 Return on Advertising Spend

ROAS measures revenue attributed to advertising expenditure.

Formula:

ROAS = Attributed Advertising Revenue / Advertising Spend

Example:

- Advertising expenditure: ₹20,000
- Attributed revenue: ₹120,000
- ROAS: 6.0

A ROAS of 6 means that each monetary unit spent generated six monetary units of attributed revenue.

ROAS is not the same as profit or return on investment. Product costs, operating expenses, discounts, taxes and fulfilment costs may substantially change actual profitability.

### 2.6 Cost Per Click

CPC measures the average expenditure associated with an advertising click.

CPC = Advertising Spend / Clicks

### 2.7 Cost Per Acquisition

CPA measures the average advertising expenditure associated with a recorded conversion.

CPA = Advertising Spend / Conversions

CPA and CAC are not automatically equivalent. A conversion may represent a purchase, registration, enquiry or another action rather than a newly acquired customer.

## 3. Campaign Analysis

Campaign analysis compares performance across channels and objectives.

The example dataset contains:

| Campaign | Channel | Spend | Clicks | Conversions | Revenue |
|---|---|---:|---:|---:|---:|
| C001 | Search | 20,000 | 8,000 | 480 | 120,000 |
| C002 | Social | 30,000 | 6,000 | 180 | 75,000 |
| C003 | Email | 5,000 | 7,500 | 900 | 90,000 |
| C004 | Display | 15,000 | 5,000 | 250 | 60,000 |
| C005 | Affiliate | 12,000 | 4,000 | 320 | 72,000 |

The campaign records provide a consistent basis for comparing advertising efficiency.

### 3.1 Portfolio measurement

Portfolio analysis aggregates campaign expenditure, revenue, impressions, clicks and conversions.

Aggregate CTR:

Total Clicks / Total Impressions × 100

Aggregate Conversion Rate:

Total Conversions / Total Clicks × 100

Portfolio ROAS:

Total Revenue / Total Advertising Spend

These calculations use aggregated numerators and denominators. Averaging individual campaign percentages would produce a different result when campaign sizes differ.

### 3.2 Campaign ranking

The implementations rank campaigns primarily by ROAS and use profit as a secondary ranking criterion.

A campaign with a higher ROAS may still produce less absolute revenue than a larger campaign.

Consequently, ranking decisions should consider:

- ROAS
- Absolute profit
- Conversion volume
- CAC and CPA
- Available budget
- Campaign objectives
- Customer retention and lifetime value

The recommendation categories in the source files are illustrative decision rules, not universal industry benchmarks.

## 4. Attribution Analysis

Attribution assigns conversion credit to marketing interactions that occur during a customer's journey.

A customer may encounter advertisements through several channels before purchasing.

Example:

Search Advertisement
    |
    v
Social Advertisement
    |
    v
Email Interaction
    |
    v
Purchase

Attribution models provide different interpretations of the same journey.

### 4.1 First-touch attribution

First-touch attribution assigns all conversion credit to the earliest eligible recorded interaction.

It is useful for examining initial customer discovery and acquisition channels.

### 4.2 Last-touch attribution

Last-touch attribution assigns all conversion credit to the latest eligible recorded interaction before conversion.

It is useful for identifying interactions immediately preceding recorded purchases.

It can understate the contribution of earlier awareness and consideration activities.

### 4.3 Linear attribution

Linear attribution distributes conversion credit equally across eligible recorded interactions.

For a journey with four eligible touchpoints:

Credit per touchpoint = 1 / 4 = 0.25

Each touchpoint receives 25% of the conversion credit.

### 4.4 Attribution limitations

These models are deterministic allocation methods. They do not establish causal advertising impact.

Their results depend on:

- Touchpoint collection quality
- Customer identity resolution
- Conversion timestamps
- Attribution windows
- Duplicate event handling
- Cross-device tracking
- Offline interactions
- Consent and privacy restrictions

The implementations use a single-conversion customer journey for demonstration. Production attribution must support multiple purchases, conversion reversals, explicit attribution windows and identity reconciliation.

## 5. Customer Segmentation

Customer segmentation divides a customer population into groups with similar characteristics.

The implementations use four rule-based segments.

| Segment | Classification |
|---|---|
| High Value | Lifetime value of at least 50,000, with recent purchase activity |
| Regular | Existing customer who does not meet the high-value threshold |
| New | Customer without recorded purchases |
| Inactive | More than 180 days since the last purchase |

The inactive rule takes precedence over the high-value rule.

The classification mechanism is useful for identifying differences in customer purchasing behaviour.

### 5.1 Lifetime Value

Customer Lifetime Value (CLV or LTV) estimates the economic value associated with a customer relationship.

The implementations use recorded lifetime value as an input rather than constructing a predictive CLV model.

A production implementation may incorporate:

- Historical purchasing frequency
- Average order value
- Gross margin
- Retention probability
- Expected customer lifespan
- Discounted future cash flows

### 5.2 Practical applications

High-value customers may receive retention campaigns and loyalty benefits.

Regular customers may receive cross-selling and repeat-purchase campaigns.

New customers may receive onboarding and product education.

Inactive customers may receive reactivation campaigns.

Segmentation should be periodically refreshed because customer behaviour changes over time.

## 6. Python Implementation

The Python implementation provides a repository-independent campaign simulation and reporting workflow.

### 6.1 Architecture

The main components are:

| Component | Responsibility |
|---|---|
| Campaign | Stores and validates campaign data |
| Customer | Stores customer information |
| Touchpoint | Records marketing interactions |
| CampaignMetrics | Stores calculated performance indicators |
| Marketing functions | Perform measurement and analysis |
| Export functions | Produce structured reports |

### 6.2 Implemented mechanisms

The script uses:

- Dataclasses for structured domain records.
- Enums for channels and customer segments.
- Lists for campaign, customer and interaction collections.
- Dictionaries for aggregation and reporting.
- Sets for duplicate identifier validation.
- Functions for financial and performance calculations.
- Exceptions for invalid records.
- CSV and JSON for report export.
- Logging for operational visibility.
- Assertions for basic correctness checks.

The campaign calculation functions handle zero denominators without raising division errors.

Campaign validation rejects negative financial values, impossible funnel counts and duplicate campaign identifiers.

### 6.3 Output files

Execution creates a `marketing_output` directory containing:

- `marketing_report.json`
- `campaign_metrics.csv`

The JSON report contains portfolio metrics, campaign results and campaign recommendations.

The CSV report provides tabular campaign measurements suitable for further analysis.

### 6.4 Execution

Requires Python 3.10 or later.

Run:

`python marketing_analytics.py`

No third-party Python packages are required.

## 7. JavaScript Implementation

The JavaScript implementation uses an event-driven architecture suitable for applications that receive campaign and customer events asynchronously.

### 7.1 Architecture

`MarketingAnalytics` extends Node.js `EventEmitter`.

It maintains private Maps for campaigns, customers, touchpoints and calculated results.

The system publishes events when:

- Campaigns are registered.
- Customers are registered.
- Touchpoints are recorded.
- Campaigns are analyzed.
- Attribution is calculated.
- Reports are exported.

### 7.2 Asynchronous reporting

The reporting method uses asynchronous filesystem operations.

It writes a temporary report before replacing the destination file.

The temporary-file approach reduces the possibility of leaving a partially written report when an operation fails.

A unique temporary filename also reduces collisions between concurrent executions.

### 7.3 Data structures

| Structure | Purpose |
|---|---|
| Map | Campaign and customer lookup |
| Set | Allowed marketing channels |
| EventEmitter | Event-driven processing |
| Arrays | Customer journeys |
| Frozen objects | Immutable records |
| Promises | Asynchronous file operations |

The implementation avoids third-party npm packages.

### 7.4 Execution

Requires Node.js 18 or later.

Run:

`node marketing_analytics.js`

The application writes its JSON report to `marketing_output`.

## 8. C++17 Implementation

The C++ implementation emphasizes domain modeling, explicit validation and efficient in-memory computation.

### 8.1 Architecture

The `MarketingAnalytics` class encapsulates campaign, customer and touchpoint collections.

The implementation separates:

- Campaign validation
- Customer validation
- Campaign metric calculation
- Portfolio aggregation
- Customer classification
- Attribution evaluation
- Recommendation generation
- Report presentation

### 8.2 Attribution strategies

The program implements three attribution models through an explicit `AttributionModel` enum.

The same customer journeys can be evaluated using different attribution rules without changing the underlying interaction records.

### 8.3 STL usage

| C++ feature | Application |
|---|---|
| `vector` | Campaigns, customers and touchpoints |
| `map` | Aggregated metrics and customer segments |
| `enum class` | Channels, segments and attribution models |
| `find_if` | Record lookup and validation |
| `any_of` | Duplicate conversion detection |
| `sort` | Campaign ranking and journey ordering |
| `copy_if` | Eligible touchpoint selection |
| Exceptions | Validation and runtime failures |

The implementation uses the standard library exclusively.

### 8.4 Performance considerations

Campaign aggregation is linear in the number of campaigns.

Customer segmentation is linear in the number of customers.

Attribution groups and sorts customer interactions. For a customer with \(t\) touchpoints, sorting requires \(O(t \log t)\) time.

The current implementation performs linear existence checks for certain records. A production implementation with large datasets would benefit from indexed lookup structures.

### 8.5 Execution

Compile:

`g++ -std=c++17 -O2 -Wall -Wextra -pedantic marketing_analytics.cpp -o marketing_analytics`

Run:

`./marketing_analytics`

On Windows:

`marketing_analytics.exe`

## 9. Java 17 Implementation

The Java implementation uses an enterprise-oriented service architecture with explicit domain types and interchangeable attribution strategies.

### 9.1 Domain modeling

Java records represent immutable business data.

The main records are:

- Campaign
- Customer
- Touchpoint
- CampaignMetrics
- PortfolioMetrics
- CampaignReport

The `MarketingService` manages campaign registration, customer registration, touchpoint recording, segmentation and reporting.

### 9.2 Strategy pattern

`AttributionStrategy` defines a common attribution interface.

Three implementations provide:

- FirstTouchAttribution
- LastTouchAttribution
- LinearAttribution

This separates attribution policy from campaign data management.

A new attribution model can be implemented without modifying the core campaign calculation service.

### 9.3 Collections and immutability

The implementation uses:

- LinkedHashMap for predictable campaign ordering.
- HashMap for customer journey lookup.
- EnumMap for customer segmentation.
- Streams for reporting and ranking.
- Immutable records for domain data.
- Unmodifiable maps for attribution results.

### 9.4 Enterprise considerations

The service separates data validation from performance calculations.

It rejects duplicate campaign identifiers, duplicate customer identifiers, unknown customer references, unknown campaigns and repeated conversion events.

The implementation is an in-memory service model. A production enterprise application would add persistent storage, transaction boundaries, access controls, audit events and concurrent update handling.

### 9.5 Execution

Requires Java 17.

Compile:

`javac MarketingGovernance.java`

Run:

`java MarketingGovernance`

No third-party dependencies are required.

## 10. PostgreSQL Database Implementation

The PostgreSQL implementation provides a relational model for persistent marketing analytics.

### 10.1 Database relationships

The principal data relationships are:

Organization
    |
    +---- Marketing Teams
    |         |
    |         +---- Marketing Users
    |
    +---- Campaigns
    |         |
    |         +---- Daily Performance
    |         |
    |         +---- Experiments
    |
    +---- Customers
              |
              +---- Segment Assignments
              |
              +---- Touchpoints
              |
              +---- Conversion Events
                         |
                         +---- Attribution Results

### 10.2 Relational entities

| Table | Purpose |
|---|---|
| organization | Business organization |
| marketing_team | Marketing departments or teams |
| marketing_user | Marketing personnel and roles |
| campaign | Campaign configuration and budget |
| campaign_daily_performance | Daily campaign measurements |
| customer | Customer records |
| customer_segment_assignment | Historical customer classifications |
| customer_touchpoint | Recorded customer interactions |
| conversion_event | Conversion and revenue records |
| attribution_result | Allocated conversion credit |
| campaign_experiment | Experiment configuration |

### 10.3 Referential integrity

Primary keys uniquely identify records.

Foreign keys enforce valid relationships between organizations, campaigns, customers and their associated records.

Unique constraints prevent duplicate campaign codes, customer references, daily campaign measurements and conversion order references.

Check constraints reject invalid campaign counts, negative expenditure, impossible dates and invalid financial values.

### 10.4 SQL functions

The database includes functions for:

- CTR
- Conversion Rate
- CPC
- CPA
- ROAS
- Customer classification
- Attribution calculation

The calculation functions return zero when a denominator is zero.

This prevents division-by-zero errors in ordinary reporting queries.

### 10.5 Stored procedure

`refresh_customer_segments` refreshes the current customer segment assignments for an organization.

Historical assignments are retained by setting their validity end timestamp.

A partial unique index ensures that a customer has at most one current segment assignment.

### 10.6 Trigger

`trg_validate_performance_date` verifies that recorded daily campaign performance falls within the campaign's scheduled start and end dates.

This enforcement occurs at the database level rather than relying exclusively on application validation.

### 10.7 Views

`campaign_analytics` aggregates daily performance into campaign-level metrics.

`channel_performance` aggregates campaign measurements by marketing channel.

These views simplify reporting and reduce duplicated calculation logic across queries.

### 10.8 Indexing

The database indexes campaign identifiers, campaign dates, performance dates, customer identifiers, customer journeys and conversion timestamps.

The indexes support frequent joins, filtering and time-based retrieval.

Indexes increase storage requirements and write overhead. Additional indexes should be introduced only when query patterns justify them.

### 10.9 Execution

Run the SQL script using PostgreSQL:

`psql -U postgres -d marketing_db -f marketing_analytics.sql`

The database user must have permission to create schemas, tables, functions, procedures and triggers.

The script creates the `marketing` schema and sample records.

## 11. Marketing Metric Distinctions

Several measurements are related but should not be treated as interchangeable.

| Metric | Measures | Primary denominator |
|---|---|---|
| CTR | Advertisement interaction | Impressions |
| Conversion Rate | Click-to-conversion effectiveness | Clicks |
| CPC | Cost of a click | Clicks |
| CPA | Cost of a conversion | Conversions |
| CAC | Cost of acquiring a new customer | New customers |
| ROAS | Advertising revenue efficiency | Advertising spend |
| Profit | Revenue less applicable costs | No fixed denominator |
| LTV | Customer economic value | Customer relationship |

A campaign can achieve a high CTR while generating few conversions.

A campaign can achieve a high ROAS while generating low absolute profit.

A campaign can generate many conversions while acquiring relatively few genuinely new customers.

Correct interpretation requires examining several metrics together.

## 12. Data Quality and Edge Cases

The implementations address common data quality problems.

| Condition | Treatment |
|---|---|
| Zero impressions | CTR returns zero |
| Zero clicks | Conversion Rate and CPC return zero |
| Zero conversions | CPA returns zero |
| Zero advertising spend | ROAS returns zero |
| Negative expenditure | Rejected |
| Clicks exceed impressions | Rejected |
| Conversions exceed clicks | Rejected |
| Duplicate campaign identifiers | Rejected |
| Unknown customer | Touchpoint rejected |
| Unknown campaign | Touchpoint rejected |
| Duplicate conversion | Rejected |
| Customer without purchases | Classified as new |
| Old purchase activity | Classified as inactive |

Zero-valued metrics should not be interpreted as evidence of good performance. They can indicate missing tracking data or an inactive campaign.

## 13. Security and Operational Considerations

A production marketing analytics system should implement:

- Role-based access to campaign and customer information.
- Parameterized SQL queries.
- Restricted database permissions.
- Encryption in transit and at rest.
- Secure handling of customer identifiers.
- Consent-based interaction tracking.
- Data retention and deletion policies.
- Audit trails for campaign and financial changes.
- Input validation at application and database levels.
- Monitoring of failed data imports.
- Duplicate event detection and idempotent ingestion.

Customer segmentation should not rely on sensitive personal attributes without a valid legal basis.

Campaign exports should avoid unnecessary personal information.

Marketing analytics should follow applicable privacy and data-protection requirements.

## 14. Performance and Scalability

The source implementations demonstrate in-memory analytical processing. The PostgreSQL implementation provides a persistent relational model.

For larger datasets, the architecture should distinguish event ingestion from analytical reporting.

A practical processing flow is:

Campaign Platforms
       |
       v
Event Collection
       |
       v
Data Validation
       |
       v
Persistent Storage
       |
       v
Aggregation and Attribution
       |
       v
Marketing Reports

Performance improvements may include:

- Batch insertion of daily performance records.
- Indexed timestamp-based event retrieval.
- Incremental aggregation.
- Partitioning large touchpoint tables by date.
- Materialized reporting views.
- Background attribution processing.
- Caching frequently requested campaign metrics.
- Retention policies for old event data.

For financial accuracy, currency values should use fixed-precision decimal representations rather than binary floating-point calculations in production financial reporting.

## 15. Implementation Comparison

| Implementation | Main engineering perspective | Primary output |
|---|---|---|
| Python | Analytical simulation and reporting | CSV and JSON |
| JavaScript | Event-driven campaign processing | Asynchronous JSON report |
| C++17 | In-memory analytics engine | Ranked console report |
| Java 17 | Enterprise service and strategy architecture | Structured performance reports |
| PostgreSQL | Persistent relational analytics | Views, functions and SQL reports |

The implementations intentionally use different structures and processing approaches.

Python emphasizes analytical productivity.

JavaScript emphasizes event-driven processing and asynchronous operations.

C++ emphasizes explicit domain modeling and efficient collection processing.

Java emphasizes service boundaries, immutable domain records and interchangeable business strategies.

PostgreSQL emphasizes persistence, relational integrity, reusable calculations and database-level validation.

## 16. Important Limitations

The sample implementations use deterministic rules and illustrative campaign data.

They do not implement:

- Statistical significance testing.
- Predictive customer lifetime value.
- Probabilistic attribution.
- Incrementality measurement.
- Multi-touch identity resolution.
- Real-time advertising platform integrations.
- Automated budget allocation.
- Fraud detection.
- Cross-device identity matching.
- Full financial reconciliation.

The campaign recommendation thresholds are demonstration rules rather than statistically validated decisions.

Attribution credit is an accounting allocation of observed conversions, not proof that an advertisement caused a purchase.

The CAC examples use recorded campaign conversions as a simplified acquisition proxy. Production CAC calculations require verified new-customer counts and a clearly defined expenditure scope.

These distinctions are essential when translating analytical measurements into actual marketing and budget decisions.
