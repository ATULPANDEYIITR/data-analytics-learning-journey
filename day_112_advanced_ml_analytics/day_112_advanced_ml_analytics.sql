-- Day 112: Advanced ML Analytics
-- PostgreSQL 14+. These queries are diagnostics, not a native random-forest trainer.
CREATE SCHEMA IF NOT EXISTS day_112_advanced_ml_analytics;
SET search_path TO day_112_advanced_ml_analytics, public;

CREATE TABLE IF NOT EXISTS model_observations (
  id INTEGER PRIMARY KEY,
  tenure_months INTEGER NOT NULL CHECK(tenure_months >= 0),
  usage_score NUMERIC(10,2) NOT NULL,
  profit NUMERIC(12,2) NOT NULL,
  acquisition_channel_code INTEGER NOT NULL
);

INSERT INTO model_observations VALUES
(1,2,35,18,1),
(2,4,42,24,2),
(3,6,48,31,1),
(4,8,55,39,2),
(5,10,61,44,1),
(6,12,70,53,3),
(7,14,75,60,2),
(8,16,82,68,3),
(9,18,88,75,1),
(10,20,95,83,3),
(11,22,102,91,2),
(12,24,110,99,3)
ON CONFLICT(id) DO NOTHING;

-- 1. Compare explanatory strength of two simple one-feature baselines.
SELECT 'tenure_months' feature,
       ROUND(CORR(profit,tenure_months)::numeric,4) correlation,
       ROUND(REGR_SLOPE(profit,tenure_months)::numeric,4) slope,
       ROUND(REGR_R2(profit,tenure_months)::numeric,4) r_squared
FROM model_observations
UNION ALL
SELECT 'usage_score',
       ROUND(CORR(profit,usage_score)::numeric,4),
       ROUND(REGR_SLOPE(profit,usage_score)::numeric,4),
       ROUND(REGR_R2(profit,usage_score)::numeric,4)
FROM model_observations;

-- 2. Calculate residual MAE for each one-feature baseline and a mean baseline.
WITH stats AS (
 SELECT REGR_SLOPE(profit,tenure_months) tenure_slope,
        REGR_INTERCEPT(profit,tenure_months) tenure_intercept,
        REGR_SLOPE(profit,usage_score) usage_slope,
        REGR_INTERCEPT(profit,usage_score) usage_intercept,
        AVG(profit) mean_profit
 FROM model_observations
)
SELECT ROUND(AVG(ABS(o.profit-(s.tenure_intercept+s.tenure_slope*o.tenure_months)))::numeric,3) tenure_mae,
       ROUND(AVG(ABS(o.profit-(s.usage_intercept+s.usage_slope*o.usage_score)))::numeric,3) usage_mae,
       ROUND(AVG(ABS(o.profit-s.mean_profit))::numeric,3) mean_baseline_mae
FROM model_observations o CROSS JOIN stats s;

-- 3. Residual diagnostics make model errors visible by acquisition channel.
WITH stats AS (
 SELECT REGR_SLOPE(profit,usage_score) slope,
        REGR_INTERCEPT(profit,usage_score) intercept FROM model_observations
)
SELECT acquisition_channel_code,COUNT(*) sample_size,
       ROUND(AVG(ABS(o.profit-(s.intercept+s.slope*o.usage_score)))::numeric,2) mean_absolute_error
FROM model_observations o CROSS JOIN stats s
GROUP BY acquisition_channel_code ORDER BY acquisition_channel_code;

-- Permutation importance requires a fitted model and a controlled disruption
-- of one feature. The application files demonstrate the small-sample concept.
-- These SQL regressions are transparent comparators, not SHAP explanations.
