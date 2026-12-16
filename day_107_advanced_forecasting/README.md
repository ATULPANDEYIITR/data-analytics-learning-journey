# Advanced Forecasting

## 1. Project Overview

Advanced Forecasting demonstrates important time-series forecasting concepts using five independent implementations:

1. Python 3
2. JavaScript (Node.js)
3. C++17
4. Java 17
5. PostgreSQL

The project covers SARIMA concepts, Prophet-style additive forecasting, prediction intervals, rolling-origin backtesting, forecasting evaluation, and hierarchical reconciliation.

The implementations use the same sample forecasting problem while applying native language features and data structures.

The forecasting dataset represents monthly sales observations containing:

- Long-term growth.
- Seasonal fluctuations.
- Random noise.
- Historical observations.
- Future forecasting periods.

## 2. Problem Statement

Historical observations are frequently used to estimate future demand, sales, production, inventory, and operational performance.

A useful forecasting system must address several challenges:

- Identifying long-term trends.
- Detecting recurring seasonal patterns.
- Handling non-stationary time series.
- Estimating future values.
- Quantifying forecast uncertainty.
- Measuring historical forecasting performance.
- Maintaining consistency between organizational forecasting levels.

The project demonstrates these requirements through an integrated forecasting workflow.

## 3. Forecasting Concepts

### 3.1 SARIMA

SARIMA stands for Seasonal Autoregressive Integrated Moving Average.

Its general notation is:

SARIMA(p,d,q)(P,D,Q)m

Where:

- p: Non-seasonal autoregressive order.
- d: Non-seasonal differencing order.
- q: Non-seasonal moving-average order.
- P: Seasonal autoregressive order.
- D: Seasonal differencing order.
- Q: Seasonal moving-average order.
- m: Seasonal period.

A SARIMA model combines historical dependencies with seasonal relationships.

The differencing transformation is:

Δy(t) = y(t) - y(t-1)

Seasonal differencing is:

Δm y(t) = y(t) - y(t-m)

The implementations demonstrate differencing and SARIMA-inspired forecasting.

Important technical distinction: the included SARIMA forecasting routines are educational approximations. They do not perform full maximum-likelihood estimation, automatic order selection, or Kalman-filter-based ARIMA estimation.

For production SARIMA modelling, use a validated statistical implementation such as statsmodels.

### 3.2 Prophet Concepts

Prophet uses an additive forecasting framework.

Its general structure is:

y(t) = g(t) + s(t) + h(t) + ε(t)

Where:

- g(t): Trend component.
- s(t): Seasonal component.
- h(t): Holiday or event effects.
- ε(t): Unexplained error.

This project implements a simplified additive model.

The trend component uses linear regression:

g(t) = intercept + slope × t

Seasonality is calculated using average historical residuals grouped by seasonal phase.

The implementation demonstrates the underlying additive forecasting concept without reproducing the official Prophet optimization, automatic changepoint detection, holiday modelling, or uncertainty simulation.

### 3.3 Forecast Intervals

A forecast interval represents uncertainty around an estimated future value.

The project uses:

Forecast interval = Forecast ± z × σ × √h

Where:

- z: Confidence multiplier.
- σ: Estimated historical residual standard deviation.
- h: Forecast horizon.

For an approximately normal distribution:

| Confidence level | z-value |
|---|---:|
| 90% | 1.645 |
| 95% | 1.960 |
| 99% | 2.576 |

The implementation uses 95% as its default.

These intervals are illustrative approximations, not calibrated prediction intervals. They assume a simplified uncertainty structure and do not fully account for changing variance, parameter uncertainty, non-normal errors, or seasonal uncertainty.

### 3.4 Backtesting

Backtesting evaluates forecasting performance using historical observations.

The project implements rolling-origin evaluation.

Workflow:

1. Select an initial training window.
2. Train the forecasting model.
3. Forecast future observations.
4. Compare predictions with actual values.
5. Move the training window forward.
6. Repeat the evaluation.
7. Aggregate performance metrics.

This approach prevents future observations from entering the training dataset for an earlier forecast.

Backtesting is particularly important when comparing different forecasting models.

### 3.5 Hierarchical Forecasting

Hierarchical forecasting maintains consistency across organizational levels.

Example:

Total
- Domestic
  - North
  - South
- International
  - East
  - West

The bottom-up reconciliation method forecasts individual regions first.

Parent forecasts are calculated by summing their children:

Domestic = North + South

International = East + West

Total = Domestic + International

This guarantees arithmetic consistency between the hierarchy levels.

The implementation supports multiple levels and detects unresolved dependencies and cycles.

Bottom-up reconciliation is not the only available reconciliation approach. Other methods include top-down, middle-out, and MinT (Minimum Trace).

## 4. Project Architecture

The implementations follow this workflow:

1. Load historical observations.
2. Validate numeric inputs.
3. Examine differencing requirements.
4. Estimate trend and seasonal components.
5. Generate future forecasts.
6. Calculate uncertainty intervals.
7. Evaluate historical forecasting performance.
8. Reconcile hierarchical forecasts.
9. Display structured results.

### Python

Uses:

- Lists and sequences.
- Dataclasses.
- Statistical calculations.
- Command-line arguments.
- CSV processing.
- JSON output.

### JavaScript

Uses:

- ES6 classes.
- Array transformations.
- Native mathematical functions.
- Node.js filesystem operations.
- JSON serialization.
- Command-line processing.

### C++17

Uses:

- STL vectors.
- Maps.
- Random number generation.
- Numerical calculations.
- Structured data types.
- Exception handling.

### Java 17

Uses:

- Classes and records.
- Collections Framework.
- Streams.
- NIO file operations.
- Numerical calculations.
- Exception handling.

### PostgreSQL

Uses:

- Relational tables.
- PL/pgSQL functions.
- Array processing.
- Window functions.
- Common table expressions.
- Transaction-safe inserts.
- Database constraints.
- Hierarchical reconciliation.

## 5. Installation Requirements

### Python

Python 3.9 or later.

No external packages are required.

### JavaScript

Node.js 18 or later.

No npm packages are required.

### C++

A compiler supporting C++17, such as GCC 9+ or a compatible Clang compiler.

### Java

Java Development Kit 17 or later.

### PostgreSQL

PostgreSQL 14 or later.

No additional PostgreSQL extensions are required.

## 6. Execution Instructions

### Python

Save the Python implementation as:

advanced_forecasting.py

Execute:

    python advanced_forecasting.py

Run with custom forecast horizon:

    python advanced_forecasting.py --horizon 6

Run with a CSV file:

    python advanced_forecasting.py --input sales.csv --column value --horizon 12

Specify the seasonal period:

    python advanced_forecasting.py --seasonal-period 12 --horizon 12

CSV format:

    period,value
    1,100
    2,110
    3,125
    4,140

### JavaScript

Save the implementation as:

advanced_forecasting.js

Execute:

    node advanced_forecasting.js

Run with custom arguments:

    node advanced_forecasting.js --horizon 6

Run using CSV:

    node advanced_forecasting.js --input sales.csv --column value --horizon 12

### C++17

Save the implementation as:

advanced_forecasting.cpp

Compile:

    g++ -std=c++17 -O2 -Wall -Wextra -pedantic advanced_forecasting.cpp -o advanced_forecasting

Execute:

    ./advanced_forecasting

On Windows PowerShell:

    g++ -std=c++17 -O2 -Wall -Wextra -pedantic advanced_forecasting.cpp -o advanced_forecasting.exe

    .\advanced_forecasting.exe

Run using CSV:

    .\advanced_forecasting.exe --input sales.csv --column value --horizon 12

### Java 17

Save the implementation as:

AdvancedForecasting.java

Compile:

    javac AdvancedForecasting.java

Execute:

    java AdvancedForecasting

Run using CSV:

    java AdvancedForecasting --input sales.csv --column value --horizon 12

### PostgreSQL

Save the SQL implementation as:

advanced_forecasting.sql

Execute using PostgreSQL command-line tools:

    psql -U postgres -d forecasting_db -f advanced_forecasting.sql

The script creates the advanced_forecasting schema, tables, functions, sample data, forecasts, and reconciliation examples.

The sample dataset is generated automatically.

## 7. Forecasting Evaluation

The project calculates four evaluation metrics.

### Mean Absolute Error

MAE = Σ|Actual - Forecast| / n

MAE measures the average absolute forecasting error.

Lower values indicate better forecasting accuracy.

### Root Mean Squared Error

RMSE = √(Σ(Actual - Forecast)² / n)

RMSE penalizes larger errors more heavily than MAE.

### Mean Absolute Percentage Error

MAPE = 100 × Mean(|Actual - Forecast| / |Actual|)

MAPE expresses forecasting error as a percentage.

It is undefined when actual observations are zero. The implementations exclude zero-valued observations from the calculation.

### Forecast Bias

Bias = Mean(Actual - Forecast)

Interpretation:

- Positive bias: Underforecasting.
- Negative bias: Overforecasting.
- Bias near zero: Limited average directional error.

A low bias does not necessarily indicate good forecasting accuracy.

## 8. Complexity Analysis

Let:

- n = Number of historical observations.
- h = Forecast horizon.
- m = Seasonal period.
- k = Number of hierarchy nodes.

| Operation | Time complexity | Space complexity |
|---|---|---|
| Input validation | O(n) | O(n) for copied data |
| First-order differencing | O(n) | O(n) |
| Seasonal differencing | O(n) | O(n) |
| Trend estimation | O(n) | O(m) |
| Seasonal estimation | O(n + m) | O(m) |
| Forecast generation | O(h) | O(h) |
| Interval calculation | O(n + h) | O(n + h) |
| Single evaluation | O(h) | O(h) |
| Rolling-origin backtesting | O(n²) for expanding one-step evaluation | O(n) to O(n²), depending on retained results |
| Hierarchical reconciliation | O(k²) worst case in the iterative implementation | O(k) |

The rolling-origin implementation intentionally prioritizes clarity and reproducibility over large-scale optimization.

For extensive production backtesting, vectorized numerical libraries and parallel execution can substantially improve performance.

## 9. Input Validation and Security

The implementations include the following protections:

- Empty-series rejection.
- Non-finite numeric value rejection.
- Invalid horizon detection.
- Invalid seasonal-period detection.
- Differencing-order validation.
- Backtesting configuration validation.
- CSV column verification.
- Numeric conversion validation.
- Missing hierarchy dependency detection.
- Hierarchy cycle detection.
- Database constraints.
- Parameterized function arguments.
- Exception handling.

For production database deployments:

- Restrict schema modification privileges.
- Apply appropriate table-level permissions.
- Use authenticated database connections.
- Protect sensitive operational datasets.
- Avoid exposing database credentials in scripts.
- Use backups and transaction management.

The SQL implementation uses generated identifiers and constrained relational structures.

## 10. Technical Limitations

This project is designed for learning and demonstrating forecasting architecture.

The following distinctions are important:

1. The SARIMA-inspired implementation is not a full SARIMA parameter-estimation engine.
2. The Prophet-style implementation uses linear trend estimation and seasonal averages rather than official Prophet optimization.
3. Forecast intervals use a simplified historical-error approximation.
4. Holiday effects and external regressors are not implemented.
5. Automatic hyperparameter selection is not included.
6. Structural breaks and changing seasonality require additional modelling.
7. Hierarchical reconciliation implements bottom-up aggregation rather than MinT.
8. The CSV readers support simple comma-separated numeric data and are not full RFC 4180 parsers.

For serious forecasting applications, validate the model against suitable statistical benchmarks and evaluate prediction interval coverage.

## 11. Recommended Production Extensions

Potential enhancements include:

- Full SARIMA estimation.
- Automatic ARIMA order selection.
- Fourier seasonal regressors.
- Prophet changepoint detection.
- Holiday and event regressors.
- Exogenous variable support.
- Multiple confidence levels.
- Bootstrap prediction intervals.
- Conformal prediction.
- Hyperparameter optimization.
- Expanding-window and sliding-window backtesting.
- Seasonal naive benchmarks.
- Weighted interval score.
- Prediction interval coverage evaluation.
- MinT hierarchical reconciliation.
- Forecast monitoring and drift detection.
- Model versioning.
- Automated retraining.
- REST API integration.
- Dashboard-based forecast visualization.

Recommended Python libraries for advanced production implementations include statsmodels, Prophet, pandas, NumPy, scikit-learn, and hierarchicalforecast.

## 12. Expected Output

The executable implementations produce:

1. Historical observation count.
2. Future forecast values.
3. Lower prediction bounds.
4. Upper prediction bounds.
5. Backtesting performance metrics.
6. Hierarchical regional forecasts.

The SQL implementation stores forecast results and hierarchical outputs in PostgreSQL tables.

## 13. Learning Outcomes

After completing this project, developers should understand:

- The mathematical foundations of seasonal time-series forecasting.
- The role of differencing in stationarity.
- Additive trend and seasonal decomposition.
- Forecast uncertainty estimation.
- Rolling-origin backtesting.
- Forecast evaluation metrics.
- Bottom-up hierarchical reconciliation.
- Cross-language implementation of statistical algorithms.
- Database-driven forecasting workflows.
- The distinction between educational forecasting approximations and production-grade statistical models.

## 14. License and Usage

This project is an educational implementation.

It can be extended for research, experimentation, academic demonstrations, and forecasting application development.

Forecasts should not be treated as guaranteed future outcomes. Production deployment requires appropriate statistical validation, data-quality controls, uncertainty calibration, and domain-specific review.
