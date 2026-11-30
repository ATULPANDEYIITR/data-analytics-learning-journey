/*
=============================================================
EXECUTIVE BUSINESS INTELLIGENCE PORTFOLIO
PostgreSQL 15+
=============================================================

Domain:
- Business transactions
- Executive KPIs
- Revenue and profitability
- Regional performance
- Business-unit performance
- Product drilldowns
- Monthly trends
- Revenue targets
- Management insights
- Reporting and dashboard snapshots

All monetary values are stored as NUMERIC.
*/

BEGIN;

CREATE SCHEMA IF NOT EXISTS bi_portfolio;

SET search_path TO bi_portfolio, public;

-- ==========================================================
-- 1. MASTER DATA
-- ==========================================================

CREATE TABLE IF NOT EXISTS regions (
    region_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    region_name VARCHAR(50) NOT NULL UNIQUE,
    is_active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE IF NOT EXISTS business_units (
    business_unit_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    unit_name VARCHAR(100) NOT NULL UNIQUE,
    is_active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE IF NOT EXISTS products (
    product_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_name VARCHAR(150) NOT NULL UNIQUE,
    business_unit_id BIGINT NOT NULL
        REFERENCES business_units(business_unit_id),
    is_active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE IF NOT EXISTS reporting_periods (
    period_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    period_name VARCHAR(7) NOT NULL UNIQUE,
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,
    CHECK (end_date >= start_date),
    CHECK (period_name ~ '^[0-9]{4}-[0-9]{2}$')
);

-- ==========================================================
-- 2. TRANSACTION FACT TABLE
-- ==========================================================

CREATE TABLE IF NOT EXISTS sales_transactions (
    transaction_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    external_reference VARCHAR(60) NOT NULL UNIQUE,
    transaction_date DATE NOT NULL,
    region_id BIGINT NOT NULL REFERENCES regions(region_id),
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    revenue NUMERIC(16,2) NOT NULL CHECK (revenue >= 0),
    cost NUMERIC(16,2) NOT NULL CHECK (cost >= 0),
    units_sold INTEGER NOT NULL CHECK (units_sold > 0),
    target_revenue NUMERIC(16,2) NOT NULL
        CHECK (target_revenue > 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CHECK (cost <= revenue)
);

-- ==========================================================
-- 3. USERS AND DASHBOARD ACCESS
-- ==========================================================

CREATE TABLE IF NOT EXISTS dashboard_users (
    user_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    username VARCHAR(100) NOT NULL UNIQUE,
    role VARCHAR(30) NOT NULL CHECK (
        role IN ('EXECUTIVE', 'MANAGER', 'ANALYST', 'VIEWER')
    ),
    is_active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE IF NOT EXISTS dashboard_access (
    access_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES dashboard_users(user_id),
    region_id BIGINT REFERENCES regions(region_id),
    can_view BOOLEAN NOT NULL DEFAULT TRUE,
    can_export BOOLEAN NOT NULL DEFAULT FALSE,
    UNIQUE(user_id, region_id)
);

-- ==========================================================
-- 4. MANAGEMENT TARGETS
-- ==========================================================

CREATE TABLE IF NOT EXISTS revenue_targets (
    target_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    period_id BIGINT NOT NULL
        REFERENCES reporting_periods(period_id),
    region_id BIGINT NOT NULL REFERENCES regions(region_id),
    business_unit_id BIGINT NOT NULL
        REFERENCES business_units(business_unit_id),
    target_amount NUMERIC(16,2) NOT NULL
        CHECK (target_amount > 0),
    UNIQUE(period_id, region_id, business_unit_id)
);

-- ==========================================================
-- 5. MANAGEMENT INSIGHT HISTORY
-- ==========================================================

CREATE TABLE IF NOT EXISTS management_insights (
    insight_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    insight_type VARCHAR(40) NOT NULL CHECK (
        insight_type IN (
            'REVENUE',
            'PROFITABILITY',
            'TARGET',
            'REGIONAL',
            'PRODUCT',
            'TREND'
        )
    ),
    severity VARCHAR(20) NOT NULL CHECK (
        severity IN ('INFO', 'WARNING', 'CRITICAL')
    ),
    insight_text TEXT NOT NULL,
    generated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    acknowledged BOOLEAN NOT NULL DEFAULT FALSE
);

CREATE TABLE IF NOT EXISTS dashboard_snapshots (
    snapshot_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    dashboard_name VARCHAR(100) NOT NULL,
    generated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    total_revenue NUMERIC(16,2) NOT NULL,
    total_profit NUMERIC(16,2) NOT NULL,
    profit_margin NUMERIC(8,2) NOT NULL,
    target_achievement NUMERIC(8,2) NOT NULL
);

-- ==========================================================
-- 6. PERFORMANCE INDEXES
-- ==========================================================

CREATE INDEX IF NOT EXISTS idx_sales_date
ON sales_transactions(transaction_date);

CREATE INDEX IF NOT EXISTS idx_sales_region_date
ON sales_transactions(region_id, transaction_date);

CREATE INDEX IF NOT EXISTS idx_sales_product
ON sales_transactions(product_id);

CREATE INDEX IF NOT EXISTS idx_sales_created
ON sales_transactions(created_at DESC);

CREATE INDEX IF NOT EXISTS idx_insights_unacknowledged
ON management_insights(generated_at DESC)
WHERE acknowledged = FALSE;

-- ==========================================================
-- 7. AUTOMATIC TRANSACTION VALIDATION
-- ==========================================================

CREATE OR REPLACE FUNCTION validate_sales_transaction()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.revenue < NEW.cost THEN
        RAISE EXCEPTION
            'Revenue cannot be lower than cost';
    END IF;

    IF NEW.transaction_date IS NULL THEN
        RAISE EXCEPTION
            'Transaction date is required';
    END IF;

    IF NEW.external_reference IS NULL
       OR LENGTH(TRIM(NEW.external_reference)) = 0 THEN
        RAISE EXCEPTION
            'External reference cannot be empty';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_sales
ON sales_transactions;

CREATE TRIGGER trg_validate_sales
BEFORE INSERT OR UPDATE
ON sales_transactions
FOR EACH ROW
EXECUTE FUNCTION validate_sales_transaction();

-- ==========================================================
-- 8. EXECUTIVE KPI VIEW
-- ==========================================================

CREATE OR REPLACE VIEW executive_kpis AS
SELECT
    COUNT(*) AS transaction_count,
    COALESCE(SUM(revenue), 0)::NUMERIC(16,2)
        AS total_revenue,
    COALESCE(SUM(cost), 0)::NUMERIC(16,2)
        AS total_cost,
    COALESCE(SUM(revenue - cost), 0)::NUMERIC(16,2)
        AS total_profit,
    COALESCE(
        ROUND(
            SUM(revenue - cost) /
            NULLIF(SUM(revenue), 0) * 100,
            2
        ),
        0
    ) AS profit_margin_percent,
    COALESCE(SUM(units_sold), 0) AS units_sold,
    COALESCE(
        ROUND(AVG(revenue), 2),
        0
    ) AS average_transaction_value,
    COALESCE(SUM(target_revenue), 0)::NUMERIC(16,2)
        AS total_target,
    COALESCE(
        ROUND(
            SUM(revenue) /
            NULLIF(SUM(target_revenue), 0) * 100,
            2
        ),
        0
    ) AS target_achievement_percent
FROM sales_transactions;

-- ==========================================================
-- 9. REGIONAL PERFORMANCE DRILLDOWN
-- ==========================================================

CREATE OR REPLACE VIEW regional_performance AS
SELECT
    r.region_name,
    COUNT(s.transaction_id) AS transactions,
    COALESCE(SUM(s.revenue), 0) AS revenue,
    COALESCE(SUM(s.cost), 0) AS cost,
    COALESCE(SUM(s.revenue - s.cost), 0) AS profit,
    COALESCE(
        ROUND(
            SUM(s.revenue - s.cost) /
            NULLIF(SUM(s.revenue), 0) * 100,
            2
        ),
        0
    ) AS margin_percent,
    COALESCE(SUM(s.target_revenue), 0) AS target,
    COALESCE(
        ROUND(
            SUM(s.revenue) /
            NULLIF(SUM(s.target_revenue), 0) * 100,
            2
        ),
        0
    ) AS target_achievement_percent
FROM regions r
LEFT JOIN sales_transactions s
    ON s.region_id = r.region_id
GROUP BY r.region_id, r.region_name;

-- ==========================================================
-- 10. PRODUCT PERFORMANCE DRILLDOWN
-- ==========================================================

CREATE OR REPLACE VIEW product_performance AS
SELECT
    p.product_name,
    b.unit_name,
    COUNT(s.transaction_id) AS transactions,
    COALESCE(SUM(s.revenue), 0) AS revenue,
    COALESCE(SUM(s.cost), 0) AS cost,
    COALESCE(SUM(s.revenue - s.cost), 0) AS profit,
    COALESCE(
        ROUND(
            SUM(s.revenue - s.cost) /
            NULLIF(SUM(s.revenue), 0) * 100,
            2
        ),
        0
    ) AS margin_percent
FROM products p
JOIN business_units b
    ON b.business_unit_id = p.business_unit_id
LEFT JOIN sales_transactions s
    ON s.product_id = p.product_id
GROUP BY p.product_id, p.product_name, b.unit_name;

-- ==========================================================
-- 11. MONTHLY PERFORMANCE
-- ==========================================================

CREATE OR REPLACE VIEW monthly_performance AS
SELECT
    DATE_TRUNC('month', transaction_date)::DATE AS month,
    COUNT(*) AS transactions,
    SUM(revenue) AS revenue,
    SUM(cost) AS cost,
    SUM(revenue - cost) AS profit,
    ROUND(
        SUM(revenue - cost) /
        NULLIF(SUM(revenue), 0) * 100,
        2
    ) AS margin_percent,
    SUM(target_revenue) AS target,
    ROUND(
        SUM(revenue) /
        NULLIF(SUM(target_revenue), 0) * 100,
        2
    ) AS target_achievement_percent
FROM sales_transactions
GROUP BY DATE_TRUNC('month', transaction_date);

-- ==========================================================
-- 12. BUSINESS UNIT PERFORMANCE
-- ==========================================================

CREATE OR REPLACE VIEW business_unit_performance AS
SELECT
    b.unit_name,
    COUNT(s.transaction_id) AS transactions,
    COALESCE(SUM(s.revenue), 0) AS revenue,
    COALESCE(SUM(s.revenue - s.cost), 0) AS profit,
    COALESCE(
        ROUND(
            SUM(s.revenue - s.cost) /
            NULLIF(SUM(s.revenue), 0) * 100,
            2
        ),
        0
    ) AS margin_percent
FROM business_units b
LEFT JOIN products p
    ON p.business_unit_id = b.business_unit_id
LEFT JOIN sales_transactions s
    ON s.product_id = p.product_id
GROUP BY b.business_unit_id, b.unit_name;

-- ==========================================================
-- 13. KPI FUNCTION WITH DATE FILTERS
-- ==========================================================

CREATE OR REPLACE FUNCTION get_executive_kpis(
    p_start_date DATE,
    p_end_date DATE
)
RETURNS TABLE (
    transaction_count BIGINT,
    revenue NUMERIC,
    cost NUMERIC,
    profit NUMERIC,
    margin_percent NUMERIC,
    target_achievement_percent NUMERIC
)
LANGUAGE plpgsql
STABLE
AS $$
BEGIN
    IF p_start_date IS NOT NULL
       AND p_end_date IS NOT NULL
       AND p_start_date > p_end_date THEN
        RAISE EXCEPTION 'Invalid reporting date range';
    END IF;

    RETURN QUERY
    SELECT
        COUNT(*)::BIGINT,
        COALESCE(SUM(s.revenue), 0)::NUMERIC,
        COALESCE(SUM(s.cost), 0)::NUMERIC,
        COALESCE(SUM(s.revenue - s.cost), 0)::NUMERIC,
        COALESCE(
            ROUND(
                SUM(s.revenue - s.cost) /
                NULLIF(SUM(s.revenue), 0) * 100,
                2
            ),
            0
        )::NUMERIC,
        COALESCE(
            ROUND(
                SUM(s.revenue) /
                NULLIF(SUM(s.target_revenue), 0) * 100,
                2
            ),
            0
        )::NUMERIC
    FROM sales_transactions s
    WHERE (p_start_date IS NULL
           OR s.transaction_date >= p_start_date)
      AND (p_end_date IS NULL
           OR s.transaction_date <= p_end_date);
END;
$$;

-- ==========================================================
-- 14. DASHBOARD SNAPSHOT PROCEDURE
-- ==========================================================

CREATE OR REPLACE PROCEDURE refresh_dashboard_snapshot()
LANGUAGE plpgsql
AS $$
DECLARE
    v_kpi RECORD;
BEGIN
    SELECT * INTO v_kpi
    FROM executive_kpis;

    INSERT INTO dashboard_snapshots (
        dashboard_name,
        total_revenue,
        total_profit,
        profit_margin,
        target_achievement
    )
    VALUES (
        'Executive BI Portfolio',
        v_kpi.total_revenue,
        v_kpi.total_profit,
        v_kpi.profit_margin_percent,
        v_kpi.target_achievement_percent
    );
END;
$$;

-- ==========================================================
-- 15. SAMPLE MASTER DATA
-- ==========================================================

INSERT INTO regions(region_name)
VALUES
    ('North'), ('South'), ('East'), ('West')
ON CONFLICT (region_name) DO NOTHING;

INSERT INTO business_units(unit_name)
VALUES
    ('Technology'), ('Consulting'), ('Services')
ON CONFLICT (unit_name) DO NOTHING;

INSERT INTO products(product_name, business_unit_id)
SELECT v.product_name, b.business_unit_id
FROM (
    VALUES
        ('Cloud Platform', 'Technology'),
        ('Analytics Consulting', 'Consulting'),
        ('Managed Services', 'Services'),
        ('Cybersecurity Suite', 'Technology')
) AS v(product_name, unit_name)
JOIN business_units b
    ON b.unit_name = v.unit_name
ON CONFLICT (product_name) DO NOTHING;

INSERT INTO reporting_periods(
    period_name, start_date, end_date
)
VALUES
    ('2026-01', '2026-01-01', '2026-01-31'),
    ('2026-02', '2026-02-01', '2026-02-28'),
    ('2026-03', '2026-03-01', '2026-03-31'),
    ('2026-04', '2026-04-01', '2026-04-30')
ON CONFLICT (period_name) DO NOTHING;

-- ==========================================================
-- 16. SAMPLE BUSINESS TRANSACTIONS
-- ==========================================================

INSERT INTO sales_transactions(
    external_reference,
    transaction_date,
    region_id,
    product_id,
    revenue,
    cost,
    units_sold,
    target_revenue
)
SELECT
    v.reference,
    v.transaction_date,
    r.region_id,
    p.product_id,
    v.revenue,
    v.cost,
    v.units_sold,
    v.target_revenue
FROM (
    VALUES
    ('TX001', DATE '2026-01-10', 'North',
     'Cloud Platform', 150000, 90000, 15, 140000),

    ('TX002', DATE '2026-01-15', 'South',
     'Analytics Consulting', 95000, 57000, 10, 110000),

    ('TX003', DATE '2026-02-05', 'East',
     'Managed Services', 120000, 72000, 12, 115000),

    ('TX004', DATE '2026-02-12', 'West',
     'Cloud Platform', 180000, 99000, 18, 170000),

    ('TX005', DATE '2026-03-08', 'North',
     'Analytics Consulting', 135000, 81000, 14, 130000),

    ('TX006', DATE '2026-03-19', 'South',
     'Cybersecurity Suite', 200000, 120000, 20, 190000),

    ('TX007', DATE '2026-04-11', 'East',
     'Cloud Platform', 165000, 99000, 16, 160000),

    ('TX008', DATE '2026-04-23', 'West',
     'Managed Services', 110000, 66000, 11, 120000)
) AS v(
    reference,
    transaction_date,
    region_name,
    product_name,
    revenue,
    cost,
    units_sold,
    target_revenue
)
JOIN regions r
    ON r.region_name = v.region_name
JOIN products p
    ON p.product_name = v.product_name
ON CONFLICT (external_reference) DO NOTHING;

-- ==========================================================
-- 17. DASHBOARD USER AND ACCESS CONFIGURATION
-- ==========================================================

INSERT INTO dashboard_users(username, role)
VALUES
    ('executive_director', 'EXECUTIVE'),
    ('north_manager', 'MANAGER'),
    ('bi_analyst', 'ANALYST'),
    ('dashboard_viewer', 'VIEWER')
ON CONFLICT (username) DO NOTHING;

INSERT INTO dashboard_access(
    user_id, region_id, can_view, can_export
)
SELECT
    u.user_id,
    r.region_id,
    TRUE,
    u.role IN ('EXECUTIVE', 'ANALYST')
FROM dashboard_users u
CROSS JOIN regions r
WHERE u.username IN ('executive_director', 'north_manager')
AND (
    u.username = 'executive_director'
    OR r.region_name = 'North'
)
ON CONFLICT (user_id, region_id) DO NOTHING;

-- ==========================================================
-- 18. REVENUE TARGET CONFIGURATION
-- ==========================================================

INSERT INTO revenue_targets(
    period_id,
    region_id,
    business_unit_id,
    target_amount
)
SELECT
    rp.period_id,
    r.region_id,
    b.business_unit_id,
    100000
FROM reporting_periods rp
CROSS JOIN regions r
CROSS JOIN business_units b
WHERE rp.period_name IN (
    '2026-01', '2026-02', '2026-03', '2026-04'
)
ON CONFLICT (
    period_id, region_id, business_unit_id
) DO NOTHING;

COMMIT;

-- ==========================================================
-- 19. EXECUTIVE REPORTING QUERIES
-- ==========================================================

-- Executive KPI scorecard.
SELECT * FROM executive_kpis;

-- Regional performance ranking.
SELECT *
FROM regional_performance
ORDER BY revenue DESC;

-- Product profitability ranking.
SELECT *
FROM product_performance
ORDER BY profit DESC;

-- Monthly revenue and profit trend.
SELECT *
FROM monthly_performance
ORDER BY month;

-- Business unit comparison.
SELECT *
FROM business_unit_performance
ORDER BY revenue DESC;

-- ==========================================================
-- 20. DRILLDOWN QUERY
-- ==========================================================

SELECT
    r.region_name,
    p.product_name,
    COUNT(*) AS transaction_count,
    SUM(s.revenue) AS revenue,
    SUM(s.revenue - s.cost) AS profit
FROM sales_transactions s
JOIN regions r
    ON r.region_id = s.region_id
JOIN products p
    ON p.product_id = s.product_id
GROUP BY
    r.region_name,
    p.product_name
ORDER BY
    r.region_name,
    revenue DESC;

-- ==========================================================
-- 21. TARGET ACHIEVEMENT ANALYSIS
-- ==========================================================

WITH actual_performance AS (
    SELECT
        s.region_id,
        p.business_unit_id,
        rp.period_id,
        SUM(s.revenue) AS actual_revenue
    FROM sales_transactions s
    JOIN products p
        ON p.product_id = s.product_id
    JOIN reporting_periods rp
        ON s.transaction_date BETWEEN
           rp.start_date AND rp.end_date
    GROUP BY
        s.region_id,
        p.business_unit_id,
        rp.period_id
)
SELECT
    r.region_name,
    b.unit_name,
    rp.period_name,
    rt.target_amount,
    COALESCE(a.actual_revenue, 0) AS actual_revenue,
    ROUND(
        COALESCE(a.actual_revenue, 0) /
        rt.target_amount * 100,
        2
    ) AS achievement_percent,
    CASE
        WHEN COALESCE(a.actual_revenue, 0) >= rt.target_amount
            THEN 'ACHIEVED'
        ELSE 'BELOW_TARGET'
    END AS performance_status
FROM revenue_targets rt
JOIN regions r
    ON r.region_id = rt.region_id
JOIN business_units b
    ON b.business_unit_id = rt.business_unit_id
JOIN reporting_periods rp
    ON rp.period_id = rt.period_id
LEFT JOIN actual_performance a
    ON a.region_id = rt.region_id
   AND a.business_unit_id = rt.business_unit_id
   AND a.period_id = rt.period_id
ORDER BY rp.period_name, r.region_name, b.unit_name;

-- ==========================================================
-- 22. MANAGEMENT INSIGHT GENERATION
-- ==========================================================

INSERT INTO management_insights(
    insight_type,
    severity,
    insight_text
)
SELECT
    'REVENUE',
    CASE
        WHEN target_achievement_percent < 100
            THEN 'WARNING'
        ELSE 'INFO'
    END,
    CASE
        WHEN target_achievement_percent < 100
            THEN 'Aggregate revenue is below target.'
        ELSE 'Aggregate revenue target has been achieved.'
    END
FROM executive_kpis;

INSERT INTO management_insights(
    insight_type,
    severity,
    insight_text
)
SELECT
    'PROFITABILITY',
    CASE
        WHEN profit_margin_percent < 20
            THEN 'CRITICAL'
        ELSE 'INFO'
    END,
    'Portfolio profit margin is ' ||
    profit_margin_percent || ' percent.'
FROM executive_kpis;

INSERT INTO management_insights(
    insight_type,
    severity,
    insight_text
)
SELECT
    'REGIONAL',
    'INFO',
    'Highest revenue region: ' || region_name
FROM regional_performance
ORDER BY revenue DESC
LIMIT 1;

-- ==========================================================
-- 23. DASHBOARD SNAPSHOT REFRESH
-- ==========================================================

CALL refresh_dashboard_snapshot();

SELECT *
FROM dashboard_snapshots
ORDER BY generated_at DESC;

-- ==========================================================
-- 24. MANAGEMENT INSIGHT REPORT
-- ==========================================================

SELECT
    insight_type,
    severity,
    insight_text,
    generated_at,
    acknowledged
FROM management_insights
ORDER BY
    CASE severity
        WHEN 'CRITICAL' THEN 1
        WHEN 'WARNING' THEN 2
        ELSE 3
    END,
    generated_at DESC;

-- ==========================================================
-- 25. DATE-FILTERED KPI REPORT
-- ==========================================================

SELECT *
FROM get_executive_kpis(
    DATE '2026-01-01',
    DATE '2026-04-30'
);

-- ==========================================================
-- 26. DATA QUALITY VALIDATION
-- ==========================================================

SELECT
    COUNT(*) AS total_records,
    COUNT(*) FILTER (WHERE revenue < cost)
        AS negative_profit_records,
    COUNT(*) FILTER (WHERE target_revenue <= 0)
        AS invalid_target_records,
    COUNT(*) FILTER (WHERE units_sold <= 0)
        AS invalid_unit_records,
    COUNT(DISTINCT external_reference)
        AS unique_transactions
FROM sales_transactions;

-- ==========================================================
-- 27. FILTERED MANAGEMENT DRILLDOWN
-- ==========================================================

SELECT
    r.region_name,
    p.product_name,
    SUM(s.revenue) AS revenue,
    SUM(s.cost) AS cost,
    SUM(s.revenue - s.cost) AS profit
FROM sales_transactions s
JOIN regions r
    ON r.region_id = s.region_id
JOIN products p
    ON p.product_id = s.product_id
WHERE r.region_name = 'North'
  AND s.transaction_date BETWEEN
      DATE '2026-01-01' AND DATE '2026-04-30'
GROUP BY r.region_name, p.product_name
ORDER BY revenue DESC;

-- ==========================================================
-- 28. TRANSACTION SAFETY TEST
-- ==========================================================

-- The following statement is intentionally rolled back.
-- It demonstrates database constraint enforcement.

BEGIN;

DO $$
BEGIN
    BEGIN
        INSERT INTO sales_transactions(
            external_reference,
            transaction_date,
            region_id,
            product_id,
            revenue,
            cost,
            units_sold,
            target_revenue
        )
        VALUES (
            'INVALID-TEST',
            DATE '2026-05-01',
            (SELECT region_id FROM regions WHERE region_name = 'North'),
            (SELECT product_id FROM products
             WHERE product_name = 'Cloud Platform'),
            100,
            150,
            1,
            100
        );

        RAISE EXCEPTION
            'Invalid transaction unexpectedly accepted';

    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE
                'Invalid transaction correctly rejected';
    END;
END;
$$;

ROLLBACK;

-- ==========================================================
-- 29. FINAL PORTFOLIO REPORT
-- ==========================================================

SELECT
    e.transaction_count,
    e.total_revenue,
    e.total_cost,
    e.total_profit,
    e.profit_margin_percent,
    e.units_sold,
    e.average_transaction_value,
    e.total_target,
    e.target_achievement_percent
FROM executive_kpis e;
