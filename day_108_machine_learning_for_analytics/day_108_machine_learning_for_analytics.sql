-- Day 108: Machine Learning for Analytics
-- PostgreSQL 14+
-- Use labelled observations to distinguish supervised regression and classification from unsupervised clustering. Build simple models, reserve unseen observations for evaluation, and interpret results as decision support rather than automatic truth.
CREATE SCHEMA IF NOT EXISTS day_108_machine_learning_for_analytics;
SET search_path TO day_108_machine_learning_for_analytics, public;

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
(1, 1, 2, 42, 0),
(2, 2, 1, 47, 1),
(3, 3, 4, 55, 0),
(4, 4, 2, 58, 1),
(5, 5, 5, 65, 1),
(6, 6, 3, 71, 0),
(7, 7, 6, 78, 1),
(8, 8, 4, 84, 0),
(9, 9, 7, 90, 1),
(10, 10, 5, 96, 0)
ON CONFLICT (id) DO NOTHING;

-- Supervised model diagnostics using PostgreSQL regression aggregates.
WITH ordered AS (
    SELECT *, ROW_NUMBER() OVER (ORDER BY id) AS rn,
           COUNT(*) OVER () AS n
    FROM observations
),
train AS (SELECT * FROM ordered WHERE rn <= n - 3),
test AS (SELECT * FROM ordered WHERE rn > n - 3),
parameters AS (
    SELECT REGR_SLOPE(target_value, feature_x) AS slope,
           REGR_INTERCEPT(target_value, feature_x) AS intercept,
           AVG(target_value) AS baseline
    FROM train
),
predictions AS (
    SELECT t.id, t.target_value,
           p.intercept + p.slope * t.feature_x AS prediction,
           p.baseline
    FROM test t CROSS JOIN parameters p
)
SELECT COUNT(*) AS holdout_rows,
       ROUND(AVG(ABS(target_value - prediction))::numeric, 3) AS model_mae,
       ROUND(AVG(ABS(target_value - baseline))::numeric, 3) AS baseline_mae
FROM predictions;

-- Classification view: explicitly define a threshold for the numeric label.
WITH threshold AS (SELECT AVG(target_value) AS cutoff FROM observations),
scored AS (
    SELECT o.id,
           (o.target_value >= t.cutoff) AS actual_positive,
           ((o.feature_x * 5.2 + 38) >= t.cutoff) AS predicted_positive
    FROM observations o CROSS JOIN threshold t
)
SELECT COUNT(*) FILTER (WHERE actual_positive AND predicted_positive) AS true_positive,
       COUNT(*) FILTER (WHERE NOT actual_positive AND NOT predicted_positive) AS true_negative,
       COUNT(*) FILTER (WHERE actual_positive AND NOT predicted_positive) AS false_negative,
       COUNT(*) FILTER (WHERE NOT actual_positive AND predicted_positive) AS false_positive
FROM scored;

-- Unsupervised cohort proxy: NTILE is a SQL segmentation aid, not K-Means.
SELECT id, feature_x, feature_z,
       NTILE(3) OVER (ORDER BY feature_x, feature_z) AS similarity_band
FROM observations
ORDER BY id;

-- Reproducibility check: the dataset grain is one row per observation id.
SELECT COUNT(*) AS observation_count,
       COUNT(DISTINCT id) AS distinct_ids,
       MIN(target_value) AS minimum_target,
       MAX(target_value) AS maximum_target
FROM observations;
