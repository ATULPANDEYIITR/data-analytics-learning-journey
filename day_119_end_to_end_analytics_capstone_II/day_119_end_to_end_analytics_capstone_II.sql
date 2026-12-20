-- Day 119: End-to-End Analytics Capstone II
-- Randomized experiment summary and treatment-minus-control uncertainty.
CREATE SCHEMA IF NOT EXISTS day_119_end_to_end_analytics_capstone_II;
SET search_path TO day_119_end_to_end_analytics_capstone_II,public;

CREATE TABLE IF NOT EXISTS experiment_results(
  subject_id INTEGER PRIMARY KEY,
  pretest_score NUMERIC(8,2) NOT NULL,
  tenure_months INTEGER NOT NULL CHECK(tenure_months>=0),
  outcome_revenue NUMERIC(12,2) NOT NULL,
  experiment_variant SMALLINT NOT NULL CHECK(experiment_variant IN (0,1))
);
INSERT INTO experiment_results VALUES
(1,55,4,120,0),
(2,60,5,125,0),
(3,58,3,118,0),
(4,62,6,128,0),
(5,57,4,122,0),
(6,61,7,130,0),
(7,56,4,126,1),
(8,61,5,133,1),
(9,59,3,125,1),
(10,63,6,138,1),
(11,58,4,129,1),
(12,62,7,140,1)
ON CONFLICT(subject_id) DO NOTHING;

-- 1. Sample size, mean, standard deviation, and baseline balance.
SELECT experiment_variant,COUNT(*) sample_size,
       ROUND(AVG(pretest_score),2) avg_pretest,
       ROUND(AVG(outcome_revenue),2) avg_outcome,
       ROUND(STDDEV_SAMP(outcome_revenue),3) outcome_stddev
FROM experiment_results GROUP BY experiment_variant ORDER BY experiment_variant;

-- 2. Difference and 95% normal-approximation interval.
WITH group_stats AS (
  SELECT COUNT(*) FILTER(WHERE experiment_variant=0) n_control,
         COUNT(*) FILTER(WHERE experiment_variant=1) n_treatment,
         AVG(outcome_revenue) FILTER(WHERE experiment_variant=0) mean_control,
         AVG(outcome_revenue) FILTER(WHERE experiment_variant=1) mean_treatment,
         VAR_SAMP(outcome_revenue) FILTER(WHERE experiment_variant=0) var_control,
         VAR_SAMP(outcome_revenue) FILTER(WHERE experiment_variant=1) var_treatment
  FROM experiment_results
), estimate AS (
  SELECT *,mean_treatment-mean_control difference,
         SQRT(var_control/n_control+var_treatment/n_treatment) standard_error
  FROM group_stats
)
SELECT n_control,n_treatment,
       ROUND(mean_control,2) mean_control,
       ROUND(mean_treatment,2) mean_treatment,
       ROUND(difference,2) treatment_minus_control,
       ROUND(standard_error,3) standard_error,
       ROUND((difference-1.96*standard_error)::numeric,2) ci_lower,
       ROUND((difference+1.96*standard_error)::numeric,2) ci_upper
FROM estimate;

-- 3. Guardrail-ready group metrics; add conversion/quality metrics in a real test.
SELECT experiment_variant,COUNT(*) denominator,
       SUM(outcome_revenue) total_outcome,
       AVG(outcome_revenue) mean_outcome
FROM experiment_results GROUP BY experiment_variant;
