-- ============================================================
-- MARKETING ANALYTICS AND CAMPAIGN PERFORMANCE DATABASE
-- PostgreSQL 14+
-- ============================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS marketing;

SET search_path TO marketing, public;

-- ============================================================
-- 1. DOMAIN TYPES
-- ============================================================

CREATE TYPE marketing_channel AS ENUM (
    'SEARCH',
    'SOCIAL',
    'EMAIL',
    'DISPLAY',
    'AFFILIATE'
);

CREATE TYPE customer_segment AS ENUM (
    'HIGH_VALUE',
    'REGULAR',
    'NEW',
    'INACTIVE'
);

CREATE TYPE attribution_model AS ENUM (
    'FIRST_TOUCH',
    'LAST_TOUCH',
    'LINEAR'
);

CREATE TYPE conversion_status AS ENUM (
    'PENDING',
    'CONVERTED',
    'CANCELLED'
);

-- ============================================================
-- 2. ORGANIZATIONAL STRUCTURE
-- ============================================================

CREATE TABLE organization (
    organization_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    organization_name VARCHAR(150) NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE marketing_team (
    team_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    organization_id BIGINT NOT NULL
        REFERENCES organization(organization_id),
    team_name VARCHAR(120) NOT NULL,
    UNIQUE (organization_id, team_name)
);

CREATE TABLE marketing_user (
    user_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    team_id BIGINT NOT NULL REFERENCES marketing_team(team_id),
    full_name VARCHAR(150) NOT NULL,
    email VARCHAR(255) NOT NULL UNIQUE,
    role VARCHAR(40) NOT NULL CHECK (
        role IN ('ADMIN', 'MANAGER', 'ANALYST', 'VIEWER')
    ),
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================
-- 3. CAMPAIGNS
-- ============================================================

CREATE TABLE campaign (
    campaign_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    organization_id BIGINT NOT NULL
        REFERENCES organization(organization_id),
    team_id BIGINT NOT NULL REFERENCES marketing_team(team_id),
    owner_id BIGINT REFERENCES marketing_user(user_id),

    campaign_code VARCHAR(40) NOT NULL UNIQUE,
    campaign_name VARCHAR(180) NOT NULL,
    channel marketing_channel NOT NULL,

    start_date DATE NOT NULL,
    end_date DATE NOT NULL,

    budget NUMERIC(16,2) NOT NULL CHECK (budget >= 0),
    objective VARCHAR(100) NOT NULL,

    status VARCHAR(20) NOT NULL DEFAULT 'PLANNED'
        CHECK (
            status IN (
                'PLANNED',
                'ACTIVE',
                'PAUSED',
                'COMPLETED',
                'CANCELLED'
            )
        ),

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CHECK (end_date >= start_date)
);

CREATE INDEX idx_campaign_organization
    ON campaign(organization_id);

CREATE INDEX idx_campaign_channel_status
    ON campaign(channel, status);

CREATE INDEX idx_campaign_dates
    ON campaign(start_date, end_date);

-- ============================================================
-- 4. DAILY CAMPAIGN PERFORMANCE
-- ============================================================

CREATE TABLE campaign_daily_performance (
    performance_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    campaign_id BIGINT NOT NULL
        REFERENCES campaign(campaign_id),

    performance_date DATE NOT NULL,

    impressions BIGINT NOT NULL CHECK (impressions >= 0),
    clicks BIGINT NOT NULL CHECK (clicks >= 0),
    conversions BIGINT NOT NULL DEFAULT 0 CHECK (conversions >= 0),

    spend NUMERIC(16,2) NOT NULL CHECK (spend >= 0),
    attributed_revenue NUMERIC(16,2) NOT NULL DEFAULT 0
        CHECK (attributed_revenue >= 0),

    recorded_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CHECK (clicks <= impressions),
    CHECK (conversions <= clicks),

    UNIQUE (campaign_id, performance_date)
);

CREATE INDEX idx_performance_campaign_date
    ON campaign_daily_performance(campaign_id, performance_date DESC);

CREATE INDEX idx_performance_date
    ON campaign_daily_performance(performance_date);

-- ============================================================
-- 5. CUSTOMER MANAGEMENT
-- ============================================================

CREATE TABLE customer (
    customer_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    organization_id BIGINT NOT NULL
        REFERENCES organization(organization_id),

    customer_reference VARCHAR(60) NOT NULL,
    age SMALLINT CHECK (age BETWEEN 18 AND 120),
    location VARCHAR(120),

    registration_date DATE NOT NULL DEFAULT CURRENT_DATE,

    total_purchases INTEGER NOT NULL DEFAULT 0
        CHECK (total_purchases >= 0),

    lifetime_value NUMERIC(16,2) NOT NULL DEFAULT 0
        CHECK (lifetime_value >= 0),

    acquisition_cost NUMERIC(16,2) NOT NULL DEFAULT 0
        CHECK (acquisition_cost >= 0),

    last_purchase_date DATE,

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    UNIQUE (organization_id, customer_reference)
);

CREATE INDEX idx_customer_organization
    ON customer(organization_id);

CREATE INDEX idx_customer_lifetime_value
    ON customer(organization_id, lifetime_value DESC);

CREATE TABLE customer_segment_assignment (
    assignment_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    customer_id BIGINT NOT NULL REFERENCES customer(customer_id),

    segment customer_segment NOT NULL,

    assigned_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    valid_until TIMESTAMPTZ,

    CHECK (
        valid_until IS NULL OR valid_until > assigned_at
    )
);

CREATE INDEX idx_segment_customer
    ON customer_segment_assignment(customer_id, assigned_at DESC);

CREATE UNIQUE INDEX uq_customer_current_segment
    ON customer_segment_assignment(customer_id)
    WHERE valid_until IS NULL;

-- ============================================================
-- 6. CUSTOMER JOURNEYS AND ATTRIBUTION
-- ============================================================

CREATE TABLE customer_touchpoint (
    touchpoint_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    customer_id BIGINT NOT NULL REFERENCES customer(customer_id),

    campaign_id BIGINT NOT NULL REFERENCES campaign(campaign_id),

    touchpoint_time TIMESTAMPTZ NOT NULL,

    interaction_type VARCHAR(30) NOT NULL
        CHECK (
            interaction_type IN (
                'IMPRESSION',
                'CLICK',
                'EMAIL_OPEN',
                'EMAIL_CLICK',
                'VISIT'
            )
        ),

    source_reference VARCHAR(120),

    UNIQUE (customer_id, campaign_id, touchpoint_time, interaction_type)
);

CREATE INDEX idx_touchpoint_customer_time
    ON customer_touchpoint(customer_id, touchpoint_time);

CREATE INDEX idx_touchpoint_campaign
    ON customer_touchpoint(campaign_id, touchpoint_time);

CREATE TABLE conversion_event (
    conversion_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    customer_id BIGINT NOT NULL REFERENCES customer(customer_id),

    order_reference VARCHAR(100) NOT NULL UNIQUE,

    conversion_time TIMESTAMPTZ NOT NULL,

    revenue NUMERIC(16,2) NOT NULL CHECK (revenue >= 0),

    status conversion_status NOT NULL DEFAULT 'PENDING',

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_conversion_customer_time
    ON conversion_event(customer_id, conversion_time);

-- ============================================================
-- 7. ATTRIBUTION RESULTS
-- ============================================================

CREATE TABLE attribution_result (
    attribution_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    conversion_id BIGINT NOT NULL
        REFERENCES conversion_event(conversion_id),

    campaign_id BIGINT NOT NULL
        REFERENCES campaign(campaign_id),

    model attribution_model NOT NULL,

    credit NUMERIC(12,8) NOT NULL
        CHECK (credit >= 0 AND credit <= 1),

    attributed_revenue NUMERIC(16,2) NOT NULL
        CHECK (attributed_revenue >= 0),

    calculated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    UNIQUE (conversion_id, campaign_id, model, calculated_at)
);

CREATE INDEX idx_attribution_model
    ON attribution_result(model, calculated_at DESC);

-- ============================================================
-- 8. MARKETING EXPERIMENTS
-- ============================================================

CREATE TABLE campaign_experiment (
    experiment_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    campaign_id BIGINT NOT NULL REFERENCES campaign(campaign_id),

    experiment_name VARCHAR(150) NOT NULL,

    control_group VARCHAR(80) NOT NULL,
    treatment_group VARCHAR(80) NOT NULL,

    start_date DATE NOT NULL,
    end_date DATE NOT NULL,

    confidence_level NUMERIC(5,2)
        CHECK (confidence_level > 0 AND confidence_level < 100),

    status VARCHAR(20) NOT NULL DEFAULT 'PLANNED'
        CHECK (status IN ('PLANNED', 'RUNNING', 'COMPLETED', 'CANCELLED')),

    CHECK (end_date >= start_date),
    CHECK (control_group <> treatment_group)
);

-- ============================================================
-- 9. VALIDATION FUNCTIONS
-- ============================================================

CREATE OR REPLACE FUNCTION calculate_ctr(
    p_clicks BIGINT,
    p_impressions BIGINT
)
RETURNS NUMERIC
LANGUAGE SQL
IMMUTABLE
PARALLEL SAFE
AS $$
    SELECT CASE
        WHEN p_impressions = 0 THEN 0::NUMERIC
        ELSE ROUND(
            p_clicks::NUMERIC / p_impressions * 100,
            4
        )
    END;
$$;

CREATE OR REPLACE FUNCTION calculate_conversion_rate(
    p_conversions BIGINT,
    p_clicks BIGINT
)
RETURNS NUMERIC
LANGUAGE SQL
IMMUTABLE
PARALLEL SAFE
AS $$
    SELECT CASE
        WHEN p_clicks = 0 THEN 0::NUMERIC
        ELSE ROUND(
            p_conversions::NUMERIC / p_clicks * 100,
            4
        )
    END;
$$;

CREATE OR REPLACE FUNCTION calculate_cpc(
    p_spend NUMERIC,
    p_clicks BIGINT
)
RETURNS NUMERIC
LANGUAGE SQL
IMMUTABLE
PARALLEL SAFE
AS $$
    SELECT CASE
        WHEN p_clicks = 0 THEN 0::NUMERIC
        ELSE ROUND(p_spend / p_clicks, 2)
    END;
$$;

CREATE OR REPLACE FUNCTION calculate_cpa(
    p_spend NUMERIC,
    p_conversions BIGINT
)
RETURNS NUMERIC
LANGUAGE SQL
IMMUTABLE
PARALLEL SAFE
AS $$
    SELECT CASE
        WHEN p_conversions = 0 THEN 0::NUMERIC
        ELSE ROUND(p_spend / p_conversions, 2)
    END;
$$;

CREATE OR REPLACE FUNCTION calculate_roas(
    p_revenue NUMERIC,
    p_spend NUMERIC
)
RETURNS NUMERIC
LANGUAGE SQL
IMMUTABLE
PARALLEL SAFE
AS $$
    SELECT CASE
        WHEN p_spend = 0 THEN 0::NUMERIC
        ELSE ROUND(p_revenue / p_spend, 4)
    END;
$$;

-- ============================================================
-- 10. CUSTOMER SEGMENTATION FUNCTION
-- ============================================================

CREATE OR REPLACE FUNCTION classify_customer(
    p_customer_id BIGINT
)
RETURNS customer_segment
LANGUAGE SQL
STABLE
AS $$
    SELECT CASE
        WHEN last_purchase_date IS NULL THEN 'NEW'::customer_segment

        WHEN CURRENT_DATE - last_purchase_date > 180
            THEN 'INACTIVE'::customer_segment

        WHEN total_purchases = 0
            THEN 'NEW'::customer_segment

        WHEN lifetime_value >= 50000
            THEN 'HIGH_VALUE'::customer_segment

        ELSE 'REGULAR'::customer_segment
    END
    FROM customer
    WHERE customer_id = p_customer_id;
$$;

-- ============================================================
-- 11. SEGMENT ASSIGNMENT PROCEDURE
-- ============================================================

CREATE OR REPLACE PROCEDURE refresh_customer_segments(
    p_organization_id BIGINT
)
LANGUAGE plpgsql
AS $$
DECLARE
    customer_record RECORD;
    new_segment customer_segment;
BEGIN
    FOR customer_record IN
        SELECT customer_id
        FROM customer
        WHERE organization_id = p_organization_id
    LOOP
        new_segment := classify_customer(
            customer_record.customer_id
        );

        UPDATE customer_segment_assignment
        SET valid_until = CURRENT_TIMESTAMP
        WHERE customer_id = customer_record.customer_id
          AND valid_until IS NULL
          AND segment <> new_segment;

        IF NOT EXISTS (
            SELECT 1
            FROM customer_segment_assignment
            WHERE customer_id = customer_record.customer_id
              AND valid_until IS NULL
              AND segment = new_segment
        ) THEN
            INSERT INTO customer_segment_assignment(
                customer_id,
                segment
            )
            VALUES (
                customer_record.customer_id,
                new_segment
            );
        END IF;
    END LOOP;
END;
$$;

-- ============================================================
-- 12. DAILY PERFORMANCE TRIGGER
-- ============================================================

CREATE OR REPLACE FUNCTION validate_performance_date()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    campaign_start DATE;
    campaign_end DATE;
BEGIN
    SELECT start_date, end_date
    INTO campaign_start, campaign_end
    FROM campaign
    WHERE campaign_id = NEW.campaign_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Campaign % does not exist', NEW.campaign_id;
    END IF;

    IF NEW.performance_date < campaign_start
       OR NEW.performance_date > campaign_end THEN
        RAISE EXCEPTION
            'Performance date is outside campaign schedule';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validate_performance_date
BEFORE INSERT OR UPDATE ON campaign_daily_performance
FOR EACH ROW
EXECUTE FUNCTION validate_performance_date();

-- ============================================================
-- 13. CAMPAIGN ANALYTICS VIEW
-- ============================================================

CREATE OR REPLACE VIEW campaign_analytics AS
SELECT
    c.campaign_id,
    c.campaign_code,
    c.campaign_name,
    c.channel,
    c.status,

    COALESCE(SUM(p.impressions), 0) AS impressions,
    COALESCE(SUM(p.clicks), 0) AS clicks,
    COALESCE(SUM(p.conversions), 0) AS conversions,

    COALESCE(SUM(p.spend), 0) AS spend,
    COALESCE(SUM(p.attributed_revenue), 0) AS revenue,

    calculate_ctr(
        COALESCE(SUM(p.clicks), 0),
        COALESCE(SUM(p.impressions), 0)
    ) AS ctr,

    calculate_conversion_rate(
        COALESCE(SUM(p.conversions), 0),
        COALESCE(SUM(p.clicks), 0)
    ) AS conversion_rate,

    calculate_cpc(
        COALESCE(SUM(p.spend), 0),
        COALESCE(SUM(p.clicks), 0)
    ) AS cpc,

    calculate_cpa(
        COALESCE(SUM(p.spend), 0),
        COALESCE(SUM(p.conversions), 0)
    ) AS cpa,

    calculate_roas(
        COALESCE(SUM(p.attributed_revenue), 0),
        COALESCE(SUM(p.spend), 0)
    ) AS roas,

    COALESCE(SUM(p.attributed_revenue), 0)
        - COALESCE(SUM(p.spend), 0) AS profit

FROM campaign c

LEFT JOIN campaign_daily_performance p
    ON p.campaign_id = c.campaign_id

GROUP BY
    c.campaign_id,
    c.campaign_code,
    c.campaign_name,
    c.channel,
    c.status;

-- ============================================================
-- 14. ATTRIBUTION FUNCTION
-- ============================================================

CREATE OR REPLACE FUNCTION calculate_attribution(
    p_conversion_id BIGINT,
    p_model attribution_model
)
RETURNS TABLE (
    campaign_id BIGINT,
    credit NUMERIC
)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    conversion_timestamp TIMESTAMPTZ;
    customer_identifier BIGINT;
BEGIN
    SELECT customer_id, conversion_time
    INTO customer_identifier, conversion_timestamp
    FROM conversion_event
    WHERE conversion_id = p_conversion_id
      AND status = 'CONVERTED';

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Converted event % does not exist',
            p_conversion_id;
    END IF;

    IF p_model = 'FIRST_TOUCH' THEN
        RETURN QUERY
        SELECT
            selected.campaign_id,
            1::NUMERIC
        FROM (
            SELECT t.campaign_id
            FROM customer_touchpoint t
            WHERE t.customer_id = customer_identifier
              AND t.touchpoint_time <= conversion_timestamp
            ORDER BY t.touchpoint_time, t.touchpoint_id
            LIMIT 1
        ) selected;

    ELSIF p_model = 'LAST_TOUCH' THEN
        RETURN QUERY
        SELECT
            selected.campaign_id,
            1::NUMERIC
        FROM (
            SELECT t.campaign_id
            FROM customer_touchpoint t
            WHERE t.customer_id = customer_identifier
              AND t.touchpoint_time <= conversion_timestamp
            ORDER BY t.touchpoint_time DESC, t.touchpoint_id DESC
            LIMIT 1
        ) selected;

    ELSIF p_model = 'LINEAR' THEN
        RETURN QUERY
        SELECT
            t.campaign_id,
            COUNT(*)::NUMERIC
                / SUM(COUNT(*)) OVER () AS credit
        FROM customer_touchpoint t
        WHERE t.customer_id = customer_identifier
          AND t.touchpoint_time <= conversion_timestamp
        GROUP BY t.campaign_id;
    END IF;
END;
$$;

-- ============================================================
-- 15. REPORTING VIEW
-- ============================================================

CREATE OR REPLACE VIEW channel_performance AS
SELECT
    channel,
    COUNT(*) AS campaign_count,
    SUM(impressions) AS impressions,
    SUM(clicks) AS clicks,
    SUM(conversions) AS conversions,
    SUM(spend) AS spend,
    SUM(revenue) AS revenue,

    calculate_ctr(
        SUM(clicks),
        SUM(impressions)
    ) AS ctr,

    calculate_conversion_rate(
        SUM(conversions),
        SUM(clicks)
    ) AS conversion_rate,

    calculate_roas(
        SUM(revenue),
        SUM(spend)
    ) AS roas

FROM campaign_analytics
GROUP BY channel;

-- ============================================================
-- 16. SAMPLE ORGANIZATION AND USERS
-- ============================================================

INSERT INTO organization(organization_name)
VALUES ('Enterprise Marketing Group');

INSERT INTO marketing_team(organization_id, team_name)
SELECT organization_id, 'Digital Growth'
FROM organization
WHERE organization_name = 'Enterprise Marketing Group';

INSERT INTO marketing_user(
    team_id, full_name, email, role
)
SELECT
    team_id,
    'Marketing Administrator',
    'admin@marketing.example',
    'ADMIN'
FROM marketing_team;

INSERT INTO marketing_user(
    team_id, full_name, email, role
)
SELECT
    team_id,
    'Campaign Analyst',
    'analyst@marketing.example',
    'ANALYST'
FROM marketing_team;

-- ============================================================
-- 17. SAMPLE CAMPAIGNS
-- ============================================================

INSERT INTO campaign(
    organization_id,
    team_id,
    owner_id,
    campaign_code,
    campaign_name,
    channel,
    start_date,
    end_date,
    budget,
    objective,
    status
)
SELECT
    o.organization_id,
    t.team_id,
    u.user_id,
    sample.campaign_code,
    sample.campaign_name,
    sample.channel::marketing_channel,
    DATE '2026-11-01',
    DATE '2026-12-31',
    sample.budget,
    sample.objective,
    'ACTIVE'
FROM organization o
JOIN marketing_team t
    ON t.organization_id = o.organization_id
JOIN marketing_user u
    ON u.team_id = t.team_id
CROSS JOIN (
    VALUES
        ('C001', 'Search Brand', 'SEARCH', 30000::NUMERIC, 'Acquisition'),
        ('C002', 'Social Awareness', 'SOCIAL', 40000::NUMERIC, 'Awareness'),
        ('C003', 'Email Retention', 'EMAIL', 10000::NUMERIC, 'Retention'),
        ('C004', 'Display Retargeting', 'DISPLAY', 25000::NUMERIC, 'Retargeting'),
        ('C005', 'Affiliate Growth', 'AFFILIATE', 20000::NUMERIC, 'Acquisition')
) AS sample(
    campaign_code,
    campaign_name,
    channel,
    budget,
    objective
)
WHERE o.organization_name = 'Enterprise Marketing Group'
  AND u.email = 'admin@marketing.example';

-- ============================================================
-- 18. SAMPLE DAILY PERFORMANCE
-- ============================================================

INSERT INTO campaign_daily_performance(
    campaign_id,
    performance_date,
    impressions,
    clicks,
    conversions,
    spend,
    attributed_revenue
)
SELECT
    c.campaign_id,
    DATE '2026-12-01',
    sample.impressions,
    sample.clicks,
    sample.conversions,
    sample.spend,
    sample.revenue
FROM campaign c
JOIN (
    VALUES
        ('C001', 100000::BIGINT, 8000::BIGINT, 480::BIGINT, 20000::NUMERIC, 120000::NUMERIC),
        ('C002', 300000::BIGINT, 6000::BIGINT, 180::BIGINT, 30000::NUMERIC, 75000::NUMERIC),
        ('C003', 50000::BIGINT, 7500::BIGINT, 900::BIGINT, 5000::NUMERIC, 90000::NUMERIC),
        ('C004', 200000::BIGINT, 5000::BIGINT, 250::BIGINT, 15000::NUMERIC, 60000::NUMERIC),
        ('C005', 80000::BIGINT, 4000::BIGINT, 320::BIGINT, 12000::NUMERIC, 72000::NUMERIC)
) AS sample(
    campaign_code,
    impressions,
    clicks,
    conversions,
    spend,
    revenue
)
ON c.campaign_code = sample.campaign_code;

-- ============================================================
-- 19. SAMPLE CUSTOMERS
-- ============================================================

INSERT INTO customer(
    organization_id,
    customer_reference,
    age,
    location,
    registration_date,
    total_purchases,
    lifetime_value,
    acquisition_cost,
    last_purchase_date
)
SELECT
    o.organization_id,
    sample.customer_reference,
    sample.age,
    sample.location,
    DATE '2026-01-01',
    sample.purchases,
    sample.lifetime_value,
    sample.acquisition_cost,
    sample.last_purchase_date
FROM organization o
CROSS JOIN (
    VALUES
        ('U001', 28, 'Delhi', 8, 75000::NUMERIC, 1500::NUMERIC, CURRENT_DATE - 10),
        ('U002', 35, 'Mumbai', 3, 18000::NUMERIC, 2200::NUMERIC, CURRENT_DATE - 30),
        ('U003', 22, 'Lucknow', 0, 0::NUMERIC, 0::NUMERIC, NULL::DATE),
        ('U004', 45, 'Pune', 12, 95000::NUMERIC, 1200::NUMERIC, CURRENT_DATE - 210),
        ('U005', 31, 'Delhi', 2, 12000::NUMERIC, 1800::NUMERIC, CURRENT_DATE - 45)
) AS sample(
    customer_reference,
    age,
    location,
    purchases,
    lifetime_value,
    acquisition_cost,
    last_purchase_date
)
WHERE o.organization_name = 'Enterprise Marketing Group';

-- ============================================================
-- 20. SAMPLE TOUCHPOINTS
-- ============================================================

INSERT INTO customer_touchpoint(
    customer_id,
    campaign_id,
    touchpoint_time,
    interaction_type
)
SELECT
    cu.customer_id,
    ca.campaign_id,
    sample.touchpoint_time,
    sample.interaction_type
FROM (
    VALUES
        ('U001', 'C001', TIMESTAMPTZ '2026-12-01 09:00:00+05:30', 'CLICK'),
        ('U001', 'C002', TIMESTAMPTZ '2026-12-02 10:00:00+05:30', 'CLICK'),
        ('U001', 'C003', TIMESTAMPTZ '2026-12-03 11:00:00+05:30', 'EMAIL_CLICK'),
        ('U002', 'C002', TIMESTAMPTZ '2026-12-01 12:00:00+05:30', 'CLICK'),
        ('U002', 'C004', TIMESTAMPTZ '2026-12-04 14:00:00+05:30', 'CLICK'),
        ('U003', 'C001', TIMESTAMPTZ '2026-12-02 10:00:00+05:30', 'CLICK'),
        ('U003', 'C005', TIMESTAMPTZ '2026-12-05 10:00:00+05:30', 'CLICK')
) AS sample(
    customer_reference,
    campaign_code,
    touchpoint_time,
    interaction_type
)
JOIN customer cu
    ON cu.customer_reference = sample.customer_reference
JOIN campaign ca
    ON ca.campaign_code = sample.campaign_code;

-- ============================================================
-- 21. SAMPLE CONVERSIONS
-- ============================================================

INSERT INTO conversion_event(
    customer_id,
    order_reference,
    conversion_time,
    revenue,
    status
)
SELECT
    cu.customer_id,
    sample.order_reference,
    sample.conversion_time,
    sample.revenue,
    'CONVERTED'
FROM (
    VALUES
        ('U001', 'ORD-001', TIMESTAMPTZ '2026-12-04 12:00:00+05:30', 15000::NUMERIC),
        ('U002', 'ORD-002', TIMESTAMPTZ '2026-12-05 15:00:00+05:30', 8000::NUMERIC),
        ('U003', 'ORD-003', TIMESTAMPTZ '2026-12-06 11:00:00+05:30', 5000::NUMERIC)
) AS sample(
    customer_reference,
    order_reference,
    conversion_time,
    revenue
)
JOIN customer cu
    ON cu.customer_reference = sample.customer_reference;

-- ============================================================
-- 22. SEGMENT REFRESH
-- ============================================================

CALL refresh_customer_segments(
    (
        SELECT organization_id
        FROM organization
        WHERE organization_name = 'Enterprise Marketing Group'
    )
);

-- ============================================================
-- 23. CAMPAIGN RETRIEVAL
-- ============================================================

SELECT *
FROM campaign_analytics
ORDER BY roas DESC, profit DESC;

-- ============================================================
-- 24. CHANNEL AGGREGATION
-- ============================================================

SELECT *
FROM channel_performance
ORDER BY roas DESC;

-- ============================================================
-- 25. CUSTOMER SEGMENT REPORT
-- ============================================================

SELECT
    s.segment,
    COUNT(*) AS customer_count,
    ROUND(AVG(c.lifetime_value), 2) AS average_lifetime_value,
    ROUND(AVG(c.acquisition_cost), 2) AS average_acquisition_cost
FROM customer_segment_assignment s
JOIN customer c
    ON c.customer_id = s.customer_id
WHERE s.valid_until IS NULL
GROUP BY s.segment
ORDER BY customer_count DESC;

-- ============================================================
-- 26. ATTRIBUTION CALCULATION
-- ============================================================

SELECT
    ce.order_reference,
    ar.model,
    ca.campaign_name,
    ar.credit,
    ar.attributed_revenue
FROM conversion_event ce
CROSS JOIN LATERAL (
    SELECT 'LAST_TOUCH'::attribution_model AS model
) selected_model
CROSS JOIN LATERAL calculate_attribution(
    ce.conversion_id,
    selected_model.model
) calculated
JOIN campaign ca
    ON ca.campaign_id = calculated.campaign_id
JOIN LATERAL (
    SELECT
        calculated.credit,
        ce.revenue * calculated.credit AS attributed_revenue,
        selected_model.model
) ar ON TRUE
WHERE ce.status = 'CONVERTED'
ORDER BY ce.order_reference, ca.campaign_name;

-- ============================================================
-- 27. CUSTOMER ACQUISITION COST
-- ============================================================

WITH acquisition AS (
    SELECT
        SUM(spend) AS total_spend,
        SUM(conversions) AS new_customer_conversions
    FROM campaign_analytics
)
SELECT
    total_spend,
    new_customer_conversions,
    CASE
        WHEN new_customer_conversions = 0 THEN 0
        ELSE ROUND(
            total_spend / new_customer_conversions,
            2
        )
    END AS blended_cac
FROM acquisition;

-- ============================================================
-- 28. CAMPAIGN DECISION SUPPORT
-- ============================================================

SELECT
    campaign_code,
    campaign_name,
    roas,
    ctr,
    conversion_rate,
    cpa,
    CASE
        WHEN roas >= 4 AND conversion_rate >= 3
            THEN 'SCALE'
        WHEN roas >= 2
            THEN 'MAINTAIN'
        WHEN roas >= 1
            THEN 'OPTIMIZE'
        ELSE 'INVESTIGATE'
    END AS recommendation
FROM campaign_analytics
ORDER BY roas DESC;

-- ============================================================
-- 29. ZERO-CLICK AND ZERO-SPEND EDGE CASES
-- ============================================================

SELECT
    campaign_code,
    clicks,
    impressions,
    spend,
    ctr,
    cpc,
    cpa,
    roas
FROM campaign_analytics
WHERE clicks = 0 OR spend = 0;

-- ============================================================
-- 30. EXPERIMENT DATA
-- ============================================================

INSERT INTO campaign_experiment(
    campaign_id,
    experiment_name,
    control_group,
    treatment_group,
    start_date,
    end_date,
    confidence_level,
    status
)
SELECT
    campaign_id,
    'Landing Page Conversion Test',
    'Original Landing Page',
    'Revised Landing Page',
    DATE '2026-12-01',
    DATE '2026-12-20',
    95.00,
    'RUNNING'
FROM campaign
WHERE campaign_code = 'C001';

-- ============================================================
-- 31. TRANSACTIONAL EXAMPLE
-- ============================================================

SAVEPOINT before_performance_adjustment;

-- A correction can be made without partially committing
-- the complete reporting workflow.
UPDATE campaign_daily_performance
SET attributed_revenue = attributed_revenue
WHERE campaign_id = (
    SELECT campaign_id
    FROM campaign
    WHERE campaign_code = 'C001'
);

RELEASE SAVEPOINT before_performance_adjustment;

-- The full database setup and sample-data transaction commits here.
COMMIT;

-- ============================================================
-- 32. FINAL DATA QUALITY CHECKS
-- ============================================================

SELECT
    COUNT(*) AS campaign_count,
    COUNT(*) FILTER (WHERE clicks > impressions) AS invalid_click_counts,
    COUNT(*) FILTER (WHERE conversions > clicks) AS invalid_conversion_counts
FROM campaign_daily_performance;

SELECT
    campaign_code,
    SUM(spend) AS actual_spend,
    MAX(budget) AS allocated_budget,
    CASE
        WHEN SUM(spend) > MAX(budget) THEN 'OVER BUDGET'
        ELSE 'WITHIN BUDGET'
    END AS budget_status
FROM campaign
JOIN campaign_daily_performance USING (campaign_id)
GROUP BY campaign_code;

SELECT
    c.customer_reference,
    s.segment,
    c.lifetime_value,
    c.last_purchase_date
FROM customer c
LEFT JOIN customer_segment_assignment s
    ON s.customer_id = c.customer_id
   AND s.valid_until IS NULL
ORDER BY c.customer_reference;
