-- Product Analytics Database
-- PostgreSQL 15+
-- Models event collection, funnels, activation, engagement,
-- retention, churn, feature adoption and cohort reporting.

BEGIN;

CREATE SCHEMA IF NOT EXISTS product_analytics;

SET search_path TO product_analytics, public;

-- ============================================================
-- DOMAIN TYPES
-- ============================================================

CREATE TYPE event_category AS ENUM (
    'signup',
    'onboarding_completed',
    'activation',
    'login',
    'feature_used',
    'purchase',
    'subscription_cancelled'
);

CREATE TYPE subscription_status AS ENUM (
    'trial',
    'active',
    'cancelled',
    'expired'
);

-- ============================================================
-- CORE TABLES
-- ============================================================

CREATE TABLE users (
    user_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    external_user_id VARCHAR(100) NOT NULL UNIQUE,
    signup_at TIMESTAMPTZ NOT NULL,
    acquisition_channel VARCHAR(80) NOT NULL,
    country_code CHAR(2) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT valid_external_user
        CHECK (length(trim(external_user_id)) > 0),

    CONSTRAINT valid_channel
        CHECK (length(trim(acquisition_channel)) > 0),

    CONSTRAINT valid_country
        CHECK (country_code ~ '^[A-Z]{2}$')
);

CREATE TABLE products (
    product_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_name VARCHAR(150) NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE features (
    feature_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    feature_name VARCHAR(100) NOT NULL,
    release_date DATE NOT NULL,
    is_enabled BOOLEAN NOT NULL DEFAULT TRUE,

    UNIQUE (product_id, feature_name)
);

CREATE TABLE subscriptions (
    subscription_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id BIGINT NOT NULL REFERENCES users(user_id),
    product_id BIGINT NOT NULL REFERENCES products(product_id),
    status subscription_status NOT NULL,
    started_at TIMESTAMPTZ NOT NULL,
    cancelled_at TIMESTAMPTZ,
    monthly_revenue NUMERIC(12,2) NOT NULL DEFAULT 0,

    CONSTRAINT valid_revenue CHECK (monthly_revenue >= 0),

    CONSTRAINT valid_cancellation
        CHECK (
            cancelled_at IS NULL
            OR cancelled_at >= started_at
        )
);

CREATE TABLE analytics_events (
    event_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    external_event_id VARCHAR(150) NOT NULL UNIQUE,
    user_id BIGINT NOT NULL REFERENCES users(user_id),
    event_type event_category NOT NULL,
    event_timestamp TIMESTAMPTZ NOT NULL,
    feature_id BIGINT REFERENCES features(feature_id),
    session_id VARCHAR(150),
    properties JSONB NOT NULL DEFAULT '{}'::jsonb,
    ingested_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CONSTRAINT valid_properties
        CHECK (jsonb_typeof(properties) = 'object'),

    CONSTRAINT valid_feature_event
        CHECK (
            event_type <> 'feature_used'
            OR feature_id IS NOT NULL
        ),

    CONSTRAINT valid_session
        CHECK (
            session_id IS NULL
            OR length(trim(session_id)) > 0
        )
);

-- ============================================================
-- PERFORMANCE INDEXES
-- ============================================================

CREATE INDEX idx_events_user_time
    ON analytics_events(user_id, event_timestamp);

CREATE INDEX idx_events_type_time
    ON analytics_events(event_type, event_timestamp);

CREATE INDEX idx_events_time
    ON analytics_events(event_timestamp);

CREATE INDEX idx_events_feature
    ON analytics_events(feature_id, event_timestamp)
    WHERE feature_id IS NOT NULL;

CREATE INDEX idx_events_properties
    ON analytics_events USING GIN(properties);

CREATE INDEX idx_users_signup
    ON users(signup_at);

CREATE INDEX idx_subscriptions_status
    ON subscriptions(status, user_id);

-- ============================================================
-- DATA INTEGRITY AND INGESTION
-- ============================================================

-- Reject events that predate the user's registration.
CREATE OR REPLACE FUNCTION validate_event_timestamp()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    registration_time TIMESTAMPTZ;
BEGIN
    SELECT signup_at
    INTO registration_time
    FROM users
    WHERE user_id = NEW.user_id;

    IF registration_time IS NULL THEN
        RAISE EXCEPTION 'Unknown user ID: %', NEW.user_id;
    END IF;

    IF NEW.event_timestamp < registration_time THEN
        RAISE EXCEPTION
            'Event timestamp cannot predate registration';
    END IF;

    IF NEW.event_timestamp > NOW() + INTERVAL '5 minutes' THEN
        RAISE EXCEPTION
            'Event timestamp is too far in the future';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validate_event
BEFORE INSERT OR UPDATE ON analytics_events
FOR EACH ROW
EXECUTE FUNCTION validate_event_timestamp();

-- Idempotent event ingestion.
CREATE OR REPLACE FUNCTION ingest_event(
    p_external_event_id VARCHAR,
    p_user_id BIGINT,
    p_event_type event_category,
    p_event_timestamp TIMESTAMPTZ,
    p_feature_id BIGINT DEFAULT NULL,
    p_session_id VARCHAR DEFAULT NULL,
    p_properties JSONB DEFAULT '{}'::jsonb
)
RETURNS BOOLEAN
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO analytics_events (
        external_event_id,
        user_id,
        event_type,
        event_timestamp,
        feature_id,
        session_id,
        properties
    )
    VALUES (
        p_external_event_id,
        p_user_id,
        p_event_type,
        p_event_timestamp,
        p_feature_id,
        p_session_id,
        COALESCE(p_properties, '{}'::jsonb)
    )
    ON CONFLICT (external_event_id) DO NOTHING;

    RETURN FOUND;
END;
$$;

-- ============================================================
-- SAMPLE PRODUCT AND USERS
-- ============================================================

INSERT INTO products(product_name)
VALUES ('Product Atlas');

INSERT INTO features(product_id, feature_name, release_date)
VALUES
    (1, 'Dashboard', '2026-09-01'),
    (1, 'Reports', '2026-09-15'),
    (1, 'Data Export', '2026-10-01'),
    (1, 'Collaboration', '2026-10-15');

INSERT INTO users(
    external_user_id, signup_at, acquisition_channel, country_code
)
VALUES
    ('u001', '2026-10-05 09:00:00+00', 'organic', 'IN'),
    ('u002', '2026-10-05 10:00:00+00', 'advertising', 'IN'),
    ('u003', '2026-10-12 09:00:00+00', 'referral', 'US'),
    ('u004', '2026-10-19 09:00:00+00', 'organic', 'GB'),
    ('u005', '2026-10-26 09:00:00+00', 'advertising', 'IN'),
    ('u006', '2026-10-05 11:00:00+00', 'referral', 'US');

INSERT INTO subscriptions(
    user_id, product_id, status, started_at,
    cancelled_at, monthly_revenue
)
VALUES
    (1, 1, 'active', '2026-10-09 09:00:00+00', NULL, 49.00),
    (2, 1, 'cancelled', '2026-10-12 09:00:00+00',
        '2026-10-20 09:00:00+00', 49.00),
    (3, 1, 'trial', '2026-10-12 09:00:00+00', NULL, 0.00),
    (4, 1, 'active', '2026-11-04 09:00:00+00', NULL, 49.00),
    (6, 1, 'active', '2026-10-09 09:00:00+00', NULL, 99.00);

-- ============================================================
-- SAMPLE EVENT DATA
-- ============================================================

-- Dates are fixed for reproducible cohort analysis.
INSERT INTO analytics_events(
    external_event_id,
    user_id,
    event_type,
    event_timestamp,
    feature_id,
    session_id,
    properties
)
VALUES
    ('e001', 1, 'signup', '2026-10-05 09:00:00+00', NULL, NULL, '{}'),
    ('e002', 1, 'onboarding_completed', '2026-10-05 10:00:00+00', NULL, NULL, '{}'),
    ('e003', 1, 'activation', '2026-10-06 09:00:00+00', NULL, NULL, '{}'),
    ('e004', 1, 'login', '2026-10-07 09:00:00+00', NULL, 's001', '{}'),
    ('e005', 1, 'feature_used', '2026-10-08 09:00:00+00', 1, 's001', '{}'),
    ('e006', 1, 'purchase', '2026-10-09 09:00:00+00', NULL, 's001', '{}'),
    ('e007', 1, 'login', '2026-10-15 09:00:00+00', NULL, 's002', '{}'),
    ('e008', 1, 'feature_used', '2026-10-16 09:00:00+00', 2, 's002', '{}'),

    ('e009', 2, 'signup', '2026-10-05 10:00:00+00', NULL, NULL, '{}'),
    ('e010', 2, 'onboarding_completed', '2026-10-07 10:00:00+00', NULL, NULL, '{}'),
    ('e011', 2, 'activation', '2026-10-08 10:00:00+00', NULL, NULL, '{}'),
    ('e012', 2, 'login', '2026-10-10 10:00:00+00', NULL, 's003', '{}'),
    ('e013', 2, 'feature_used', '2026-10-11 10:00:00+00', 1, 's003', '{}'),
    ('e014', 2, 'purchase', '2026-10-12 10:00:00+00', NULL, 's003', '{}'),
    ('e015', 2, 'subscription_cancelled', '2026-10-20 10:00:00+00', NULL, NULL, '{}'),

    ('e016', 3, 'signup', '2026-10-12 09:00:00+00', NULL, NULL, '{}'),
    ('e017', 3, 'login', '2026-10-13 09:00:00+00', NULL, 's004', '{}'),
    ('e018', 3, 'feature_used', '2026-10-13 10:00:00+00', 2, 's004', '{}'),

    ('e019', 4, 'signup', '2026-10-19 09:00:00+00', NULL, NULL, '{}'),
    ('e020', 4, 'onboarding_completed', '2026-10-20 09:00:00+00', NULL, NULL, '{}'),
    ('e021', 4, 'activation', '2026-10-21 09:00:00+00', NULL, NULL, '{}'),
    ('e022', 4, 'login', '2026-10-22 09:00:00+00', NULL, 's005', '{}'),
    ('e023', 4, 'feature_used', '2026-10-23 09:00:00+00', 1, 's005', '{}'),

    ('e024', 5, 'signup', '2026-10-26 09:00:00+00', NULL, NULL, '{}'),
    ('e025', 5, 'login', '2026-10-26 10:00:00+00', NULL, 's006', '{}'),
    ('e026', 5, 'feature_used', '2026-10-26 11:00:00+00', 3, 's006', '{}'),

    ('e027', 6, 'signup', '2026-10-05 11:00:00+00', NULL, NULL, '{}'),
    ('e028', 6, 'onboarding_completed', '2026-10-06 11:00:00+00', NULL, NULL, '{}'),
    ('e029', 6, 'activation', '2026-10-07 11:00:00+00', NULL, NULL, '{}'),
    ('e030', 6, 'login', '2026-10-08 11:00:00+00', NULL, 's007', '{}'),
    ('e031', 6, 'purchase', '2026-10-09 11:00:00+00', NULL, 's007', '{}');

-- ============================================================
-- REUSABLE METRIC VIEWS
-- ============================================================

CREATE OR REPLACE VIEW user_activity_summary AS
SELECT
    u.user_id,
    u.external_user_id,
    u.signup_at,
    COUNT(e.event_id) FILTER (
        WHERE e.event_type IN ('login', 'feature_used', 'purchase')
    ) AS interaction_count,
    COUNT(DISTINCT e.event_timestamp::date) FILTER (
        WHERE e.event_type IN ('login', 'feature_used', 'purchase')
    ) AS active_days,
    MAX(e.event_timestamp) FILTER (
        WHERE e.event_type IN ('login', 'feature_used', 'purchase')
    ) AS last_activity
FROM users u
LEFT JOIN analytics_events e ON e.user_id = u.user_id
GROUP BY u.user_id;

CREATE OR REPLACE VIEW feature_adoption_summary AS
SELECT
    f.feature_id,
    f.feature_name,
    COUNT(DISTINCT e.user_id) AS adopting_users,
    (SELECT COUNT(*) FROM users) AS total_users,
    ROUND(
        COUNT(DISTINCT e.user_id)::NUMERIC
        / NULLIF((SELECT COUNT(*) FROM users), 0),
        4
    ) AS adoption_rate
FROM features f
LEFT JOIN analytics_events e
    ON e.feature_id = f.feature_id
    AND e.event_type = 'feature_used'
GROUP BY f.feature_id, f.feature_name;

CREATE OR REPLACE VIEW subscription_metrics AS
SELECT
    COUNT(*) AS total_subscriptions,
    COUNT(*) FILTER (
        WHERE status = 'active'
    ) AS active_subscriptions,
    COUNT(*) FILTER (
        WHERE status = 'cancelled'
    ) AS cancelled_subscriptions,
    ROUND(
        COUNT(*) FILTER (WHERE status = 'cancelled')::NUMERIC
        / NULLIF(COUNT(*), 0),
        4
    ) AS cancellation_rate,
    COALESCE(
        SUM(monthly_revenue) FILTER (WHERE status = 'active'),
        0
    ) AS active_monthly_revenue
FROM subscriptions;

-- ============================================================
-- FUNNEL ANALYSIS
-- ============================================================

-- Sequential funnel: an event must occur after the preceding step.
CREATE OR REPLACE FUNCTION calculate_funnel()
RETURNS TABLE (
    step_number INTEGER,
    step_name TEXT,
    converted_users BIGINT,
    conversion_from_previous NUMERIC
)
LANGUAGE sql
STABLE
AS $$
    WITH funnel_steps(step_number, step_name, event_type) AS (
        VALUES
            (1, 'Signup', 'signup'::event_category),
            (2, 'Onboarding', 'onboarding_completed'::event_category),
            (3, 'Activation', 'activation'::event_category),
            (4, 'Purchase', 'purchase'::event_category)
    ),
    user_sequences AS (
        SELECT
            u.user_id,
            MIN(e.event_timestamp) FILTER (
                WHERE e.event_type = 'signup'
            ) AS signup_time,
            MIN(e.event_timestamp) FILTER (
                WHERE e.event_type = 'onboarding_completed'
            ) AS onboarding_time,
            MIN(e.event_timestamp) FILTER (
                WHERE e.event_type = 'activation'
            ) AS activation_time,
            MIN(e.event_timestamp) FILTER (
                WHERE e.event_type = 'purchase'
            ) AS purchase_time
        FROM users u
        LEFT JOIN analytics_events e ON e.user_id = u.user_id
        GROUP BY u.user_id
    ),
    qualified AS (
        SELECT
            COUNT(*) FILTER (
                WHERE signup_time IS NOT NULL
            ) AS signup_count,
            COUNT(*) FILTER (
                WHERE signup_time IS NOT NULL
                AND onboarding_time >= signup_time
            ) AS onboarding_count,
            COUNT(*) FILTER (
                WHERE signup_time IS NOT NULL
                AND onboarding_time >= signup_time
                AND activation_time >= onboarding_time
            ) AS activation_count,
            COUNT(*) FILTER (
                WHERE signup_time IS NOT NULL
                AND onboarding_time >= signup_time
                AND activation_time >= onboarding_time
                AND purchase_time >= activation_time
            ) AS purchase_count
        FROM user_sequences
    ),
    counts AS (
        SELECT
            step_number,
            step_name,
            count_value
        FROM qualified
        CROSS JOIN LATERAL (
            VALUES
                (1, 'Signup', signup_count),
                (2, 'Onboarding', onboarding_count),
                (3, 'Activation', activation_count),
                (4, 'Purchase', purchase_count)
        ) AS x(step_number, step_name, count_value)
    )
    SELECT
        c.step_number,
        c.step_name::TEXT,
        c.count_value,
        ROUND(
            c.count_value::NUMERIC
            / NULLIF(previous.count_value, 0),
            4
        )
    FROM counts c
    LEFT JOIN counts previous
        ON previous.step_number = c.step_number - 1
    ORDER BY c.step_number;
$$;

-- ============================================================
-- ACTIVATION ANALYSIS
-- ============================================================

CREATE OR REPLACE VIEW activation_metrics AS
SELECT
    COUNT(DISTINCT u.user_id) AS signed_up_users,
    COUNT(DISTINCT e.user_id) AS activated_users,
    ROUND(
        COUNT(DISTINCT e.user_id)::NUMERIC
        / NULLIF(COUNT(DISTINCT u.user_id), 0),
        4
    ) AS activation_rate
FROM users u
LEFT JOIN analytics_events e
    ON e.user_id = u.user_id
    AND e.event_type = 'activation';

-- ============================================================
-- ENGAGEMENT ANALYSIS
-- ============================================================

CREATE OR REPLACE FUNCTION calculate_engagement(
    p_start TIMESTAMPTZ,
    p_end TIMESTAMPTZ
)
RETURNS TABLE (
    active_users BIGINT,
    total_interactions BIGINT,
    average_interactions NUMERIC,
    average_active_days NUMERIC
)
LANGUAGE sql
STABLE
AS $$
    SELECT
        COUNT(*)::BIGINT,
        COALESCE(SUM(interaction_count), 0)::BIGINT,
        ROUND(AVG(interaction_count), 2),
        ROUND(AVG(active_days), 2)
    FROM (
        SELECT
            user_id,
            COUNT(*) FILTER (
                WHERE event_type IN ('login', 'feature_used', 'purchase')
            ) AS interaction_count,
            COUNT(DISTINCT event_timestamp::date) FILTER (
                WHERE event_type IN ('login', 'feature_used', 'purchase')
            ) AS active_days
        FROM analytics_events
        WHERE event_timestamp >= p_start
          AND event_timestamp <= p_end
        GROUP BY user_id
        HAVING COUNT(*) FILTER (
            WHERE event_type IN ('login', 'feature_used', 'purchase')
        ) > 0
    ) activity;
$$;

-- ============================================================
-- COHORT RETENTION
-- ============================================================

CREATE OR REPLACE FUNCTION calculate_retention(
    p_periods INTEGER DEFAULT 8
)
RETURNS TABLE (
    cohort_week DATE,
    period_number INTEGER,
    cohort_size BIGINT,
    retained_users BIGINT,
    retention_rate NUMERIC
)
LANGUAGE sql
STABLE
AS $$
    WITH first_signup AS (
        SELECT
            user_id,
            DATE_TRUNC('week', MIN(event_timestamp))::DATE AS cohort_week
        FROM analytics_events
        WHERE event_type = 'signup'
        GROUP BY user_id
    ),
    cohorts AS (
        SELECT cohort_week, COUNT(*) AS cohort_size
        FROM first_signup
        GROUP BY cohort_week
    ),
    active_weeks AS (
        SELECT DISTINCT
            user_id,
            DATE_TRUNC('week', event_timestamp)::DATE AS activity_week
        FROM analytics_events
        WHERE event_type IN ('login', 'feature_used', 'purchase')
    ),
    periods AS (
        SELECT generate_series(0, p_periods - 1) AS period_number
    ),
    retention_counts AS (
        SELECT
            c.cohort_week,
            p.period_number,
            c.cohort_size,
            COUNT(DISTINCT a.user_id) AS retained_users
        FROM cohorts c
        CROSS JOIN periods p
        LEFT JOIN first_signup f
            ON f.cohort_week = c.cohort_week
        LEFT JOIN active_weeks a
            ON a.user_id = f.user_id
            AND a.activity_week =
                c.cohort_week + (p.period_number * 7)
        GROUP BY c.cohort_week, p.period_number, c.cohort_size
    )
    SELECT
        cohort_week,
        period_number,
        cohort_size,
        retained_users,
        ROUND(
            retained_users::NUMERIC / NULLIF(cohort_size, 0),
            4
        )
    FROM retention_counts
    ORDER BY cohort_week, period_number;
$$;

-- ============================================================
-- INACTIVITY-BASED CHURN
-- ============================================================

CREATE OR REPLACE FUNCTION calculate_inactivity_churn(
    p_as_of DATE,
    p_inactivity_days INTEGER DEFAULT 30
)
RETURNS TABLE (
    eligible_users BIGINT,
    churned_users BIGINT,
    churn_rate NUMERIC
)
LANGUAGE sql
STABLE
AS $$
    WITH last_activity AS (
        SELECT
            user_id,
            MAX(event_timestamp::DATE) AS last_seen
        FROM analytics_events
        WHERE event_type IN ('login', 'feature_used', 'purchase')
        GROUP BY user_id
    )
    SELECT
        COUNT(*)::BIGINT,
        COUNT(*) FILTER (
            WHERE p_as_of - last_seen > p_inactivity_days
        )::BIGINT,
        ROUND(
            COUNT(*) FILTER (
                WHERE p_as_of - last_seen > p_inactivity_days
            )::NUMERIC / NULLIF(COUNT(*), 0),
            4
        )
    FROM last_activity;
$$;

-- ============================================================
-- FEATURE ADOPTION
-- ============================================================

CREATE OR REPLACE FUNCTION feature_adoption_by_channel()
RETURNS TABLE (
    feature_name VARCHAR,
    acquisition_channel VARCHAR,
    adopting_users BIGINT,
    eligible_users BIGINT,
    adoption_rate NUMERIC
)
LANGUAGE sql
STABLE
AS $$
    SELECT
        f.feature_name,
        u.acquisition_channel,
        COUNT(DISTINCT e.user_id),
        COUNT(DISTINCT u.user_id),
        ROUND(
            COUNT(DISTINCT e.user_id)::NUMERIC
            / NULLIF(COUNT(DISTINCT u.user_id), 0),
            4
        )
    FROM features f
    CROSS JOIN users u
    LEFT JOIN analytics_events e
        ON e.feature_id = f.feature_id
        AND e.user_id = u.user_id
        AND e.event_type = 'feature_used'
    GROUP BY f.feature_name, u.acquisition_channel;
$$;

-- ============================================================
-- TRANSACTIONAL EVENT PROCESSING
-- ============================================================

CREATE OR REPLACE PROCEDURE register_product_event(
    p_event_id VARCHAR,
    p_external_user_id VARCHAR,
    p_type event_category,
    p_timestamp TIMESTAMPTZ,
    p_feature_name VARCHAR DEFAULT NULL,
    p_properties JSONB DEFAULT '{}'::jsonb
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_user_id BIGINT;
    v_feature_id BIGINT;
BEGIN
    SELECT user_id
    INTO STRICT v_user_id
    FROM users
    WHERE external_user_id = p_external_user_id;

    IF p_feature_name IS NOT NULL THEN
        SELECT feature_id
        INTO v_feature_id
        FROM features
        WHERE feature_name = p_feature_name
          AND is_enabled = TRUE;

        IF v_feature_id IS NULL THEN
            RAISE EXCEPTION
                'Unknown or disabled feature: %', p_feature_name;
        END IF;
    END IF;

    PERFORM ingest_event(
        p_event_id,
        v_user_id,
        p_type,
        p_timestamp,
        v_feature_id,
        NULL,
        COALESCE(p_properties, '{}'::jsonb)
    );
END;
$$;

-- ============================================================
-- REPORTING
-- ============================================================

CREATE OR REPLACE VIEW product_dashboard AS
SELECT
    (SELECT COUNT(*) FROM users) AS total_users,
    (SELECT COUNT(*) FROM analytics_events) AS total_events,
    (SELECT activation_rate FROM activation_metrics) AS activation_rate,
    (SELECT active_subscriptions FROM subscription_metrics)
        AS active_subscriptions,
    (SELECT cancellation_rate FROM subscription_metrics)
        AS subscription_cancellation_rate,
    (SELECT active_monthly_revenue FROM subscription_metrics)
        AS active_monthly_revenue;

COMMIT;

-- ============================================================
-- ANALYTICS QUERIES
-- ============================================================

-- 1. General product dashboard.
SELECT * FROM product_dashboard;

-- 2. Conversion funnel.
SELECT * FROM calculate_funnel();

-- 3. Activation performance.
SELECT * FROM activation_metrics;

-- 4. Engagement for the reporting window.
SELECT *
FROM calculate_engagement(
    '2026-10-01 00:00:00+00',
    '2026-11-30 23:59:59+00'
);

-- 5. Weekly retention cohorts.
SELECT * FROM calculate_retention(8);

-- 6. Inactivity-based churn.
SELECT *
FROM calculate_inactivity_churn('2026-11-30', 30);

-- 7. Feature adoption.
SELECT *
FROM feature_adoption_summary
ORDER BY adoption_rate DESC;

-- 8. Feature adoption by acquisition channel.
SELECT *
FROM feature_adoption_by_channel()
ORDER BY feature_name, acquisition_channel;

-- 9. User-level engagement.
SELECT *
FROM user_activity_summary
ORDER BY interaction_count DESC;

-- 10. Subscription and revenue analysis.
SELECT * FROM subscription_metrics;

-- 11. Daily active users.
SELECT
    event_timestamp::DATE AS activity_date,
    COUNT(DISTINCT user_id) AS daily_active_users
FROM analytics_events
WHERE event_type IN ('login', 'feature_used', 'purchase')
GROUP BY event_timestamp::DATE
ORDER BY activity_date;

-- 12. Monthly active users.
SELECT
    DATE_TRUNC('month', event_timestamp)::DATE AS activity_month,
    COUNT(DISTINCT user_id) AS monthly_active_users
FROM analytics_events
WHERE event_type IN ('login', 'feature_used', 'purchase')
GROUP BY DATE_TRUNC('month', event_timestamp)
ORDER BY activity_month;

-- 13. Acquisition channel performance.
SELECT
    u.acquisition_channel,
    COUNT(DISTINCT u.user_id) AS acquired_users,
    COUNT(DISTINCT e.user_id) FILTER (
        WHERE e.event_type = 'activation'
    ) AS activated_users,
    ROUND(
        COUNT(DISTINCT e.user_id) FILTER (
            WHERE e.event_type = 'activation'
        )::NUMERIC / NULLIF(COUNT(DISTINCT u.user_id), 0),
        4
    ) AS activation_rate
FROM users u
LEFT JOIN analytics_events e ON e.user_id = u.user_id
GROUP BY u.acquisition_channel
ORDER BY activation_rate DESC;

-- 14. Detect users with signup but no activation.
SELECT
    u.external_user_id,
    u.signup_at
FROM users u
WHERE EXISTS (
    SELECT 1
    FROM analytics_events s
    WHERE s.user_id = u.user_id
      AND s.event_type = 'signup'
)
AND NOT EXISTS (
    SELECT 1
    FROM analytics_events a
    WHERE a.user_id = u.user_id
      AND a.event_type = 'activation'
);

-- 15. Identify inactive customers.
SELECT
    external_user_id,
    last_activity,
    CURRENT_DATE - last_activity::DATE AS inactive_days
FROM user_activity_summary
WHERE last_activity IS NOT NULL
  AND CURRENT_DATE - last_activity::DATE > 30
ORDER BY inactive_days DESC;

-- 16. Verify duplicate ingestion behavior.
SELECT ingest_event(
    'e001',
    1,
    'signup',
    '2026-10-05 09:00:00+00'
);

-- 17. Transaction rollback demonstration.
-- The failed operation leaves no partially inserted event.
DO $$
BEGIN
    BEGIN
        INSERT INTO analytics_events(
            external_event_id,
            user_id,
            event_type,
            event_timestamp
        )
        VALUES (
            'invalid-event',
            1,
            'feature_used',
            '2026-10-05 12:00:00+00'
        );

        RAISE NOTICE 'Unexpectedly accepted invalid event';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'Expected validation failure: %', SQLERRM;
    END;
END;
$$;

-- 18. Procedure-based event registration.
CALL register_product_event(
    'e032',
    'u001',
    'feature_used',
    '2026-10-25 09:00:00+00',
    'Dashboard',
    '{"source":"web"}'::jsonb
);

-- 19. Data quality validation.
SELECT
    event_type,
    COUNT(*) AS event_count,
    COUNT(DISTINCT user_id) AS unique_users,
    COUNT(*) FILTER (
        WHERE event_timestamp IS NULL
    ) AS missing_timestamps
FROM analytics_events
GROUP BY event_type
ORDER BY event_count DESC;

-- 20. Funnel and cohort reporting with a CTE.
WITH funnel AS (
    SELECT * FROM calculate_funnel()
),
retention AS (
    SELECT * FROM calculate_retention(4)
)
SELECT
    f.step_name,
    f.converted_users,
    f.conversion_from_previous,
    (SELECT COUNT(DISTINCT cohort_week) FROM retention)
        AS observed_cohorts
FROM funnel f
ORDER BY f.step_number;
