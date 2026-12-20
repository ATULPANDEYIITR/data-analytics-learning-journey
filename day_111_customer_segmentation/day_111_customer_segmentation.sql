-- Day 111: Customer Segmentation
-- PostgreSQL 14+. NTILE creates rule-based bands; it is not K-Means.
CREATE SCHEMA IF NOT EXISTS day_111_customer_segmentation;
SET search_path TO day_111_customer_segmentation, public;

CREATE TABLE IF NOT EXISTS customers (
  customer_id INTEGER PRIMARY KEY,
  monthly_sessions INTEGER NOT NULL CHECK(monthly_sessions >= 0),
  average_spend NUMERIC(12,2) NOT NULL CHECK(average_spend >= 0),
  lifetime_value NUMERIC(14,2) NOT NULL CHECK(lifetime_value >= 0),
  region_code INTEGER NOT NULL
);

INSERT INTO customers VALUES
(1,2,120,600,1),
(2,3,135,650,1),
(3,8,480,2400,2),
(4,9,510,2600,2),
(5,4,160,800,1),
(6,12,720,3900,3),
(7,11,680,3600,3),
(8,2,100,520,1),
(9,7,430,2100,2),
(10,13,760,4200,3),
(11,8,455,2250,2),
(12,12,700,3800,3)
ON CONFLICT(customer_id) DO NOTHING;

-- 1. Build separate tercile bands to make the chosen thresholds auditable.
WITH session_bands AS (
  SELECT customer_id,monthly_sessions,average_spend,lifetime_value,region_code,
         NTILE(3) OVER(ORDER BY monthly_sessions) AS session_band
  FROM customers
), combined AS (
  SELECT *,NTILE(3) OVER(ORDER BY average_spend) AS spend_band
  FROM session_bands
)
SELECT session_band,spend_band,COUNT(*) customer_count,
       ROUND(AVG(monthly_sessions),2) avg_sessions,
       ROUND(AVG(average_spend),2) avg_spend,
       ROUND(AVG(lifetime_value),2) avg_lifetime_value
FROM combined
GROUP BY session_band,spend_band
ORDER BY session_band,spend_band;

-- 2. Profile the customer records within a band; labels describe rank bands only.
WITH ranked AS (
  SELECT *,NTILE(3) OVER(ORDER BY average_spend) AS spend_band
  FROM customers
)
SELECT customer_id,monthly_sessions,average_spend,lifetime_value,spend_band,
       RANK() OVER(PARTITION BY spend_band ORDER BY lifetime_value DESC) AS value_rank
FROM ranked
ORDER BY spend_band,value_rank;

-- 3. Inspect the numeric feature scales before selecting a distance metric.
SELECT MIN(monthly_sessions) min_sessions,MAX(monthly_sessions) max_sessions,
       MIN(average_spend) min_spend,MAX(average_spend) max_spend,
       CORR(monthly_sessions,average_spend) feature_correlation
FROM customers;

-- In a production clustering exercise, standardize features, compare several K
-- values with inertia/silhouette and validate cluster stability before activation.
