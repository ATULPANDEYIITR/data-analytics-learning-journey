/*
============================================================
TABLEAU VISUALIZATION ANALYTICS
PostgreSQL 15+

Relational analytical model supporting:
1. Bar charts
2. Line charts
3. Scatter plots
4. Geographic maps
5. Heatmaps
6. Treemaps
7. Box plots

Includes data ingestion, validation, aggregation,
visualization datasets, reporting and access controls.
============================================================
*/

BEGIN;

CREATE SCHEMA IF NOT EXISTS tableau_analytics;

SET search_path TO tableau_analytics, public;

-- ========================================================
-- 1. DIMENSION TABLES
-- ========================================================

CREATE TABLE IF NOT EXISTS regions (
    region_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    region_name VARCHAR(100) NOT NULL UNIQUE,
    latitude NUMERIC(9,6) NOT NULL,
    longitude NUMERIC(9,6) NOT NULL,

    CONSTRAINT valid_latitude
        CHECK (latitude BETWEEN -90 AND 90),

    CONSTRAINT valid_longitude
        CHECK (longitude BETWEEN -180 AND 180)
);

CREATE TABLE IF NOT EXISTS categories (
    category_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    category_name VARCHAR(100) NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS calendar_months (
    month_number SMALLINT PRIMARY KEY,
    month_name VARCHAR(3) NOT NULL UNIQUE,

    CONSTRAINT valid_month
        CHECK (month_number BETWEEN 1 AND 12)
);

CREATE TABLE IF NOT EXISTS sales (
    sale_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    region_id BIGINT NOT NULL
        REFERENCES regions(region_id),

    category_id BIGINT NOT NULL
        REFERENCES categories(category_id),

    month_number SMALLINT NOT NULL
        REFERENCES calendar_months(month_number),

    sales_amount NUMERIC(14,2) NOT NULL,
    profit_amount NUMERIC(14,2) NOT NULL,
    quantity INTEGER NOT NULL,

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT nonnegative_sales
        CHECK (sales_amount >= 0),

    CONSTRAINT nonnegative_quantity
        CHECK (quantity >= 0),

    CONSTRAINT valid_profit
        CHECK (profit_amount > -1000000000000)
);

CREATE INDEX IF NOT EXISTS idx_sales_region
    ON sales(region_id);

CREATE INDEX IF NOT EXISTS idx_sales_category
    ON sales(category_id);

CREATE INDEX IF NOT EXISTS idx_sales_month
    ON sales(month_number);

CREATE INDEX IF NOT EXISTS idx_sales_region_month
    ON sales(region_id, month_number);

CREATE INDEX IF NOT EXISTS idx_sales_category_month
    ON sales(category_id, month_number);

CREATE INDEX IF NOT EXISTS idx_sales_created_at
    ON sales(created_at);

-- ========================================================
-- 2. DATA GOVERNANCE AND REFRESH TRACKING
-- ========================================================

CREATE TABLE IF NOT EXISTS refresh_runs (
    refresh_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    started_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    completed_at TIMESTAMPTZ,
    status VARCHAR(20) NOT NULL DEFAULT 'RUNNING',
    rows_processed INTEGER NOT NULL DEFAULT 0,
    error_message TEXT,

    CHECK (status IN ('RUNNING', 'COMPLETED', 'FAILED')),
    CHECK (rows_processed >= 0),
    CHECK (
        completed_at IS NULL OR completed_at >= started_at
    )
);

CREATE TABLE IF NOT EXISTS visualization_definitions (
    visualization_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    visualization_name VARCHAR(100) NOT NULL UNIQUE,
    visualization_type VARCHAR(30) NOT NULL,
    dimension_field VARCHAR(100) NOT NULL,
    measure_field VARCHAR(100) NOT NULL,
    description TEXT,

    CHECK (
        visualization_type IN (
            'BAR',
            'LINE',
            'SCATTER',
            'MAP',
            'HEATMAP',
            'TREEMAP',
            'BOX_PLOT'
        )
    )
);

CREATE TABLE IF NOT EXISTS dashboard_access (
    access_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    username VARCHAR(100) NOT NULL,
    visualization_id BIGINT NOT NULL
        REFERENCES visualization_definitions(visualization_id),
    access_level VARCHAR(20) NOT NULL,

    UNIQUE(username, visualization_id),

    CHECK (access_level IN ('VIEWER', 'EDITOR', 'ADMIN'))
);

-- ========================================================
-- 3. AUDIT TRIGGER
-- ========================================================

CREATE TABLE IF NOT EXISTS sales_audit (
    audit_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    sale_id BIGINT NOT NULL,
    operation VARCHAR(10) NOT NULL,
    old_sales NUMERIC(14,2),
    new_sales NUMERIC(14,2),
    changed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    changed_by TEXT NOT NULL DEFAULT CURRENT_USER
);

CREATE OR REPLACE FUNCTION audit_sales_changes()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO sales_audit (
            sale_id, operation, new_sales
        )
        VALUES (
            NEW.sale_id, 'INSERT', NEW.sales_amount
        );

        RETURN NEW;

    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO sales_audit (
            sale_id, operation, old_sales, new_sales
        )
        VALUES (
            NEW.sale_id, 'UPDATE',
            OLD.sales_amount, NEW.sales_amount
        );

        RETURN NEW;

    ELSIF TG_OP = 'DELETE' THEN
        INSERT INTO sales_audit (
            sale_id, operation, old_sales
        )
        VALUES (
            OLD.sale_id, 'DELETE', OLD.sales_amount
        );

        RETURN OLD;
    END IF;

    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_sales_audit ON sales;

CREATE TRIGGER trg_sales_audit
AFTER INSERT OR UPDATE OR DELETE
ON sales
FOR EACH ROW
EXECUTE FUNCTION audit_sales_changes();

-- ========================================================
-- 4. REFERENCE DATA
-- ========================================================

INSERT INTO regions(region_name, latitude, longitude)
VALUES
    ('North', 28.613900, 77.209000),
    ('South', 12.971600, 77.594600),
    ('East', 22.572600, 88.363900),
    ('West', 19.076000, 72.877700),
    ('Central', 26.846700, 80.946200)
ON CONFLICT(region_name) DO NOTHING;

INSERT INTO categories(category_name)
VALUES
    ('Technology'),
    ('Furniture'),
    ('Office Supplies')
ON CONFLICT(category_name) DO NOTHING;

INSERT INTO calendar_months(month_number, month_name)
VALUES
    (1, 'Jan'), (2, 'Feb'), (3, 'Mar'),
    (4, 'Apr'), (5, 'May'), (6, 'Jun'),
    (7, 'Jul'), (8, 'Aug'), (9, 'Sep'),
    (10, 'Oct'), (11, 'Nov'), (12, 'Dec')
ON CONFLICT(month_number) DO NOTHING;

INSERT INTO visualization_definitions (
    visualization_name,
    visualization_type,
    dimension_field,
    measure_field,
    description
)
VALUES
    ('Sales by Category', 'BAR',
     'category_name', 'sales_amount',
     'Category comparison'),

    ('Monthly Sales', 'LINE',
     'month_name', 'sales_amount',
     'Monthly trend'),

    ('Sales versus Profit', 'SCATTER',
     'sales_amount', 'profit_amount',
     'Relationship between two measures'),

    ('Regional Sales Map', 'MAP',
     'region_name', 'sales_amount',
     'Geographic distribution'),

    ('Category Month Heatmap', 'HEATMAP',
     'category_name', 'sales_amount',
     'Two-dimensional intensity'),

    ('Sales Composition', 'TREEMAP',
     'category_name', 'sales_amount',
     'Hierarchical area comparison'),

    ('Profit Distribution', 'BOX_PLOT',
     'category_name', 'profit_amount',
     'Distribution and outliers')
ON CONFLICT(visualization_name) DO NOTHING;

-- ========================================================
-- 5. SAMPLE SALES DATA
-- ========================================================

INSERT INTO sales (
    region_id,
    category_id,
    month_number,
    sales_amount,
    profit_amount,
    quantity
)
SELECT
    r.region_id,
    c.category_id,
    m.month_number,

    round(
        (1200 + random() * 8300)::numeric,
        2
    ),

    round(
        (
            (1200 + random() * 8300)
            * (-0.12 + random() * 0.44)
        )::numeric,
        2
    ),

    5 + floor(random() * 96)::INTEGER

FROM regions r
CROSS JOIN categories c
CROSS JOIN calendar_months m;

-- ========================================================
-- 6. ANALYTICAL VIEWS
-- ========================================================

-- BAR CHART DATA

CREATE OR REPLACE VIEW v_bar_sales_by_category AS
SELECT
    c.category_name,
    SUM(s.sales_amount) AS total_sales,
    SUM(s.profit_amount) AS total_profit,
    SUM(s.quantity) AS total_quantity
FROM sales s
JOIN categories c USING(category_id)
GROUP BY c.category_name;

-- LINE CHART DATA

CREATE OR REPLACE VIEW v_line_monthly_sales AS
SELECT
    m.month_number,
    m.month_name,
    COALESCE(SUM(s.sales_amount), 0) AS total_sales
FROM calendar_months m
LEFT JOIN sales s USING(month_number)
GROUP BY m.month_number, m.month_name;

-- SCATTER PLOT DATA

CREATE OR REPLACE VIEW v_scatter_sales_profit AS
SELECT
    s.sale_id,
    c.category_name,
    r.region_name,
    s.sales_amount,
    s.profit_amount,
    s.quantity
FROM sales s
JOIN categories c USING(category_id)
JOIN regions r USING(region_id);

-- GEOGRAPHIC MAP DATA

CREATE OR REPLACE VIEW v_map_regional_sales AS
SELECT
    r.region_name,
    r.latitude,
    r.longitude,
    SUM(s.sales_amount) AS total_sales,
    COUNT(s.sale_id) AS transaction_count
FROM regions r
LEFT JOIN sales s USING(region_id)
GROUP BY r.region_id;

-- HEATMAP DATA

CREATE OR REPLACE VIEW v_heatmap_category_month AS
SELECT
    c.category_name,
    m.month_number,
    m.month_name,
    COALESCE(SUM(s.sales_amount), 0) AS total_sales
FROM categories c
CROSS JOIN calendar_months m
LEFT JOIN sales s
    ON s.category_id = c.category_id
   AND s.month_number = m.month_number
GROUP BY
    c.category_name,
    m.month_number,
    m.month_name;

-- TREEMAP DATA

CREATE OR REPLACE VIEW v_treemap_sales_composition AS
WITH category_totals AS (
    SELECT
        c.category_name,
        SUM(s.sales_amount) AS total_sales
    FROM categories c
    JOIN sales s USING(category_id)
    GROUP BY c.category_name
)
SELECT
    category_name,
    total_sales,
    ROUND(
        100 * total_sales /
        NULLIF(SUM(total_sales) OVER (), 0),
        2
    ) AS sales_percentage
FROM category_totals;

-- BOX PLOT SOURCE DATA

CREATE OR REPLACE VIEW v_boxplot_profit_observations AS
SELECT
    c.category_name,
    s.sale_id,
    s.profit_amount
FROM sales s
JOIN categories c USING(category_id);

-- ========================================================
-- 7. BOX PLOT STATISTICS
-- ========================================================

CREATE OR REPLACE VIEW v_boxplot_statistics AS
WITH quartiles AS (
    SELECT
        category_name,

        MIN(profit_amount) AS minimum_observation,

        percentile_cont(0.25)
            WITHIN GROUP (ORDER BY profit_amount) AS q1,

        percentile_cont(0.50)
            WITHIN GROUP (ORDER BY profit_amount) AS median,

        percentile_cont(0.75)
            WITHIN GROUP (ORDER BY profit_amount) AS q3,

        MAX(profit_amount) AS maximum_observation

    FROM v_boxplot_profit_observations
    GROUP BY category_name
),
limits AS (
    SELECT *,
        q1 - 1.5 * (q3 - q1) AS lower_limit,
        q3 + 1.5 * (q3 - q1) AS upper_limit
    FROM quartiles
)
SELECT
    category_name,
    minimum_observation,
    q1,
    median,
    q3,
    maximum_observation,
    lower_limit,
    upper_limit
FROM limits;

-- ========================================================
-- 8. OUTLIER CLASSIFICATION
-- ========================================================

CREATE OR REPLACE VIEW v_boxplot_outliers AS
SELECT
    o.category_name,
    o.sale_id,
    o.profit_amount,
    CASE
        WHEN o.profit_amount < b.lower_limit THEN 'LOWER_OUTLIER'
        WHEN o.profit_amount > b.upper_limit THEN 'UPPER_OUTLIER'
        ELSE 'REGULAR'
    END AS observation_class
FROM v_boxplot_profit_observations o
JOIN v_boxplot_statistics b USING(category_name);

-- ========================================================
-- 9. FILTERING FUNCTION
-- ========================================================

CREATE OR REPLACE FUNCTION filter_sales(
    p_region TEXT DEFAULT NULL,
    p_category TEXT DEFAULT NULL,
    p_month SMALLINT DEFAULT NULL
)
RETURNS TABLE (
    sale_id BIGINT,
    region_name VARCHAR,
    category_name VARCHAR,
    month_name VARCHAR,
    sales_amount NUMERIC,
    profit_amount NUMERIC
)
LANGUAGE sql
STABLE
AS $$
    SELECT
        s.sale_id,
        r.region_name,
        c.category_name,
        m.month_name,
        s.sales_amount,
        s.profit_amount
    FROM sales s
    JOIN regions r USING(region_id)
    JOIN categories c USING(category_id)
    JOIN calendar_months m USING(month_number)
    WHERE (p_region IS NULL OR r.region_name = p_region)
      AND (p_category IS NULL OR c.category_name = p_category)
      AND (p_month IS NULL OR s.month_number = p_month);
$$;

-- ========================================================
-- 10. AGGREGATION FUNCTION
-- ========================================================

CREATE OR REPLACE FUNCTION get_category_sales()
RETURNS TABLE (
    category_name VARCHAR,
    total_sales NUMERIC,
    average_sales NUMERIC
)
LANGUAGE sql
STABLE
AS $$
    SELECT
        c.category_name,
        SUM(s.sales_amount),
        AVG(s.sales_amount)
    FROM sales s
    JOIN categories c USING(category_id)
    GROUP BY c.category_name
    ORDER BY SUM(s.sales_amount) DESC;
$$;

-- ========================================================
-- 11. REFRESH PROCEDURE
-- ========================================================

CREATE OR REPLACE PROCEDURE record_refresh(
    p_rows_processed INTEGER,
    p_status VARCHAR DEFAULT 'COMPLETED'
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_refresh_id BIGINT;
BEGIN
    IF p_rows_processed < 0 THEN
        RAISE EXCEPTION 'Invalid row count';
    END IF;

    IF p_status NOT IN ('COMPLETED', 'FAILED') THEN
        RAISE EXCEPTION 'Invalid refresh status';
    END IF;

    INSERT INTO refresh_runs (
        status,
        completed_at,
        rows_processed
    )
    VALUES (
        p_status,
        CURRENT_TIMESTAMP,
        p_rows_processed
    )
    RETURNING refresh_id INTO v_refresh_id;

    RAISE NOTICE 'Refresh run recorded: %', v_refresh_id;
END;
$$;

-- ========================================================
-- 12. REPORTING AND ANALYTICAL QUERIES
-- ========================================================

-- BAR CHART

SELECT *
FROM v_bar_sales_by_category
ORDER BY total_sales DESC;

-- LINE CHART

SELECT *
FROM v_line_monthly_sales
ORDER BY month_number;

-- SCATTER PLOT

SELECT
    sales_amount AS x_axis,
    profit_amount AS y_axis,
    category_name
FROM v_scatter_sales_profit;

-- MAP

SELECT *
FROM v_map_regional_sales
ORDER BY total_sales DESC;

-- HEATMAP

SELECT
    category_name,
    month_name,
    total_sales
FROM v_heatmap_category_month
ORDER BY category_name, month_number;

-- TREEMAP

SELECT *
FROM v_treemap_sales_composition
ORDER BY total_sales DESC;

-- BOX PLOT

SELECT *
FROM v_boxplot_statistics
ORDER BY category_name;

-- OUTLIER ANALYSIS

SELECT *
FROM v_boxplot_outliers
WHERE observation_class <> 'REGULAR';

-- CORRELATION ANALYSIS

SELECT
    corr(sales_amount, profit_amount) AS sales_profit_correlation
FROM sales;

-- REGIONAL RANKING

SELECT
    r.region_name,
    SUM(s.sales_amount) AS total_sales,
    RANK() OVER (
        ORDER BY SUM(s.sales_amount) DESC
    ) AS regional_rank
FROM sales s
JOIN regions r USING(region_id)
GROUP BY r.region_name;

-- CATEGORY CONTRIBUTION

SELECT
    category_name,
    total_sales,
    sales_percentage
FROM v_treemap_sales_composition;

-- ========================================================
-- 13. DATA VALIDATION REPORT
-- ========================================================

SELECT
    COUNT(*) AS total_records,
    COUNT(*) FILTER (
        WHERE sales_amount < 0
    ) AS invalid_sales,
    COUNT(*) FILTER (
        WHERE quantity < 0
    ) AS invalid_quantity,
    COUNT(*) FILTER (
        WHERE profit_amount IS NULL
    ) AS missing_profit,
    COUNT(DISTINCT region_id) AS regions,
    COUNT(DISTINCT category_id) AS categories
FROM sales;

-- ========================================================
-- 14. ACCESS CONTROL EXAMPLE
-- ========================================================

INSERT INTO dashboard_access (
    username,
    visualization_id,
    access_level
)
SELECT
    'analytics_viewer',
    visualization_id,
    'VIEWER'
FROM visualization_definitions
ON CONFLICT(username, visualization_id) DO NOTHING;

SELECT
    d.visualization_name,
    d.visualization_type,
    a.username,
    a.access_level
FROM dashboard_access a
JOIN visualization_definitions d USING(visualization_id);

-- ========================================================
-- 15. AUDIT REPORT
-- ========================================================

SELECT
    operation,
    COUNT(*) AS operation_count,
    MAX(changed_at) AS last_change
FROM sales_audit
GROUP BY operation;

-- ========================================================
-- 16. REFRESH EXECUTION
-- ========================================================

CALL record_refresh(
    (SELECT COUNT(*)::INTEGER FROM sales),
    'COMPLETED'
);

SELECT *
FROM refresh_runs
ORDER BY started_at DESC;

-- ========================================================
-- 17. TRANSACTION FAILURE DEMONSTRATION
-- ========================================================

-- The following transaction demonstrates rollback.
-- Its invalid row violates the sales constraint.

SAVEPOINT before_invalid_test;

DO $$
BEGIN
    BEGIN
        INSERT INTO sales (
            region_id,
            category_id,
            month_number,
            sales_amount,
            profit_amount,
            quantity
        )
        VALUES (
            1, 1, 1, -500, 100, 5
        );

    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE
                'Invalid sales rejected by database constraint.';
    END;
END;
$$;

-- ========================================================
-- 18. FINAL DASHBOARD METRICS
-- ========================================================

SELECT
    COUNT(*) AS transaction_count,
    ROUND(SUM(sales_amount), 2) AS total_sales,
    ROUND(SUM(profit_amount), 2) AS total_profit,
    ROUND(AVG(sales_amount), 2) AS average_transaction,
    SUM(quantity) AS units_sold
FROM sales;

COMMIT;

-- ========================================================
-- PERFORMANCE NOTES
-- ========================================================
-- 1. Dimension foreign-key indexes accelerate joins.
-- 2. Composite indexes support common dashboard filters.
-- 3. Views preserve a consistent analytical definition.
-- 4. Large production datasets may need materialized views.
-- 5. Refresh operations should be scheduled and monitored.
-- 6. Row-level security should be configured for tenant data.
-- 7. PostgreSQL is the analytical source; Tableau handles
--    presentation, interaction, extracts and dashboards.
-- ========================================================
