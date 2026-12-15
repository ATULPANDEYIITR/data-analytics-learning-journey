# Time Series Forecasting: Moving Averages, Exponential Smoothing, ARIMA and Evaluation

## 1. Project Overview

This project implements fundamental time series forecasting techniques using five programming technologies:

1. Python 3
2. JavaScript (Node.js)
3. C++17
4. Java 17
5. PostgreSQL

The implementations solve the same forecasting problem independently.

The project demonstrates how historical observations can be used to estimate future values and how forecasting accuracy can be measured.

## 2. Problem Statement

Time series forecasting estimates future observations using previously collected, chronologically ordered data.

Typical applications include:

- Sales forecasting.
- Financial market analysis.
- Demand prediction.
- Inventory management.
- Energy consumption forecasting.
- Business performance analysis.
- Economic indicator prediction.
- Operational resource planning.

The project implements four major forecasting concepts:

- Simple Moving Average.
- Weighted Moving Average.
- Simple Exponential Smoothing.
- ARIMA fundamentals.

It also provides statistical evaluation metrics to assess forecast accuracy.

## 3. Mathematical Foundations

### 3.1 Simple Moving Average

A Simple Moving Average calculates the arithmetic mean of the most recent observations.

Formula:

SMA(t) = [Y(t) + Y(t-1) + ... + Y(t-n+1)] / n

Where:

- Y(t) represents the latest observation.
- n represents the window size.

Example:

Observations: 120, 125, 123, 130

SMA = (120 + 125 + 123 + 130) / 4

SMA = 124.5

Advantages:

- Easy to understand.
- Computationally inexpensive.
- Reduces short-term fluctuations.

Limitations:

- Assigns equal importance to all observations in the window.
- Responds slowly to sudden changes.
- Does not explicitly model trends or seasonality.

### 3.2 Weighted Moving Average

Weighted Moving Average assigns different weights to historical observations.

Formula:

WMA(t) = Sum(w(i) * Y(i)) / Sum(w(i))

Where:

- w(i) represents the assigned weight.
- Y(i) represents the corresponding observation.

Example:

Observations: 120, 125, 123, 130

Weights: 1, 2, 3, 4

WMA = (120*1 + 125*2 + 123*3 + 130*4) / 10

WMA = 126.3

Recent observations receive greater importance when higher weights are assigned to them.

Advantages:

- Flexible weighting.
- Greater responsiveness to recent changes.
- Straightforward implementation.

Limitations:

- Weight selection affects accuracy.
- Does not independently model seasonality.
- Requires appropriate window selection.

### 3.3 Simple Exponential Smoothing

Simple Exponential Smoothing assigns exponentially decreasing importance to older observations.

Formula:

L(t) = alpha * Y(t) + (1-alpha) * L(t-1)

Where:

- L(t) represents the updated level.
- Y(t) represents the current observation.
- alpha represents the smoothing parameter.

Parameter:

0 < alpha <= 1

Interpretation:

- Higher alpha: Greater responsiveness to recent observations.
- Lower alpha: Smoother forecasts with greater historical influence.

The next-period forecast is:

Forecast(t+1) = L(t)

Simple Exponential Smoothing is appropriate for data without a strong trend or seasonal component.

For trending data, Holt's linear method may be more suitable.

For seasonal data, Holt-Winters methods can be considered.

### 3.4 ARIMA Fundamentals

ARIMA stands for:

AutoRegressive Integrated Moving Average.

Its general notation is:

ARIMA(p, d, q)

Where:

- p = Autoregressive order.
- d = Differencing order.
- q = Moving Average error order.

The implementation demonstrates ARIMA(1,1,1).

First differencing:

Delta Y(t) = Y(t) - Y(t-1)

The differenced model is:

Delta Y(t) = c + phi * Delta Y(t-1) + epsilon(t) + theta * epsilon(t-1)

Where:

- c = Intercept.
- phi = Autoregressive coefficient.
- theta = Moving Average coefficient.
- epsilon(t) = Forecast residual.

The implementation uses conditional least-squares optimization with gradient descent to demonstrate parameter estimation.

Important technical limitation:

This implementation is an educational ARIMA approximation. It is not a complete statistical ARIMA package.

It does not implement full maximum-likelihood estimation, automatic order selection, formal stationarity testing, seasonal ARIMA, or statistical confidence intervals.

Production forecasting should use a validated statistical implementation.

## 4. Forecast Evaluation

Forecast evaluation compares actual observations with predicted observations.

The project implements four metrics.

### 4.1 Mean Absolute Error

MAE = Sum(|Actual - Predicted|) / n

Measures average absolute prediction error.

Lower values indicate better accuracy.

### 4.2 Mean Squared Error

MSE = Sum((Actual - Predicted)^2) / n

Penalizes larger errors more heavily.

Lower values indicate better accuracy.

### 4.3 Root Mean Squared Error

RMSE = sqrt(MSE)

Expresses forecast error in the original measurement unit.

Lower values indicate better accuracy.

### 4.4 Mean Absolute Percentage Error

MAPE = Mean(|(Actual - Predicted) / Actual|) * 100

Expresses error as a percentage.

MAPE is undefined for zero actual values.

The implementation excludes zero-valued actual observations from its MAPE calculation. It reports an undefined result when all actual observations are zero.

MAPE is also problematic for values close to zero and asymmetric when comparing over- and under-forecasting.

For datasets containing zero or negative observations, consider alternatives such as:

- MAE.
- RMSE.
- WAPE, where its denominator is non-zero.
- MASE.

## 5. Project Architecture

Each implementation independently performs:

1. Input validation.
2. Historical observation processing.
3. Moving average calculation.
4. Weighted moving average calculation.
5. Exponential smoothing.
6. ARIMA(1,1,1) approximation.
7. Forecast evaluation.
8. Error handling.
9. Forecast result reporting.

The five implementations share the same underlying mathematical concepts but use native language features.

## 6. Project Files

Recommended structure:

time-series-forecasting/
|
|-- forecasting.py
|-- forecasting.js
|-- forecasting.cpp
|-- TimeSeriesForecasting.java
|-- forecasting.sql
|
|-- README.md

## 7. Execution Instructions

### 7.1 Python

Requirements:

- Python 3.9 or later.
- No external dependencies.

Run:

python forecasting.py

Run with custom observations:

python forecasting.py --values 120,125,123,130,135,132,140,145 --horizon 5

The input must contain at least eight observations for the ARIMA demonstration.

### 7.2 JavaScript

Requirements:

- Node.js 18 or later.

Run:

node forecasting.js

The program uses built-in JavaScript functionality without external packages.

### 7.3 C++17

Requirements:

- C++17-compatible compiler.
- GCC, Clang, or MSVC.

Compile using GCC:

g++ -std=c++17 -O2 -Wall -Wextra forecasting.cpp -o forecasting

Execute:

./forecasting

On Windows:

forecasting.exe

### 7.4 Java 17

Requirements:

- JDK 17 or later.

Compile:

javac TimeSeriesForecasting.java

Execute:

java TimeSeriesForecasting

The implementation uses Java records, supported in Java 17.

### 7.5 PostgreSQL

Requirements:

- PostgreSQL 14 or later.
- Permission to create schemas, tables and functions.

Execute:

psql -U postgres -d forecasting_db -f forecasting.sql

Alternatively, connect through pgAdmin and execute the SQL script.

The SQL script creates:

- forecasting.observations
- forecasting.forecast_results
- forecasting.evaluation_results

It also creates forecasting functions for each implemented technique.

## 8. Input Validation

All implementations validate their inputs.

Important checks include:

- Minimum observation count.
- Numeric and finite values.
- Positive forecast horizon.
- Valid moving average window.
- Valid weight arrays.
- Non-negative weights.
- Positive total weight.
- Valid smoothing parameter.
- Matching evaluation array lengths.
- Non-empty evaluation arrays.
- Division-by-zero protection in MAPE.
- ARIMA optimization parameter constraints.

Invalid inputs produce meaningful errors instead of silently generating unreliable results.

## 9. Performance Analysis

Let:

- n = Number of observations.
- w = Moving average window size.
- h = Forecast horizon.
- k = Number of optimization iterations.

| Algorithm | Time Complexity | Auxiliary Space |
|---|---|---|
| Simple Moving Average | O(w) | O(1) |
| Weighted Moving Average | O(w) | O(1) |
| Exponential Smoothing | O(n) | O(n) for fitted values |
| ARIMA approximation | O(nk + h) | O(n) |
| MAE evaluation | O(n) | O(1) |
| MSE evaluation | O(n) | O(1) |
| RMSE evaluation | O(n) | O(1) |
| MAPE evaluation | O(n) | O(1) |

The ARIMA implementation uses a fixed number of gradient descent iterations.

Its computational cost increases with both observation count and optimization iterations.

## 10. Forecasting Best Practices

### Data preparation

- Maintain chronological ordering.
- Identify missing observations.
- Detect duplicate timestamps.
- Investigate outliers.
- Verify consistent measurement intervals.
- Avoid introducing future information into historical training data.

### Model selection

Use Simple Moving Average when the series is relatively stable.

Use Weighted Moving Average when recent observations deserve greater importance.

Use Simple Exponential Smoothing when the series has a relatively stable level without a pronounced trend or seasonality.

Use ARIMA when autocorrelation and differencing provide a reasonable representation of the series.

For trend and seasonality, investigate Holt-Winters or Seasonal ARIMA.

### Model evaluation

Use chronological train-test splitting rather than random splitting.

Apply rolling-origin or walk-forward validation.

Compare candidate models against a simple baseline such as:

- Last-observation forecast.
- Seasonal-naive forecast.
- Moving average forecast.

Evaluate forecasts over the same test periods and horizons.

Avoid selecting models using training accuracy alone.

## 11. Security and Reliability Considerations

The implementations use numeric validation and reject non-finite observations.

The PostgreSQL implementation uses:

- Explicit schema names.
- Primary keys.
- Unique constraints.
- Check constraints.
- Typed function parameters.
- Structured database objects.

For production deployments:

- Use parameterized SQL queries.
- Apply least-privilege database permissions.
- Restrict access to forecasting tables.
- Validate uploaded datasets.
- Set input-size limits.
- Monitor forecast errors.
- Maintain historical forecast records.
- Protect sensitive business data.
- Avoid exposing database credentials in source code.

## 12. Testing Recommendations

Test each implementation using the following scenarios.

### Test 1: Increasing observations

Input:

10, 20, 30, 40, 50, 60, 70, 80

Expected behavior:

The moving average should reflect the increasing trend.

### Test 2: Constant observations

Input:

10, 10, 10, 10, 10, 10, 10, 10

Expected behavior:

Moving averages and exponential smoothing should return 10.

The ARIMA approximation should generate forecasts close to 10.

### Test 3: Decreasing observations

Input:

100, 90, 80, 70, 60, 50, 40, 30

Expected behavior:

The forecasting methods should process negative first differences correctly.

### Test 4: Zero actual observations

Actual:

0, 0, 0

Predicted:

1, 2, 3

Expected behavior:

MAE, MSE and RMSE should be calculated.

MAPE should be reported as undefined.

### Test 5: Invalid alpha

Input:

alpha = 1.5

Expected behavior:

The program should reject the smoothing parameter.

### Test 6: Insufficient observations

Input:

10, 20, 30

Expected behavior:

The ARIMA implementation should reject the dataset because it requires at least eight observations.

### Test 7: Invalid weights

Input:

Weights = -1, 2, 3

Expected behavior:

The weighted moving average should reject negative weights.

## 13. Technical Limitations

This project is intended for learning and algorithmic comparison.

The ARIMA implementation is a simplified conditional least-squares approximation.

Its coefficients are estimated using a basic gradient descent procedure and are not guaranteed to be globally optimal.

The parameter bounds are practical educational restrictions, not a complete mathematical guarantee of ARIMA stationarity or invertibility.

The implementations do not automatically determine the best ARIMA orders.

They also do not provide prediction intervals or uncertainty estimates.

A production forecasting pipeline should include:

- Stationarity analysis.
- ACF and PACF analysis.
- Model order selection.
- Residual diagnostics.
- Parameter estimation using established statistical methods.
- Rolling-origin validation.
- Prediction intervals.
- Forecast monitoring.
- Model retraining policies.

## 14. Further Development

Potential extensions include:

1. Holt's Linear Trend Method.
2. Holt-Winters Seasonal Forecasting.
3. Seasonal ARIMA (SARIMA).
4. Auto-ARIMA model selection.
5. ACF and PACF visualization.
6. Augmented Dickey-Fuller testing.
7. Rolling-window validation.
8. Forecast confidence intervals.
9. MASE and WAPE evaluation.
10. Automated model comparison.
11. Forecast monitoring dashboards.
12. FastAPI forecasting service.
13. PostgreSQL-based historical forecasting.
14. Machine learning forecasting with Random Forest and XGBoost.
15. Deep learning forecasting using LSTM and Transformer architectures.

## 15. Learning Outcomes

After completing this project, learners should understand:

- Time series data representation.
- Moving average calculations.
- Weighted historical observations.
- Exponential smoothing.
- Differencing and autoregressive relationships.
- ARIMA model fundamentals.
- Forecast error measurement.
- Model validation.
- Cross-language algorithm implementation.
- PostgreSQL-based forecasting workflows.
- Production forecasting considerations.

## 16. License

This project can be distributed under the MIT License.

Copyright (c) 2026.

Permission is granted to use, copy, modify, merge, publish, distribute, sublicense, and sell copies of this software, subject to the conditions of the MIT License.
