-- Day 109: Predictive Analytics
-- PostgreSQL 14+
-- Build a leakage-aware predictive workflow that creates usable features, preserves time order, establishes a baseline, evaluates a holdout period, and uses rolling-origin validation.
CREATE SCHEMA IF NOT EXISTS day_109_predictive_analytics;
SET search_path TO day_109_predictive_analytics, public;

CREATE TABLE IF NOT EXISTS observations (
    id INTEGER PRIMARY KEY,
    feature_x DOUBLE PRECISION NOT NULL,
    feature_z DOUBLE PRECISION NOT NULL,
    target_value DOUBLE PRECISION NOT NULL,
    group_code INTEGER NOT NULL,
    CONSTRAINT finite_features CHECK (
        feature_x NOT IN ('Infinity'::float8, '-Infinity'::float8)
        AND feature_z NOT IN ('Infinity'::float8, '-Infinity'::float8)
        AND target_value NOT IN ('Infinity'::float8, '-Infinity'::float8)
    )
);

INSERT INTO observations(id,feature_x,feature_z,target_value,group_code) VALUES
(1, 1, 18, 105, 1),
(2, 2, 20, 111, 1),
(3, 3, 19, 113, 2),
(4, 4, 23, 124, 2),
(5, 5, 24, 130, 1),
(6, 6, 26, 137, 2),
(7, 7, 25, 141, 1),
(8, 8, 29, 153, 2),
(9, 9, 31, 160, 1),
(10, 10, 30, 165, 2),
(11, 11, 34, 178, 1),
(12, 12, 35, 184, 2)
ON CONFLICT (id) DO NOTHING;

-- Chronological holdout: the final three periods are never used to fit parameters.
WITH ordered AS (
    SELECT *, ROW_NUMBER() OVER (ORDER BY period_index) AS rn,
           COUNT(*) OVER () AS n
    FROM observations
),
train AS (SELECT * FROM ordered WHERE rn <= n - 3),
test AS (SELECT * FROM ordered WHERE rn > n - 3),
fit AS (
    SELECT REGR_SLOPE(target_value, feature_x) AS slope,
           REGR_INTERCEPT(target_value, feature_x) AS intercept,
           AVG(target_value) AS baseline
    FROM train
),
scored AS (
    SELECT t.period_index, t.target_value,
           f.intercept + f.slope * t.feature_x AS prediction,
           f.baseline
    FROM test t CROSS JOIN fit f
)
SELECT period_index, target_value, ROUND(prediction::numeric, 2) AS prediction,
       ROUND(ABS(target_value - prediction)::numeric, 2) AS absolute_error
FROM scored ORDER BY period_index;

-- Compare holdout MAE with a transparent historical-mean baseline.
WITH ordered AS (
    SELECT *, ROW_NUMBER() OVER (ORDER BY period_index) rn,
           COUNT(*) OVER () n FROM observations
),
train AS (SELECT * FROM ordered WHERE rn <= n - 3),
test AS (SELECT * FROM ordered WHERE rn > n - 3),
fit AS (
    SELECT REGR_SLOPE(target_value, feature_x) slope,
           REGR_INTERCEPT(target_value, feature_x) intercept,
           AVG(target_value) baseline FROM train
)
SELECT ROUND(AVG(ABS(t.target_value - (f.intercept + f.slope*t.feature_x)))::numeric, 3) AS model_mae,
       ROUND(AVG(ABS(t.target_value - f.baseline))::numeric, 3) AS baseline_mae
FROM test t CROSS JOIN fit f;

-- Expanding-window one-step diagnostics (early windows with fewer than 3 rows are skipped).
SELECT origin, next_period, training_mean,
       actual_next_value,
       ABS(actual_next_value - training_mean) AS naive_absolute_error
FROM (
    SELECT period_index AS origin,
           LEAD(period_index) OVER (ORDER BY period_index) AS next_period,
           AVG(target_value) OVER (ORDER BY period_index
               ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS training_mean,
           LEAD(target_value) OVER (ORDER BY period_index) AS actual_next_value,
           COUNT(*) OVER (ORDER BY period_index
               ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS train_count
    FROM observations
) b
WHERE next_period IS NOT NULL AND train_count >= 3
ORDER BY origin;

-- Reproducibility check: the dataset grain is one row per observation id.
SELECT COUNT(*) AS observation_count,
       COUNT(DISTINCT id) AS distinct_ids,
       MIN(target_value) AS minimum_target,
       MAX(target_value) AS maximum_target
FROM observations;
