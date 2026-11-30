-- ============================================================
-- TABLEAU FUNDAMENTALS
-- PostgreSQL 14+
--
-- Analytical data model demonstrating:
-- 1. Data sources
-- 2. Dimensions and measures
-- 3. Discrete and continuous field metadata
-- 4. Worksheets and visualization specifications
-- 5. Aggregations and calculated fields
-- 6. Dashboard composition and filters
-- 7. Stories and story points
-- 8. Analytical validation and reporting
--
-- The schema models the underlying analytical concepts.
-- It does not attempt to reproduce Tableau's proprietary
-- workbook file format or visualization rendering engine.
-- ============================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tableau_lab;

SET search_path TO tableau_lab, public;

-- ------------------------------------------------------------
-- 1. DATA SOURCE
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS data_sources (
    data_source_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    source_name VARCHAR(150) NOT NULL UNIQUE,
    description TEXT,
    connection_type VARCHAR(30) NOT NULL
        CHECK (
            connection_type IN (
                'POSTGRESQL',
                'CSV',
                'EXCEL',
                'EXTRACT'
            )
        ),
    refresh_status VARCHAR(20) NOT NULL DEFAULT 'READY'
        CHECK (
            refresh_status IN (
                'READY',
                'REFRESHING',
                'FAILED',
                'STALE'
            )
        ),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ------------------------------------------------------------
-- 2. FIELD METADATA
--
-- A dimension identifies categories or grouping attributes.
-- A measure represents values that can be aggregated.
-- Discrete and continuous describe analytical treatment.
-- They are not synonyms for dimension and measure.
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS field_definitions (
    field_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    data_source_id BIGINT NOT NULL
        REFERENCES data_sources(data_source_id)
        ON DELETE CASCADE,
    field_name VARCHAR(100) NOT NULL,
    field_role VARCHAR(15) NOT NULL
        CHECK (field_role IN ('DIMENSION', 'MEASURE')),
    data_type VARCHAR(20) NOT NULL
        CHECK (
            data_type IN (
                'STRING',
                'INTEGER',
                'DECIMAL',
                'DATE',
                'BOOLEAN'
            )
        ),
    field_behavior VARCHAR(15) NOT NULL
        CHECK (
            field_behavior IN ('DISCRETE', 'CONTINUOUS')
        ),
    is_calculated BOOLEAN NOT NULL DEFAULT FALSE,
    calculation_expression TEXT,
    description TEXT,
    UNIQUE (data_source_id, field_name),
    CHECK (
        (is_calculated = FALSE AND calculation_expression IS NULL)
        OR
        (is_calculated = TRUE AND calculation_expression IS NOT NULL)
    )
);

CREATE INDEX IF NOT EXISTS idx_fields_source_role
ON field_definitions(data_source_id, field_role);

-- ------------------------------------------------------------
-- 3. RETAIL ANALYTICAL FACT TABLE
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS sales_orders (
    order_id VARCHAR(20) PRIMARY KEY,
    region VARCHAR(40) NOT NULL,
    category VARCHAR(60) NOT NULL,
    segment VARCHAR(40) NOT NULL,
    order_date DATE NOT NULL,
    sales NUMERIC(14, 2) NOT NULL
        CHECK (sales >= 0),
    profit NUMERIC(14, 2) NOT NULL,
    quantity INTEGER NOT NULL
        CHECK (quantity >= 0),
    discount NUMERIC(5, 4) NOT NULL
        CHECK (discount BETWEEN 0 AND 1),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_sales_region
ON sales_orders(region);

CREATE INDEX IF NOT EXISTS idx_sales_category
ON sales_orders(category);

CREATE INDEX IF NOT EXISTS idx_sales_segment
ON sales_orders(segment);

CREATE INDEX IF NOT EXISTS idx_sales_date
ON sales_orders(order_date);

CREATE INDEX IF NOT EXISTS idx_sales_region_date
ON sales_orders(region, order_date);

CREATE INDEX IF NOT EXISTS idx_sales_segment_category
ON sales_orders(segment, category);

-- ------------------------------------------------------------
-- 4. WORKSHEETS
--
-- A worksheet represents one analytical view.
-- Its specification is separate from the underlying
-- transactional data.
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS worksheets (
    worksheet_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    data_source_id BIGINT NOT NULL
        REFERENCES data_sources(data_source_id)
        ON DELETE RESTRICT,
    worksheet_name VARCHAR(120) NOT NULL,
    visualization_type VARCHAR(20) NOT NULL
        CHECK (
            visualization_type IN (
                'BAR',
                'LINE',
                'PIE',
                'SCATTER',
                'TABLE',
                'MAP',
                'AREA'
            )
        ),
    dimension_field_id BIGINT NOT NULL
        REFERENCES field_definitions(field_id),
    measure_field_id BIGINT NOT NULL
        REFERENCES field_definitions(field_id),
    aggregation_method VARCHAR(15) NOT NULL
        CHECK (
            aggregation_method IN (
                'SUM',
                'AVG',
                'MIN',
                'MAX',
                'COUNT',
                'COUNTD'
            )
        ),
    worksheet_description TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (data_source_id, worksheet_name)
);

-- Validate that worksheet axes reference fields belonging
-- to the worksheet's data source and have correct roles.

CREATE OR REPLACE FUNCTION validate_worksheet_fields()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    dimension_source BIGINT;
    measure_source BIGINT;
    dimension_role VARCHAR(15);
    measure_role VARCHAR(15);
BEGIN
    SELECT data_source_id, field_role
    INTO dimension_source, dimension_role
    FROM field_definitions
    WHERE field_id = NEW.dimension_field_id;

    SELECT data_source_id, field_role
    INTO measure_source, measure_role
    FROM field_definitions
    WHERE field_id = NEW.measure_field_id;

    IF dimension_source IS NULL OR measure_source IS NULL THEN
        RAISE EXCEPTION 'Worksheet field does not exist';
    END IF;

    IF dimension_source <> NEW.data_source_id
       OR measure_source <> NEW.data_source_id THEN
        RAISE EXCEPTION
            'Worksheet fields must belong to its data source';
    END IF;

    IF dimension_role <> 'DIMENSION' THEN
        RAISE EXCEPTION
            'Worksheet grouping field must be a dimension';
    END IF;

    IF measure_role <> 'MEASURE' THEN
        RAISE EXCEPTION
            'Worksheet value field must be a measure';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_worksheet_fields
ON worksheets;

CREATE TRIGGER trg_validate_worksheet_fields
BEFORE INSERT OR UPDATE ON worksheets
FOR EACH ROW
EXECUTE FUNCTION validate_worksheet_fields();

-- ------------------------------------------------------------
-- 5. DASHBOARDS
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS dashboards (
    dashboard_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    dashboard_name VARCHAR(120) NOT NULL UNIQUE,
    description TEXT,
    layout_direction VARCHAR(15) NOT NULL DEFAULT 'AUTO'
        CHECK (
            layout_direction IN (
                'AUTO',
                'HORIZONTAL',
                'VERTICAL'
            )
        ),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS dashboard_worksheets (
    dashboard_id BIGINT NOT NULL
        REFERENCES dashboards(dashboard_id)
        ON DELETE CASCADE,
    worksheet_id BIGINT NOT NULL
        REFERENCES worksheets(worksheet_id)
        ON DELETE CASCADE,
    display_order INTEGER NOT NULL CHECK (display_order > 0),
    width_ratio NUMERIC(5, 2) NOT NULL DEFAULT 1
        CHECK (width_ratio > 0),
    height_ratio NUMERIC(5, 2) NOT NULL DEFAULT 1
        CHECK (height_ratio > 0),
    PRIMARY KEY (dashboard_id, worksheet_id),
    UNIQUE (dashboard_id, display_order)
);

-- ------------------------------------------------------------
-- 6. DASHBOARD FILTERS
--
-- Filters represent categorical restrictions applied to
-- dashboard data. A filter's field must belong to the same
-- data source as its dashboard worksheets.
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS dashboard_filters (
    filter_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    dashboard_id BIGINT NOT NULL
        REFERENCES dashboards(dashboard_id)
        ON DELETE CASCADE,
    field_id BIGINT NOT NULL
        REFERENCES field_definitions(field_id),
    filter_name VARCHAR(100) NOT NULL,
    filter_value TEXT NOT NULL,
    filter_operator VARCHAR(15) NOT NULL DEFAULT 'EQUALS'
        CHECK (
            filter_operator IN (
                'EQUALS',
                'NOT_EQUALS'
            )
        ),
    UNIQUE (dashboard_id, filter_name)
);

-- ------------------------------------------------------------
-- 7. STORIES
--
-- A story is an ordered collection of analytical points.
-- Each point can refer to an existing worksheet.
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS stories (
    story_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    story_name VARCHAR(150) NOT NULL UNIQUE,
    description TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS story_points (
    story_point_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    story_id BIGINT NOT NULL
        REFERENCES stories(story_id)
        ON DELETE CASCADE,
    worksheet_id BIGINT NOT NULL
        REFERENCES worksheets(worksheet_id),
    sequence_number INTEGER NOT NULL
        CHECK (sequence_number > 0),
    point_title VARCHAR(150) NOT NULL,
    observation TEXT NOT NULL,
    UNIQUE (story_id, sequence_number)
);

-- ------------------------------------------------------------
-- 8. SOURCE METADATA AND SAMPLE DATA
-- ------------------------------------------------------------

INSERT INTO data_sources (
    source_name,
    description,
    connection_type,
    refresh_status
)
VALUES (
    'Retail Sales',
    'Retail order-level analytical dataset',
    'POSTGRESQL',
    'READY'
)
ON CONFLICT (source_name) DO NOTHING;

INSERT INTO field_definitions (
    data_source_id,
    field_name,
    field_role,
    data_type,
    field_behavior,
    description
)
SELECT
    ds.data_source_id,
    v.field_name,
    v.field_role,
    v.data_type,
    v.field_behavior,
    v.description
FROM data_sources ds
CROSS JOIN (
    VALUES
    ('OrderID', 'DIMENSION', 'STRING', 'DISCRETE', 'Unique order identifier'),
    ('Region', 'DIMENSION', 'STRING', 'DISCRETE', 'Geographic region'),
    ('Category', 'DIMENSION', 'STRING', 'DISCRETE', 'Product category'),
    ('Segment', 'DIMENSION', 'STRING', 'DISCRETE', 'Customer segment'),
    ('OrderDate', 'DIMENSION', 'DATE', 'CONTINUOUS', 'Order date'),
    ('Sales', 'MEASURE', 'DECIMAL', 'CONTINUOUS', 'Order revenue'),
    ('Profit', 'MEASURE', 'DECIMAL', 'CONTINUOUS', 'Order profit'),
    ('Quantity', 'MEASURE', 'INTEGER', 'DISCRETE', 'Units ordered'),
    ('Discount', 'MEASURE', 'DECIMAL', 'CONTINUOUS', 'Discount rate'),
    ('ProfitMargin', 'MEASURE', 'DECIMAL', 'CONTINUOUS', 'Calculated row-level profit margin')
) AS v(field_name, field_role, data_type, field_behavior, description)
WHERE ds.source_name = 'Retail Sales'
ON CONFLICT (data_source_id, field_name) DO NOTHING;

INSERT INTO sales_orders (
    order_id,
    region,
    category,
    segment,
    order_date,
    sales,
    profit,
    quantity,
    discount
)
VALUES
('O001', 'East', 'Technology', 'Consumer', '2026-01-05', 1200, 240, 4, 0.10),
('O002', 'West', 'Furniture', 'Corporate', '2026-01-12', 850, 80, 2, 0.20),
('O003', 'North', 'Office Supplies', 'Home Office', '2026-02-03', 430, 95, 8, 0.05),
('O004', 'South', 'Technology', 'Corporate', '2026-02-18', 2100, 500, 5, 0.15),
('O005', 'East', 'Furniture', 'Consumer', '2026-03-08', 760, -60, 3, 0.25),
('O006', 'West', 'Technology', 'Home Office', '2026-03-21', 1650, 330, 3, 0.10),
('O007', 'North', 'Furniture', 'Corporate', '2026-04-04', 920, 140, 4, 0.05),
('O008', 'South', 'Office Supplies', 'Consumer', '2026-04-17', 380, 65, 10, 0.00),
('O009', 'East', 'Technology', 'Corporate', '2026-05-02', 2450, 610, 6, 0.10),
('O010', 'West', 'Office Supplies', 'Consumer', '2026-05-19', 510, 110, 12, 0.05)
ON CONFLICT (order_id) DO NOTHING;

-- ------------------------------------------------------------
-- 9. CALCULATED FIELD
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW v_sales_analysis AS
SELECT
    order_id,
    region,
    category,
    segment,
    order_date,
    sales,
    profit,
    quantity,
    discount,
    CASE
        WHEN sales = 0 THEN 0::NUMERIC
        ELSE ROUND(profit / sales, 4)
    END AS profit_margin,
    CASE
        WHEN sales >= 1500 THEN 'High'
        WHEN sales >= 700 THEN 'Medium'
        ELSE 'Low'
    END AS sales_band
FROM sales_orders;

-- ------------------------------------------------------------
-- 10. WORKSHEET CONFIGURATION
-- ------------------------------------------------------------

INSERT INTO worksheets (
    data_source_id,
    worksheet_name,
    visualization_type,
    dimension_field_id,
    measure_field_id,
    aggregation_method,
    worksheet_description
)
SELECT
    ds.data_source_id,
    configuration.worksheet_name,
    configuration.visualization_type,
    dimension.field_id,
    measure.field_id,
    configuration.aggregation_method,
    configuration.description
FROM data_sources ds
CROSS JOIN (
    VALUES
    (
        'Regional Sales',
        'BAR',
        'Region',
        'Sales',
        'SUM',
        'Total sales by geographic region'
    ),
    (
        'Category Profit',
        'BAR',
        'Category',
        'Profit',
        'SUM',
        'Total profit by product category'
    ),
    (
        'Regional Profit Margin',
        'TABLE',
        'Region',
        'ProfitMargin',
        'AVG',
        'Average row-level profit margin by region'
    )
) AS configuration(
    worksheet_name,
    visualization_type,
    dimension_name,
    measure_name,
    aggregation_method,
    description
)
JOIN field_definitions dimension
    ON dimension.data_source_id = ds.data_source_id
   AND dimension.field_name = configuration.dimension_name
JOIN field_definitions measure
    ON measure.data_source_id = ds.data_source_id
   AND measure.field_name = configuration.measure_name
WHERE ds.source_name = 'Retail Sales'
ON CONFLICT (data_source_id, worksheet_name) DO NOTHING;

-- ------------------------------------------------------------
-- 11. DASHBOARD CONFIGURATION
-- ------------------------------------------------------------

INSERT INTO dashboards (
    dashboard_name,
    description,
    layout_direction
)
VALUES (
    'Executive Sales Dashboard',
    'Regional sales, category profit and margin analysis',
    'AUTO'
)
ON CONFLICT (dashboard_name) DO NOTHING;

INSERT INTO dashboard_worksheets (
    dashboard_id,
    worksheet_id,
    display_order,
    width_ratio,
    height_ratio
)
SELECT
    d.dashboard_id,
    w.worksheet_id,
    configuration.display_order,
    configuration.width_ratio,
    configuration.height_ratio
FROM dashboards d
CROSS JOIN (
    VALUES
    ('Regional Sales', 1, 1.0::NUMERIC, 1.0::NUMERIC),
    ('Category Profit', 2, 1.0::NUMERIC, 1.0::NUMERIC),
    ('Regional Profit Margin', 3, 1.0::NUMERIC, 1.0::NUMERIC)
) AS configuration(
    worksheet_name,
    display_order,
    width_ratio,
    height_ratio
)
JOIN worksheets w
    ON w.worksheet_name = configuration.worksheet_name
ON CONFLICT DO NOTHING;

-- ------------------------------------------------------------
-- 12. DASHBOARD FILTER CONFIGURATION
-- ------------------------------------------------------------

INSERT INTO dashboard_filters (
    dashboard_id,
    field_id,
    filter_name,
    filter_value,
    filter_operator
)
SELECT
    d.dashboard_id,
    f.field_id,
    'Corporate Segment',
    'Corporate',
    'EQUALS'
FROM dashboards d
JOIN data_sources ds
    ON ds.source_name = 'Retail Sales'
JOIN field_definitions f
    ON f.data_source_id = ds.data_source_id
   AND f.field_name = 'Segment'
WHERE d.dashboard_name = 'Executive Sales Dashboard'
ON CONFLICT (dashboard_id, filter_name) DO NOTHING;

-- ------------------------------------------------------------
-- 13. STORY CONFIGURATION
-- ------------------------------------------------------------

INSERT INTO stories (
    story_name,
    description
)
VALUES (
    'Retail Business Performance',
    'A sequence of regional, category and margin analysis'
)
ON CONFLICT (story_name) DO NOTHING;

INSERT INTO story_points (
    story_id,
    worksheet_id,
    sequence_number,
    point_title,
    observation
)
SELECT
    s.story_id,
    w.worksheet_id,
    configuration.sequence_number,
    configuration.point_title,
    configuration.observation
FROM stories s
CROSS JOIN (
    VALUES
    (
        'Regional Sales',
        1,
        'Regional comparison',
        'Compare total sales across geographic regions.'
    ),
    (
        'Category Profit',
        2,
        'Category profitability',
        'Identify profitable and loss-making categories.'
    ),
    (
        'Regional Profit Margin',
        3,
        'Margin analysis',
        'Compare average row-level profit margins.'
    )
) AS configuration(
    worksheet_name,
    sequence_number,
    point_title,
    observation
)
JOIN worksheets w
    ON w.worksheet_name = configuration.worksheet_name
WHERE s.story_name = 'Retail Business Performance'
ON CONFLICT (story_id, sequence_number) DO NOTHING;

COMMIT;

-- ============================================================
-- 14. ANALYTICAL QUERIES
-- ============================================================

-- Query 1: Inspect dimensions and measures.

SELECT
    ds.source_name,
    fd.field_name,
    fd.field_role,
    fd.data_type,
    fd.field_behavior,
    fd.is_calculated
FROM data_sources ds
JOIN field_definitions fd
    ON fd.data_source_id = ds.data_source_id
ORDER BY fd.field_role, fd.field_name;

-- Query 2: Regional sales aggregation.

SELECT
    region,
    SUM(sales) AS total_sales,
    COUNT(*) AS order_count,
    AVG(sales) AS average_order_value
FROM sales_orders
GROUP BY region
ORDER BY total_sales DESC;

-- Query 3: Category profitability.

SELECT
    category,
    SUM(sales) AS revenue,
    SUM(profit) AS total_profit,
    CASE
        WHEN SUM(sales) = 0 THEN 0
        ELSE ROUND(SUM(profit) / SUM(sales), 4)
    END AS weighted_profit_margin
FROM sales_orders
GROUP BY category
ORDER BY total_profit DESC;

-- Query 4: Average row-level profit margin.
-- This differs from total profit divided by total sales.

SELECT
    region,
    ROUND(AVG(profit_margin), 4) AS average_row_margin,
    ROUND(
        SUM(profit) / NULLIF(SUM(sales), 0),
        4
    ) AS weighted_margin
FROM v_sales_analysis
GROUP BY region
ORDER BY region;

-- Query 5: Corporate segment filter.

SELECT
    region,
    SUM(sales) AS corporate_sales
FROM sales_orders
WHERE segment = 'Corporate'
GROUP BY region
ORDER BY corporate_sales DESC;

-- Query 6: Distinct-value aggregation.

SELECT
    region,
    COUNT(DISTINCT category) AS distinct_categories,
    COUNT(DISTINCT segment) AS distinct_segments
FROM sales_orders
GROUP BY region
ORDER BY region;

-- Query 7: Time-based continuous analysis.

SELECT
    DATE_TRUNC('month', order_date)::DATE AS sales_month,
    SUM(sales) AS monthly_sales,
    SUM(profit) AS monthly_profit
FROM sales_orders
GROUP BY DATE_TRUNC('month', order_date)
ORDER BY sales_month;

-- Query 8: Worksheet configuration report.

SELECT
    w.worksheet_name,
    w.visualization_type,
    dimension.field_name AS dimension,
    measure.field_name AS measure,
    w.aggregation_method
FROM worksheets w
JOIN field_definitions dimension
    ON dimension.field_id = w.dimension_field_id
JOIN field_definitions measure
    ON measure.field_id = w.measure_field_id
ORDER BY w.worksheet_name;

-- Query 9: Dashboard composition report.

SELECT
    d.dashboard_name,
    dw.display_order,
    w.worksheet_name,
    w.visualization_type,
    dw.width_ratio,
    dw.height_ratio
FROM dashboards d
JOIN dashboard_worksheets dw
    ON dw.dashboard_id = d.dashboard_id
JOIN worksheets w
    ON w.worksheet_id = dw.worksheet_id
ORDER BY d.dashboard_name, dw.display_order;

-- Query 10: Story sequence report.

SELECT
    s.story_name,
    sp.sequence_number,
    sp.point_title,
    w.worksheet_name,
    sp.observation
FROM stories s
JOIN story_points sp
    ON sp.story_id = s.story_id
JOIN worksheets w
    ON w.worksheet_id = sp.worksheet_id
ORDER BY s.story_name, sp.sequence_number;

-- ------------------------------------------------------------
-- 15. VALIDATION AND DATA QUALITY REPORT
-- ------------------------------------------------------------

SELECT
    COUNT(*) AS total_orders,
    COUNT(DISTINCT order_id) AS unique_orders,
    SUM(sales) AS total_sales,
    SUM(profit) AS total_profit,
    COUNT(*) FILTER (WHERE profit < 0) AS loss_making_orders,
    COUNT(*) FILTER (WHERE sales = 0) AS zero_sales_orders,
    COUNT(*) FILTER (WHERE quantity = 0) AS zero_quantity_orders
FROM sales_orders;

-- Missing values in core categorical and numerical fields.

SELECT
    COUNT(*) FILTER (WHERE region IS NULL) AS missing_region,
    COUNT(*) FILTER (WHERE category IS NULL) AS missing_category,
    COUNT(*) FILTER (WHERE sales IS NULL) AS missing_sales,
    COUNT(*) FILTER (WHERE profit IS NULL) AS missing_profit
FROM sales_orders;

-- ------------------------------------------------------------
-- 16. DASHBOARD FILTER EVALUATION FUNCTION
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION dashboard_sales(
    p_dashboard_id BIGINT
)
RETURNS TABLE (
    region VARCHAR,
    total_sales NUMERIC,
    total_profit NUMERIC,
    order_count BIGINT
)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    filter_record RECORD;
    filter_field TEXT;
    filter_value TEXT;
BEGIN
    SELECT
        fd.field_name,
        df.filter_value
    INTO filter_field, filter_value
    FROM dashboard_filters df
    JOIN field_definitions fd
        ON fd.field_id = df.field_id
    WHERE df.dashboard_id = p_dashboard_id
      AND df.filter_operator = 'EQUALS'
    ORDER BY df.filter_id
    LIMIT 1;

    IF filter_field IS NULL THEN
        RETURN QUERY
        SELECT
            so.region,
            SUM(so.sales),
            SUM(so.profit),
            COUNT(*)
        FROM sales_orders so
        GROUP BY so.region
        ORDER BY so.region;

    ELSIF filter_field = 'Segment' THEN
        RETURN QUERY
        SELECT
            so.region,
            SUM(so.sales),
            SUM(so.profit),
            COUNT(*)
        FROM sales_orders so
        WHERE so.segment = filter_value
        GROUP BY so.region
        ORDER BY so.region;

    ELSIF filter_field = 'Region' THEN
        RETURN QUERY
        SELECT
            so.region,
            SUM(so.sales),
            SUM(so.profit),
            COUNT(*)
        FROM sales_orders so
        WHERE so.region = filter_value
        GROUP BY so.region
        ORDER BY so.region;

    ELSIF filter_field = 'Category' THEN
        RETURN QUERY
        SELECT
            so.region,
            SUM(so.sales),
            SUM(so.profit),
            COUNT(*)
        FROM sales_orders so
        WHERE so.category = filter_value
        GROUP BY so.region
        ORDER BY so.region;

    ELSE
        RAISE EXCEPTION
            'Unsupported dashboard filter field: %',
            filter_field;
    END IF;
END;
$$;

-- Evaluate configured dashboard filter.

SELECT *
FROM dashboard_sales(
    (
        SELECT dashboard_id
        FROM dashboards
        WHERE dashboard_name = 'Executive Sales Dashboard'
    )
);

-- ------------------------------------------------------------
-- 17. WORKFLOW PROCEDURE
--
-- Adds a dashboard worksheet while preserving the
-- display-order uniqueness constraint.
-- ------------------------------------------------------------

CREATE OR REPLACE PROCEDURE add_dashboard_worksheet(
    p_dashboard_id BIGINT,
    p_worksheet_id BIGINT,
    p_width NUMERIC DEFAULT 1,
    p_height NUMERIC DEFAULT 1
)
LANGUAGE plpgsql
AS $$
DECLARE
    next_order INTEGER;
BEGIN
    IF p_width <= 0 OR p_height <= 0 THEN
        RAISE EXCEPTION
            'Dashboard dimensions must be positive';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM dashboards
        WHERE dashboard_id = p_dashboard_id
    ) THEN
        RAISE EXCEPTION 'Dashboard does not exist';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM worksheets
        WHERE worksheet_id = p_worksheet_id
    ) THEN
        RAISE EXCEPTION 'Worksheet does not exist';
    END IF;

    PERFORM 1
    FROM dashboards
    WHERE dashboard_id = p_dashboard_id
    FOR UPDATE;

    SELECT COALESCE(MAX(display_order), 0) + 1
    INTO next_order
    FROM dashboard_worksheets
    WHERE dashboard_id = p_dashboard_id;

    INSERT INTO dashboard_worksheets (
        dashboard_id,
        worksheet_id,
        display_order,
        width_ratio,
        height_ratio
    )
    VALUES (
        p_dashboard_id,
        p_worksheet_id,
        next_order,
        p_width,
        p_height
    );
END;
$$;

-- ------------------------------------------------------------
-- 18. TRANSACTIONAL WORKFLOW EXAMPLE
-- ------------------------------------------------------------

BEGIN;

DO $$
DECLARE
    dashboard_identifier BIGINT;
    worksheet_identifier BIGINT;
BEGIN
    SELECT dashboard_id
    INTO dashboard_identifier
    FROM dashboards
    WHERE dashboard_name = 'Executive Sales Dashboard';

    SELECT worksheet_id
    INTO worksheet_identifier
    FROM worksheets
    WHERE worksheet_name = 'Regional Sales';

    IF dashboard_identifier IS NULL
       OR worksheet_identifier IS NULL THEN
        RAISE EXCEPTION
            'Required dashboard or worksheet is missing';
    END IF;

    RAISE NOTICE
        'Validated dashboard % and worksheet %',
        dashboard_identifier,
        worksheet_identifier;
END;
$$;

COMMIT;

-- ------------------------------------------------------------
-- 19. AGGREGATED MATERIALIZED VIEW
--
-- Useful for repeatedly requested regional reporting.
-- Refresh when source data changes.
-- ------------------------------------------------------------

CREATE MATERIALIZED VIEW IF NOT EXISTS mv_regional_sales
AS
SELECT
    region,
    COUNT(*) AS order_count,
    SUM(sales) AS total_sales,
    SUM(profit) AS total_profit,
    AVG(sales) AS average_order_value
FROM sales_orders
GROUP BY region
WITH DATA;

CREATE UNIQUE INDEX IF NOT EXISTS idx_mv_regional_sales_region
ON mv_regional_sales(region);

-- Refresh the materialized view after data changes.
REFRESH MATERIALIZED VIEW mv_regional_sales;

SELECT *
FROM mv_regional_sales
ORDER BY total_sales DESC;

-- ------------------------------------------------------------
-- 20. FINAL WORKBOOK INVENTORY
-- ------------------------------------------------------------

SELECT
    'DATA SOURCES' AS component,
    COUNT(*) AS component_count
FROM data_sources

UNION ALL

SELECT
    'FIELDS',
    COUNT(*)
FROM field_definitions

UNION ALL

SELECT
    'WORKSHEETS',
    COUNT(*)
FROM worksheets

UNION ALL

SELECT
    'DASHBOARDS',
    COUNT(*)
FROM dashboards

UNION ALL

SELECT
    'STORIES',
    COUNT(*)
FROM stories

UNION ALL

SELECT
    'STORY POINTS',
    COUNT(*)
FROM story_points;

-- ============================================================
-- SECURITY AND PRODUCTION NOTES
--
-- 1. Use a dedicated database role for reporting.
-- 2. Grant SELECT only on approved reporting views.
-- 3. Avoid granting application users schema ownership.
-- 4. Use parameterized queries in applications.
-- 5. Restrict access to sensitive source records.
-- 6. Monitor refresh failures and materialized-view freshness.
-- 7. Apply row-level security when users have different
--    geographic or business-unit access.
-- 8. Use appropriate indexes and inspect EXPLAIN ANALYZE.
-- 9. Avoid exposing untrusted SQL expressions as calculated fields.
-- 10. Use database transactions for multi-object changes.
-- ============================================================
