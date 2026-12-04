-- ============================================================
-- TABLEAU ADVANCED DASHBOARDS
-- Actions, filters, navigation, storytelling and performance
--
-- PostgreSQL 15+
-- Self-contained relational dashboard workflow.
-- ============================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tableau_analytics;

SET search_path TO tableau_analytics, public;

-- ------------------------------------------------------------
-- 1. Repository of analytical data
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS regions (
    region_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    region_name VARCHAR(80) NOT NULL UNIQUE,
    country VARCHAR(80) NOT NULL,
    active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE IF NOT EXISTS products (
    product_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_name VARCHAR(120) NOT NULL UNIQUE,
    category VARCHAR(80) NOT NULL,
    active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE IF NOT EXISTS sales (
    sale_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_number VARCHAR(40) NOT NULL UNIQUE,
    region_id BIGINT NOT NULL REFERENCES regions(region_id),
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    order_date DATE NOT NULL,
    sales_amount NUMERIC(14, 2) NOT NULL CHECK (sales_amount >= 0),
    profit_amount NUMERIC(14, 2) NOT NULL,
    quantity INTEGER NOT NULL CHECK (quantity >= 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_sales_region_date
    ON sales(region_id, order_date);

CREATE INDEX IF NOT EXISTS idx_sales_product_date
    ON sales(product_id, order_date);

CREATE INDEX IF NOT EXISTS idx_sales_order_date
    ON sales(order_date);

CREATE INDEX IF NOT EXISTS idx_sales_amount
    ON sales(sales_amount);

-- ------------------------------------------------------------
-- 2. Dashboard workspace and dashboard sheets
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS dashboards (
    dashboard_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    dashboard_name VARCHAR(120) NOT NULL UNIQUE,
    description TEXT NOT NULL,
    owner_name VARCHAR(120) NOT NULL,
    is_published BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS dashboard_sheets (
    sheet_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    dashboard_id BIGINT NOT NULL
        REFERENCES dashboards(dashboard_id) ON DELETE CASCADE,
    sheet_name VARCHAR(120) NOT NULL,
    visualization_type VARCHAR(40) NOT NULL CHECK (
        visualization_type IN (
            'bar', 'line', 'pie', 'table',
            'map', 'scatter', 'kpi', 'heatmap'
        )
    ),
    description TEXT NOT NULL DEFAULT '',
    display_order INTEGER NOT NULL DEFAULT 1,
    UNIQUE (dashboard_id, sheet_name)
);

-- ------------------------------------------------------------
-- 3. Dashboard filters
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS dashboard_filters (
    filter_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    dashboard_id BIGINT NOT NULL
        REFERENCES dashboards(dashboard_id) ON DELETE CASCADE,
    filter_name VARCHAR(100) NOT NULL,
    field_name VARCHAR(80) NOT NULL,
    operator VARCHAR(20) NOT NULL CHECK (
        operator IN (
            'EQUAL', 'IN', 'BETWEEN',
            'GREATER_THAN', 'LESS_THAN'
        )
    ),
    filter_value JSONB NOT NULL,
    is_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (dashboard_id, filter_name)
);

CREATE INDEX IF NOT EXISTS idx_dashboard_filters_dashboard
    ON dashboard_filters(dashboard_id);

-- ------------------------------------------------------------
-- 4. Filter propagation and dashboard actions
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS dashboard_actions (
    action_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    dashboard_id BIGINT NOT NULL
        REFERENCES dashboards(dashboard_id) ON DELETE CASCADE,
    source_sheet_id BIGINT NOT NULL
        REFERENCES dashboard_sheets(sheet_id) ON DELETE CASCADE,
    target_sheet_id BIGINT
        REFERENCES dashboard_sheets(sheet_id) ON DELETE CASCADE,
    action_name VARCHAR(120) NOT NULL,
    action_type VARCHAR(30) NOT NULL CHECK (
        action_type IN (
            'FILTER', 'HIGHLIGHT',
            'NAVIGATION', 'PARAMETER'
        )
    ),
    source_field VARCHAR(80),
    target_field VARCHAR(80),
    target_dashboard_id BIGINT REFERENCES dashboards(dashboard_id),
    is_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (dashboard_id, action_name),

    CHECK (
        action_type <> 'FILTER'
        OR (
            target_sheet_id IS NOT NULL
            AND source_field IS NOT NULL
            AND target_field IS NOT NULL
        )
    ),

    CHECK (
        action_type <> 'NAVIGATION'
        OR target_dashboard_id IS NOT NULL
    )
);

CREATE INDEX IF NOT EXISTS idx_actions_source
    ON dashboard_actions(source_sheet_id);

-- ------------------------------------------------------------
-- 5. Filter interaction history
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS filter_interactions (
    interaction_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    filter_id BIGINT REFERENCES dashboard_filters(filter_id),
    action_id BIGINT REFERENCES dashboard_actions(action_id),
    user_name VARCHAR(120) NOT NULL,
    selected_value JSONB NOT NULL,
    interaction_time TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_filter_interactions_time
    ON filter_interactions(interaction_time DESC);

-- ------------------------------------------------------------
-- 6. Dashboard navigation
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS navigation_events (
    navigation_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_name VARCHAR(120) NOT NULL,
    source_dashboard_id BIGINT REFERENCES dashboards(dashboard_id),
    target_dashboard_id BIGINT NOT NULL
        REFERENCES dashboards(dashboard_id),
    navigation_method VARCHAR(30) NOT NULL CHECK (
        navigation_method IN (
            'ACTION', 'BUTTON', 'STORY_POINT', 'DRILL_DOWN'
        )
    ),
    navigation_time TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_navigation_user_time
    ON navigation_events(user_name, navigation_time DESC);

-- ------------------------------------------------------------
-- 7. Storytelling and narrative sequence
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS dashboard_stories (
    story_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    dashboard_id BIGINT NOT NULL
        REFERENCES dashboards(dashboard_id) ON DELETE CASCADE,
    story_title VARCHAR(160) NOT NULL,
    story_description TEXT NOT NULL,
    owner_name VARCHAR(120) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS story_points (
    story_point_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    story_id BIGINT NOT NULL
        REFERENCES dashboard_stories(story_id) ON DELETE CASCADE,
    sequence_number INTEGER NOT NULL CHECK (sequence_number > 0),
    title VARCHAR(160) NOT NULL,
    observation TEXT NOT NULL,
    metric_name VARCHAR(80) NOT NULL,
    metric_value NUMERIC(16, 2),
    business_implication TEXT NOT NULL,
    UNIQUE (story_id, sequence_number)
);

-- ------------------------------------------------------------
-- 8. Performance and refresh monitoring
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS dashboard_performance (
    performance_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    dashboard_id BIGINT NOT NULL
        REFERENCES dashboards(dashboard_id) ON DELETE CASCADE,
    sheet_id BIGINT REFERENCES dashboard_sheets(sheet_id),
    user_name VARCHAR(120) NOT NULL,
    operation_name VARCHAR(120) NOT NULL,
    execution_time_ms NUMERIC(12, 3) NOT NULL
        CHECK (execution_time_ms >= 0),
    records_scanned BIGINT NOT NULL DEFAULT 0
        CHECK (records_scanned >= 0),
    records_returned BIGINT NOT NULL DEFAULT 0
        CHECK (records_returned >= 0),
    cache_hit BOOLEAN NOT NULL DEFAULT FALSE,
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_dashboard_performance_time
    ON dashboard_performance(dashboard_id, recorded_at DESC);

CREATE INDEX IF NOT EXISTS idx_dashboard_performance_latency
    ON dashboard_performance(execution_time_ms DESC);

CREATE TABLE IF NOT EXISTS refresh_jobs (
    refresh_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    dashboard_id BIGINT NOT NULL
        REFERENCES dashboards(dashboard_id) ON DELETE CASCADE,
    refresh_status VARCHAR(20) NOT NULL CHECK (
        refresh_status IN ('PENDING', 'RUNNING', 'SUCCESS', 'FAILED')
    ),
    started_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    completed_at TIMESTAMPTZ,
    error_message TEXT,
    CHECK (
        completed_at IS NULL OR completed_at >= started_at
    )
);

-- ------------------------------------------------------------
-- 9. Users and access control
-- ------------------------------------------------------------

CREATE TABLE IF NOT EXISTS dashboard_users (
    user_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    username VARCHAR(120) NOT NULL UNIQUE,
    role_name VARCHAR(30) NOT NULL CHECK (
        role_name IN (
            'ADMIN', 'AUTHOR', 'ANALYST', 'VIEWER'
        )
    ),
    active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE IF NOT EXISTS dashboard_permissions (
    permission_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id BIGINT NOT NULL
        REFERENCES dashboard_users(user_id) ON DELETE CASCADE,
    dashboard_id BIGINT NOT NULL
        REFERENCES dashboards(dashboard_id) ON DELETE CASCADE,
    permission_level VARCHAR(20) NOT NULL CHECK (
        permission_level IN ('VIEW', 'INTERACT', 'EDIT', 'ADMIN')
    ),
    UNIQUE (user_id, dashboard_id)
);

-- ------------------------------------------------------------
-- 10. Data integrity triggers
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION validate_dashboard_action()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    source_dashboard BIGINT;
    target_dashboard BIGINT;
BEGIN
    SELECT dashboard_id
    INTO source_dashboard
    FROM dashboard_sheets
    WHERE sheet_id = NEW.source_sheet_id;

    IF source_dashboard IS NULL
       OR source_dashboard <> NEW.dashboard_id THEN
        RAISE EXCEPTION
            'Action source sheet must belong to its dashboard';
    END IF;

    IF NEW.target_sheet_id IS NOT NULL THEN
        SELECT dashboard_id
        INTO target_dashboard
        FROM dashboard_sheets
        WHERE sheet_id = NEW.target_sheet_id;

        IF target_dashboard IS NULL THEN
            RAISE EXCEPTION 'Target sheet does not exist';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_dashboard_action
    ON dashboard_actions;

CREATE TRIGGER trg_validate_dashboard_action
BEFORE INSERT OR UPDATE ON dashboard_actions
FOR EACH ROW
EXECUTE FUNCTION validate_dashboard_action();

CREATE OR REPLACE FUNCTION prevent_invalid_story_order()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.sequence_number <= 0 THEN
        RAISE EXCEPTION 'Story sequence must be positive';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_story_order
    ON story_points;

CREATE TRIGGER trg_validate_story_order
BEFORE INSERT OR UPDATE ON story_points
FOR EACH ROW
EXECUTE FUNCTION prevent_invalid_story_order();

-- ------------------------------------------------------------
-- 11. Sales analytical views
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW regional_sales_summary AS
SELECT
    r.region_id,
    r.region_name,
    COUNT(s.sale_id) AS transaction_count,
    COALESCE(SUM(s.sales_amount), 0) AS total_sales,
    COALESCE(SUM(s.profit_amount), 0) AS total_profit,
    COALESCE(SUM(s.quantity), 0) AS total_quantity,
    ROUND(
        COALESCE(SUM(s.profit_amount), 0) /
        NULLIF(SUM(s.sales_amount), 0) * 100,
        2
    ) AS profit_margin_percentage
FROM regions r
LEFT JOIN sales s ON s.region_id = r.region_id
GROUP BY r.region_id, r.region_name;

CREATE OR REPLACE VIEW product_performance_summary AS
SELECT
    p.product_id,
    p.product_name,
    p.category,
    COUNT(s.sale_id) AS transaction_count,
    COALESCE(SUM(s.sales_amount), 0) AS total_sales,
    COALESCE(SUM(s.profit_amount), 0) AS total_profit,
    COALESCE(SUM(s.quantity), 0) AS total_quantity
FROM products p
LEFT JOIN sales s ON s.product_id = p.product_id
GROUP BY p.product_id, p.product_name, p.category;

-- ------------------------------------------------------------
-- 12. Reusable filter evaluation function
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION evaluate_numeric_filter(
    p_actual NUMERIC,
    p_operator VARCHAR,
    p_value JSONB
)
RETURNS BOOLEAN
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    lower_value NUMERIC;
    upper_value NUMERIC;
    expected_value NUMERIC;
BEGIN
    IF p_actual IS NULL OR p_value IS NULL THEN
        RETURN FALSE;
    END IF;

    CASE p_operator
        WHEN 'EQUAL' THEN
            expected_value := (p_value #>> '{}')::NUMERIC;
            RETURN p_actual = expected_value;

        WHEN 'GREATER_THAN' THEN
            expected_value := (p_value #>> '{}')::NUMERIC;
            RETURN p_actual > expected_value;

        WHEN 'LESS_THAN' THEN
            expected_value := (p_value #>> '{}')::NUMERIC;
            RETURN p_actual < expected_value;

        WHEN 'BETWEEN' THEN
            IF jsonb_typeof(p_value) <> 'array'
               OR jsonb_array_length(p_value) <> 2 THEN
                RAISE EXCEPTION 'BETWEEN requires two numeric values';
            END IF;

            lower_value := (p_value ->> 0)::NUMERIC;
            upper_value := (p_value ->> 1)::NUMERIC;

            IF lower_value > upper_value THEN
                RAISE EXCEPTION 'Invalid range';
            END IF;

            RETURN p_actual BETWEEN lower_value AND upper_value;

        ELSE
            RAISE EXCEPTION 'Unsupported numeric operator: %', p_operator;
    END CASE;
END;
$$;

-- ------------------------------------------------------------
-- 13. Dashboard filter processing
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION apply_numeric_dashboard_filter(
    p_dashboard_id BIGINT,
    p_metric VARCHAR
)
RETURNS TABLE (
    region_name VARCHAR,
    transaction_count BIGINT,
    total_value NUMERIC
)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    filter_record RECORD;
    actual_operator VARCHAR;
    actual_value JSONB;
BEGIN
    IF p_metric NOT IN ('sales', 'profit', 'quantity') THEN
        RAISE EXCEPTION 'Unsupported dashboard metric';
    END IF;

    SELECT f.operator, f.filter_value
    INTO actual_operator, actual_value
    FROM dashboard_filters f
    WHERE f.dashboard_id = p_dashboard_id
      AND f.is_enabled = TRUE
      AND f.field_name = p_metric
    ORDER BY f.filter_id DESC
    LIMIT 1;

    RETURN QUERY
    SELECT
        r.region_name,
        COUNT(s.sale_id),
        SUM(
            CASE p_metric
                WHEN 'sales' THEN s.sales_amount
                WHEN 'profit' THEN s.profit_amount
                WHEN 'quantity' THEN s.quantity::NUMERIC
            END
        )
    FROM regions r
    JOIN sales s ON s.region_id = r.region_id
    WHERE
        actual_operator IS NULL
        OR evaluate_numeric_filter(
            CASE p_metric
                WHEN 'sales' THEN s.sales_amount
                WHEN 'profit' THEN s.profit_amount
                WHEN 'quantity' THEN s.quantity::NUMERIC
            END,
            actual_operator,
            actual_value
        )
    GROUP BY r.region_name
    ORDER BY r.region_name;
END;
$$;

-- ------------------------------------------------------------
-- 14. Performance reporting
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW dashboard_performance_report AS
SELECT
    d.dashboard_name,
    p.operation_name,
    COUNT(*) AS execution_count,
    ROUND(AVG(p.execution_time_ms), 3) AS average_execution_ms,
    ROUND(MAX(p.execution_time_ms), 3) AS maximum_execution_ms,
    ROUND(
        percentile_cont(0.95)
        WITHIN GROUP (ORDER BY p.execution_time_ms)::NUMERIC,
        3
    ) AS p95_execution_ms,
    SUM(p.records_scanned) AS total_records_scanned,
    SUM(p.records_returned) AS total_records_returned,
    ROUND(
        AVG(CASE WHEN p.cache_hit THEN 1.0 ELSE 0.0 END) * 100,
        2
    ) AS cache_hit_percentage
FROM dashboard_performance p
JOIN dashboards d ON d.dashboard_id = p.dashboard_id
GROUP BY d.dashboard_name, p.operation_name;

-- ------------------------------------------------------------
-- 15. Dashboard eligibility evaluation
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION dashboard_is_eligible(
    p_dashboard_id BIGINT,
    p_maximum_latency_ms NUMERIC DEFAULT 1000,
    p_minimum_cache_hit_percentage NUMERIC DEFAULT 0
)
RETURNS TABLE (
    eligible BOOLEAN,
    average_latency_ms NUMERIC,
    cache_hit_percentage NUMERIC,
    reason TEXT
)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    avg_latency NUMERIC;
    cache_percentage NUMERIC;
    dashboard_exists BOOLEAN;
BEGIN
    SELECT EXISTS (
        SELECT 1
        FROM dashboards
        WHERE dashboard_id = p_dashboard_id
    )
    INTO dashboard_exists;

    IF NOT dashboard_exists THEN
        RETURN QUERY
        SELECT FALSE, 0::NUMERIC, 0::NUMERIC,
               'Dashboard does not exist'::TEXT;
        RETURN;
    END IF;

    IF p_maximum_latency_ms <= 0
       OR p_minimum_cache_hit_percentage NOT BETWEEN 0 AND 100 THEN
        RAISE EXCEPTION 'Invalid performance policy';
    END IF;

    SELECT
        COALESCE(AVG(execution_time_ms), 0),
        COALESCE(
            AVG(CASE WHEN cache_hit THEN 100.0 ELSE 0.0 END),
            0
        )
    INTO avg_latency, cache_percentage
    FROM dashboard_performance
    WHERE dashboard_id = p_dashboard_id
      AND recorded_at >= CURRENT_TIMESTAMP - INTERVAL '24 hours';

    IF avg_latency > p_maximum_latency_ms THEN
        RETURN QUERY
        SELECT FALSE, avg_latency, cache_percentage,
               'Average query latency exceeds policy'::TEXT;
        RETURN;
    END IF;

    IF cache_percentage < p_minimum_cache_hit_percentage THEN
        RETURN QUERY
        SELECT FALSE, avg_latency, cache_percentage,
               'Cache hit rate is below policy'::TEXT;
        RETURN;
    END IF;

    RETURN QUERY
    SELECT TRUE, avg_latency, cache_percentage,
           'Performance requirements satisfied'::TEXT;
END;
$$;

-- ------------------------------------------------------------
-- 16. Transaction-safe navigation procedure
-- ------------------------------------------------------------

CREATE OR REPLACE PROCEDURE record_dashboard_navigation(
    p_username VARCHAR,
    p_source_dashboard BIGINT,
    p_target_dashboard BIGINT,
    p_method VARCHAR
)
LANGUAGE plpgsql
AS $$
DECLARE
    user_active BOOLEAN;
    source_exists BOOLEAN;
    target_exists BOOLEAN;
BEGIN
    SELECT active
    INTO user_active
    FROM dashboard_users
    WHERE username = p_username;

    IF user_active IS DISTINCT FROM TRUE THEN
        RAISE EXCEPTION 'User is not active';
    END IF;

    SELECT EXISTS (
        SELECT 1 FROM dashboards
        WHERE dashboard_id = p_source_dashboard
    )
    INTO source_exists;

    SELECT EXISTS (
        SELECT 1 FROM dashboards
        WHERE dashboard_id = p_target_dashboard
          AND is_published = TRUE
    )
    INTO target_exists;

    IF NOT source_exists OR NOT target_exists THEN
        RAISE EXCEPTION 'Invalid navigation destination';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM dashboard_permissions
        WHERE user_id = (
            SELECT user_id
            FROM dashboard_users
            WHERE username = p_username
        )
        AND dashboard_id = p_target_dashboard
        AND permission_level IN ('VIEW', 'INTERACT', 'EDIT', 'ADMIN')
    ) THEN
        RAISE EXCEPTION 'User cannot access target dashboard';
    END IF;

    INSERT INTO navigation_events (
        user_name,
        source_dashboard_id,
        target_dashboard_id,
        navigation_method
    )
    VALUES (
        p_username,
        p_source_dashboard,
        p_target_dashboard,
        p_method
    );
END;
$$;

-- ------------------------------------------------------------
-- 17. Sample analytical data
-- ------------------------------------------------------------

INSERT INTO regions (region_name, country)
VALUES
    ('North', 'India'),
    ('South', 'India'),
    ('East', 'India'),
    ('West', 'India')
ON CONFLICT (region_name) DO NOTHING;

INSERT INTO products (product_name, category)
VALUES
    ('Laptop', 'Technology'),
    ('Monitor', 'Technology'),
    ('Chair', 'Furniture'),
    ('Desk', 'Furniture'),
    ('Paper', 'Office Supplies'),
    ('Pen', 'Office Supplies')
ON CONFLICT (product_name) DO NOTHING;

INSERT INTO sales (
    order_number,
    region_id,
    product_id,
    order_date,
    sales_amount,
    profit_amount,
    quantity
)
SELECT
    sample.order_number,
    r.region_id,
    p.product_id,
    sample.order_date::DATE,
    sample.sales_amount,
    sample.profit_amount,
    sample.quantity
FROM (
    VALUES
    ('O1001', 'North', 'Laptop', '2026-01-10', 12500.00, 2100.00, 2),
    ('O1002', 'South', 'Chair', '2026-01-11', 4500.00, 900.00, 5),
    ('O1003', 'East', 'Monitor', '2026-01-12', 7200.00, 1400.00, 3),
    ('O1004', 'West', 'Paper', '2026-01-13', 1800.00, 250.00, 12),
    ('O1005', 'North', 'Desk', '2026-01-14', 9800.00, 1600.00, 2),
    ('O1006', 'South', 'Laptop', '2026-01-15', 15000.00, 2800.00, 3),
    ('O1007', 'East', 'Pen', '2026-01-16', 900.00, 180.00, 20),
    ('O1008', 'West', 'Chair', '2026-01-17', 5200.00, 1000.00, 6)
) AS sample(
    order_number,
    region_name,
    product_name,
    order_date,
    sales_amount,
    profit_amount,
    quantity
)
JOIN regions r ON r.region_name = sample.region_name
JOIN products p ON p.product_name = sample.product_name
ON CONFLICT (order_number) DO NOTHING;

-- ------------------------------------------------------------
-- 18. Create dashboard workspace
-- ------------------------------------------------------------

INSERT INTO dashboards (
    dashboard_name,
    description,
    owner_name,
    is_published
)
VALUES
    (
        'Executive Overview',
        'High-level sales and profitability analysis.',
        'dashboard_admin',
        TRUE
    ),
    (
        'Regional Analysis',
        'Regional sales and performance comparisons.',
        'dashboard_admin',
        TRUE
    ),
    (
        'Product Analysis',
        'Product category and transaction analysis.',
        'dashboard_admin',
        TRUE
    )
ON CONFLICT (dashboard_name) DO NOTHING;

INSERT INTO dashboard_sheets (
    dashboard_id,
    sheet_name,
    visualization_type,
    description,
    display_order
)
SELECT
    d.dashboard_id,
    sample.sheet_name,
    sample.visualization_type,
    sample.description,
    sample.display_order
FROM (
    VALUES
    ('Executive Overview', 'Regional Sales', 'bar',
     'Regional sales comparison.', 1),
    ('Executive Overview', 'Profitability', 'kpi',
     'Profit and margin indicators.', 2),
    ('Regional Analysis', 'Regional Trends', 'line',
     'Sales trends by region.', 1),
    ('Product Analysis', 'Category Performance', 'bar',
     'Product category comparison.', 1),
    ('Product Analysis', 'Product Details', 'table',
     'Detailed product performance.', 2)
) AS sample(
    dashboard_name,
    sheet_name,
    visualization_type,
    description,
    display_order
)
JOIN dashboards d
    ON d.dashboard_name = sample.dashboard_name
ON CONFLICT (dashboard_id, sheet_name) DO NOTHING;

-- ------------------------------------------------------------
-- 19. Configure filters and actions
-- ------------------------------------------------------------

INSERT INTO dashboard_filters (
    dashboard_id,
    filter_name,
    field_name,
    operator,
    filter_value
)
SELECT
    dashboard_id,
    'Minimum Sales',
    'sales',
    'BETWEEN',
    '[1000, 15000]'::JSONB
FROM dashboards
WHERE dashboard_name = 'Executive Overview'
ON CONFLICT (dashboard_id, filter_name) DO NOTHING;

INSERT INTO dashboard_actions (
    dashboard_id,
    source_sheet_id,
    target_sheet_id,
    action_name,
    action_type,
    source_field,
    target_field
)
SELECT
    d.dashboard_id,
    source.sheet_id,
    target.sheet_id,
    'Regional Filter',
    'FILTER',
    'region',
    'region'
FROM dashboards d
JOIN dashboard_sheets source
    ON source.dashboard_id = d.dashboard_id
   AND source.sheet_name = 'Regional Sales'
JOIN dashboard_sheets target
    ON target.dashboard_id = d.dashboard_id
   AND target.sheet_name = 'Profitability'
WHERE d.dashboard_name = 'Executive Overview'
ON CONFLICT (dashboard_id, action_name) DO NOTHING;

INSERT INTO dashboard_actions (
    dashboard_id,
    source_sheet_id,
    action_name,
    action_type,
    target_dashboard_id
)
SELECT
    d.dashboard_id,
    s.sheet_id,
    'Open Regional Dashboard',
    'NAVIGATION',
    target.dashboard_id
FROM dashboards d
JOIN dashboard_sheets s
    ON s.dashboard_id = d.dashboard_id
   AND s.sheet_name = 'Regional Sales'
JOIN dashboards target
    ON target.dashboard_name = 'Regional Analysis'
WHERE d.dashboard_name = 'Executive Overview'
ON CONFLICT (dashboard_id, action_name) DO NOTHING;

-- ------------------------------------------------------------
-- 20. Story creation
-- ------------------------------------------------------------

INSERT INTO dashboard_stories (
    dashboard_id,
    story_title,
    story_description,
    owner_name
)
SELECT
    dashboard_id,
    'Regional Sales Performance',
    'A structured analysis of regional performance.',
    'dashboard_admin'
FROM dashboards
WHERE dashboard_name = 'Executive Overview'
AND NOT EXISTS (
    SELECT 1
    FROM dashboard_stories s
    WHERE s.dashboard_id = dashboards.dashboard_id
      AND s.story_title = 'Regional Sales Performance'
);

INSERT INTO story_points (
    story_id,
    sequence_number,
    title,
    observation,
    metric_name,
    metric_value,
    business_implication
)
SELECT
    s.story_id,
    point.sequence_number,
    point.title,
    point.observation,
    point.metric_name,
    point.metric_value,
    point.business_implication
FROM dashboard_stories s
CROSS JOIN (
    VALUES
    (
        1,
        'Sales overview',
        'Sales are distributed across four regions.',
        'total_sales',
        56900.00,
        'Compare total sales with organizational targets.'
    ),
    (
        2,
        'Regional leadership',
        'The leading region requires closer examination.',
        'leading_region_sales',
        22300.00,
        'Investigate successful sales practices.'
    ),
    (
        3,
        'Performance opportunity',
        'Regional performance varies across the business.',
        'regional_comparison',
        NULL::NUMERIC,
        'Investigate demand and product mix.'
    )
) AS point(
    sequence_number,
    title,
    observation,
    metric_name,
    metric_value,
    business_implication
)
WHERE s.story_title = 'Regional Sales Performance'
AND NOT EXISTS (
    SELECT 1
    FROM story_points existing
    WHERE existing.story_id = s.story_id
      AND existing.sequence_number = point.sequence_number
);

-- ------------------------------------------------------------
-- 21. Dashboard users and permissions
-- ------------------------------------------------------------

INSERT INTO dashboard_users (username, role_name)
VALUES
    ('dashboard_admin', 'ADMIN'),
    ('regional_analyst', 'ANALYST'),
    ('executive_viewer', 'VIEWER')
ON CONFLICT (username) DO NOTHING;

INSERT INTO dashboard_permissions (
    user_id,
    dashboard_id,
    permission_level
)
SELECT
    u.user_id,
    d.dashboard_id,
    CASE u.role_name
        WHEN 'ADMIN' THEN 'ADMIN'
        WHEN 'ANALYST' THEN 'EDIT'
        ELSE 'VIEW'
    END
FROM dashboard_users u
CROSS JOIN dashboards d
ON CONFLICT (user_id, dashboard_id) DO NOTHING;

-- ------------------------------------------------------------
-- 22. Record realistic performance measurements
-- ------------------------------------------------------------

INSERT INTO dashboard_performance (
    dashboard_id,
    sheet_id,
    user_name,
    operation_name,
    execution_time_ms,
    records_scanned,
    records_returned,
    cache_hit
)
SELECT
    d.dashboard_id,
    s.sheet_id,
    'regional_analyst',
    'regional_aggregation',
    sample.execution_time_ms,
    sample.records_scanned,
    sample.records_returned,
    sample.cache_hit
FROM dashboards d
JOIN dashboard_sheets s
    ON s.dashboard_id = d.dashboard_id
   AND s.sheet_name = 'Regional Trends'
CROSS JOIN (
    VALUES
    (45.200, 1000, 4, TRUE),
    (72.400, 1000, 8, FALSE),
    (38.100, 1000, 4, TRUE),
    (1250.000, 1000, 8, FALSE),
    (55.300, 1000, 4, TRUE)
) AS sample(
    execution_time_ms,
    records_scanned,
    records_returned,
    cache_hit
)
WHERE d.dashboard_name = 'Regional Analysis';

-- ------------------------------------------------------------
-- 23. Demonstration queries: retrieval
-- ------------------------------------------------------------

SELECT *
FROM regional_sales_summary
ORDER BY total_sales DESC;

SELECT *
FROM product_performance_summary
ORDER BY total_sales DESC;

-- ------------------------------------------------------------
-- 24. Demonstration queries: aggregation using CTE
-- ------------------------------------------------------------

WITH regional_metrics AS (
    SELECT
        r.region_name,
        SUM(s.sales_amount) AS sales,
        SUM(s.profit_amount) AS profit,
        SUM(s.quantity) AS quantity
    FROM sales s
    JOIN regions r ON r.region_id = s.region_id
    GROUP BY r.region_name
),
ranked_regions AS (
    SELECT
        *,
        RANK() OVER (ORDER BY sales DESC) AS sales_rank
    FROM regional_metrics
)
SELECT *
FROM ranked_regions
ORDER BY sales_rank;

-- ------------------------------------------------------------
-- 25. Demonstration queries: filter evaluation
-- ------------------------------------------------------------

SELECT evaluate_numeric_filter(
    12000,
    'BETWEEN',
    '[10000, 15000]'::JSONB
) AS valid_range_result;

SELECT evaluate_numeric_filter(
    800,
    'GREATER_THAN',
    '500'::JSONB
) AS greater_than_result;

-- ------------------------------------------------------------
-- 26. Demonstration queries: dashboard filter processing
-- ------------------------------------------------------------

SELECT *
FROM apply_numeric_dashboard_filter(
    (
        SELECT dashboard_id
        FROM dashboards
        WHERE dashboard_name = 'Executive Overview'
    ),
    'sales'
);

-- ------------------------------------------------------------
-- 27. Demonstration queries: storytelling
-- ------------------------------------------------------------

WITH regional AS (
    SELECT
        region_name,
        total_sales
    FROM regional_sales_summary
),
story_metrics AS (
    SELECT
        SUM(total_sales) AS total_sales,
        MAX(total_sales) AS highest_sales,
        MIN(total_sales) AS lowest_sales
    FROM regional
)
SELECT
    total_sales,
    highest_sales,
    lowest_sales,
    ROUND(
        highest_sales / NULLIF(total_sales, 0) * 100,
        2
    ) AS leading_region_share_percentage
FROM story_metrics;

-- ------------------------------------------------------------
-- 28. Demonstration queries: performance
-- ------------------------------------------------------------

SELECT *
FROM dashboard_performance_report
ORDER BY average_execution_ms DESC;

SELECT *
FROM dashboard_is_eligible(
    (
        SELECT dashboard_id
        FROM dashboards
        WHERE dashboard_name = 'Regional Analysis'
    ),
    1000,
    20
);

-- ------------------------------------------------------------
-- 29. Demonstration queries: dashboard configuration
-- ------------------------------------------------------------

SELECT
    d.dashboard_name,
    s.sheet_name,
    s.visualization_type,
    s.display_order
FROM dashboards d
JOIN dashboard_sheets s
    ON s.dashboard_id = d.dashboard_id
ORDER BY d.dashboard_name, s.display_order;

SELECT
    a.action_name,
    a.action_type,
    source.sheet_name AS source_sheet,
    target.sheet_name AS target_sheet,
    target_dashboard.dashboard_name AS navigation_destination
FROM dashboard_actions a
JOIN dashboard_sheets source
    ON source.sheet_id = a.source_sheet_id
LEFT JOIN dashboard_sheets target
    ON target.sheet_id = a.target_sheet_id
LEFT JOIN dashboards target_dashboard
    ON target_dashboard.dashboard_id = a.target_dashboard_id;

-- ------------------------------------------------------------
-- 30. Demonstration queries: workflow and navigation
-- ------------------------------------------------------------

BEGIN;

CALL record_dashboard_navigation(
    'regional_analyst',
    (
        SELECT dashboard_id
        FROM dashboards
        WHERE dashboard_name = 'Executive Overview'
    ),
    (
        SELECT dashboard_id
        FROM dashboards
        WHERE dashboard_name = 'Regional Analysis'
    ),
    'ACTION'
);

COMMIT;

SELECT
    user_name,
    source.dashboard_name AS source_dashboard,
    target.dashboard_name AS target_dashboard,
    navigation_method,
    navigation_time
FROM navigation_events n
LEFT JOIN dashboards source
    ON source.dashboard_id = n.source_dashboard_id
JOIN dashboards target
    ON target.dashboard_id = n.target_dashboard_id
ORDER BY navigation_time DESC;

-- ------------------------------------------------------------
-- 31. Demonstration queries: refresh failures
-- ------------------------------------------------------------

INSERT INTO refresh_jobs (
    dashboard_id,
    refresh_status,
    completed_at,
    error_message
)
SELECT
    dashboard_id,
    'FAILED',
    CURRENT_TIMESTAMP,
    'Source data connection timed out.'
FROM dashboards
WHERE dashboard_name = 'Regional Analysis';

SELECT
    d.dashboard_name,
    r.refresh_status,
    r.started_at,
    r.completed_at,
    r.error_message
FROM refresh_jobs r
JOIN dashboards d ON d.dashboard_id = r.dashboard_id
ORDER BY r.started_at DESC;

-- ------------------------------------------------------------
-- 32. Demonstration queries: access governance
-- ------------------------------------------------------------

SELECT
    u.username,
    u.role_name,
    d.dashboard_name,
    p.permission_level
FROM dashboard_permissions p
JOIN dashboard_users u ON u.user_id = p.user_id
JOIN dashboards d ON d.dashboard_id = p.dashboard_id
ORDER BY u.username, d.dashboard_name;

-- ------------------------------------------------------------
-- 33. Validation of dashboard configuration
-- ------------------------------------------------------------

SELECT
    d.dashboard_name,
    COUNT(DISTINCT s.sheet_id) AS sheet_count,
    COUNT(DISTINCT a.action_id) AS action_count,
    COUNT(DISTINCT f.filter_id) AS filter_count,
    CASE
        WHEN COUNT(DISTINCT s.sheet_id) = 0 THEN 'INVALID'
        ELSE 'VALID'
    END AS configuration_status
FROM dashboards d
LEFT JOIN dashboard_sheets s
    ON s.dashboard_id = d.dashboard_id
LEFT JOIN dashboard_actions a
    ON a.dashboard_id = d.dashboard_id
LEFT JOIN dashboard_filters f
    ON f.dashboard_id = d.dashboard_id
GROUP BY d.dashboard_id, d.dashboard_name;

-- ------------------------------------------------------------
-- 34. Diagnostic query: slow dashboard operations
-- ------------------------------------------------------------

SELECT
    d.dashboard_name,
    p.operation_name,
    p.execution_time_ms,
    p.records_scanned,
    p.records_returned,
    p.cache_hit,
    p.recorded_at
FROM dashboard_performance p
JOIN dashboards d ON d.dashboard_id = p.dashboard_id
WHERE p.execution_time_ms > 100
ORDER BY p.execution_time_ms DESC;

-- ------------------------------------------------------------
-- 35. Diagnostic query: failed refresh jobs
-- ------------------------------------------------------------

SELECT
    d.dashboard_name,
    r.error_message,
    r.started_at
FROM refresh_jobs r
JOIN dashboards d ON d.dashboard_id = r.dashboard_id
WHERE r.refresh_status = 'FAILED'
ORDER BY r.started_at DESC;

COMMIT;

RESET search_path;
