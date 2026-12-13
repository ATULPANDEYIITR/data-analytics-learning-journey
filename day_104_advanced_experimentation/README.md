# Time Series Analytics Engine

## 1. Problem Statement

Time series analytics is the process of analyzing observations collected sequentially over time to identify patterns, relationships, changes, and statistical properties.

This project implements a time series analytics engine in five independent programming environments:

1. Python 3
2. JavaScript (Node.js)
3. C++17
4. Java 17
5. PostgreSQL

Every implementation analyzes the same underlying dataset and provides consistent analytical outputs.

### Analytical objectives

| Component | Objective |
|---|---|
| Trend | Identify long-term increasing or decreasing behavior |
| Seasonality | Identify repeating patterns at a specified period |
| Cycles | Examine persistence and possible recurring behavior |
| Stationarity | Examine stability of first-difference statistics |
| Autocorrelation | Measure relationships between observations at different lags |
| Decomposition | Separate observations into trend, seasonal, and remainder components |

## 2. Input Data Format

All implementations use CSV input with two required columns:

- `timestamp`: Observation timestamp.
- `value`: Numeric measurement.

Example dataset:

    timestamp,value
    2026-01-01,120
    2026-01-02,125
    2026-01-03,130
    2026-01-04,127
    2026-01-05,140
    2026-01-06,145
    2026-01-07,150
    2026-01-08,148
    2026-01-09,155
    2026-01-10,160
    2026-01-11,158
    2026-01-12,165

### Input validation

The implementations enforce the following conditions:

- The CSV file must exist.
- Both required columns must exist.
- At least four observations must be available.
- Timestamps must be nonempty and strictly increasing.
- Numeric observations must be finite.
- Seasonal period must be zero or at least two.
- Seasonal period cannot exceed half the number of observations.
- Autocorrelation lag must be positive and smaller than the observation count.

Timestamps are used to validate ordering and identify the date range. Trend calculations use observation indices rather than elapsed calendar time. Consequently, observations should be regularly spaced for standard periodic interpretations.

## 3. Mathematical Approach

### 3.1 Descriptive Statistics

The arithmetic mean is:

    Mean = Σ(yᵢ) / n

Sample variance:

    Variance = Σ(yᵢ - Mean)² / (n - 1)

Standard deviation:

    Standard Deviation = √Variance

Minimum and maximum values identify the observed range.

### 3.2 Trend Analysis

Trend analysis uses ordinary least squares linear regression.

The estimated trend is:

    T(t) = a + bt

Where:

- a = Intercept.
- b = Slope.
- t = Observation index.

The slope is calculated as:

    b = Σ[(t - mean(t))(y - mean(y))]
        / Σ[(t - mean(t))²]

Interpretation:

- Positive slope: Increasing trend.
- Negative slope: Decreasing trend.
- Zero slope: Flat linear trend.

The fitted trend is calculated for every observation.

This approach identifies linear trends. It does not independently model nonlinear trends, structural breaks, or changing growth rates.

### 3.3 Seasonality Analysis

Seasonality describes patterns that repeat at a known frequency.

The user supplies the seasonal period.

Examples:

| Data frequency | Possible seasonal period |
|---|---:|
| Daily observations with weekly seasonality | 7 |
| Monthly observations with annual seasonality | 12 |
| Quarterly observations with annual seasonality | 4 |
| Hourly observations with daily seasonality | 24 |

First, the linear trend is removed:

    D(t) = Y(t) - T(t)

Observations are grouped according to their seasonal position.

The seasonal index for phase j is:

    S(j) = Mean(D(t) for phase j) - Mean(all phase means)

The resulting seasonal indices sum to approximately zero.

When period is zero, seasonal analysis is disabled.

The approach assumes a fixed seasonal period and does not automatically discover the best seasonal frequency.

### 3.4 Autocorrelation

Autocorrelation measures the relationship between a time series and its lagged values.

For lag k:

    ACF(k) =
    Σ[(Y(t) - Mean)(Y(t-k) - Mean)]
    /
    Σ[(Y(t) - Mean)²]

Interpretation:

| ACF value | General interpretation |
|---|---|
| Close to +1 | Strong positive persistence |
| Close to 0 | Weak linear autocorrelation |
| Close to -1 | Strong negative persistence |

The engine calculates:

- User-selected lag autocorrelation.
- Lag-one autocorrelation.
- Detrended lag-one autocorrelation.

The autocorrelation calculations use the same denominator convention across the five implementations.

### 3.5 Cyclical Behavior

Cycles are longer-term fluctuations that may not repeat at a fixed seasonal frequency.

The engine examines detrended autocorrelation to identify persistence and alternating behavior.

Positive autocorrelation can indicate persistence.

Negative autocorrelation can indicate alternating movement.

Important distinction:

- Seasonality generally repeats at a known frequency.
- Cycles may have variable duration.
- Autocorrelation alone cannot establish a reliable cycle period.

Formal cycle identification may require spectral analysis, periodograms, Fourier transforms, or frequency-domain methods.

### 3.6 Stationarity Analysis

A stationary time series has statistical properties that remain stable over time.

Common properties include:

- Stable mean.
- Stable variance.
- Stable autocovariance structure.

The implementation calculates first differences:

    ΔY(t) = Y(t) - Y(t-1)

It divides the differenced observations into two chronological halves.

It then compares:

1. First-half mean.
2. Second-half mean.
3. First-half variance.
4. Second-half variance.

Mean stability uses the following heuristic:

    |Mean₁ - Mean₂| ≤ 0.5 × max(σ₁, σ₂, 10⁻¹²)

Variance stability requires:

    0.5 ≤ Variance₂ / Variance₁ ≤ 2.0

Special handling is provided when both variances are zero.

The output reports whether the first differences appear stable under these thresholds.

**Statistical limitation:** This is a diagnostic heuristic, not a formal stationarity test. It does not establish that the original series is stationary.

For rigorous research, use:

- Augmented Dickey-Fuller (ADF) test.
- KPSS test.
- Phillips-Perron test.
- Structural-break analysis.

The ADF test evaluates a unit-root null hypothesis, whereas KPSS uses a stationarity null hypothesis. Their results should be interpreted together.

### 3.7 Additive Decomposition

The engine implements additive decomposition:

    Y(t) = T(t) + S(t) + R(t)

Where:

- Y(t): Original observation.
- T(t): Estimated linear trend.
- S(t): Seasonal component.
- R(t): Remainder or unexplained component.

The remainder is calculated as:

    R(t) = Y(t) - T(t) - S(t)

The decomposition reconstruction error is:

    Error = max(|Y(t) - T(t) - S(t) - R(t)|)

The expected reconstruction error is zero or close to floating-point precision.

This is a regression-based additive decomposition, not classical moving-average decomposition or STL decomposition.

## 4. Project Architecture

### Python

Implementation features:

- Python standard library.
- CSV processing.
- Statistical calculations.
- Dictionary-based analytical results.
- JSON reporting.
- Command-line arguments.
- Exception handling.

### JavaScript

Implementation features:

- Node.js runtime.
- Built-in filesystem module.
- CSV parsing.
- Native array operations.
- Modular analytical functions.
- JSON reporting.
- Command-line argument processing.

### C++17

Implementation features:

- Standard C++17 library.
- Vector-based numerical processing.
- Efficient accumulation.
- Structured analytical results.
- File-stream handling.
- Exception-based validation.

### Java 17

Implementation features:

- Java 17 standard library.
- Buffered file processing.
- Array-based numerical operations.
- Encapsulated analytical structures.
- JSON serialization.
- Exception handling.

### PostgreSQL

Implementation features:

- Relational data storage.
- Primary and foreign keys.
- Unique timestamp constraints.
- Numeric validation.
- Window functions.
- Aggregate functions.
- Common table expressions.
- PL/pgSQL analytical functions.
- JSONB reporting.

## 5. Execution Instructions

### 5.1 Python

Save the implementation as:

    time_series.py

Execute:

    python time_series.py input.csv

Enable seven-observation seasonality:

    python time_series.py input.csv --period 7

Set autocorrelation lag:

    python time_series.py input.csv --period 7 --lag 2

Save JSON output:

    python time_series.py input.csv --period 7 --lag 2 --output results.json

Requirements:

- Python 3.9 or later.
- No third-party packages required.

### 5.2 JavaScript

Save the implementation as:

    time_series.js

Execute:

    node time_series.js input.csv

With seasonality:

    node time_series.js input.csv --period 7

With custom lag:

    node time_series.js input.csv --period 7 --lag 2

Save results:

    node time_series.js input.csv --period 7 --lag 2 --output results.json

Requirements:

- Node.js 18 or later.
- No external npm dependencies.

### 5.3 C++17

Save the implementation as:

    time_series.cpp

Compile using:

    g++ -std=c++17 -O2 -Wall -Wextra -pedantic time_series.cpp -o time_series

Run:

    ./time_series input.csv

With seasonality and autocorrelation lag:

    ./time_series input.csv 7 2

Save results:

    ./time_series input.csv 7 2 results.json

On Windows PowerShell:

    g++ -std=c++17 -O2 -Wall -Wextra -pedantic time_series.cpp -o time_series.exe

    .\time_series.exe input.csv 7 2 results.json

Requirements:

- C++17-compatible compiler.
- GCC 9+, Clang 10+, or a compatible modern compiler.

### 5.4 Java 17

Save the implementation as:

    TimeSeriesAnalytics.java

Compile:

    javac TimeSeriesAnalytics.java

Execute:

    java TimeSeriesAnalytics input.csv

With seasonality:

    java TimeSeriesAnalytics input.csv 7

With custom autocorrelation lag:

    java TimeSeriesAnalytics input.csv 7 2

Save output:

    java TimeSeriesAnalytics input.csv 7 2 results.json

Requirements:

- Java Development Kit 17.
- No external dependencies.

### 5.5 PostgreSQL

Requirements:

- PostgreSQL 14 or later.
- Permission to create a schema, tables, and functions.

Execute the SQL implementation using:

    psql -U postgres -d your_database -f time_series.sql

Create a series:

    INSERT INTO ts.series(series_name, description)
    VALUES ('Daily Sales', 'Daily sales analysis')
    RETURNING series_id;

Insert observations:

    INSERT INTO ts.observations(series_id, observed_at, value)
    VALUES
    (1, '2026-01-01 00:00:00+00', 120),
    (1, '2026-01-02 00:00:00+00', 125),
    (1, '2026-01-03 00:00:00+00', 130),
    (1, '2026-01-04 00:00:00+00', 127),
    (1, '2026-01-05 00:00:00+00', 140),
    (1, '2026-01-06 00:00:00+00', 145),
    (1, '2026-01-07 00:00:00+00', 150);

Execute analytics:

    SELECT ts.analyze_series(1, 7, 1);

Calculate autocorrelation independently:

    SELECT ts.autocorrelation(1, 2);

The analytics function returns a JSONB report.

## 6. Output Structure

The implementations produce the following analytical sections:

    {
      "observations": 12,
      "date_range": {
        "start": "...",
        "end": "..."
      },
      "descriptive_statistics": {},
      "trend": {},
      "seasonality": {},
      "cycles": {},
      "stationarity": {},
      "autocorrelation": {},
      "decomposition": {}
    }

The decomposition contains three arrays of equal length:

- Trend.
- Seasonal component.
- Remainder.

Each array position corresponds to the same input observation.

## 7. Complexity Analysis

Let:

- n = Number of observations.
- p = Seasonal period.
- k = Autocorrelation lag.

| Operation | Time complexity | Additional space |
|---|---:|---:|
| CSV loading | O(n) | O(n) |
| Descriptive statistics | O(n) | O(1) |
| Linear trend | O(n) | O(n) |
| Seasonal grouping | O(n + p) | O(n + p) |
| Autocorrelation | O(n) per lag | O(1) |
| Stationarity heuristic | O(n) | O(n) |
| Additive decomposition | O(n) | O(n) |
| Overall analysis | O(n + p) | O(n + p) |

The SQL implementation uses relational sorting, window functions, and joins. Its practical performance depends on indexes, query planning, and dataset size.

For large datasets, consider:

- Indexing `(series_id, observed_at)`.
- Processing data in batches.
- Maintaining pre-aggregated statistics.
- Using partitioning for very large time series.
- Avoiding repeated sorting.
- Using streaming algorithms for descriptive statistics.

## 8. Validation and Edge Cases

The implementations address:

| Edge case | Handling |
|---|---|
| Missing CSV file | Error reported |
| Missing required columns | Error reported |
| Empty timestamp | Rejected |
| Duplicate timestamp | Rejected |
| Unordered timestamps | Rejected |
| Invalid numeric input | Rejected |
| NaN or infinity | Rejected |
| Insufficient observations | Rejected |
| Zero variance | Autocorrelation returns zero |
| Invalid seasonal period | Rejected |
| Invalid lag | Rejected |
| Constant observations | Handled without division by zero |
| No seasonal analysis | Zero seasonal component |
| JSON non-finite values | Serialized as null where applicable |

The CSV implementations expect one observation per CSV record and do not support multiline quoted fields.

## 9. Security Considerations

- CSV files are opened through standard file APIs.
- Input paths are handled as filesystem paths.
- Numerical inputs are checked before statistical calculations.
- Non-finite values are rejected.
- SQL operations use typed parameters in the analytical functions.
- The PostgreSQL implementation enforces referential integrity.
- Duplicate timestamps are prevented through database constraints.
- SQL execution should use a database account with only the permissions required.
- Input datasets should be checked for sensitive information before being shared or exported.

The SQL implementation does not execute dynamically constructed SQL statements.

## 10. Cross-Language Consistency

All five implementations use the same analytical definitions:

| Feature | Python | JavaScript | C++17 | Java 17 | PostgreSQL |
|---|---|---|---|---|---|
| Descriptive statistics | Yes | Yes | Yes | Yes | Yes |
| OLS linear trend | Yes | Yes | Yes | Yes | Yes |
| Seasonal indices | Yes | Yes | Yes | Yes | Yes |
| Lagged autocorrelation | Yes | Yes | Yes | Yes | Yes |
| Cycle indicators | Yes | Yes | Yes | Yes | Yes |
| Stationarity heuristic | Yes | Yes | Yes | Yes | Yes |
| Additive decomposition | Yes | Yes | Yes | Yes | Yes |
| JSON output | Yes | Yes | Yes | Yes | JSONB |

Floating-point results can differ slightly because of implementation-specific numerical precision and arithmetic ordering.

For cross-language testing, compare values using a numerical tolerance rather than exact string equality.

A practical tolerance is:

    Absolute Error <= 1e-8

## 11. Further Statistical Extensions

The current engine provides a foundation for more advanced time series research and engineering.

Potential extensions include:

1. Augmented Dickey-Fuller testing.
2. KPSS stationarity testing.
3. STL decomposition.
4. Moving-average trend estimation.
5. Fourier-based seasonal analysis.
6. Periodogram and spectral density estimation.
7. AR, MA, ARMA, and ARIMA models.
8. SARIMA seasonal forecasting.
9. Exponential smoothing.
10. Change-point detection.
11. Anomaly detection.
12. Rolling statistics.
13. Multivariate time series analysis.
14. Vector autoregression.
15. Forecast accuracy evaluation using MAE, RMSE, and MAPE.

## 12. Technical Limitations

- The linear trend model assumes a straight-line relationship.
- Seasonal indices require a user-specified period.
- Seasonal effects are estimated using available observations in each phase.
- The cycle indicator is based on autocorrelation, not formal spectral cycle detection.
- The stationarity result is a heuristic and must not be interpreted as a formal hypothesis-test result.
- The additive decomposition assumes additive rather than multiplicative effects.
- Missing timestamps are not automatically imputed.
- Irregularly spaced observations are not converted into a regular time grid.
- The implementation does not provide forecasting.

For research-grade analysis, preprocessing, frequency validation, missing-value treatment, statistical testing, and residual diagnostics should be performed before interpreting the results.

## 13. Final Project Objective

This project demonstrates the implementation of core time series analytics across five independent technologies.

It provides a reusable foundation for:

- Business intelligence.
- Financial market analysis.
- Sales and demand analytics.
- Operational monitoring.
- Industrial sensor analytics.
- Research datasets.
- AI and machine learning preprocessing.
- Time-dependent anomaly investigation.

The five implementations solve the same analytical problem using native language capabilities and a consistent mathematical specification.
