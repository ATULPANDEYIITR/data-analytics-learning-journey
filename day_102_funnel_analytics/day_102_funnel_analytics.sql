-- ============================================================
-- FUNNEL ANALYTICS DATABASE
-- PostgreSQL 15+
--
-- Models:
--   Funnel definitions and ordered stages
--   Users and acquisition attribution
--   Raw event ingestion
--   Idempotent event processing
--   Sequential funnel progression
--   Conversion and drop-off reporting
--   Cohort and campaign analysis
--   Bottleneck identification
--
-- Conversion rule:
--   A user must complete each configured stage in order.
--   Each event must occur after the previous qualifying event.
--   The conversion window is measured from the first stage.
-- ============================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS funnel_analytics;

SET search_path TO funnel_analytics, public;

-- ------------------------------------------------------------
-- 1. Domain types
-- ------------------------------------------------------------

CREATE TYPE event_status AS ENUM (
    'accepted',
    'duplicate',
    'rejected'
);

CREATE TYPE funnel_status AS ENUM (
    'draft',
    'active',
    'archived'
);

-- ------------------------------------------------------------
-- 2. Funnel definitions
-- ------------------------------------------------------------

CREATE TABLE funnels (
    funnel_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    funnel_name VARCHAR(120) NOT NULL UNIQUE,
    description TEXT NOT NULL DEFAULT '',
    conversion_window_days INTEGER NOT NULL DEFAULT 30,
    status funnel_status NOT NULL DEFAULT 'draft',
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT valid_conversion_window
        CHECK (conversion_window_days BETWEEN 1 AND 3650)
);

CREATE TABLE funnel_stages (
    stage_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    funnel_id BIGINT NOT NULL REFERENCES funnels(funnel_id)
        ON DELETE CASCADE,
    stage_name VARCHAR(80) NOT NULL,
    stage_position INTEGER NOT NULL,
    is_conversion_goal BOOLEAN NOT NULL DEFAULT FALSE,

    CONSTRAINT valid_stage_position
        CHECK (stage_position >= 0),

    CONSTRAINT unique_stage_position
        UNIQUE (funnel_id, stage_position),

    CONSTRAINT unique_stage_name
        UNIQUE (funnel_id, stage_name)
);

-- ------------------------------------------------------------
-- 3. Users and attribution
-- ------------------------------------------------------------

CREATE TABLE users (
    user_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    external_user_key VARCHAR(150) NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL,
    acquisition_source VARCHAR(100) NOT NULL,
    acquisition_campaign VARCHAR(150) NOT NULL,
    country_code CHAR(2),

    CONSTRAINT valid_external_key
        CHECK (length(trim(external_user_key)) > 0),

    CONSTRAINT valid_acquisition_source
        CHECK (length(trim(acquisition_source)) > 0),

    CONSTRAINT valid_acquisition_campaign
        CHECK (length(trim(acquisition_campaign)) > 0)
);

-- ------------------------------------------------------------
-- 4. Raw event storage
-- ------------------------------------------------------------

CREATE TABLE events (
    event_id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    idempotency_key VARCHAR(200) NOT NULL UNIQUE,
    funnel_id BIGINT NOT NULL REFERENCES funnels(funnel_id),
    user_id BIGINT NOT NULL REFERENCES users(user_id),
    stage_id BIGINT NOT NULL REFERENCES funnel_stages(stage_id),
    occurred_at TIMESTAMPTZ NOT NULL,
    received_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    event_source VARCHAR(100) NOT NULL,
    event_payload JSONB NOT NULL DEFAULT '{}'::jsonb,

    CONSTRAINT valid_event_source
        CHECK (length(trim(event_source)) > 0),

    CONSTRAINT valid_payload
        CHECK (jsonb_typeof(event_payload) = 'object'),

    CONSTRAINT valid_event_stage
        UNIQUE (event_id, funnel_id, stage_id)
);

CREATE INDEX idx_events_funnel_user_time
    ON events(funnel_id, user_id, occurred_at, event_id);

CREATE INDEX idx_events_stage_time
    ON events(funnel_id, stage_id, occurred_at);

CREATE INDEX idx_events_received_at
    ON events(received_at);

CREATE INDEX idx_events_payload
    ON events USING GIN(event_payload);

-- ------------------------------------------------------------
-- 5. Event ingestion audit
-- ------------------------------------------------------------

CREATE TABLE ingestion_audit (
    audit_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    idempotency_key VARCHAR(200) NOT NULL,
    processing_status event_status NOT NULL,
    details TEXT NOT NULL DEFAULT '',
    processed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_ingestion_audit_status
    ON ingestion_audit(processing_status, processed_at DESC);

-- ------------------------------------------------------------
-- 6. Stage validation
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION validate_event_stage()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM funnel_stages fs
        WHERE fs.stage_id = NEW.stage_id
          AND fs.funnel_id = NEW.funnel_id
    ) THEN
        RAISE EXCEPTION
            'Stage % does not belong to funnel %',
            NEW.stage_id,
            NEW.funnel_id;
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM funnels f
        WHERE f.funnel_id = NEW.funnel_id
          AND f.status = 'active'
    ) THEN
        RAISE EXCEPTION
            'Events cannot be inserted into an inactive funnel';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validate_event_stage
BEFORE INSERT OR UPDATE OF funnel_id, stage_id
ON events
FOR EACH ROW
EXECUTE FUNCTION validate_event_stage();

-- ------------------------------------------------------------
-- 7. Idempotent event ingestion
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION ingest_event(
    p_idempotency_key VARCHAR,
    p_funnel_id BIGINT,
    p_user_id BIGINT,
    p_stage_id BIGINT,
    p_occurred_at TIMESTAMPTZ,
    p_event_source VARCHAR,
    p_payload JSONB DEFAULT '{}'::jsonb
)
RETURNS event_status
LANGUAGE plpgsql
AS $$
DECLARE
    v_event_id UUID;
BEGIN
    IF p_idempotency_key IS NULL
       OR length(trim(p_idempotency_key)) = 0 THEN
        RAISE EXCEPTION 'Idempotency key is required';
    END IF;

    IF p_occurred_at IS NULL OR p_occurred_at > CURRENT_TIMESTAMP
       + INTERVAL '1 day' THEN
        RAISE EXCEPTION 'Invalid event timestamp';
    END IF;

    IF p_event_source IS NULL
       OR length(trim(p_event_source)) = 0 THEN
        RAISE EXCEPTION 'Event source is required';
    END IF;

    IF p_payload IS NULL
       OR jsonb_typeof(p_payload) <> 'object' THEN
        RAISE EXCEPTION 'Payload must be a JSON object';
    END IF;

    INSERT INTO events (
        idempotency_key,
        funnel_id,
        user_id,
        stage_id,
        occurred_at,
        event_source,
        event_payload
    )
    VALUES (
        p_idempotency_key,
        p_funnel_id,
        p_user_id,
        p_stage_id,
        p_occurred_at,
        p_event_source,
        p_payload
    )
    ON CONFLICT (idempotency_key) DO NOTHING
    RETURNING event_id INTO v_event_id;

    IF v_event_id IS NOT NULL THEN
        INSERT INTO ingestion_audit (
            idempotency_key,
            processing_status,
            details
        )
        VALUES (
            p_idempotency_key,
            'accepted',
            'Event inserted successfully'
        );

        RETURN 'accepted';
    END IF;

    -- Repeated keys are accepted only when the original payload matches.
    IF EXISTS (
        SELECT 1
        FROM events e
        WHERE e.idempotency_key = p_idempotency_key
          AND e.funnel_id = p_funnel_id
          AND e.user_id = p_user_id
          AND e.stage_id = p_stage_id
          AND e.occurred_at = p_occurred_at
          AND e.event_source = p_event_source
          AND e.event_payload = p_payload
    ) THEN
        INSERT INTO ingestion_audit (
            idempotency_key,
            processing_status,
            details
        )
        VALUES (
            p_idempotency_key,
            'duplicate',
            'Identical event delivery ignored'
        );

        RETURN 'duplicate';
    END IF;

    INSERT INTO ingestion_audit (
        idempotency_key,
        processing_status,
        details
    )
    VALUES (
        p_idempotency_key,
        'rejected',
        'Idempotency key reused with conflicting content'
    );

    RAISE EXCEPTION
        'Idempotency key % has conflicting event content',
        p_idempotency_key;
END;
$$;

-- ------------------------------------------------------------
-- 8. Sequential funnel progression
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION get_funnel_progress(
    p_funnel_id BIGINT
)
RETURNS TABLE (
    user_id BIGINT,
    stage_position INTEGER,
    stage_name VARCHAR,
    qualifying_event_id UUID,
    qualifying_timestamp TIMESTAMPTZ
)
LANGUAGE sql
STABLE
AS $$
    WITH RECURSIVE ordered_stages AS (
        SELECT
            fs.stage_id,
            fs.funnel_id,
            fs.stage_name,
            fs.stage_position
        FROM funnel_stages fs
        WHERE fs.funnel_id = p_funnel_id
    ),
    first_events AS (
        SELECT DISTINCT ON (e.user_id)
            e.user_id,
            e.event_id,
            e.occurred_at
        FROM events e
        JOIN ordered_stages os
          ON os.stage_id = e.stage_id
        WHERE e.funnel_id = p_funnel_id
          AND os.stage_position = 0
        ORDER BY
            e.user_id,
            e.occurred_at,
            e.event_id
    ),
    progression (
        user_id,
        stage_id,
        stage_position,
        stage_name,
        event_id,
        occurred_at,
        first_timestamp
    ) AS (
        SELECT
            fe.user_id,
            os.stage_id,
            os.stage_position,
            os.stage_name,
            fe.event_id,
            fe.occurred_at,
            fe.occurred_at
        FROM first_events fe
        JOIN ordered_stages os
          ON os.stage_position = 0
        JOIN funnels f
          ON f.funnel_id = p_funnel_id

        UNION ALL

        SELECT
            p.user_id,
            next_stage.stage_id,
            next_stage.stage_position,
            next_stage.stage_name,
            next_event.event_id,
            next_event.occurred_at,
            p.first_timestamp
        FROM progression p
        JOIN ordered_stages next_stage
          ON next_stage.stage_position = p.stage_position + 1
        JOIN funnels f
          ON f.funnel_id = p_funnel_id
        JOIN LATERAL (
            SELECT
                e.event_id,
                e.occurred_at
            FROM events e
            WHERE e.funnel_id = p_funnel_id
              AND e.user_id = p.user_id
              AND e.stage_id = next_stage.stage_id
              AND e.occurred_at > p.occurred_at
              AND e.occurred_at <= p.first_timestamp
                  + make_interval(days => f.conversion_window_days)
            ORDER BY e.occurred_at, e.event_id
            LIMIT 1
        ) next_event ON TRUE
    )
    SELECT
        p.user_id,
        p.stage_position,
        p.stage_name,
        p.event_id,
        p.occurred_at
    FROM progression p;
$$;

-- ------------------------------------------------------------
-- 9. Stage performance view
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW v_funnel_stage_metrics AS
WITH stage_counts AS (
    SELECT
        f.funnel_id,
        fs.stage_id,
        fs.stage_name,
        fs.stage_position,
        COUNT(DISTINCT fp.user_id) AS users
    FROM funnels f
    JOIN funnel_stages fs
      ON fs.funnel_id = f.funnel_id
    LEFT JOIN LATERAL get_funnel_progress(f.funnel_id) fp
      ON fp.stage_id = fs.stage_id
    GROUP BY
        f.funnel_id,
        fs.stage_id,
        fs.stage_name,
        fs.stage_position
),
metrics AS (
    SELECT
        sc.*,
        LAG(sc.users) OVER (
            PARTITION BY sc.funnel_id
            ORDER BY sc.stage_position
        ) AS previous_users,
        FIRST_VALUE(sc.users) OVER (
            PARTITION BY sc.funnel_id
            ORDER BY sc.stage_position
        ) AS first_stage_users
    FROM stage_counts sc
)
SELECT
    funnel_id,
    stage_id,
    stage_name,
    stage_position,
    users,
    COALESCE(previous_users, first_stage_users, 0) AS previous_users,
    GREATEST(
        0,
        COALESCE(previous_users, first_stage_users, 0) - users
    ) AS dropped_users,
    CASE
        WHEN COALESCE(previous_users, first_stage_users, 0) = 0
        THEN 0
        ELSE ROUND(
            100.0 * users /
            COALESCE(previous_users, first_stage_users),
            2
        )
    END AS conversion_rate,
    CASE
        WHEN COALESCE(previous_users, first_stage_users, 0) = 0
        THEN 0
        ELSE ROUND(
            100.0 *
            GREATEST(
                0,
                COALESCE(previous_users, first_stage_users) - users
            ) /
            COALESCE(previous_users, first_stage_users),
            2
        )
    END AS drop_off_rate
FROM metrics;

-- ------------------------------------------------------------
-- 10. Overall funnel report
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW v_funnel_summary AS
WITH final_stage AS (
    SELECT DISTINCT ON (funnel_id)
        funnel_id,
        stage_id,
        stage_name
    FROM funnel_stages
    ORDER BY funnel_id, stage_position DESC
),
first_stage AS (
    SELECT DISTINCT ON (funnel_id)
        funnel_id,
        stage_id,
        stage_name
    FROM funnel_stages
    ORDER BY funnel_id, stage_position
),
totals AS (
    SELECT
        f.funnel_id,
        COUNT(DISTINCT fp.user_id) AS users_at_start,
        COUNT(DISTINCT fp.user_id)
            FILTER (WHERE fp.stage_id = fs.stage_id)
            AS converted_users
    FROM funnels f
    JOIN first_stage firsts
      ON firsts.funnel_id = f.funnel_id
    JOIN final_stage fs
      ON fs.funnel_id = f.funnel_id
    LEFT JOIN LATERAL get_funnel_progress(f.funnel_id) fp
      ON TRUE
    GROUP BY f.funnel_id, fs.stage_id
)
SELECT
    f.funnel_id,
    f.funnel_name,
    t.users_at_start,
    t.converted_users,
    CASE
        WHEN t.users_at_start = 0 THEN 0
        ELSE ROUND(
            100.0 * t.converted_users / t.users_at_start,
            2
        )
    END AS overall_conversion_rate,
    CASE
        WHEN t.users_at_start = 0 THEN 0
        ELSE ROUND(
            100.0 * (
                t.users_at_start - t.converted_users
            ) / t.users_at_start,
            2
        )
    END AS overall_drop_off_rate
FROM funnels f
JOIN totals t
  ON t.funnel_id = f.funnel_id;

-- ------------------------------------------------------------
-- 11. Bottleneck identification
-- ------------------------------------------------------------

CREATE OR REPLACE FUNCTION identify_bottleneck(
    p_funnel_id BIGINT
)
RETURNS TABLE (
    stage_name VARCHAR,
    drop_off_rate NUMERIC,
    dropped_users BIGINT
)
LANGUAGE sql
STABLE
AS $$
    SELECT
        m.stage_name,
        m.drop_off_rate,
        m.dropped_users
    FROM v_funnel_stage_metrics m
    WHERE m.funnel_id = p_funnel_id
    ORDER BY
        m.drop_off_rate DESC,
        m.dropped_users DESC,
        m.stage_position
    LIMIT 1;
$$;

-- ------------------------------------------------------------
-- 12. Conversion-time reporting
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW v_funnel_conversion_time AS
WITH progression AS (
    SELECT
        funnel_id,
        user_id,
        MIN(qualifying_timestamp) FILTER (
            WHERE stage_position = 0
        ) AS first_timestamp,
        MAX(qualifying_timestamp) FILTER (
            WHERE stage_position = (
                SELECT MAX(fs.stage_position)
                FROM funnel_stages fs
                WHERE fs.funnel_id = p.funnel_id
            )
        ) AS final_timestamp,
        COUNT(*) AS completed_stages
    FROM (
        SELECT
            fp.*,
            fp.user_id AS progress_user_id,
            p.funnel_id
        FROM (
            SELECT DISTINCT funnel_id
            FROM funnels
        ) p
        CROSS JOIN LATERAL get_funnel_progress(p.funnel_id) fp
    ) p
    GROUP BY funnel_id, user_id
)
SELECT
    funnel_id,
    user_id,
    EXTRACT(
        EPOCH FROM (final_timestamp - first_timestamp)
    ) AS conversion_seconds
FROM progression
WHERE first_timestamp IS NOT NULL
  AND final_timestamp IS NOT NULL;

-- ------------------------------------------------------------
-- 13. Cohort analysis
-- ------------------------------------------------------------

CREATE OR REPLACE VIEW v_monthly_cohort_conversion AS
WITH user_cohorts AS (
    SELECT
        u.user_id,
        DATE_TRUNC('month', u.created_at)::DATE AS cohort_month
    FROM users u
),
progress AS (
    SELECT DISTINCT
        fp.user_id,
        fp.stage_id,
        fp.stage_position,
        fp.qualifying_timestamp
    FROM funnels f
    CROSS JOIN LATERAL get_funnel_progress(f.funnel_id) fp
    WHERE fp.stage_position = (
        SELECT MAX(fs.stage_position)
        FROM funnel_stages fs
        WHERE fs.funnel_id = f.funnel_id
    )
)
SELECT
    uc.cohort_month,
    COUNT(DISTINCT uc.user_id) AS cohort_users,
    COUNT(DISTINCT p.user_id) AS converted_users,
    CASE
        WHEN COUNT(DISTINCT uc.user_id) = 0 THEN 0
        ELSE ROUND(
            100.0 * COUNT(DISTINCT p.user_id) /
            COUNT(DISTINCT uc.user_id),
            2
        )
    END AS conversion_rate
FROM user_cohorts uc
LEFT JOIN progress p
  ON p.user_id = uc.user_id
GROUP BY uc.cohort_month;

-- ------------------------------------------------------------
-- 14. Operational reporting procedure
-- ------------------------------------------------------------

CREATE OR REPLACE PROCEDURE refresh_funnel_report(
    p_funnel_id BIGINT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_total BIGINT;
BEGIN
    SELECT users_at_start
    INTO v_total
    FROM v_funnel_summary
    WHERE funnel_id = p_funnel_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Funnel % does not exist', p_funnel_id;
    END IF;

    RAISE NOTICE
        'Funnel % currently contains % starting users',
        p_funnel_id,
        v_total;
END;
$$;

-- ------------------------------------------------------------
-- 15. Demo funnel
-- ------------------------------------------------------------

INSERT INTO funnels (
    funnel_name,
    description,
    conversion_window_days,
    status
)
VALUES (
    'Ecommerce Acquisition Funnel',
    'Visitor to completed purchase conversion analysis',
    30,
    'active'
);

INSERT INTO funnel_stages (
    funnel_id,
    stage_name,
    stage_position,
    is_conversion_goal
)
SELECT
    f.funnel_id,
    stage_name,
    stage_position,
    stage_position = 5
FROM funnels f
CROSS JOIN (
    VALUES
        ('visit', 0),
        ('signup', 1),
        ('activation', 2),
        ('add_to_cart', 3),
        ('checkout', 4),
        ('purchase', 5)
) AS stages(stage_name, stage_position)
WHERE f.funnel_name = 'Ecommerce Acquisition Funnel';

INSERT INTO users (
    external_user_key,
    created_at,
    acquisition_source,
    acquisition_campaign,
    country_code
)
SELECT
    user_key,
    TIMESTAMPTZ '2026-12-01 09:00:00+00'
        + (user_number - 1) * INTERVAL '1 day',
    CASE
        WHEN user_number % 2 = 1 THEN 'organic'
        ELSE 'advertising'
    END,
    CASE
        WHEN user_number % 3 = 1 THEN 'winter_campaign'
        ELSE 'general'
    END,
    'IN'
FROM (
    SELECT
        'U' || LPAD(n::TEXT, 3, '0') AS user_key,
        n AS user_number
    FROM generate_series(1, 10) AS n
) demo;

-- ------------------------------------------------------------
-- 16. Sample event generation
-- ------------------------------------------------------------

DO $$
DECLARE
    v_funnel_id BIGINT;
    v_user_id BIGINT;
    v_stage_id BIGINT;
    v_user_number INTEGER;
    v_position INTEGER;
    v_completed INTEGER[];
    v_stage_name VARCHAR;
    v_base TIMESTAMPTZ :=
        TIMESTAMPTZ '2026-12-01 09:00:00+00';
    v_source VARCHAR;
BEGIN
    SELECT funnel_id
    INTO v_funnel_id
    FROM funnels
    WHERE funnel_name = 'Ecommerce Acquisition Funnel';

    FOR v_user_number IN 1..10 LOOP

        SELECT user_id
        INTO v_user_id
        FROM users
        WHERE external_user_key =
            'U' || LPAD(v_user_number::TEXT, 3, '0');

        v_completed := CASE v_user_number
            WHEN 1 THEN ARRAY[0,1,2,3,4,5]
            WHEN 2 THEN ARRAY[0,1,2,3,4,5]
            WHEN 3 THEN ARRAY[0,1,2,4]
            WHEN 4 THEN ARRAY[0,1,2]
            WHEN 5 THEN ARRAY[0,1]
            WHEN 6 THEN ARRAY[0,1,2,3,4]
            WHEN 7 THEN ARRAY[0,1,2,3,4,5]
            WHEN 8 THEN ARRAY[0]
            WHEN 9 THEN ARRAY[0,1,2,3]
            WHEN 10 THEN ARRAY[0,1,2,3,4,5]
        END;

        v_source := CASE
            WHEN v_user_number % 2 = 1 THEN 'organic'
            ELSE 'advertising'
        END;

        FOREACH v_position IN ARRAY v_completed LOOP

            SELECT stage_id, funnel_stages.stage_name
            INTO v_stage_id, v_stage_name
            FROM funnel_stages
            WHERE funnel_id = v_funnel_id
              AND stage_position = v_position;

            PERFORM ingest_event(
                'E-U' || LPAD(v_user_number::TEXT, 3, '0')
                    || '-' || v_position,
                v_funnel_id,
                v_user_id,
                v_stage_id,
                v_base
                    + (v_user_number - 1) * INTERVAL '1 day'
                    + v_position * INTERVAL '15 minutes',
                v_source,
                jsonb_build_object(
                    'device', CASE
                        WHEN v_user_number % 2 = 0
                        THEN 'mobile'
                        ELSE 'desktop'
                    END,
                    'campaign',
                    CASE
                        WHEN v_user_number % 3 = 1
                        THEN 'winter_campaign'
                        ELSE 'general'
                    END
                )
            );

        END LOOP;
    END LOOP;
END;
$$;

-- ------------------------------------------------------------
-- 17. Demonstrate duplicate ingestion
-- ------------------------------------------------------------

DO $$
DECLARE
    v_funnel_id BIGINT;
    v_user_id BIGINT;
    v_stage_id BIGINT;
    v_status event_status;
BEGIN
    SELECT funnel_id
    INTO v_funnel_id
    FROM funnels
    WHERE funnel_name = 'Ecommerce Acquisition Funnel';

    SELECT user_id
    INTO v_user_id
    FROM users
    WHERE external_user_key = 'U001';

    SELECT stage_id
    INTO v_stage_id
    FROM funnel_stages
    WHERE funnel_id = v_funnel_id
      AND stage_name = 'visit';

    v_status := ingest_event(
        'E-U001-0',
        v_funnel_id,
        v_user_id,
        v_stage_id,
        TIMESTAMPTZ '2026-12-01 09:00:00+00',
        'organic',
        '{"device": "desktop", "campaign": "winter_campaign"}'::jsonb
    );

    RAISE NOTICE 'Duplicate processing result: %', v_status;
END;
$$;

-- ------------------------------------------------------------
-- 18. Transactional validation example
-- ------------------------------------------------------------

SAVEPOINT validation_demo;

DO $$
BEGIN
    BEGIN
        PERFORM ingest_event(
            '',
            1,
            1,
            1,
            CURRENT_TIMESTAMP,
            'organic',
            '{}'::jsonb
        );
    EXCEPTION WHEN OTHERS THEN
        RAISE NOTICE 'Expected validation failure: %', SQLERRM;
    END;
END;
$$;

RELEASE SAVEPOINT validation_demo;

COMMIT;

-- ============================================================
-- REPORTING QUERIES
-- ============================================================

-- A. Overall conversion.
SELECT *
FROM v_funnel_summary
ORDER BY funnel_id;

-- B. Stage-level conversion and drop-off.
SELECT
    stage_position,
    stage_name,
    users,
    previous_users,
    conversion_rate,
    dropped_users,
    drop_off_rate
FROM v_funnel_stage_metrics
WHERE funnel_id = (
    SELECT funnel_id
    FROM funnels
    WHERE funnel_name = 'Ecommerce Acquisition Funnel'
)
ORDER BY stage_position;

-- C. Bottleneck identification.
SELECT *
FROM identify_bottleneck(
    (
        SELECT funnel_id
        FROM funnels
        WHERE funnel_name = 'Ecommerce Acquisition Funnel'
    )
);

-- D. User-level progression.
SELECT
    u.external_user_key,
    p.stage_position,
    p.stage_name,
    p.qualifying_timestamp
FROM funnels f
CROSS JOIN LATERAL get_funnel_progress(f.funnel_id) p
JOIN users u
  ON u.user_id = p.user_id
WHERE f.funnel_name = 'Ecommerce Acquisition Funnel'
ORDER BY u.external_user_key, p.stage_position;

-- E. Conversion-time distribution.
SELECT
    COUNT(*) AS converted_users,
    ROUND(AVG(conversion_seconds), 2) AS average_seconds,
    ROUND(
        PERCENTILE_CONT(0.5)
        WITHIN GROUP (ORDER BY conversion_seconds)::NUMERIC,
        2
    ) AS median_seconds
FROM v_funnel_conversion_time;

-- F. Acquisition-source conversion.
WITH source_users AS (
    SELECT
        u.acquisition_source,
        COUNT(DISTINCT u.user_id) AS acquired_users
    FROM users u
    GROUP BY u.acquisition_source
),
converted AS (
    SELECT
        u.acquisition_source,
        COUNT(DISTINCT p.user_id) AS converted_users
    FROM funnels f
    CROSS JOIN LATERAL get_funnel_progress(f.funnel_id) p
    JOIN funnel_stages fs
      ON fs.stage_id = (
          SELECT stage_id
          FROM funnel_stages
          WHERE funnel_id = f.funnel_id
          ORDER BY stage_position DESC
          LIMIT 1
      )
     AND fs.stage_id = (
         SELECT stage_id
         FROM funnel_stages
         WHERE funnel_id = f.funnel_id
         ORDER BY stage_position DESC
         LIMIT 1
     )
    JOIN users u
      ON u.user_id = p.user_id
    WHERE p.stage_id = fs.stage_id
    GROUP BY u.acquisition_source
)
SELECT
    s.acquisition_source,
    s.acquired_users,
    COALESCE(c.converted_users, 0) AS converted_users,
    CASE
        WHEN s.acquired_users = 0 THEN 0
        ELSE ROUND(
            100.0 * COALESCE(c.converted_users, 0) /
            s.acquired_users,
            2
        )
    END AS conversion_rate
FROM source_users s
LEFT JOIN converted c
  ON c.acquisition_source = s.acquisition_source
ORDER BY conversion_rate DESC;

-- G. Campaign-level user acquisition.
SELECT
    acquisition_campaign,
    COUNT(*) AS users,
    COUNT(*) FILTER (
        WHERE acquisition_source = 'organic'
    ) AS organic_users,
    COUNT(*) FILTER (
        WHERE acquisition_source = 'advertising'
    ) AS advertising_users
FROM users
GROUP BY acquisition_campaign
ORDER BY users DESC;

-- H. Monthly cohort report.
SELECT *
FROM v_monthly_cohort_conversion
ORDER BY cohort_month;

-- I. Ingestion health.
SELECT
    processing_status,
    COUNT(*) AS records
FROM ingestion_audit
GROUP BY processing_status
ORDER BY processing_status;

-- J. JSON payload analysis.
SELECT
    event_payload ->> 'device' AS device,
    COUNT(*) AS event_count,
    COUNT(DISTINCT user_id) AS unique_users
FROM events
GROUP BY event_payload ->> 'device'
ORDER BY event_count DESC;

-- K. Execute operational report procedure.
CALL refresh_funnel_report(
    (
        SELECT funnel_id
        FROM funnels
        WHERE funnel_name = 'Ecommerce Acquisition Funnel'
    )
);
