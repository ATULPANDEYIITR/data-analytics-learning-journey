-- Day 120: Extreme Advanced Analytics Capstone
-- Integrated customer analytics: quality gate, KPI layer, churn scores and trend diagnostics.
CREATE SCHEMA IF NOT EXISTS day_120_extreme_advanced_analytics_capstone;
SET search_path TO day_120_extreme_advanced_analytics_capstone,public;

CREATE TABLE IF NOT EXISTS raw_customer_snapshot(
  customer_id INTEGER PRIMARY KEY,
  tenure_months INTEGER NOT NULL CHECK(tenure_months>=0),
  monthly_sessions INTEGER NOT NULL CHECK(monthly_sessions>=0),
  monthly_revenue NUMERIC(14,2) NOT NULL CHECK(monthly_revenue>=0),
  churn_label SMALLINT NOT NULL CHECK(churn_label IN (0,1)),
  snapshot_date DATE NOT NULL DEFAULT DATE '2026-12-01'
);
INSERT INTO raw_customer_snapshot(customer_id,tenure_months,monthly_sessions,monthly_revenue,churn_label) VALUES
(1,2,1,60,1),
(2,4,3,95,0),
(3,6,5,120,0),
(4,1,1,45,1),
(5,8,7,165,0),
(6,3,2,80,1),
(7,10,9,210,0),
(8,5,4,110,0),
(9,2,1,55,1),
(10,12,10,240,0),
(11,7,6,150,0),
(12,3,2,75,1)
ON CONFLICT(customer_id) DO NOTHING;

-- Curated customer snapshot. Invalid rows remain in the raw source for audit.
CREATE OR REPLACE VIEW stg_customer_snapshot AS
SELECT customer_id,tenure_months,monthly_sessions,monthly_revenue,churn_label,snapshot_date
FROM raw_customer_snapshot
WHERE tenure_months>=0 AND monthly_sessions>=0 AND monthly_revenue>=0
  AND churn_label IN (0,1);

-- Semantic KPI layer: explicitly report numerator and denominator.
CREATE OR REPLACE VIEW mart_customer_kpis AS
SELECT COUNT(*) AS customer_count,
       SUM(monthly_revenue) AS total_monthly_revenue,
       AVG(monthly_revenue) AS average_monthly_revenue,
       COUNT(*) FILTER(WHERE churn_label=1) AS churned_customers,
       COUNT(*) FILTER(WHERE churn_label=1)::numeric/NULLIF(COUNT(*),0) AS churn_rate
FROM stg_customer_snapshot;
SELECT * FROM mart_customer_kpis;

-- Segment KPI view. This is descriptive segmentation by churn status.
SELECT churn_label,COUNT(*) customers,
       SUM(monthly_revenue) monthly_revenue,
       AVG(monthly_sessions) average_sessions,
       AVG(tenure_months) average_tenure
FROM stg_customer_snapshot GROUP BY churn_label ORDER BY churn_label;

-- Illustrative logistic scoring equation. Replace with fitted and validated parameters.
CREATE OR REPLACE VIEW churn_risk_scores AS
SELECT customer_id,churn_label,
       1.0/(1.0+EXP(-(-2.0-0.08*tenure_months-0.12*monthly_sessions))) AS churn_probability
FROM stg_customer_snapshot;
SELECT customer_id,churn_probability,
       CASE WHEN churn_probability>=0.50 THEN 'review_candidate' ELSE 'standard_monitoring' END AS suggested_queue
FROM churn_risk_scores ORDER BY churn_probability DESC;

-- Forecasting diagnostic: historical association only, not a time-series model.
SELECT REGR_SLOPE(monthly_revenue,tenure_months) revenue_per_tenure_slope,
       REGR_INTERCEPT(monthly_revenue,tenure_months) intercept,
       REGR_R2(monthly_revenue,tenure_months) r_squared
FROM stg_customer_snapshot;

-- Data quality and reconciliation report.
SELECT (SELECT COUNT(*) FROM raw_customer_snapshot) raw_rows,
       (SELECT COUNT(*) FROM stg_customer_snapshot) accepted_rows,
       (SELECT COUNT(*) FROM raw_customer_snapshot)-(SELECT COUNT(*) FROM stg_customer_snapshot) rejected_rows,
       (SELECT COUNT(DISTINCT customer_id) FROM stg_customer_snapshot) unique_customers;
