-- Day 113: Analytics Engineering
-- A compact ELT workflow: raw source -> staging rules -> regional mart.
CREATE SCHEMA IF NOT EXISTS day_113_analytics_engineering;
SET search_path TO day_113_analytics_engineering,public;

CREATE TABLE IF NOT EXISTS raw_orders(
  order_id INTEGER PRIMARY KEY,
  customer_id INTEGER NOT NULL,
  region_code INTEGER NOT NULL,
  net_amount NUMERIC(14,2) NOT NULL,
  settled_flag BOOLEAN NOT NULL,
  ingested_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

INSERT INTO raw_orders(order_id,customer_id,region_code,net_amount,settled_flag) VALUES
(1,501,1,1200,TRUE),
(2,502,1,850,TRUE),
(3,503,2,640,TRUE),
(4,501,1,300,FALSE),
(5,504,2,910,TRUE),
(6,505,3,1100,TRUE),
(7,503,2,640,TRUE),
(8,506,3,720,TRUE),
(9,507,2,450,FALSE),
(10,508,1,1300,TRUE),
(11,509,3,990,TRUE),
(12,510,2,780,TRUE)
ON CONFLICT(order_id) DO NOTHING;

-- Staging: normalize the business fields and retain only settled positive orders.
CREATE OR REPLACE VIEW stg_orders AS
SELECT order_id,customer_id,region_code,net_amount::numeric(14,2) net_amount,
       ingested_at
FROM raw_orders
WHERE settled_flag IS TRUE AND net_amount > 0;

-- Mart: one row per region. Declare this grain in downstream BI documentation.
CREATE OR REPLACE VIEW mart_regional_revenue AS
SELECT region_code,COUNT(*) AS settled_orders,
       SUM(net_amount) AS net_revenue,
       AVG(net_amount) AS average_order_value
FROM stg_orders
GROUP BY region_code;

SELECT * FROM mart_regional_revenue ORDER BY region_code;

-- Tests: unique source key is enforced by the primary key; inspect rejected rows.
SELECT COUNT(*) AS raw_rows,
       COUNT(*) FILTER(WHERE NOT settled_flag OR net_amount<=0) AS rejected_rows,
       COUNT(DISTINCT order_id) AS unique_orders
FROM raw_orders;

-- Reconciliation check: total mart revenue must equal the valid staging total.
SELECT (SELECT COALESCE(SUM(net_amount),0) FROM stg_orders) AS staging_revenue,
       (SELECT COALESCE(SUM(net_revenue),0) FROM mart_regional_revenue) AS mart_revenue;
