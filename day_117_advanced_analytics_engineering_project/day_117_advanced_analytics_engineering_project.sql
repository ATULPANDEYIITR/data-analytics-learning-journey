-- Day 117: Advanced Analytics Engineering Project
-- Raw -> staging -> customer dimension and order fact -> regional analytics mart.
CREATE SCHEMA IF NOT EXISTS day_117_advanced_analytics_engineering_project;
SET search_path TO day_117_advanced_analytics_engineering_project,public;

CREATE TABLE IF NOT EXISTS raw_orders(
  order_id INTEGER PRIMARY KEY,
  customer_id INTEGER NOT NULL,
  region_code INTEGER NOT NULL,
  net_amount NUMERIC(14,2) NOT NULL,
  valid_order_flag BOOLEAN NOT NULL,
  loaded_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);
INSERT INTO raw_orders(order_id,customer_id,region_code,net_amount,valid_order_flag) VALUES
(1,501,1,1200,TRUE),
(2,502,1,850,TRUE),
(3,503,2,640,TRUE),
(4,501,1,300,TRUE),
(5,504,2,910,TRUE),
(6,505,3,1100,TRUE),
(7,503,2,640,FALSE),
(8,506,3,720,TRUE),
(9,507,2,450,TRUE),
(10,508,1,1300,TRUE),
(11,509,3,990,TRUE),
(12,510,2,780,TRUE)
ON CONFLICT(order_id) DO NOTHING;

CREATE OR REPLACE VIEW stg_orders AS
SELECT order_id,customer_id,region_code,net_amount::numeric(14,2) net_amount
FROM raw_orders
WHERE valid_order_flag IS TRUE AND net_amount>=0;

CREATE TABLE IF NOT EXISTS dim_customer(
  customer_sk BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  customer_id INTEGER NOT NULL UNIQUE
);
INSERT INTO dim_customer(customer_id)
SELECT DISTINCT customer_id FROM stg_orders
ON CONFLICT(customer_id) DO NOTHING;

CREATE TABLE IF NOT EXISTS fact_order(
  order_id INTEGER PRIMARY KEY,
  customer_sk BIGINT NOT NULL REFERENCES dim_customer(customer_sk),
  region_code INTEGER NOT NULL,
  net_amount NUMERIC(14,2) NOT NULL CHECK(net_amount>=0)
);
INSERT INTO fact_order(order_id,customer_sk,region_code,net_amount)
SELECT s.order_id,d.customer_sk,s.region_code,s.net_amount
FROM stg_orders s JOIN dim_customer d USING(customer_id)
ON CONFLICT(order_id) DO NOTHING;

CREATE OR REPLACE VIEW mart_regional_performance AS
SELECT region_code,COUNT(*) order_count,
       COUNT(DISTINCT customer_sk) customer_count,
       SUM(net_amount) net_revenue,
       AVG(net_amount) average_order_value
FROM fact_order GROUP BY region_code;

SELECT * FROM mart_regional_performance ORDER BY region_code;

-- Data tests: duplicate grain, missing dimension keys, invalid fact amounts.
SELECT order_id,COUNT(*) FROM fact_order GROUP BY order_id HAVING COUNT(*)>1;
SELECT COUNT(*) AS facts_without_customer
FROM fact_order f LEFT JOIN dim_customer d USING(customer_sk)
WHERE d.customer_sk IS NULL;
SELECT COUNT(*) AS invalid_amounts FROM fact_order WHERE net_amount<0;

-- Reconciliation: accepted staging total must equal the fact and mart totals.
SELECT (SELECT COALESCE(SUM(net_amount),0) FROM stg_orders) staging_total,
       (SELECT COALESCE(SUM(net_amount),0) FROM fact_order) fact_total,
       (SELECT COALESCE(SUM(net_revenue),0) FROM mart_regional_performance) mart_total;
