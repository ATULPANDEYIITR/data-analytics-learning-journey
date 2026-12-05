-- ============================================================
-- BUSINESS ANALYTICS: RELATIONAL KPI AND PERFORMANCE SYSTEM
-- PostgreSQL 14+
--
-- Business scenario:
-- Multi-region retail operations with financial, customer,
-- marketing and operational performance measurements.
--
-- Capabilities:
-- 1. Business problem and KPI definitions
-- 2. Business dimensions and fact records
-- 3. KPI targets and benchmarks
-- 4. Business driver identification
-- 5. Period-based comparisons
-- 6. Dimensional aggregation
-- 7. Data-quality validation
-- 8. Analytical views and functions
-- 9. Transaction-controlled ingestion
-- ============================================================

BEGIN;

-- ------------------------------------------------------------
-- 1. SCHEMA
-- ------------------------------------------------------------

CREATE SCHEMA IF NOT EXISTS business_analytics;

SET search_path TO business_analytics, public;

-- ------------------------------------------------------------
-- 2. ENUMERATIONS
-- ------------------------------------------------------------

CREATE TYPE metric_category AS ENUM (
    'financial',
    'customer',
    'marketing',
    'operational'
);

CREATE TYPE metric_direction AS ENUM (
    'higher',
    'lower'
);

CREATE TYPE performance_status AS ENUM (
    'above_target',
    'on_target',
    'below_target',
    'no_data'
);

CREATE TYPE benchmark_type AS ENUM (
    'internal',
    'industry',
    'historical',
    'strategic'
);

-- ------------------------------------------------------------
-- 3. BUSINESS PROBLEM DEFINITIONS
-- ------------------------------------------------------------

CREATE TABLE business_problems (
    problem_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    problem_code VARCHAR(40) NOT NULL UNIQUE,

    problem_name VARCHAR(150) NOT NULL,

    description TEXT NOT NULL,

    business_owner VARCHAR(120) NOT NULL,

    priority SMALLINT NOT NULL DEFAULT 3,

    active BOOLEAN NOT NULL DEFAULT TRUE,

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT valid_problem_priority
        CHECK (priority BETWEEN 1 AND 5),

    CONSTRAINT nonempty_problem_name
        CHECK (length(trim(problem_name)) > 0)
);

-- ------------------------------------------------------------
-- 4. BUSINESS DIMENSIONS
-- ------------------------------------------------------------

CREATE TABLE regions (
    region_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    region_code VARCHAR(20) NOT NULL UNIQUE,

    region_name VARCHAR(100) NOT NULL UNIQUE,

    country_code CHAR(2) NOT NULL DEFAULT 'IN',

    active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE products (
    product_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    product_code VARCHAR(40) NOT NULL UNIQUE,

    product_name VARCHAR(120) NOT NULL,

    product_category VARCHAR(100) NOT NULL,

    active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE sales_channels (
    channel_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    channel_code VARCHAR(30) NOT NULL UNIQUE,

    channel_name VARCHAR(100) NOT NULL,

    active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE reporting_periods (
    period_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    period_code VARCHAR(30) NOT NULL UNIQUE,

    start_date DATE NOT NULL,

    end_date DATE NOT NULL,

    CONSTRAINT valid_reporting_period
        CHECK (end_date >= start_date),

    CONSTRAINT unique_period_dates
        UNIQUE (start_date, end_date)
);

-- ------------------------------------------------------------
-- 5. BUSINESS PROBLEMS AND KPI DEFINITIONS
-- ------------------------------------------------------------

CREATE TABLE kpi_definitions (
    kpi_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    problem_id BIGINT REFERENCES business_problems(problem_id),

    kpi_code VARCHAR(50) NOT NULL UNIQUE,

    kpi_name VARCHAR(150) NOT NULL,

    category metric_category NOT NULL,

    unit VARCHAR(30) NOT NULL,

    direction metric_direction NOT NULL,

    formula_description TEXT NOT NULL,

    active BOOLEAN NOT NULL DEFAULT TRUE,

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT valid_kpi_name
        CHECK (length(trim(kpi_name)) > 0)
);

-- ------------------------------------------------------------
-- 6. KPI TARGETS
-- ------------------------------------------------------------

CREATE TABLE kpi_targets (
    target_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    kpi_id BIGINT NOT NULL
        REFERENCES kpi_definitions(kpi_id),

    period_id BIGINT NOT NULL
        REFERENCES reporting_periods(period_id),

    region_id BIGINT
        REFERENCES regions(region_id),

    target_value NUMERIC(18, 4) NOT NULL,

    tolerance NUMERIC(18, 4) NOT NULL DEFAULT 0,

    effective_from DATE NOT NULL,

    effective_to DATE,

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT nonnegative_target
        CHECK (target_value >= 0),

    CONSTRAINT nonnegative_tolerance
        CHECK (tolerance >= 0),

    CONSTRAINT valid_target_dates
        CHECK (
            effective_to IS NULL
            OR effective_to >= effective_from
        ),

    CONSTRAINT unique_kpi_target
        UNIQUE NULLS NOT DISTINCT (
            kpi_id,
            period_id,
            region_id
        )
);

-- ------------------------------------------------------------
-- 7. INDUSTRY AND INTERNAL BENCHMARKS
-- ------------------------------------------------------------

CREATE TABLE benchmarks (
    benchmark_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    kpi_id BIGINT NOT NULL
        REFERENCES kpi_definitions(kpi_id),

    benchmark_category benchmark_type NOT NULL,

    benchmark_name VARCHAR(150) NOT NULL,

    benchmark_value NUMERIC(18, 4) NOT NULL,

    source_description TEXT NOT NULL,

    valid_from DATE NOT NULL,

    valid_to DATE,

    CONSTRAINT valid_benchmark_dates
        CHECK (
            valid_to IS NULL
            OR valid_to >= valid_from
        ),

    CONSTRAINT unique_benchmark
        UNIQUE (
            kpi_id,
            benchmark_category,
            benchmark_name,
            valid_from
        )
);

-- ------------------------------------------------------------
-- 8. BUSINESS FACT TABLE
-- ------------------------------------------------------------

CREATE TABLE business_facts (
    fact_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    external_reference VARCHAR(100) NOT NULL UNIQUE,

    region_id BIGINT NOT NULL
        REFERENCES regions(region_id),

    product_id BIGINT NOT NULL
        REFERENCES products(product_id),

    channel_id BIGINT NOT NULL
        REFERENCES sales_channels(channel_id),

    period_id BIGINT NOT NULL
        REFERENCES reporting_periods(period_id),

    revenue NUMERIC(18, 2) NOT NULL DEFAULT 0,

    cost NUMERIC(18, 2) NOT NULL DEFAULT 0,

    orders BIGINT NOT NULL DEFAULT 0,

    visitors BIGINT NOT NULL DEFAULT 0,

    customers BIGINT NOT NULL DEFAULT 0,

    returning_customers BIGINT NOT NULL DEFAULT 0,

    marketing_spend NUMERIC(18, 2) NOT NULL DEFAULT 0,

    units_sold BIGINT NOT NULL DEFAULT 0,

    units_returned BIGINT NOT NULL DEFAULT 0,

    recorded_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT nonnegative_revenue
        CHECK (revenue >= 0),

    CONSTRAINT nonnegative_cost
        CHECK (cost >= 0),

    CONSTRAINT nonnegative_marketing_spend
        CHECK (marketing_spend >= 0),

    CONSTRAINT nonnegative_orders
        CHECK (orders >= 0),

    CONSTRAINT nonnegative_visitors
        CHECK (visitors >= 0),

    CONSTRAINT nonnegative_customers
        CHECK (customers >= 0),

    CONSTRAINT valid_returning_customers
        CHECK (
            returning_customers >= 0
            AND returning_customers <= customers
        ),

    CONSTRAINT valid_orders_and_visitors
        CHECK (orders <= visitors),

    CONSTRAINT valid_unit_counts
        CHECK (
            units_sold >= 0
            AND units_returned >= 0
            AND units_returned <= units_sold
        ),

    CONSTRAINT revenue_requires_orders
        CHECK (revenue = 0 OR orders > 0)
);

-- ------------------------------------------------------------
-- 9. KPI OBSERVATIONS
-- ------------------------------------------------------------

CREATE TABLE kpi_observations (
    observation_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    kpi_id BIGINT NOT NULL
        REFERENCES kpi_definitions(kpi_id),

    period_id BIGINT NOT NULL
        REFERENCES reporting_periods(period_id),

    region_id BIGINT
        REFERENCES regions(region_id),

    actual_value NUMERIC(18, 4),

    observation_count BIGINT NOT NULL DEFAULT 1,

    calculation_version VARCHAR(30) NOT NULL DEFAULT '1.0',

    calculated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT valid_observation_count
        CHECK (observation_count >= 0),

    CONSTRAINT unique_observation
        UNIQUE NULLS NOT DISTINCT (
            kpi_id,
            period_id,
            region_id,
            calculation_version
        )
);

-- ------------------------------------------------------------
-- 10. BUSINESS DRIVER REGISTER
-- ------------------------------------------------------------

CREATE TABLE business_drivers (
    driver_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    problem_id BIGINT
        REFERENCES business_problems(problem_id),

    driver_code VARCHAR(50) NOT NULL UNIQUE,

    driver_name VARCHAR(150) NOT NULL,

    driver_category metric_category NOT NULL,

    description TEXT NOT NULL,

    measurable BOOLEAN NOT NULL DEFAULT TRUE,

    active BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE driver_observations (
    driver_observation_id BIGINT
        GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    driver_id BIGINT NOT NULL
        REFERENCES business_drivers(driver_id),

    period_id BIGINT NOT NULL
        REFERENCES reporting_periods(period_id),

    region_id BIGINT
        REFERENCES regions(region_id),

    observed_value NUMERIC(18, 4) NOT NULL,

    expected_value NUMERIC(18, 4),

    evidence_description TEXT NOT NULL,

    observed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ------------------------------------------------------------
-- 11. INDEXES
-- ------------------------------------------------------------

CREATE INDEX idx_facts_period_region
    ON business_facts(period_id, region_id);

CREATE INDEX idx_facts_product
    ON business_facts(product_id);

CREATE INDEX idx_facts_channel
    ON business_facts(channel_id);

CREATE INDEX idx_facts_recorded_at
    ON business_facts(recorded_at DESC);

CREATE INDEX idx_kpi_targets_period
    ON kpi_targets(period_id, kpi_id);

CREATE INDEX idx_observations_kpi_period
    ON kpi_observations(kpi_id, period_id);

CREATE INDEX idx_driver_observations_period
    ON driver_observations(period_id, driver_id);

-- ------------------------------------------------------------
-- 12. KPI TARGET VALIDATION TRIGGER
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION validate_kpi_target()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_direction metric_direction;
    v_start DATE;
    v_end DATE;
BEGIN
    SELECT direction
    INTO v_direction
    FROM kpi_definitions
    WHERE kpi_id = NEW.kpi_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'KPI definition does not exist.';
    END IF;

    SELECT start_date, end_date
    INTO v_start, v_end
    FROM reporting_periods
    WHERE period_id = NEW.period_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Reporting period does not exist.';
    END IF;

    IF NEW.effective_from < v_start
       OR NEW.effective_from > v_end THEN
        RAISE EXCEPTION
            'Target effective date must be inside the reporting period.';
    END IF;

    IF NEW.effective_to IS NOT NULL
       AND NEW.effective_to > v_end THEN
        RAISE EXCEPTION
            'Target expiry exceeds reporting period.';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validate_kpi_target
BEFORE INSERT OR UPDATE ON kpi_targets
FOR EACH ROW
EXECUTE FUNCTION validate_kpi_target();

-- ------------------------------------------------------------
-- 13. KPI CALCULATION FUNCTION
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION calculate_business_metrics(
    p_period_id BIGINT,
    p_region_id BIGINT DEFAULT NULL
)
RETURNS TABLE (
    total_revenue NUMERIC,
    total_cost NUMERIC,
    gross_profit NUMERIC,
    profit_margin NUMERIC,
    conversion_rate NUMERIC,
    average_order_value NUMERIC,
    customer_retention NUMERIC,
    return_rate NUMERIC,
    marketing_roi NUMERIC
)
LANGUAGE SQL
STABLE
AS $$
    SELECT
        COALESCE(SUM(f.revenue), 0),

        COALESCE(SUM(f.cost), 0),

        COALESCE(SUM(f.revenue - f.cost), 0),

        ROUND(
            100.0 * SUM(f.revenue - f.cost)
            / NULLIF(SUM(f.revenue), 0),
            2
        ),

        ROUND(
            100.0 * SUM(f.orders)
            / NULLIF(SUM(f.visitors), 0),
            2
        ),

        ROUND(
            SUM(f.revenue)
            / NULLIF(SUM(f.orders), 0),
            2
        ),

        ROUND(
            100.0 * SUM(f.returning_customers)
            / NULLIF(SUM(f.customers), 0),
            2
        ),

        ROUND(
            100.0 * SUM(f.units_returned)
            / NULLIF(SUM(f.units_sold), 0),
            2
        ),

        ROUND(
            100.0 * (
                SUM(f.revenue - f.cost)
                - SUM(f.marketing_spend)
            )
            / NULLIF(SUM(f.marketing_spend), 0),
            2
        )

    FROM business_facts f

    WHERE f.period_id = p_period_id

      AND (
          p_region_id IS NULL
          OR f.region_id = p_region_id
      );
$$;

-- ------------------------------------------------------------
-- 14. KPI PERFORMANCE EVALUATION FUNCTION
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION evaluate_kpi(
    p_kpi_id BIGINT,
    p_actual NUMERIC,
    p_target NUMERIC,
    p_tolerance NUMERIC
)
RETURNS performance_status
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    v_direction metric_direction;
BEGIN
    IF p_actual IS NULL THEN
        RETURN 'no_data';
    END IF;

    IF p_target < 0 OR p_tolerance < 0 THEN
        RAISE EXCEPTION
            'Target and tolerance cannot be negative.';
    END IF;

    SELECT direction
    INTO v_direction
    FROM kpi_definitions
    WHERE kpi_id = p_kpi_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Unknown KPI ID: %', p_kpi_id;
    END IF;

    IF v_direction = 'higher' THEN

        IF p_actual > p_target + p_tolerance THEN
            RETURN 'above_target';

        ELSIF p_actual >= p_target - p_tolerance THEN
            RETURN 'on_target';

        ELSE
            RETURN 'below_target';
        END IF;

    ELSE

        IF p_actual < p_target - p_tolerance THEN
            RETURN 'above_target';

        ELSIF p_actual <= p_target + p_tolerance THEN
            RETURN 'on_target';

        ELSE
            RETURN 'below_target';
        END IF;

    END IF;
END;
$$;

-- ------------------------------------------------------------
-- 15. KPI PERFORMANCE VIEW
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW v_kpi_performance AS
SELECT
    k.kpi_code,
    k.kpi_name,
    k.category,
    p.period_code,
    r.region_name,

    o.actual_value,

    t.target_value,

    t.tolerance,

    CASE
        WHEN o.actual_value IS NULL THEN NULL
        ELSE
            CASE
                WHEN k.direction = 'higher'
                    THEN o.actual_value - t.target_value
                ELSE
                    t.target_value - o.actual_value
            END
    END AS favorable_variance,

    evaluate_kpi(
        k.kpi_id,
        o.actual_value,
        t.target_value,
        t.tolerance
    ) AS performance_status

FROM kpi_definitions k

JOIN kpi_targets t
    ON t.kpi_id = k.kpi_id

JOIN reporting_periods p
    ON p.period_id = t.period_id

LEFT JOIN regions r
    ON r.region_id = t.region_id

LEFT JOIN kpi_observations o
    ON o.kpi_id = k.kpi_id
    AND o.period_id = t.period_id
    AND o.region_id IS NOT DISTINCT FROM t.region_id;

-- ------------------------------------------------------------
-- 16. REGIONAL REVENUE VIEW
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW v_regional_performance AS
SELECT
    p.period_code,
    r.region_name,

    SUM(f.revenue) AS revenue,

    SUM(f.cost) AS cost,

    SUM(f.revenue - f.cost) AS gross_profit,

    ROUND(
        100.0 * SUM(f.revenue - f.cost)
        / NULLIF(SUM(f.revenue), 0),
        2
    ) AS profit_margin,

    SUM(f.orders) AS orders,

    SUM(f.visitors) AS visitors,

    ROUND(
        100.0 * SUM(f.orders)
        / NULLIF(SUM(f.visitors), 0),
        2
    ) AS conversion_rate

FROM business_facts f

JOIN regions r
    ON r.region_id = f.region_id

JOIN reporting_periods p
    ON p.period_id = f.period_id

GROUP BY
    p.period_code,
    r.region_name;

-- ------------------------------------------------------------
-- 17. PRODUCT PERFORMANCE VIEW
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW v_product_performance AS
SELECT
    p.period_code,
    pr.product_name,
    pr.product_category,

    SUM(f.revenue) AS revenue,

    SUM(f.cost) AS cost,

    SUM(f.revenue - f.cost) AS gross_profit,

    SUM(f.units_sold) AS units_sold,

    SUM(f.units_returned) AS units_returned,

    ROUND(
        100.0 * SUM(f.units_returned)
        / NULLIF(SUM(f.units_sold), 0),
        2
    ) AS return_rate

FROM business_facts f

JOIN products pr
    ON pr.product_id = f.product_id

JOIN reporting_periods p
    ON p.period_id = f.period_id

GROUP BY
    p.period_code,
    pr.product_name,
    pr.product_category;

-- ------------------------------------------------------------
-- 18. CHANNEL PERFORMANCE VIEW
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW v_channel_performance AS
SELECT
    p.period_code,
    c.channel_name,

    SUM(f.revenue) AS revenue,

    SUM(f.marketing_spend) AS marketing_spend,

    SUM(f.orders) AS orders,

    SUM(f.visitors) AS visitors,

    ROUND(
        100.0 * SUM(f.orders)
        / NULLIF(SUM(f.visitors), 0),
        2
    ) AS conversion_rate,

    ROUND(
        SUM(f.revenue)
        / NULLIF(SUM(f.orders), 0),
        2
    ) AS average_order_value

FROM business_facts f

JOIN sales_channels c
    ON c.channel_id = f.channel_id

JOIN reporting_periods p
    ON p.period_id = f.period_id

GROUP BY
    p.period_code,
    c.channel_name;

-- ------------------------------------------------------------
-- 19. PERIOD COMPARISON FUNCTION
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION compare_business_periods(
    p_first_period BIGINT,
    p_second_period BIGINT
)
RETURNS TABLE (
    first_revenue NUMERIC,
    second_revenue NUMERIC,
    absolute_change NUMERIC,
    growth_percentage NUMERIC
)
LANGUAGE SQL
STABLE
AS $$
    WITH period_totals AS (
        SELECT
            period_id,
            SUM(revenue) AS revenue
        FROM business_facts
        WHERE period_id IN (
            p_first_period,
            p_second_period
        )
        GROUP BY period_id
    ),
    comparison AS (
        SELECT
            MAX(revenue) FILTER (
                WHERE period_id = p_first_period
            ) AS first_value,

            MAX(revenue) FILTER (
                WHERE period_id = p_second_period
            ) AS second_value

        FROM period_totals
    )
    SELECT
        first_value,
        second_value,

        second_value - first_value,

        ROUND(
            100.0 * (second_value - first_value)
            / NULLIF(first_value, 0),
            2
        )

    FROM comparison;
$$;

-- ------------------------------------------------------------
-- 20. KPI OBSERVATION REFRESH PROCEDURE
-- ------------------------------------------------------------

CREATE OR REPLACE PROCEDURE refresh_kpi_observations(
    p_period_id BIGINT
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM reporting_periods
        WHERE period_id = p_period_id
    ) THEN
        RAISE EXCEPTION 'Invalid reporting period.';
    END IF;

    INSERT INTO kpi_observations (
        kpi_id,
        period_id,
        region_id,
        actual_value,
        observation_count,
        calculation_version
    )
    SELECT
        k.kpi_id,
        p_period_id,
        NULL::BIGINT,
        CASE k.kpi_code

            WHEN 'REVENUE'
                THEN m.total_revenue

            WHEN 'GROSS_PROFIT'
                THEN m.gross_profit

            WHEN 'PROFIT_MARGIN'
                THEN m.profit_margin

            WHEN 'CONVERSION_RATE'
                THEN m.conversion_rate

            WHEN 'AVERAGE_ORDER_VALUE'
                THEN m.average_order_value

            WHEN 'CUSTOMER_RETENTION'
                THEN m.customer_retention

            WHEN 'RETURN_RATE'
                THEN m.return_rate

            WHEN 'MARKETING_ROI'
                THEN m.marketing_roi

            ELSE NULL
        END,

        (
            SELECT COUNT(*)
            FROM business_facts f
            WHERE f.period_id = p_period_id
        ),

        '1.0'

    FROM kpi_definitions k

    CROSS JOIN LATERAL (
        SELECT *
        FROM calculate_business_metrics(
            p_period_id,
            NULL
        )
    ) m

    WHERE k.active = TRUE

    ON CONFLICT (
        kpi_id,
        period_id,
        region_id,
        calculation_version
    )
    DO UPDATE SET
        actual_value = EXCLUDED.actual_value,
        observation_count = EXCLUDED.observation_count,
        calculated_at = CURRENT_TIMESTAMP;
END;
$$;

-- ------------------------------------------------------------
-- 21. BUSINESS DRIVER SAMPLE RULES
-- ------------------------------------------------------------

CREATE TABLE driver_thresholds (
    threshold_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    driver_id BIGINT NOT NULL
        REFERENCES business_drivers(driver_id),

    threshold_value NUMERIC(18, 4) NOT NULL,

    direction metric_direction NOT NULL,

    period_id BIGINT NOT NULL
        REFERENCES reporting_periods(period_id),

    active BOOLEAN NOT NULL DEFAULT TRUE,

    CONSTRAINT valid_driver_threshold
        CHECK (threshold_value >= 0),

    CONSTRAINT unique_driver_threshold
        UNIQUE (driver_id, period_id)
);

-- ------------------------------------------------------------
-- 22. DRIVER EXCEPTION REPORT
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW v_driver_exceptions AS
SELECT
    d.driver_code,
    d.driver_name,
    d.driver_category,

    p.period_code,

    o.observed_value,
    t.threshold_value,
    t.direction,

    CASE
        WHEN t.direction = 'higher'
            AND o.observed_value > t.threshold_value
            THEN TRUE

        WHEN t.direction = 'lower'
            AND o.observed_value < t.threshold_value
            THEN TRUE

        ELSE FALSE
    END AS threshold_breached,

    o.evidence_description

FROM driver_observations o

JOIN business_drivers d
    ON d.driver_id = o.driver_id

JOIN driver_thresholds t
    ON t.driver_id = o.driver_id
    AND t.period_id = o.period_id

JOIN reporting_periods p
    ON p.period_id = o.period_id

WHERE d.active = TRUE
  AND t.active = TRUE;

-- ------------------------------------------------------------
-- 23. SAMPLE BUSINESS PROBLEMS
-- ------------------------------------------------------------

INSERT INTO business_problems (
    problem_code,
    problem_name,
    description,
    business_owner,
    priority
)
VALUES
(
    'BP_REVENUE',
    'Revenue Growth',
    'Improve revenue performance across business regions.',
    'Sales Director',
    1
),
(
    'BP_PROFIT',
    'Profitability',
    'Improve gross profit and operating efficiency.',
    'Finance Director',
    1
),
(
    'BP_CUSTOMER',
    'Customer Retention',
    'Improve returning customer participation.',
    'Customer Director',
    2
),
(
    'BP_CONVERSION',
    'Digital Conversion',
    'Improve visitor-to-order conversion.',
    'Marketing Director',
    2
),
(
    'BP_RETURNS',
    'Product Returns',
    'Reduce avoidable product returns.',
    'Operations Director',
    3
);

-- ------------------------------------------------------------
-- 24. DIMENSION SAMPLE DATA
-- ------------------------------------------------------------

INSERT INTO regions (
    region_code,
    region_name
)
VALUES
('NORTH', 'North'),
('SOUTH', 'South'),
('EAST', 'East'),
('WEST', 'West');

INSERT INTO products (
    product_code,
    product_name,
    product_category
)
VALUES
('LAPTOP', 'Laptop', 'Computing'),
('MOBILE', 'Mobile', 'Electronics'),
('TABLET', 'Tablet', 'Computing');

INSERT INTO sales_channels (
    channel_code,
    channel_name
)
VALUES
('ONLINE', 'Online'),
('RETAIL', 'Retail');

INSERT INTO reporting_periods (
    period_code,
    start_date,
    end_date
)
VALUES
(
    '2026-Q1',
    '2026-01-01',
    '2026-03-31'
),
(
    '2026-Q2',
    '2026-04-01',
    '2026-06-30'
);

-- ------------------------------------------------------------
-- 25. KPI DEFINITIONS
-- ------------------------------------------------------------

INSERT INTO kpi_definitions (
    problem_id,
    kpi_code,
    kpi_name,
    category,
    unit,
    direction,
    formula_description
)
VALUES
(
    (SELECT problem_id FROM business_problems
     WHERE problem_code = 'BP_REVENUE'),
    'REVENUE',
    'Total Revenue',
    'financial',
    'INR',
    'higher',
    'Sum of recognized sales revenue.'
),
(
    (SELECT problem_id FROM business_problems
     WHERE problem_code = 'BP_PROFIT'),
    'GROSS_PROFIT',
    'Gross Profit',
    'financial',
    'INR',
    'higher',
    'Revenue minus direct costs.'
),
(
    (SELECT problem_id FROM business_problems
     WHERE problem_code = 'BP_PROFIT'),
    'PROFIT_MARGIN',
    'Gross Profit Margin',
    'financial',
    'percentage',
    'higher',
    'Gross profit divided by revenue multiplied by 100.'
),
(
    (SELECT problem_id FROM business_problems
     WHERE problem_code = 'BP_CONVERSION'),
    'CONVERSION_RATE',
    'Conversion Rate',
    'marketing',
    'percentage',
    'higher',
    'Orders divided by visitors multiplied by 100.'
),
(
    (SELECT problem_id FROM business_problems
     WHERE problem_code = 'BP_CUSTOMER'),
    'AVERAGE_ORDER_VALUE',
    'Average Order Value',
    'customer',
    'INR',
    'higher',
    'Revenue divided by order count.'
),
(
    (SELECT problem_id FROM business_problems
     WHERE problem_code = 'BP_CUSTOMER'),
    'CUSTOMER_RETENTION',
    'Returning Customer Rate',
    'customer',
    'percentage',
    'higher',
    'Returning customers divided by customers multiplied by 100.'
),
(
    (SELECT problem_id FROM business_problems
     WHERE problem_code = 'BP_RETURNS'),
    'RETURN_RATE',
    'Product Return Rate',
    'operational',
    'percentage',
    'lower',
    'Returned units divided by units sold multiplied by 100.'
),
(
    (SELECT problem_id FROM business_problems
     WHERE problem_code = 'BP_PROFIT'),
    'MARKETING_ROI',
    'Marketing Return on Investment',
    'marketing',
    'percentage',
    'higher',
    'Gross profit less marketing spend divided by marketing spend multiplied by 100.'
);

-- ------------------------------------------------------------
-- 26. SAMPLE BUSINESS FACTS
-- ------------------------------------------------------------

INSERT INTO business_facts (
    external_reference,
    region_id,
    product_id,
    channel_id,
    period_id,
    revenue,
    cost,
    orders,
    visitors,
    customers,
    returning_customers,
    marketing_spend,
    units_sold,
    units_returned
)
VALUES
(
    'SALE-001',
    (SELECT region_id FROM regions WHERE region_code = 'NORTH'),
    (SELECT product_id FROM products WHERE product_code = 'LAPTOP'),
    (SELECT channel_id FROM sales_channels WHERE channel_code = 'ONLINE'),
    (SELECT period_id FROM reporting_periods WHERE period_code = '2026-Q1'),
    250000, 175000, 50, 1000, 45, 20, 25000, 50, 2
),
(
    'SALE-002',
    (SELECT region_id FROM regions WHERE region_code = 'SOUTH'),
    (SELECT product_id FROM products WHERE product_code = 'LAPTOP'),
    (SELECT channel_id FROM sales_channels WHERE channel_code = 'RETAIL'),
    (SELECT period_id FROM reporting_periods WHERE period_code = '2026-Q1'),
    180000, 135000, 36, 900, 32, 15, 18000, 36, 3
),
(
    'SALE-003',
    (SELECT region_id FROM regions WHERE region_code = 'EAST'),
    (SELECT product_id FROM products WHERE product_code = 'MOBILE'),
    (SELECT channel_id FROM sales_channels WHERE channel_code = 'ONLINE'),
    (SELECT period_id FROM reporting_periods WHERE period_code = '2026-Q1'),
    300000, 210000, 100, 2000, 90, 40, 30000, 100, 5
),
(
    'SALE-004',
    (SELECT region_id FROM regions WHERE region_code = 'WEST'),
    (SELECT product_id FROM products WHERE product_code = 'MOBILE'),
    (SELECT channel_id FROM sales_channels WHERE channel_code = 'RETAIL'),
    (SELECT period_id FROM reporting_periods WHERE period_code = '2026-Q1'),
    160000, 128000, 80, 1000, 70, 30, 20000, 80, 4
),
(
    'SALE-005',
    (SELECT region_id FROM regions WHERE region_code = 'NORTH'),
    (SELECT product_id FROM products WHERE product_code = 'TABLET'),
    (SELECT channel_id FROM sales_channels WHERE channel_code = 'ONLINE'),
    (SELECT period_id FROM reporting_periods WHERE period_code = '2026-Q2'),
    220000, 154000, 55, 1100, 50, 25, 22000, 55, 2
),
(
    'SALE-006',
    (SELECT region_id FROM regions WHERE region_code = 'SOUTH'),
    (SELECT product_id FROM products WHERE product_code = 'TABLET'),
    (SELECT channel_id FROM sales_channels WHERE channel_code = 'RETAIL'),
    (SELECT period_id FROM reporting_periods WHERE period_code = '2026-Q2'),
    140000, 112000, 35, 700, 33, 12, 16000, 35, 3
);

-- ------------------------------------------------------------
-- 27. TARGETS FOR THE SECOND QUARTER
-- ------------------------------------------------------------

INSERT INTO kpi_targets (
    kpi_id,
    period_id,
    region_id,
    target_value,
    tolerance,
    effective_from,
    effective_to
)
SELECT
    k.kpi_id,
    p.period_id,
    NULL::BIGINT,

    CASE k.kpi_code
        WHEN 'REVENUE' THEN 1000000
        WHEN 'GROSS_PROFIT' THEN 300000
        WHEN 'PROFIT_MARGIN' THEN 25
        WHEN 'CONVERSION_RATE' THEN 5
        WHEN 'AVERAGE_ORDER_VALUE' THEN 3000
        WHEN 'CUSTOMER_RETENTION' THEN 40
        WHEN 'RETURN_RATE' THEN 5
        WHEN 'MARKETING_ROI' THEN 100
    END,

    CASE k.kpi_code
        WHEN 'PROFIT_MARGIN' THEN 2
        WHEN 'CONVERSION_RATE' THEN 0.5
        WHEN 'AVERAGE_ORDER_VALUE' THEN 100
        WHEN 'CUSTOMER_RETENTION' THEN 2
        WHEN 'RETURN_RATE' THEN 0.5
        ELSE 0
    END,

    p.start_date,
    p.end_date

FROM kpi_definitions k

CROSS JOIN reporting_periods p

WHERE p.period_code = '2026-Q2';

-- ------------------------------------------------------------
-- 28. SAMPLE BENCHMARKS
-- ------------------------------------------------------------

INSERT INTO benchmarks (
    kpi_id,
    benchmark_category,
    benchmark_name,
    benchmark_value,
    source_description,
    valid_from
)
SELECT
    kpi_id,
    'internal',
    'Internal Strategic Benchmark',
    CASE kpi_code
        WHEN 'PROFIT_MARGIN' THEN 28
        WHEN 'CONVERSION_RATE' THEN 6
        WHEN 'CUSTOMER_RETENTION' THEN 45
        WHEN 'RETURN_RATE' THEN 4
        ELSE 0
    END,
    'Illustrative internal planning benchmark.',
    '2026-01-01'
FROM kpi_definitions
WHERE kpi_code IN (
    'PROFIT_MARGIN',
    'CONVERSION_RATE',
    'CUSTOMER_RETENTION',
    'RETURN_RATE'
);

-- ------------------------------------------------------------
-- 29. SAMPLE BUSINESS DRIVERS
-- ------------------------------------------------------------

INSERT INTO business_drivers (
    problem_id,
    driver_code,
    driver_name,
    driver_category,
    description
)
VALUES
(
    (SELECT problem_id FROM business_problems
     WHERE problem_code = 'BP_PROFIT'),
    'COST_STRUCTURE',
    'Cost Structure',
    'financial',
    'Purchasing and operating expenses influencing profit.'
),
(
    (SELECT problem_id FROM business_problems
     WHERE problem_code = 'BP_CONVERSION'),
    'CUSTOMER_CONVERSION',
    'Customer Conversion',
    'marketing',
    'Visitor-to-order conversion behavior.'
),
(
    (SELECT problem_id FROM business_problems
     WHERE problem_code = 'BP_RETURNS'),
    'PRODUCT_QUALITY',
    'Product Quality',
    'operational',
    'Product quality and return-related factors.'
),
(
    (SELECT problem_id FROM business_problems
     WHERE problem_code = 'BP_CUSTOMER'),
    'CUSTOMER_RETENTION',
    'Customer Retention',
    'customer',
    'Repeat purchase behavior and customer loyalty.'
);

-- ------------------------------------------------------------
-- 30. DRIVER THRESHOLDS
-- ------------------------------------------------------------

INSERT INTO driver_thresholds (
    driver_id,
    threshold_value,
    direction,
    period_id
)
SELECT
    d.driver_id,

    CASE d.driver_code
        WHEN 'COST_STRUCTURE' THEN 25
        WHEN 'CUSTOMER_CONVERSION' THEN 5
        WHEN 'PRODUCT_QUALITY' THEN 5
        WHEN 'CUSTOMER_RETENTION' THEN 40
    END,

    CASE d.driver_code
        WHEN 'PRODUCT_QUALITY' THEN 'higher'::metric_direction
        ELSE 'lower'::metric_direction
    END,

    p.period_id

FROM business_drivers d

CROSS JOIN reporting_periods p

WHERE p.period_code = '2026-Q2';

-- ------------------------------------------------------------
-- 31. DATA QUALITY EXAMPLES
-- ------------------------------------------------------------

-- The following invalid inserts are deliberately not executed:
--
-- Negative revenue:
-- INSERT INTO business_facts (...) VALUES (..., -100, ...);
--
-- Orders exceeding visitors:
-- INSERT INTO business_facts (...) VALUES (..., 100, 50, ...);
--
-- Returned units exceeding units sold:
-- INSERT INTO business_facts (...) VALUES (..., ..., 10, 20);
--
-- The table constraints reject these records.

-- ------------------------------------------------------------
-- 32. KPI OBSERVATION REFRESH
-- ------------------------------------------------------------

CALL refresh_kpi_observations(
    (
        SELECT period_id
        FROM reporting_periods
        WHERE period_code = '2026-Q2'
    )
);

-- ------------------------------------------------------------
-- 33. KPI PERFORMANCE RETRIEVAL
-- ------------------------------------------------------------

SELECT
    kpi_code,
    kpi_name,
    category,
    period_code,
    actual_value,
    target_value,
    favorable_variance,
    performance_status
FROM v_kpi_performance
ORDER BY category, kpi_code;

-- ------------------------------------------------------------
-- 34. REGIONAL ANALYSIS
-- ------------------------------------------------------------

SELECT *
FROM v_regional_performance
ORDER BY revenue DESC;

-- ------------------------------------------------------------
-- 35. PRODUCT ANALYSIS
-- ------------------------------------------------------------

SELECT *
FROM v_product_performance
ORDER BY revenue DESC;

-- ------------------------------------------------------------
-- 36. CHANNEL ANALYSIS
-- ------------------------------------------------------------

SELECT *
FROM v_channel_performance
ORDER BY revenue DESC;

-- ------------------------------------------------------------
-- 37. FINANCIAL KPI AGGREGATION
-- ------------------------------------------------------------

SELECT *
FROM calculate_business_metrics(
    (
        SELECT period_id
        FROM reporting_periods
        WHERE period_code = '2026-Q1'
    ),
    NULL
);

-- ------------------------------------------------------------
-- 38. PERIOD COMPARISON
-- ------------------------------------------------------------

SELECT *
FROM compare_business_periods(
    (
        SELECT period_id
        FROM reporting_periods
        WHERE period_code = '2026-Q1'
    ),
    (
        SELECT period_id
        FROM reporting_periods
        WHERE period_code = '2026-Q2'
    )
);

-- ------------------------------------------------------------
-- 39. REVENUE SHARE BY REGION
-- ------------------------------------------------------------

WITH regional_revenue AS (
    SELECT
        r.region_name,
        SUM(f.revenue) AS revenue
    FROM business_facts f
    JOIN regions r
        ON r.region_id = f.region_id
    GROUP BY r.region_name
),
total_revenue AS (
    SELECT SUM(revenue) AS total
    FROM regional_revenue
)
SELECT
    rr.region_name,
    rr.revenue,
    ROUND(
        100.0 * rr.revenue
        / NULLIF(tr.total, 0),
        2
    ) AS revenue_share_percentage
FROM regional_revenue rr
CROSS JOIN total_revenue tr
ORDER BY rr.revenue DESC;

-- ------------------------------------------------------------
-- 40. BUSINESS DRIVER REPORTING
-- ------------------------------------------------------------

SELECT *
FROM v_driver_exceptions
ORDER BY period_code, driver_name;

-- ------------------------------------------------------------
-- 41. KPI CATEGORY AGGREGATION
-- ------------------------------------------------------------

SELECT
    category,
    COUNT(*) AS total_kpis,
    COUNT(*) FILTER (
        WHERE active = TRUE
    ) AS active_kpis
FROM kpi_definitions
GROUP BY category
ORDER BY category;

-- ------------------------------------------------------------
-- 42. LOW-PERFORMING KPI IDENTIFICATION
-- ------------------------------------------------------------

SELECT
    kpi_name,
    category,
    actual_value,
    target_value,
    performance_status
FROM v_kpi_performance
WHERE performance_status = 'below_target'
ORDER BY category, kpi_name;

-- ------------------------------------------------------------
-- 43. TRANSACTION-CONTROLLED VALIDATION
-- ------------------------------------------------------------

SAVEPOINT analytics_validation;

DO $$
DECLARE
    v_total NUMERIC;
BEGIN
    SELECT SUM(revenue)
    INTO v_total
    FROM business_facts;

    IF v_total IS DISTINCT FROM 1250000::NUMERIC THEN
        RAISE EXCEPTION
            'Revenue validation failed: %',
            v_total;
    END IF;

    IF EXISTS (
        SELECT 1
        FROM business_facts
        WHERE revenue < 0
           OR cost < 0
           OR orders > visitors
           OR units_returned > units_sold
    ) THEN
        RAISE EXCEPTION
            'Business data quality validation failed.';
    END IF;

    RAISE NOTICE
        'Business analytics data validation passed.';
END;
$$;

RELEASE SAVEPOINT analytics_validation;

-- All schema, data and analytical objects are committed together.
COMMIT;

-- ============================================================
-- END OF BUSINESS ANALYTICS DATABASE
-- ============================================================
