/*
===============================================================================
COHORT ANALYSIS DATABASE
PostgreSQL 14+

Domain:
- Customer acquisition cohorts
- Customer activity
- Retention matrices
- Revenue cohorts
- Acquisition channel performance
- Data quality validation
- Analytical reporting

Calendar convention:
A cohort is assigned to the UTC calendar month of customer acquisition.
Period 0 represents the acquisition month.
Period 1 represents the following calendar month.

Revenue is recognized from purchase and refund events.
Refunds reduce revenue in their recorded event month.
===============================================================================
*/

BEGIN;

CREATE SCHEMA IF NOT EXISTS cohort_analytics;

SET search_path TO cohort_analytics, public;

-- ============================================================================
-- 1. DOMAIN TYPES
-- ============================================================================

CREATE TYPE event_type AS ENUM (
    'activity',
    'purchase',
    'refund'
);

-- ============================================================================
-- 2. CUSTOMER AND ACQUISITION TABLES
-- ============================================================================

CREATE TABLE acquisition_channels (
    channel_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    channel_name VARCHAR(100) NOT NULL UNIQUE,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE customers (
    customer_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    external_customer_id VARCHAR(100) NOT NULL UNIQUE,

    acquisition_channel_id BIGINT NOT NULL
        REFERENCES acquisition_channels(channel_id),

    acquired_at TIMESTAMPTZ NOT NULL,

    acquisition_cohort DATE GENERATED ALWAYS AS (
        DATE_TRUNC('month', acquired_at AT TIME ZONE 'UTC')::DATE
    ) STORED,

    country_code CHAR(2),

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT valid_external_customer_id
        CHECK (LENGTH(TRIM(external_customer_id)) > 0),

    CONSTRAINT valid_country_code
        CHECK (
            country_code IS NULL OR
            country_code ~ '^[A-Z]{2}$'
        )
);

-- ============================================================================
-- 3. CUSTOMER EVENT LEDGER
-- ============================================================================

CREATE TABLE customer_events (
    event_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    external_event_id VARCHAR(150) NOT NULL UNIQUE,

    customer_id BIGINT NOT NULL
        REFERENCES customers(customer_id),

    event_type event_type NOT NULL,

    occurred_at TIMESTAMPTZ NOT NULL,

    event_month DATE GENERATED ALWAYS AS (
        DATE_TRUNC('month', occurred_at AT TIME ZONE 'UTC')::DATE
    ) STORED,

    amount NUMERIC(14, 2) NOT NULL DEFAULT 0,

    currency_code CHAR(3) NOT NULL DEFAULT 'INR',

    metadata JSONB NOT NULL DEFAULT '{}'::JSONB,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT valid_event_id
        CHECK (LENGTH(TRIM(external_event_id)) > 0),

    CONSTRAINT nonnegative_event_amount
        CHECK (amount >= 0),

    CONSTRAINT valid_currency_code
        CHECK (currency_code ~ '^[A-Z]{3}$'),

    CONSTRAINT valid_event_amount
        CHECK (
            (event_type = 'purchase' AND amount > 0)
            OR
            (event_type = 'refund' AND amount > 0)
            OR
            (event_type = 'activity' AND amount = 0)
        ),

    CONSTRAINT metadata_must_be_object
        CHECK (JSONB_TYPEOF(metadata) = 'object')
);

-- Prevent events from occurring before customer acquisition.
CREATE OR REPLACE FUNCTION validate_customer_event()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    acquisition_time TIMESTAMPTZ;
BEGIN
    SELECT acquired_at
    INTO acquisition_time
    FROM customers
    WHERE customer_id = NEW.customer_id
    FOR KEY SHARE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Customer % does not exist.',
            NEW.customer_id;
    END IF;

    IF NEW.occurred_at < acquisition_time THEN
        RAISE EXCEPTION
            'Event timestamp cannot predate customer acquisition.';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER customer_event_validation_trigger
BEFORE INSERT OR UPDATE OF customer_id, occurred_at
ON customer_events
FOR EACH ROW
EXECUTE FUNCTION validate_customer_event();

-- ============================================================================
-- 4. INDEXES
-- ============================================================================

CREATE INDEX idx_customers_acquisition_cohort
ON customers(acquisition_cohort, customer_id);

CREATE INDEX idx_customers_channel
ON customers(acquisition_channel_id, acquired_at);

CREATE INDEX idx_events_customer_month
ON customer_events(customer_id, event_month);

CREATE INDEX idx_events_month_type
ON customer_events(event_month, event_type);

CREATE INDEX idx_events_purchase
ON customer_events(customer_id, occurred_at)
WHERE event_type = 'purchase';

CREATE INDEX idx_events_metadata
ON customer_events USING GIN(metadata);

-- ============================================================================
-- 5. COHORT MEMBERSHIP VIEW
-- ============================================================================

CREATE OR REPLACE VIEW v_acquisition_cohorts AS
SELECT
    c.acquisition_cohort,
    c.acquisition_channel_id,
    ac.channel_name,
    COUNT(*) AS cohort_size,
    MIN(c.acquired_at) AS first_acquisition,
    MAX(c.acquired_at) AS last_acquisition
FROM customers c
JOIN acquisition_channels ac
    ON ac.channel_id = c.acquisition_channel_id
GROUP BY
    c.acquisition_cohort,
    c.acquisition_channel_id,
    ac.channel_name;

-- ============================================================================
-- 6. CUSTOMER MONTHLY ACTIVITY
-- ============================================================================

CREATE OR REPLACE VIEW v_customer_monthly_activity AS
SELECT
    c.customer_id,
    c.acquisition_cohort,
    e.event_month,

    (
        EXTRACT(YEAR FROM e.event_month)::INTEGER -
        EXTRACT(YEAR FROM c.acquisition_cohort)::INTEGER
    ) * 12
    +
    (
        EXTRACT(MONTH FROM e.event_month)::INTEGER -
        EXTRACT(MONTH FROM c.acquisition_cohort)::INTEGER
    ) AS cohort_period,

    BOOL_OR(
        e.event_type IN ('activity', 'purchase')
    ) AS is_active,

    SUM(
        CASE
            WHEN e.event_type = 'purchase' THEN e.amount
            WHEN e.event_type = 'refund' THEN -e.amount
            ELSE 0
        END
    ) AS net_revenue,

    COUNT(*) FILTER (
        WHERE e.event_type = 'purchase'
    ) AS purchase_count,

    COUNT(*) FILTER (
        WHERE e.event_type = 'refund'
    ) AS refund_count

FROM customers c
JOIN customer_events e
    ON e.customer_id = c.customer_id
GROUP BY
    c.customer_id,
    c.acquisition_cohort,
    e.event_month;

-- ============================================================================
-- 7. RETENTION MATRIX DATA
-- ============================================================================

CREATE OR REPLACE VIEW v_cohort_retention AS
WITH cohort_sizes AS (
    SELECT
        acquisition_cohort,
        COUNT(*) AS cohort_size
    FROM customers
    GROUP BY acquisition_cohort
),
monthly_activity AS (
    SELECT DISTINCT
        customer_id,
        acquisition_cohort,
        event_month,
        (
            EXTRACT(YEAR FROM event_month)::INTEGER -
            EXTRACT(YEAR FROM acquisition_cohort)::INTEGER
        ) * 12
        +
        (
            EXTRACT(MONTH FROM event_month)::INTEGER -
            EXTRACT(MONTH FROM acquisition_cohort)::INTEGER
        ) AS cohort_period
    FROM v_customer_monthly_activity
    WHERE is_active = TRUE
),
period_counts AS (
    SELECT
        acquisition_cohort,
        cohort_period,
        COUNT(DISTINCT customer_id) AS active_customers
    FROM monthly_activity
    GROUP BY
        acquisition_cohort,
        cohort_period
)
SELECT
    p.acquisition_cohort,
    p.cohort_period,
    s.cohort_size,
    p.active_customers,

    ROUND(
        100.0 * p.active_customers /
        NULLIF(s.cohort_size, 0),
        2
    ) AS retention_percentage

FROM period_counts p
JOIN cohort_sizes s
    ON s.acquisition_cohort = p.acquisition_cohort;

-- ============================================================================
-- 8. REVENUE COHORT ANALYSIS
-- ============================================================================

CREATE OR REPLACE VIEW v_cohort_revenue AS
WITH cohort_sizes AS (
    SELECT
        acquisition_cohort,
        COUNT(*) AS cohort_size
    FROM customers
    GROUP BY acquisition_cohort
),
revenue_periods AS (
    SELECT
        acquisition_cohort,

        (
            EXTRACT(YEAR FROM event_month)::INTEGER -
            EXTRACT(YEAR FROM acquisition_cohort)::INTEGER
        ) * 12
        +
        (
            EXTRACT(MONTH FROM event_month)::INTEGER -
            EXTRACT(MONTH FROM acquisition_cohort)::INTEGER
        ) AS cohort_period,

        SUM(net_revenue) AS net_revenue

    FROM v_customer_monthly_activity
    GROUP BY
        acquisition_cohort,
        event_month
)
SELECT
    r.acquisition_cohort,
    r.cohort_period,
    s.cohort_size,
    ROUND(r.net_revenue, 2) AS net_revenue,

    ROUND(
        r.net_revenue / NULLIF(s.cohort_size, 0),
        2
    ) AS revenue_per_acquired_customer

FROM revenue_periods r
JOIN cohort_sizes s
    ON s.acquisition_cohort = r.acquisition_cohort;

-- ============================================================================
-- 9. COMPLETE COHORT PERIOD GRID
-- ============================================================================
-- Missing activity periods are retained as zero-valued observations.
-- This prevents missing records from being mistaken for missing cohorts.

CREATE OR REPLACE VIEW v_complete_retention_matrix AS
WITH cohort_limits AS (
    SELECT
        acquisition_cohort,
        COUNT(*) AS cohort_size,
        (
            EXTRACT(YEAR FROM MAX(latest.event_month))::INTEGER -
            EXTRACT(YEAR FROM acquisition_cohort)::INTEGER
        ) * 12
        +
        (
            EXTRACT(MONTH FROM MAX(latest.event_month))::INTEGER -
            EXTRACT(MONTH FROM acquisition_cohort)::INTEGER
        ) AS maximum_period
    FROM customers c
    LEFT JOIN LATERAL (
        SELECT MAX(event_month) AS event_month
        FROM customer_events e
        WHERE e.customer_id = c.customer_id
    ) latest ON TRUE
    GROUP BY acquisition_cohort
),
period_grid AS (
    SELECT
        limits.acquisition_cohort,
        limits.cohort_size,
        generated.period AS cohort_period
    FROM cohort_limits limits
    CROSS JOIN LATERAL
        GENERATE_SERIES(
            0,
            GREATEST(limits.maximum_period, 0)
        ) AS generated(period)
),
activity_counts AS (
    SELECT
        acquisition_cohort,
        cohort_period,
        active_customers
    FROM v_cohort_retention
)
SELECT
    grid.acquisition_cohort,
    grid.cohort_period,
    grid.cohort_size,
    COALESCE(activity.active_customers, 0) AS active_customers,

    ROUND(
        100.0 * COALESCE(activity.active_customers, 0) /
        NULLIF(grid.cohort_size, 0),
        2
    ) AS retention_percentage

FROM period_grid grid
LEFT JOIN activity_counts activity
    ON activity.acquisition_cohort = grid.acquisition_cohort
    AND activity.cohort_period = grid.cohort_period;

-- ============================================================================
-- 10. ACQUISITION CHANNEL PERFORMANCE
-- ============================================================================

CREATE OR REPLACE VIEW v_channel_performance AS
WITH customer_revenue AS (
    SELECT
        c.customer_id,
        c.acquisition_channel_id,

        COALESCE(
            SUM(
                CASE
                    WHEN e.event_type = 'purchase' THEN e.amount
                    WHEN e.event_type = 'refund' THEN -e.amount
                    ELSE 0
                END
            ),
            0
        ) AS net_revenue,

        BOOL_OR(
            e.event_type IN ('activity', 'purchase')
        ) AS ever_active

    FROM customers c
    LEFT JOIN customer_events e
        ON e.customer_id = c.customer_id
    GROUP BY
        c.customer_id,
        c.acquisition_channel_id
)
SELECT
    ac.channel_name,
    COUNT(*) AS acquired_customers,

    COUNT(*) FILTER (
        WHERE COALESCE(cr.ever_active, FALSE)
    ) AS active_customers,

    ROUND(
        100.0 * COUNT(*) FILTER (
            WHERE COALESCE(cr.ever_active, FALSE)
        ) / NULLIF(COUNT(*), 0),
        2
    ) AS activity_rate,

    ROUND(SUM(cr.net_revenue), 2) AS net_revenue,

    ROUND(
        SUM(cr.net_revenue) / NULLIF(COUNT(*), 0),
        2
    ) AS revenue_per_customer

FROM customer_revenue cr
JOIN acquisition_channels ac
    ON ac.channel_id = cr.acquisition_channel_id
GROUP BY ac.channel_name;

-- ============================================================================
-- 11. ANALYTICAL FUNCTION
-- ============================================================================

CREATE OR REPLACE FUNCTION get_cohort_metrics(
    requested_cohort DATE
)
RETURNS TABLE (
    cohort_month DATE,
    period_number INTEGER,
    cohort_size BIGINT,
    active_customers BIGINT,
    retention_rate NUMERIC,
    revenue NUMERIC,
    revenue_per_customer NUMERIC
)
LANGUAGE sql
STABLE
AS $$
    SELECT
        r.acquisition_cohort,
        r.cohort_period,
        r.cohort_size::BIGINT,
        r.active_customers::BIGINT,
        r.retention_percentage,

        COALESCE(revenue.net_revenue, 0)::NUMERIC,

        ROUND(
            COALESCE(revenue.net_revenue, 0) /
            NULLIF(r.cohort_size, 0),
            2
        )

    FROM v_complete_retention_matrix r

    LEFT JOIN v_cohort_revenue revenue
        ON revenue.acquisition_cohort = r.acquisition_cohort
        AND revenue.cohort_period = r.cohort_period

    WHERE r.acquisition_cohort = DATE_TRUNC(
        'month',
        requested_cohort
    )::DATE

    ORDER BY r.cohort_period;
$$;

-- ============================================================================
-- 12. COHORT DATA QUALITY VALIDATION
-- ============================================================================

CREATE OR REPLACE FUNCTION validate_cohort_data()
RETURNS TABLE (
    validation_name TEXT,
    invalid_records BIGINT,
    validation_status TEXT
)
LANGUAGE sql
STABLE
AS $$
    SELECT
        'Customers without acquisition channel'::TEXT,
        COUNT(*)::BIGINT,
        CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END
    FROM customers
    WHERE acquisition_channel_id IS NULL

    UNION ALL

    SELECT
        'Events before customer acquisition',
        COUNT(*)::BIGINT,
        CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END
    FROM customer_events e
    JOIN customers c USING (customer_id)
    WHERE e.occurred_at < c.acquired_at

    UNION ALL

    SELECT
        'Negative net revenue event records',
        COUNT(*)::BIGINT,
        CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END
    FROM customer_events
    WHERE amount < 0

    UNION ALL

    SELECT
        'Cohorts without period-zero acquisition',
        COUNT(*)::BIGINT,
        CASE WHEN COUNT(*) = 0 THEN 'PASS' ELSE 'FAIL' END
    FROM (
        SELECT acquisition_cohort
        FROM customers
        GROUP BY acquisition_cohort
        HAVING acquisition_cohort IS NULL
    ) invalid_cohorts;
$$;

-- ============================================================================
-- 13. SAMPLE ACQUISITION CHANNELS
-- ============================================================================

INSERT INTO acquisition_channels(channel_name)
VALUES
    ('Organic'),
    ('Paid Search'),
    ('Referral')
ON CONFLICT (channel_name) DO NOTHING;

-- ============================================================================
-- 14. SAMPLE CUSTOMERS
-- ============================================================================
-- Months use real timestamps in UTC.
-- January 2026 = cohort month 0 for this dataset.

INSERT INTO customers (
    external_customer_id,
    acquisition_channel_id,
    acquired_at,
    country_code
)
SELECT
    data.external_id,
    channels.channel_id,
    data.acquired_at::TIMESTAMPTZ,
    'IN'
FROM (
    VALUES
        ('C001', 'Organic', '2026-01-05 10:00:00+00'),
        ('C002', 'Paid Search', '2026-01-12 10:00:00+00'),
        ('C003', 'Referral', '2026-01-20 10:00:00+00'),
        ('C004', 'Organic', '2026-02-04 10:00:00+00'),
        ('C005', 'Paid Search', '2026-02-14 10:00:00+00'),
        ('C006', 'Referral', '2026-02-22 10:00:00+00'),
        ('C007', 'Organic', '2026-03-03 10:00:00+00'),
        ('C008', 'Paid Search', '2026-03-11 10:00:00+00'),
        ('C009', 'Referral', '2026-03-19 10:00:00+00'),
        ('C010', 'Organic', '2026-03-25 10:00:00+00'),
        ('C011', 'Paid Search', '2026-04-02 10:00:00+00'),
        ('C012', 'Referral', '2026-04-13 10:00:00+00')
) AS data(external_id, channel_name, acquired_at)
JOIN acquisition_channels channels
    ON channels.channel_name = data.channel_name
ON CONFLICT (external_customer_id) DO NOTHING;

-- ============================================================================
-- 15. SAMPLE EVENT RECORDS
-- ============================================================================

INSERT INTO customer_events (
    external_event_id,
    customer_id,
    event_type,
    occurred_at,
    amount,
    currency_code,
    metadata
)
SELECT
    data.event_id,
    customers.customer_id,
    data.event_type::event_type,
    data.occurred_at::TIMESTAMPTZ,
    data.amount,
    'INR',
    data.metadata::JSONB
FROM (
    VALUES
        ('E001','C001','purchase','2026-01-05 11:00:00+00',300.00,'{}'),
        ('E002','C001','activity','2026-02-10 11:00:00+00',0.00,'{}'),
        ('E003','C001','purchase','2026-02-10 12:00:00+00',150.00,'{}'),
        ('E004','C001','activity','2026-03-10 11:00:00+00',0.00,'{}'),
        ('E005','C002','purchase','2026-01-12 11:00:00+00',200.00,'{}'),
        ('E006','C002','activity','2026-02-10 11:00:00+00',0.00,'{}'),
        ('E007','C003','purchase','2026-01-20 11:00:00+00',450.00,'{}'),
        ('E008','C003','refund','2026-02-10 11:00:00+00',50.00,'{}'),
        ('E009','C004','purchase','2026-02-04 11:00:00+00',250.00,'{}'),
        ('E010','C004','activity','2026-03-10 11:00:00+00',0.00,'{}'),
        ('E011','C004','purchase','2026-03-10 12:00:00+00',125.00,'{}'),
        ('E012','C005','purchase','2026-02-14 11:00:00+00',180.00,'{}'),
        ('E013','C005','activity','2026-03-10 11:00:00+00',0.00,'{}'),
        ('E014','C006','purchase','2026-02-22 11:00:00+00',350.00,'{}'),
        ('E015','C007','purchase','2026-03-03 11:00:00+00',275.00,'{}'),
        ('E016','C007','activity','2026-04-10 11:00:00+00',0.00,'{}'),
        ('E017','C008','purchase','2026-03-11 11:00:00+00',220.00,'{}'),
        ('E018','C009','purchase','2026-03-19 11:00:00+00',400.00,'{}'),
        ('E019','C010','purchase','2026-03-25 11:00:00+00',175.00,'{}'),
        ('E020','C011','purchase','2026-04-02 11:00:00+00',325.00,'{}'),
        ('E021','C012','purchase','2026-04-13 11:00:00+00',240.00,'{}')
) AS data(
    event_id,
    external_id,
    event_type,
    occurred_at,
    amount,
    metadata
)
JOIN customers
    ON customers.external_customer_id = data.external_id
ON CONFLICT (external_event_id) DO NOTHING;

-- ============================================================================
-- 16. TRANSACTIONAL WORKFLOW EXAMPLE
-- ============================================================================
-- The transaction guarantees that a customer and its initial purchase
-- are committed together or neither is committed.

DO $$
DECLARE
    new_customer_id BIGINT;
    new_channel_id BIGINT;
BEGIN
    SELECT channel_id
    INTO new_channel_id
    FROM acquisition_channels
    WHERE channel_name = 'Organic';

    INSERT INTO customers (
        external_customer_id,
        acquisition_channel_id,
        acquired_at,
        country_code
    )
    VALUES (
        'C_TRANSACTION_TEST',
        new_channel_id,
        '2026-04-20 09:00:00+00',
        'IN'
    )
    ON CONFLICT (external_customer_id)
    DO UPDATE SET
        external_customer_id = EXCLUDED.external_customer_id
    RETURNING customer_id INTO new_customer_id;

    INSERT INTO customer_events (
        external_event_id,
        customer_id,
        event_type,
        occurred_at,
        amount
    )
    VALUES (
        'E_TRANSACTION_TEST',
        new_customer_id,
        'purchase',
        '2026-04-20 10:00:00+00',
        500.00
    )
    ON CONFLICT (external_event_id) DO NOTHING;
END;
$$;

-- ============================================================================
-- 17. RETRIEVAL QUERIES
-- ============================================================================

-- Acquisition cohort sizes.
SELECT *
FROM v_acquisition_cohorts
ORDER BY acquisition_cohort, channel_name;

-- Customer-level activity history.
SELECT
    customer_id,
    acquisition_cohort,
    event_month,
    cohort_period,
    is_active,
    net_revenue
FROM v_customer_monthly_activity
ORDER BY customer_id, event_month;

-- ============================================================================
-- 18. RETENTION MATRIX QUERY
-- ============================================================================

SELECT
    acquisition_cohort,
    cohort_period,
    cohort_size,
    active_customers,
    retention_percentage
FROM v_complete_retention_matrix
ORDER BY acquisition_cohort, cohort_period;

-- ============================================================================
-- 19. PIVOTED RETENTION REPORT
-- ============================================================================
-- FILTER values can be changed to the desired cohort dates.

SELECT
    acquisition_cohort,

    MAX(retention_percentage) FILTER (
        WHERE cohort_period = 0
    ) AS month_0,

    MAX(retention_percentage) FILTER (
        WHERE cohort_period = 1
    ) AS month_1,

    MAX(retention_percentage) FILTER (
        WHERE cohort_period = 2
    ) AS month_2,

    MAX(retention_percentage) FILTER (
        WHERE cohort_period = 3
    ) AS month_3

FROM v_complete_retention_matrix
GROUP BY acquisition_cohort
ORDER BY acquisition_cohort;

-- ============================================================================
-- 20. REVENUE COHORT REPORT
-- ============================================================================

SELECT
    acquisition_cohort,
    cohort_period,
    cohort_size,
    net_revenue,
    revenue_per_acquired_customer
FROM v_cohort_revenue
ORDER BY acquisition_cohort, cohort_period;

-- ============================================================================
-- 21. CHANNEL AGGREGATION
-- ============================================================================

SELECT
    channel_name,
    acquired_customers,
    active_customers,
    activity_rate,
    net_revenue,
    revenue_per_customer
FROM v_channel_performance
ORDER BY net_revenue DESC;

-- ============================================================================
-- 22. PERIOD-LEVEL COHORT EVALUATION
-- ============================================================================

SELECT
    r.acquisition_cohort,
    r.cohort_period,
    r.retention_percentage,
    COALESCE(v.net_revenue, 0) AS net_revenue,
    COALESCE(v.revenue_per_acquired_customer, 0)
        AS revenue_per_customer,

    CASE
        WHEN r.retention_percentage >= 75 THEN 'HIGH RETENTION'
        WHEN r.retention_percentage >= 40 THEN 'MODERATE RETENTION'
        ELSE 'LOW RETENTION'
    END AS retention_classification

FROM v_complete_retention_matrix r

LEFT JOIN v_cohort_revenue v
    ON v.acquisition_cohort = r.acquisition_cohort
    AND v.cohort_period = r.cohort_period

ORDER BY
    r.acquisition_cohort,
    r.cohort_period;

-- ============================================================================
-- 23. FUNCTION-BASED COHORT RETRIEVAL
-- ============================================================================

SELECT *
FROM get_cohort_metrics('2026-01-01');

-- ============================================================================
-- 24. DATA QUALITY REPORT
-- ============================================================================

SELECT *
FROM validate_cohort_data();

-- ============================================================================
-- 25. CUSTOMER LIFETIME REVENUE
-- ============================================================================

SELECT
    c.external_customer_id,
    c.acquisition_cohort,
    ac.channel_name,

    COALESCE(
        SUM(
            CASE
                WHEN e.event_type = 'purchase' THEN e.amount
                WHEN e.event_type = 'refund' THEN -e.amount
                ELSE 0
            END
        ),
        0
    ) AS lifetime_net_revenue,

    COUNT(DISTINCT e.event_month) FILTER (
        WHERE e.event_type IN ('activity', 'purchase')
    ) AS active_months

FROM customers c

JOIN acquisition_channels ac
    ON ac.channel_id = c.acquisition_channel_id

LEFT JOIN customer_events e
    ON e.customer_id = c.customer_id

GROUP BY
    c.customer_id,
    c.external_customer_id,
    c.acquisition_cohort,
    ac.channel_name

ORDER BY lifetime_net_revenue DESC;

-- ============================================================================
-- 26. REVENUE CONTRIBUTION BY ACQUISITION COHORT
-- ============================================================================

SELECT
    acquisition_cohort,
    SUM(net_revenue) AS total_net_revenue,

    ROUND(
        100.0 * SUM(net_revenue) /
        NULLIF(SUM(SUM(net_revenue)) OVER (), 0),
        2
    ) AS revenue_contribution_percentage

FROM v_cohort_revenue
GROUP BY acquisition_cohort
ORDER BY acquisition_cohort;

-- ============================================================================
-- 27. REFUND MONITORING
-- ============================================================================

SELECT
    acquisition_cohort,
    event_month,
    COUNT(*) AS refund_transactions,
    SUM(amount) AS total_refunds
FROM customers c
JOIN customer_events e USING (customer_id)
WHERE e.event_type = 'refund'
GROUP BY acquisition_cohort, event_month
ORDER BY acquisition_cohort, event_month;

-- ============================================================================
-- 28. TRANSACTION COMPLETION
-- ============================================================================

COMMIT;
