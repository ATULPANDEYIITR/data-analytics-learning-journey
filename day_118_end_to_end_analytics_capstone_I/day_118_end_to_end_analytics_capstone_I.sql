-- Day 118: End-to-End Analytics Capstone I
-- Preserve source records, make cleaning rules visible, and create EDA summaries.
CREATE SCHEMA IF NOT EXISTS day_118_end_to_end_analytics_capstone_I;
SET search_path TO day_118_end_to_end_analytics_capstone_I,public;

CREATE TABLE IF NOT EXISTS raw_customer_sales(
  customer_id INTEGER PRIMARY KEY,
  units INTEGER NOT NULL,
  unit_price NUMERIC(12,2) NOT NULL,
  revenue NUMERIC(14,2) NOT NULL,
  region_code INTEGER NOT NULL,
  source_loaded_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
INSERT INTO raw_customer_sales(customer_id,units,unit_price,revenue,region_code) VALUES
(1,2,50,100,1),
(2,3,45,135,1),
(3,1,120,120,2),
(4,4,30,120,2),
(5,2,55,110,1),
(6,5,20,100,3),
(7,3,70,210,3),
(8,2,65,130,2),
(9,-1,40,-40,2),
(10,4,0,0,3),
(11,6,35,210,1),
(12,2,90,180,3)
ON CONFLICT(customer_id) DO NOTHING;

-- Keep raw data intact; this cleaned view makes each exclusion rule explicit.
CREATE OR REPLACE VIEW stg_customer_sales AS
SELECT customer_id,units,unit_price,revenue,region_code
FROM raw_customer_sales
WHERE units>0 AND unit_price>0 AND revenue>=0;

-- Quality profile: rejected records remain visible in the source table.
SELECT COUNT(*) AS raw_count,
       COUNT(*) FILTER(WHERE units<=0) AS invalid_units,
       COUNT(*) FILTER(WHERE unit_price<=0) AS invalid_unit_price,
       COUNT(*) FILTER(WHERE revenue<0) AS invalid_revenue,
       (SELECT COUNT(*) FROM stg_customer_sales) AS accepted_count
FROM raw_customer_sales;

-- Univariate EDA and region-level profile.
SELECT COUNT(*) customers,ROUND(AVG(revenue),2) average_revenue,
       MIN(revenue) min_revenue,MAX(revenue) max_revenue,
       ROUND(STDDEV_SAMP(revenue),2) revenue_stddev
FROM stg_customer_sales;
SELECT region_code,COUNT(*) customers,SUM(units) units_sold,
       SUM(revenue) revenue,ROUND(AVG(revenue),2) average_revenue
FROM stg_customer_sales GROUP BY region_code ORDER BY region_code;

-- Relationship diagnostic; correlation is descriptive, not causal.
SELECT ROUND(CORR(units,revenue)::numeric,4) units_revenue_correlation
FROM stg_customer_sales;
