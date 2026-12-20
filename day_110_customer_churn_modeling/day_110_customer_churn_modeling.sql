-- Day 110: Customer Churn Modeling
-- PostgreSQL 14+. The coefficients below are illustrative SQL scoring values,
-- not coefficients fitted by this script.
CREATE SCHEMA IF NOT EXISTS day_110_customer_churn_modeling;
SET search_path TO day_110_customer_churn_modeling, public;

CREATE TABLE IF NOT EXISTS customers (
  customer_id INTEGER PRIMARY KEY,
  monthly_sessions INTEGER NOT NULL CHECK (monthly_sessions >= 0),
  support_tickets INTEGER NOT NULL CHECK (support_tickets >= 0),
  churn_label SMALLINT NOT NULL CHECK (churn_label IN (0,1)),
  plan_code INTEGER NOT NULL,
  scored_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

INSERT INTO customers(customer_id,monthly_sessions,support_tickets,churn_label,plan_code) VALUES
(1,2,1,0,1),
(2,3,4,1,1),
(3,8,0,0,2),
(4,1,5,1,1),
(5,7,1,0,2),
(6,2,6,1,1),
(7,9,0,0,2),
(8,3,3,1,1),
(9,6,1,0,2),
(10,1,7,1,1),
(11,8,2,0,2),
(12,2,5,1,1)
ON CONFLICT(customer_id) DO NOTHING;

-- 1. Probability scoring. Replace coefficients with validated fitted parameters.
CREATE OR REPLACE VIEW churn_scores AS
SELECT customer_id, churn_label,
       1.0/(1.0+EXP(-(-2.4 + 0.16*monthly_sessions + 0.75*support_tickets))) AS churn_probability
FROM customers;

-- 2. Confusion matrix at an explicit decision threshold.
WITH classified AS (
  SELECT *, churn_probability >= 0.50 AS predicted_churn FROM churn_scores
)
SELECT COUNT(*) FILTER(WHERE churn_label=1 AND predicted_churn) AS true_positive,
       COUNT(*) FILTER(WHERE churn_label=0 AND NOT predicted_churn) AS true_negative,
       COUNT(*) FILTER(WHERE churn_label=0 AND predicted_churn) AS false_positive,
       COUNT(*) FILTER(WHERE churn_label=1 AND NOT predicted_churn) AS false_negative,
       ROUND(AVG(churn_probability)::numeric,3) AS average_predicted_risk
FROM classified;

-- 3. Precision, recall and F1. NULLIF avoids division-by-zero failures.
WITH classified AS (
  SELECT *, churn_probability >= 0.50 AS predicted_churn FROM churn_scores
), counts AS (
  SELECT COUNT(*) FILTER(WHERE churn_label=1 AND predicted_churn) tp,
         COUNT(*) FILTER(WHERE churn_label=0 AND predicted_churn) fp,
         COUNT(*) FILTER(WHERE churn_label=1 AND NOT predicted_churn) fn
  FROM classified
), metrics AS (
  SELECT tp,fp,fn,tp::numeric/NULLIF(tp+fp,0) precision,
         tp::numeric/NULLIF(tp+fn,0) recall FROM counts
)
SELECT tp,fp,fn,ROUND(precision,3) precision,ROUND(recall,3) recall,
       ROUND(2*precision*recall/NULLIF(precision+recall,0),3) f1
FROM metrics;

-- 4. Threshold review. Operational teams should select a threshold using
-- intervention capacity, expected retention value and false-alert costs.
SELECT threshold,
       COUNT(*) FILTER(WHERE churn_probability >= threshold) AS customers_flagged
FROM churn_scores
CROSS JOIN (VALUES (0.30::numeric),(0.50::numeric),(0.70::numeric)) t(threshold)
GROUP BY threshold ORDER BY threshold;

-- 5. Basic target balance check before interpreting accuracy.
SELECT churn_label,COUNT(*) AS customers,
       ROUND(100.0*COUNT(*)/SUM(COUNT(*)) OVER(),2) AS population_percent
FROM customers GROUP BY churn_label ORDER BY churn_label;
