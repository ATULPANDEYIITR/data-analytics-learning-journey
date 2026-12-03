/*
=================================================================
TABLEAU CALCULATIONS: POSTGRESQL ANALYTICAL DATA MODEL
=================================================================

Implements:
1. Sales aggregation
2. Table calculations using window functions
3. FIXED, INCLUDE, and EXCLUDE LOD equivalents
4. Parameter-driven analysis
5. Static and dynamic sets
6. Set union, intersection, and difference
7. Filtering and eligibility evaluation
8. Analytical reporting
9. Data integrity and transaction management

Target: PostgreSQL 15+
=================================================================
*/

-- =============================================================
-- 1. SCHEMA
-- =============================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tableau_analytics;

SET search_path TO tableau_analytics, public;

-- =============================================================
-- 2. DOMAIN TABLES
-- =============================================================

CREATE TABLE IF NOT EXISTS customers (
    customer_id VARCHAR(20) PRIMARY KEY,
    customer_name VARCHAR(100) NOT NULL,
    segment VARCHAR(30) NOT NULL,

    CONSTRAINT valid_segment CHECK (
        segment IN ('Consumer', 'Corporate', 'Home Office')
    )
);

CREATE TABLE IF NOT EXISTS regions (
    region_id SMALLINT PRIMARY KEY,
    region_name VARCHAR(30) NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS categories (
    category_id SMALLINT PRIMARY KEY,
    category_name VARCHAR(60) NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS sales (
    sale_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id VARCHAR(30) NOT NULL UNIQUE,
    order_date DATE NOT NULL,
    customer_id VARCHAR(20) NOT NULL,
    region_id SMALLINT NOT NULL,
    category_id SMALLINT NOT NULL,
    subcategory VARCHAR(60) NOT NULL,
    sales NUMERIC(14,2) NOT NULL,
    profit NUMERIC(14,2) NOT NULL,
    quantity INTEGER NOT NULL,

    CONSTRAINT fk_customer
        FOREIGN KEY (customer_id)
        REFERENCES customers(customer_id),

    CONSTRAINT fk_region
        FOREIGN KEY (region_id)
        REFERENCES regions(region_id),

    CONSTRAINT fk_category
        FOREIGN KEY (category_id)
        REFERENCES categories(category_id),

    CONSTRAINT nonnegative_sales
        CHECK (sales >= 0),

    CONSTRAINT valid_quantity
        CHECK (quantity > 0)
);

-- =============================================================
-- 3. PARAMETER MANAGEMENT
-- =============================================================

CREATE TABLE IF NOT EXISTS analysis_parameters (
    parameter_name VARCHAR(50) PRIMARY KEY,
    parameter_type VARCHAR(20) NOT NULL,
    parameter_value JSONB NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT valid_parameter_type CHECK (
        parameter_type IN ('NUMBER', 'INTEGER', 'TEXT')
    )
);

INSERT INTO analysis_parameters (
    parameter_name,
    parameter_type,
    parameter_value
)
VALUES
    ('minimum_sales', 'NUMBER', '500'::jsonb),
    ('top_n', 'INTEGER', '3'::jsonb),
    ('selected_region', 'TEXT', '"All"'::jsonb),
    ('profit_target', 'NUMBER', '200'::jsonb)
ON CONFLICT (parameter_name) DO NOTHING;

-- =============================================================
-- 4. SET MEMBERSHIP
-- =============================================================

CREATE TABLE IF NOT EXISTS analytical_sets (
    set_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    set_name VARCHAR(100) NOT NULL UNIQUE,
    set_type VARCHAR(20) NOT NULL,

    CONSTRAINT valid_set_type CHECK (
        set_type IN ('STATIC', 'DYNAMIC')
    )
);

CREATE TABLE IF NOT EXISTS set_members (
    set_id BIGINT NOT NULL,
    customer_id VARCHAR(20) NOT NULL,
    added_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (set_id, customer_id),

    FOREIGN KEY (set_id)
        REFERENCES analytical_sets(set_id)
        ON DELETE CASCADE,

    FOREIGN KEY (customer_id)
        REFERENCES customers(customer_id)
);

-- =============================================================
-- 5. INDEXES
-- =============================================================

CREATE INDEX IF NOT EXISTS idx_sales_order_date
    ON sales(order_date);

CREATE INDEX IF NOT EXISTS idx_sales_region_date
    ON sales(region_id, order_date);

CREATE INDEX IF NOT EXISTS idx_sales_customer
    ON sales(customer_id);

CREATE INDEX IF NOT EXISTS idx_sales_category
    ON sales(category_id);

CREATE INDEX IF NOT EXISTS idx_sales_customer_date
    ON sales(customer_id, order_date);

CREATE INDEX IF NOT EXISTS idx_set_members_customer
    ON set_members(customer_id);

-- =============================================================
-- 6. SAMPLE DATA
-- =============================================================

INSERT INTO regions(region_id, region_name)
VALUES
    (1, 'East'),
    (2, 'West'),
    (3, 'North'),
    (4, 'South')
ON CONFLICT DO NOTHING;

INSERT INTO categories(category_id, category_name)
VALUES
    (1, 'Technology'),
    (2, 'Furniture'),
    (3, 'Office Supplies')
ON CONFLICT DO NOTHING;

INSERT INTO customers(
    customer_id,
    customer_name,
    segment
)
VALUES
    ('C01', 'Customer One', 'Consumer'),
    ('C02', 'Customer Two', 'Corporate'),
    ('C03', 'Customer Three', 'Consumer'),
    ('C04', 'Customer Four', 'Corporate'),
    ('C05', 'Customer Five', 'Consumer'),
    ('C06', 'Customer Six', 'Corporate'),
    ('C07', 'Customer Seven', 'Home Office'),
    ('C08', 'Customer Eight', 'Corporate')
ON CONFLICT DO NOTHING;

INSERT INTO sales (
    order_id,
    order_date,
    customer_id,
    region_id,
    category_id,
    subcategory,
    sales,
    profit,
    quantity
)
VALUES
    ('O001', '2026-01-05', 'C01', 1, 1, 'Phones', 1200, 240, 2),
    ('O002', '2026-01-08', 'C02', 1, 2, 'Chairs', 800, 120, 4),
    ('O003', '2026-01-12', 'C01', 2, 1, 'Laptops', 2500, 500, 1),
    ('O004', '2026-01-15', 'C03', 2, 3, 'Paper', 300, 60, 10),
    ('O005', '2026-02-03', 'C04', 3, 1, 'Phones', 1800, 360, 3),
    ('O006', '2026-02-10', 'C02', 3, 2, 'Tables', 1400, 140, 2),
    ('O007', '2026-02-14', 'C05', 4, 1, 'Laptops', 3200, 640, 2),
    ('O008', '2026-02-18', 'C06', 4, 3, 'Paper', 450, 90, 15),
    ('O009', '2026-03-02', 'C03', 1, 1, 'Phones', 1600, 320, 2),
    ('O010', '2026-03-08', 'C07', 2, 2, 'Chairs', 900, 135, 3),
    ('O011', '2026-03-11', 'C01', 3, 3, 'Paper', 250, 50, 8),
    ('O012', '2026-03-20', 'C08', 4, 1, 'Laptops', 4000, 800, 2)
ON CONFLICT (order_id) DO NOTHING;

-- =============================================================
-- 7. PARAMETER VALIDATION FUNCTION
-- =============================================================

CREATE OR REPLACE FUNCTION validate_analysis_parameter()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.parameter_type IN ('NUMBER', 'INTEGER') THEN
        IF jsonb_typeof(NEW.parameter_value) <> 'number' THEN
            RAISE EXCEPTION
                'Parameter % requires a numeric value',
                NEW.parameter_name;
        END IF;

        IF (NEW.parameter_value #>> '{}')::NUMERIC < 0 THEN
            RAISE EXCEPTION
                'Parameter % cannot be negative',
                NEW.parameter_name;
        END IF;
    END IF;

    IF NEW.parameter_name = 'top_n' THEN
        IF (NEW.parameter_value #>> '{}')::NUMERIC < 1
           OR (NEW.parameter_value #>> '{}')::NUMERIC > 100
           OR (NEW.parameter_value #>> '{}')::NUMERIC <>
              trunc((NEW.parameter_value #>> '{}')::NUMERIC) THEN
            RAISE EXCEPTION 'top_n must be an integer between 1 and 100';
        END IF;
    END IF;

    IF NEW.parameter_name = 'selected_region' THEN
        IF NEW.parameter_value #>> '{}' NOT IN
            ('All', 'East', 'West', 'North', 'South') THEN
            RAISE EXCEPTION 'Unknown region parameter';
        END IF;
    END IF;

    NEW.updated_at := CURRENT_TIMESTAMP;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_parameter
ON analysis_parameters;

CREATE TRIGGER trg_validate_parameter
BEFORE INSERT OR UPDATE ON analysis_parameters
FOR EACH ROW
EXECUTE FUNCTION validate_analysis_parameter();

-- =============================================================
-- 8. PARAMETER UPDATE PROCEDURE
-- =============================================================

CREATE OR REPLACE PROCEDURE update_analysis_parameter(
    p_name VARCHAR(50),
    p_type VARCHAR(20),
    p_value JSONB
)
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO analysis_parameters (
        parameter_name,
        parameter_type,
        parameter_value
    )
    VALUES (
        p_name,
        p_type,
        p_value
    )
    ON CONFLICT (parameter_name)
    DO UPDATE SET
        parameter_type = EXCLUDED.parameter_type,
        parameter_value = EXCLUDED.parameter_value,
        updated_at = CURRENT_TIMESTAMP;
END;
$$;

-- =============================================================
-- 9. AGGREGATION VIEW
-- =============================================================

CREATE OR REPLACE VIEW v_sales_by_region AS
SELECT
    r.region_name,
    SUM(s.sales) AS total_sales,
    SUM(s.profit) AS total_profit,
    SUM(s.quantity) AS total_quantity,
    COUNT(*) AS order_count
FROM sales s
JOIN regions r ON r.region_id = s.region_id
GROUP BY r.region_name;

-- =============================================================
-- 10. TABLE CALCULATIONS
-- =============================================================

/*
Running sum:
Equivalent to RUNNING_SUM(SUM([Sales])).

The ORDER BY defines the addressing order.
The window partition defines the calculation partition.
*/

CREATE OR REPLACE VIEW v_table_calculations AS
SELECT
    region_name,
    total_sales,

    SUM(total_sales) OVER (
        ORDER BY region_name
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS running_sales,

    ROUND(
        100.0 * total_sales /
        NULLIF(SUM(total_sales) OVER (), 0),
        2
    ) AS percent_of_total,

    RANK() OVER (
        ORDER BY total_sales DESC
    ) AS competition_rank,

    DENSE_RANK() OVER (
        ORDER BY total_sales DESC
    ) AS dense_rank,

    LAG(total_sales, 1) OVER (
        ORDER BY region_name
    ) AS previous_region_sales,

    LEAD(total_sales, 1) OVER (
        ORDER BY region_name
    ) AS next_region_sales,

    AVG(total_sales) OVER (
        ORDER BY region_name
        ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
    ) AS moving_average_3_rows

FROM v_sales_by_region;

-- Partitioned table calculations.

CREATE OR REPLACE VIEW v_category_region_calculations AS
SELECT
    r.region_name,
    c.category_name,
    SUM(s.sales) AS total_sales,

    SUM(SUM(s.sales)) OVER (
        PARTITION BY r.region_name
        ORDER BY c.category_name
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS regional_running_total,

    RANK() OVER (
        PARTITION BY r.region_name
        ORDER BY SUM(s.sales) DESC
    ) AS category_rank_within_region

FROM sales s
JOIN regions r ON r.region_id = s.region_id
JOIN categories c ON c.category_id = s.category_id
GROUP BY
    r.region_name,
    c.category_name;

-- =============================================================
-- 11. FIXED LOD EQUIVALENTS
-- =============================================================

/*
FIXED [Region] : SUM([Sales])

The calculation grain is Region regardless of
the visualization's displayed dimensions.
*/

CREATE OR REPLACE VIEW v_fixed_region AS
SELECT
    r.region_name,
    SUM(s.sales) AS fixed_region_sales
FROM sales s
JOIN regions r ON r.region_id = s.region_id
GROUP BY r.region_name;

/*
FIXED [Customer ID] : SUM([Sales])
*/

CREATE OR REPLACE VIEW v_fixed_customer AS
SELECT
    customer_id,
    SUM(sales) AS fixed_customer_sales
FROM sales
GROUP BY customer_id;

/*
FIXED [Customer ID] : AVG([Sales])
*/

CREATE OR REPLACE VIEW v_fixed_customer_average AS
SELECT
    customer_id,
    AVG(sales) AS average_order_value
FROM sales
GROUP BY customer_id;

-- =============================================================
-- 12. INCLUDE LOD EQUIVALENT
-- =============================================================

/*
View grain: Category.
INCLUDE [Region].

The intermediate result is Region + Category.
The outer query aggregates the finer-grain result
back to Category.
*/

CREATE OR REPLACE VIEW v_include_region_category AS
WITH finer_grain AS (
    SELECT
        c.category_name,
        r.region_name,
        SUM(s.sales) AS regional_category_sales
    FROM sales s
    JOIN categories c
        ON c.category_id = s.category_id
    JOIN regions r
        ON r.region_id = s.region_id
    GROUP BY
        c.category_name,
        r.region_name
)
SELECT
    category_name,
    SUM(regional_category_sales) AS included_category_sales,
    COUNT(*) AS contributing_regions
FROM finer_grain
GROUP BY category_name;

-- =============================================================
-- 13. EXCLUDE LOD EQUIVALENT
-- =============================================================

/*
View grain: Region + Category.
EXCLUDE [Region].

The result is aggregated at Category level.
*/

CREATE OR REPLACE VIEW v_exclude_region AS
SELECT
    c.category_name,
    SUM(s.sales) AS category_sales_without_region
FROM sales s
JOIN categories c ON c.category_id = s.category_id
GROUP BY c.category_name;

-- =============================================================
-- 14. PARAMETER-DRIVEN FILTERING
-- =============================================================

CREATE OR REPLACE VIEW v_parameter_filtered_sales AS
SELECT
    s.*,
    r.region_name,
    c.category_name
FROM sales s
JOIN regions r ON r.region_id = s.region_id
JOIN categories c ON c.category_id = s.category_id
CROSS JOIN analysis_parameters minimum_parameter
CROSS JOIN analysis_parameters region_parameter
WHERE minimum_parameter.parameter_name = 'minimum_sales'
  AND region_parameter.parameter_name = 'selected_region'
  AND s.sales >=
      (minimum_parameter.parameter_value #>> '{}')::NUMERIC
  AND (
      region_parameter.parameter_value #>> '{}' = 'All'
      OR r.region_name =
         region_parameter.parameter_value #>> '{}'
  );

-- Parameter-driven top N.

CREATE OR REPLACE VIEW v_parameter_top_regions AS
WITH region_totals AS (
    SELECT
        region_name,
        total_sales
    FROM v_sales_by_region
),
top_limit AS (
    SELECT
        (parameter_value #>> '{}')::INTEGER AS n
    FROM analysis_parameters
    WHERE parameter_name = 'top_n'
)
SELECT
    ranked.region_name,
    ranked.total_sales,
    ranked.region_rank
FROM (
    SELECT
        region_name,
        total_sales,
        ROW_NUMBER() OVER (
            ORDER BY total_sales DESC, region_name
        ) AS region_rank
    FROM region_totals
) ranked
CROSS JOIN top_limit
WHERE ranked.region_rank <= top_limit.n;

-- =============================================================
-- 15. STATIC SET MEMBERSHIP
-- =============================================================

INSERT INTO analytical_sets(set_name, set_type)
VALUES
    ('High Value Customers', 'STATIC'),
    ('Corporate Customers', 'STATIC'),
    ('Profitable Customers', 'DYNAMIC')
ON CONFLICT DO NOTHING;

INSERT INTO set_members(set_id, customer_id)
SELECT
    aset.set_id,
    customer.customer_id
FROM analytical_sets aset
CROSS JOIN customers customer
WHERE aset.set_name = 'High Value Customers'
  AND customer.customer_id IN ('C01', 'C05', 'C08')
ON CONFLICT DO NOTHING;

INSERT INTO set_members(set_id, customer_id)
SELECT
    aset.set_id,
    customer.customer_id
FROM analytical_sets aset
JOIN customers customer
    ON customer.segment = 'Corporate'
WHERE aset.set_name = 'Corporate Customers'
ON CONFLICT DO NOTHING;

-- =============================================================
-- 16. DYNAMIC SET REFRESH PROCEDURE
-- =============================================================

CREATE OR REPLACE PROCEDURE refresh_profitable_customer_set()
LANGUAGE plpgsql
AS $$
DECLARE
    v_set_id BIGINT;
    v_target NUMERIC;
BEGIN
    SELECT set_id
    INTO v_set_id
    FROM analytical_sets
    WHERE set_name = 'Profitable Customers'
      AND set_type = 'DYNAMIC';

    SELECT (parameter_value #>> '{}')::NUMERIC
    INTO v_target
    FROM analysis_parameters
    WHERE parameter_name = 'profit_target';

    IF v_set_id IS NULL OR v_target IS NULL THEN
        RAISE EXCEPTION 'Required set or parameter is missing';
    END IF;

    DELETE FROM set_members
    WHERE set_id = v_set_id;

    INSERT INTO set_members(set_id, customer_id)
    SELECT
        v_set_id,
        customer_id
    FROM sales
    GROUP BY customer_id
    HAVING SUM(profit) >= v_target;
END;
$$;

-- =============================================================
-- 17. SET UNION, INTERSECTION, DIFFERENCE
-- =============================================================

CREATE OR REPLACE VIEW v_customer_set_union AS
SELECT customer_id
FROM set_members sm
JOIN analytical_sets aset USING (set_id)
WHERE aset.set_name = 'High Value Customers'

UNION

SELECT customer_id
FROM set_members sm
JOIN analytical_sets aset USING (set_id)
WHERE aset.set_name = 'Corporate Customers';

CREATE OR REPLACE VIEW v_customer_set_intersection AS
SELECT customer_id
FROM set_members sm
JOIN analytical_sets aset USING (set_id)
WHERE aset.set_name = 'High Value Customers'

INTERSECT

SELECT customer_id
FROM set_members sm
JOIN analytical_sets aset USING (set_id)
WHERE aset.set_name = 'Corporate Customers';

CREATE OR REPLACE VIEW v_customer_set_difference AS
SELECT customer_id
FROM set_members sm
JOIN analytical_sets aset USING (set_id)
WHERE aset.set_name = 'High Value Customers'

EXCEPT

SELECT customer_id
FROM set_members sm
JOIN analytical_sets aset USING (set_id)
WHERE aset.set_name = 'Corporate Customers';

-- =============================================================
-- 18. PROFIT TARGET EVALUATION
-- =============================================================

CREATE OR REPLACE VIEW v_region_profit_evaluation AS
SELECT
    r.region_name,
    SUM(s.profit) AS regional_profit,
    p.target,
    CASE
        WHEN SUM(s.profit) >= p.target THEN 'TARGET MET'
        ELSE 'BELOW TARGET'
    END AS evaluation_status
FROM sales s
JOIN regions r ON r.region_id = s.region_id
CROSS JOIN (
    SELECT
        (parameter_value #>> '{}')::NUMERIC AS target
    FROM analysis_parameters
    WHERE parameter_name = 'profit_target'
) p
GROUP BY r.region_name, p.target;

-- =============================================================
-- 19. ANALYTICAL REPORTING VIEW
-- =============================================================

CREATE OR REPLACE VIEW v_analytical_report AS
SELECT
    t.region_name,
    t.total_sales,
    t.running_sales,
    t.percent_of_total,
    t.competition_rank,
    p.total_profit,
    p.evaluation_status
FROM v_table_calculations t
JOIN v_region_profit_evaluation p
    ON p.region_name = t.region_name;

-- =============================================================
-- 20. REUSABLE ANALYTICAL FUNCTION
-- =============================================================

CREATE OR REPLACE FUNCTION get_customer_sales(
    p_customer_id VARCHAR(20)
)
RETURNS NUMERIC
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_total NUMERIC;
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM customers
        WHERE customer_id = p_customer_id
    ) THEN
        RAISE EXCEPTION
            'Unknown customer: %',
            p_customer_id;
    END IF;

    SELECT COALESCE(SUM(sales), 0)
    INTO v_total
    FROM sales
    WHERE customer_id = p_customer_id;

    RETURN v_total;
END;
$$;

-- =============================================================
-- 21. REPORTING AND RETRIEVAL QUERIES
-- =============================================================

-- Regional sales aggregation.
SELECT *
FROM v_sales_by_region
ORDER BY total_sales DESC;

-- Table calculations.
SELECT *
FROM v_table_calculations
ORDER BY region_name;

-- Partitioned ranking.
SELECT *
FROM v_category_region_calculations
ORDER BY region_name, category_rank_within_region;

-- FIXED LOD.
SELECT *
FROM v_fixed_customer
ORDER BY fixed_customer_sales DESC;

-- INCLUDE LOD.
SELECT *
FROM v_include_region_category
ORDER BY included_category_sales DESC;

-- EXCLUDE LOD.
SELECT *
FROM v_exclude_region
ORDER BY category_sales_without_region DESC;

-- Parameter filtering.
SELECT *
FROM v_parameter_filtered_sales
ORDER BY order_date, order_id;

-- Top N.
SELECT *
FROM v_parameter_top_regions
ORDER BY region_rank;

-- Profit evaluation.
SELECT *
FROM v_region_profit_evaluation;

-- =============================================================
-- 22. WORKFLOW PROCESSING
-- =============================================================

CALL refresh_profitable_customer_set();

SELECT
    aset.set_name,
    sm.customer_id,
    c.customer_name
FROM set_members sm
JOIN analytical_sets aset ON aset.set_id = sm.set_id
JOIN customers c ON c.customer_id = sm.customer_id
ORDER BY aset.set_name, sm.customer_id;

-- Set union.
SELECT * FROM v_customer_set_union
ORDER BY customer_id;

-- Set intersection.
SELECT * FROM v_customer_set_intersection
ORDER BY customer_id;

-- Set difference.
SELECT * FROM v_customer_set_difference
ORDER BY customer_id;

-- Customer-specific analytical retrieval.
SELECT get_customer_sales('C01');

-- =============================================================
-- 23. PARAMETER VALIDATION TEST
-- =============================================================

DO $$
BEGIN
    BEGIN
        CALL update_analysis_parameter(
            'top_n',
            'INTEGER',
            '0'::jsonb
        );

        RAISE EXCEPTION 'Invalid parameter test failed';

    EXCEPTION
        WHEN OTHERS THEN
            IF SQLERRM = 'Invalid parameter test failed' THEN
                RAISE;
            END IF;

            RAISE NOTICE
                'Expected parameter validation: %',
                SQLERRM;
    END;
END;
$$;

-- =============================================================
-- 24. TRANSACTIONAL PARAMETER UPDATE
-- =============================================================

SAVEPOINT parameter_update_checkpoint;

CALL update_analysis_parameter(
    'top_n',
    'INTEGER',
    '2'::jsonb
);

CALL update_analysis_parameter(
    'minimum_sales',
    'NUMBER',
    '1000'::jsonb
);

-- Validate the updated configuration.
SELECT
    parameter_name,
    parameter_value,
    updated_at
FROM analysis_parameters
ORDER BY parameter_name;

-- The example commits the parameter changes.
RELEASE SAVEPOINT parameter_update_checkpoint;

COMMIT;

-- =============================================================
-- 25. FINAL PERFORMANCE AND DATA QUALITY QUERIES
-- =============================================================

-- Check duplicate order identifiers.
SELECT
    order_id,
    COUNT(*) AS duplicate_count
FROM sales
GROUP BY order_id
HAVING COUNT(*) > 1;

-- Detect unexpected sales values.
SELECT *
FROM sales
WHERE sales < 0
   OR quantity <= 0;

-- Customer concentration.
SELECT
    customer_id,
    SUM(sales) AS customer_sales,
    ROUND(
        100.0 * SUM(sales) /
        NULLIF((SELECT SUM(sales) FROM sales), 0),
        2
    ) AS sales_contribution_percentage
FROM sales
GROUP BY customer_id
ORDER BY customer_sales DESC;

-- Query plan inspection.
EXPLAIN (ANALYZE, BUFFERS)
SELECT
    customer_id,
    SUM(sales)
FROM sales
WHERE order_date >= DATE '2026-01-01'
GROUP BY customer_id;

/*
PERFORMANCE NOTES

1. Indexes support selective filters and common joins.
2. Window functions calculate over aggregated result sets.
3. LOD equivalents use explicit GROUP BY operations.
4. Dynamic set membership is materialized by a refresh procedure.
5. Parameter values are stored as JSONB and validated before use.
6. Views provide reusable logical definitions, not automatically
   materialized intermediate results.
7. Large analytical workloads may benefit from materialized views,
   incremental refresh, partitioning, and workload-specific indexes.

SECURITY NOTES

1. Application roles should receive only required schema privileges.
2. Parameter updates should be restricted to authorized roles.
3. Use parameterized SQL in application integrations.
4. Do not grant application users unrestricted DDL privileges.
5. Sensitive customer data should be protected through appropriate
   access controls and row-level security where required.
*/
