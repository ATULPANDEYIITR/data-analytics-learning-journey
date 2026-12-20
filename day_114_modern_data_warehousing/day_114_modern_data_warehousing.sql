-- Day 114: Modern Data Warehousing
-- Star schema with one fact row per order and a Type 2 customer dimension.
CREATE SCHEMA IF NOT EXISTS day_114_modern_data_warehousing;
SET search_path TO day_114_modern_data_warehousing,public;

CREATE TABLE IF NOT EXISTS dim_customer(
  customer_sk BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  customer_id INTEGER NOT NULL,
  region_code INTEGER NOT NULL,
  effective_start DATE NOT NULL,
  effective_end DATE,
  is_current BOOLEAN NOT NULL,
  CHECK(effective_end IS NULL OR effective_end>=effective_start)
);
CREATE UNIQUE INDEX IF NOT EXISTS uq_dim_customer_current
  ON dim_customer(customer_id) WHERE is_current;

CREATE TABLE IF NOT EXISTS fact_order(
  order_id INTEGER PRIMARY KEY,
  customer_sk BIGINT NOT NULL REFERENCES dim_customer(customer_sk),
  order_date DATE NOT NULL,
  order_value NUMERIC(14,2) NOT NULL CHECK(order_value>=0)
);

-- Customer 501 changes region; the previous version remains available.
INSERT INTO dim_customer(customer_id,region_code,effective_start,effective_end,is_current) VALUES
(501,1,'2026-01-01','2026-01-02',FALSE),
(501,2,'2026-01-03',NULL,TRUE),
(502,1,'2026-01-01',NULL,TRUE),
(503,2,'2026-01-01',NULL,TRUE),
(504,3,'2026-01-01',NULL,TRUE),
(505,3,'2026-01-01',NULL,TRUE)
ON CONFLICT DO NOTHING;

-- Resolve each fact to the dimension version valid on its order date.
INSERT INTO fact_order(order_id,customer_sk,order_date,order_value)
SELECT v.order_id,d.customer_sk,v.order_date,v.order_value
FROM (VALUES
 (1::int,501::int,120::numeric,'2026-01-01'::date),
 (2::int,502::int,80::numeric,'2026-01-02'::date),
 (3::int,501::int,140::numeric,'2026-01-03'::date),
 (4::int,503::int,210::numeric,'2026-01-04'::date),
 (5::int,504::int,90::numeric,'2026-01-05'::date),
 (6::int,502::int,110::numeric,'2026-01-06'::date),
 (7::int,501::int,160::numeric,'2026-01-07'::date),
 (8::int,505::int,175::numeric,'2026-01-08'::date),
 (9::int,503::int,95::numeric,'2026-01-09'::date),
 (10::int,504::int,130::numeric,'2026-01-10'::date)
) AS v(order_id,customer_id,order_value,order_date)
JOIN dim_customer d ON d.customer_id=v.customer_id
 AND v.order_date>=d.effective_start
 AND (d.effective_end IS NULL OR v.order_date<=d.effective_end)
ON CONFLICT(order_id) DO NOTHING;

-- Historical revenue uses the dimension version stored on each fact.
SELECT d.region_code,COUNT(*) orders,SUM(f.order_value) revenue,
       AVG(f.order_value) average_order_value
FROM fact_order f JOIN dim_customer d ON d.customer_sk=f.customer_sk
GROUP BY d.region_code ORDER BY d.region_code;

-- Warehouse integrity checks.
SELECT customer_id,COUNT(*) current_versions
FROM dim_customer WHERE is_current
GROUP BY customer_id HAVING COUNT(*)<>1;
SELECT COUNT(*) AS facts_without_dimension
FROM fact_order f LEFT JOIN dim_customer d ON d.customer_sk=f.customer_sk
WHERE d.customer_sk IS NULL;
