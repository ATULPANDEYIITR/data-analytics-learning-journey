-- ================================================================
-- CUSTOMER ANALYTICS AND PROFITABILITY MANAGEMENT
-- PostgreSQL 15+
--
-- Functional domains:
-- 1. Customer lifetime value
-- 2. RFM analysis
-- 3. Customer segmentation
-- 4. Churn-risk assessment
-- 5. Customer profitability
-- 6. Acquisition cohort analysis
-- 7. Retention and revenue reporting
--
-- Monetary unit: USD
-- All transaction amounts use NUMERIC.
-- ================================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS customer_analytics;

SET search_path TO customer_analytics, public;

-- ================================================================
-- 1. DOMAIN TYPES
-- ================================================================

CREATE TYPE customer_status AS ENUM (
    'acquired',
    'active',
    'inactive',
    'churned'
);

CREATE TYPE customer_segment AS ENUM (
    'champions',
    'loyal',
    'potential_loyalists',
    'new_customers',
    'at_risk',
    'cannot_lose',
    'hibernating',
    'promising',
    'needs_attention'
);

CREATE TYPE churn_level AS ENUM (
    'low',
    'medium',
    'high'
);

CREATE TYPE analytics_job_status AS ENUM (
    'pending',
    'running',
    'completed',
    'failed'
);

-- ================================================================
-- 2. ANALYTICS POLICY
-- ================================================================

CREATE TABLE analytics_policy (
    policy_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    policy_name VARCHAR(100) NOT NULL UNIQUE,

    inactivity_days INTEGER NOT NULL DEFAULT 90
        CHECK (inactivity_days > 0),

    forecast_years INTEGER NOT NULL DEFAULT 5
        CHECK (forecast_years BETWEEN 1 AND 50),

    annual_discount_rate NUMERIC(8,5) NOT NULL DEFAULT 0.10
        CHECK (annual_discount_rate >= 0),

    high_churn_threshold NUMERIC(5,4) NOT NULL DEFAULT 0.70
        CHECK (high_churn_threshold BETWEEN 0 AND 1),

    medium_churn_threshold NUMERIC(5,4) NOT NULL DEFAULT 0.40
        CHECK (medium_churn_threshold BETWEEN 0 AND 1),

    is_active BOOLEAN NOT NULL DEFAULT TRUE,

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CHECK (
        high_churn_threshold > medium_churn_threshold
    )
);

CREATE UNIQUE INDEX one_active_analytics_policy
ON analytics_policy (is_active)
WHERE is_active = TRUE;

INSERT INTO analytics_policy (
    policy_name,
    inactivity_days,
    forecast_years,
    annual_discount_rate
)
VALUES (
    'Default Customer Analytics Policy',
    90,
    5,
    0.10
);

-- ================================================================
-- 3. CUSTOMER MASTER
-- ================================================================

CREATE TABLE customers (
    customer_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    external_customer_id VARCHAR(50) NOT NULL UNIQUE,

    customer_name VARCHAR(150) NOT NULL,

    email VARCHAR(254),

    acquisition_date DATE NOT NULL,

    acquisition_channel VARCHAR(80) NOT NULL,

    acquisition_cost NUMERIC(14,2) NOT NULL DEFAULT 0
        CHECK (acquisition_cost >= 0),

    customer_status customer_status NOT NULL DEFAULT 'acquired',

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CHECK (email IS NULL OR email LIKE '%@%')
);

CREATE INDEX idx_customers_acquisition_date
ON customers (acquisition_date);

CREATE INDEX idx_customers_acquisition_channel
ON customers (acquisition_channel);

CREATE INDEX idx_customers_status
ON customers (customer_status);

-- ================================================================
-- 4. PRODUCT MASTER
-- ================================================================

CREATE TABLE products (
    product_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    product_code VARCHAR(40) NOT NULL UNIQUE,

    product_name VARCHAR(150) NOT NULL,

    category VARCHAR(80) NOT NULL,

    standard_unit_cost NUMERIC(14,2) NOT NULL
        CHECK (standard_unit_cost >= 0),

    is_active BOOLEAN NOT NULL DEFAULT TRUE
);

-- ================================================================
-- 5. TRANSACTION HEADER
-- ================================================================

CREATE TABLE customer_transactions (
    transaction_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    external_transaction_id VARCHAR(60) NOT NULL UNIQUE,

    customer_id BIGINT NOT NULL
        REFERENCES customers(customer_id),

    transaction_date DATE NOT NULL,

    transaction_status VARCHAR(20) NOT NULL DEFAULT 'completed'
        CHECK (
            transaction_status IN (
                'completed',
                'refunded',
                'cancelled'
            )
        ),

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_transactions_customer_date
ON customer_transactions (
    customer_id,
    transaction_date DESC
);

CREATE INDEX idx_transactions_date
ON customer_transactions (transaction_date);

CREATE INDEX idx_transactions_completed
ON customer_transactions (
    customer_id,
    transaction_date
)
WHERE transaction_status = 'completed';

-- ================================================================
-- 6. TRANSACTION DETAILS
-- ================================================================

CREATE TABLE transaction_items (
    item_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    transaction_id BIGINT NOT NULL
        REFERENCES customer_transactions(transaction_id)
        ON DELETE CASCADE,

    product_id BIGINT NOT NULL
        REFERENCES products(product_id),

    quantity NUMERIC(12,3) NOT NULL
        CHECK (quantity > 0),

    unit_price NUMERIC(14,2) NOT NULL
        CHECK (unit_price >= 0),

    unit_cost NUMERIC(14,2) NOT NULL
        CHECK (unit_cost >= 0),

    discount_amount NUMERIC(14,2) NOT NULL DEFAULT 0
        CHECK (discount_amount >= 0),

    CHECK (
        discount_amount <= quantity * unit_price
    )
);

CREATE INDEX idx_transaction_items_transaction
ON transaction_items (transaction_id);

CREATE INDEX idx_transaction_items_product
ON transaction_items (product_id);

-- ================================================================
-- 7. CUSTOMER SERVICE COSTS
-- ================================================================

CREATE TABLE customer_service_costs (
    service_cost_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    customer_id BIGINT NOT NULL
        REFERENCES customers(customer_id),

    cost_date DATE NOT NULL,

    cost_category VARCHAR(80) NOT NULL,

    amount NUMERIC(14,2) NOT NULL
        CHECK (amount >= 0),

    description VARCHAR(250)
);

CREATE INDEX idx_service_cost_customer_date
ON customer_service_costs (
    customer_id,
    cost_date
);

-- ================================================================
-- 8. ANALYTICS EXECUTION HISTORY
-- ================================================================

CREATE TABLE analytics_jobs (
    job_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    analysis_date DATE NOT NULL,

    policy_id BIGINT NOT NULL
        REFERENCES analytics_policy(policy_id),

    job_status analytics_job_status NOT NULL DEFAULT 'pending',

    started_at TIMESTAMPTZ,

    completed_at TIMESTAMPTZ,

    error_message TEXT,

    CHECK (
        completed_at IS NULL
        OR started_at IS NULL
        OR completed_at >= started_at
    )
);

-- ================================================================
-- 9. RFM SNAPSHOTS
-- ================================================================

CREATE TABLE customer_rfm (
    rfm_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    job_id BIGINT NOT NULL
        REFERENCES analytics_jobs(job_id)
        ON DELETE CASCADE,

    customer_id BIGINT NOT NULL
        REFERENCES customers(customer_id),

    recency_days INTEGER NOT NULL
        CHECK (recency_days >= 0),

    frequency INTEGER NOT NULL
        CHECK (frequency >= 0),

    monetary_value NUMERIC(16,2) NOT NULL
        CHECK (monetary_value >= 0),

    r_score SMALLINT NOT NULL
        CHECK (r_score BETWEEN 1 AND 5),

    f_score SMALLINT NOT NULL
        CHECK (f_score BETWEEN 1 AND 5),

    m_score SMALLINT NOT NULL
        CHECK (m_score BETWEEN 1 AND 5),

    combined_score INTEGER GENERATED ALWAYS AS (
        r_score * 100 + f_score * 10 + m_score
    ) STORED,

    segment customer_segment NOT NULL,

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    UNIQUE (job_id, customer_id)
);

CREATE INDEX idx_rfm_job_segment
ON customer_rfm (job_id, segment);

CREATE INDEX idx_rfm_customer_job
ON customer_rfm (customer_id, job_id DESC);

-- ================================================================
-- 10. CHURN ASSESSMENTS
-- ================================================================

CREATE TABLE customer_churn (
    churn_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    job_id BIGINT NOT NULL
        REFERENCES analytics_jobs(job_id)
        ON DELETE CASCADE,

    customer_id BIGINT NOT NULL
        REFERENCES customers(customer_id),

    churn_probability NUMERIC(5,4) NOT NULL
        CHECK (churn_probability BETWEEN 0 AND 1),

    churn_status churn_level NOT NULL,

    assessment_method VARCHAR(60) NOT NULL,

    assessed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    UNIQUE (job_id, customer_id)
);

CREATE INDEX idx_churn_risk
ON customer_churn (job_id, churn_status);

-- ================================================================
-- 11. CUSTOMER LIFETIME VALUE
-- ================================================================

CREATE TABLE customer_lifetime_values (
    clv_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    job_id BIGINT NOT NULL
        REFERENCES analytics_jobs(job_id)
        ON DELETE CASCADE,

    customer_id BIGINT NOT NULL
        REFERENCES customers(customer_id),

    historical_revenue NUMERIC(16,2) NOT NULL
        CHECK (historical_revenue >= 0),

    annual_contribution_margin NUMERIC(16,2) NOT NULL
        CHECK (annual_contribution_margin >= 0),

    retention_rate NUMERIC(5,4) NOT NULL
        CHECK (retention_rate BETWEEN 0 AND 1),

    forecast_clv NUMERIC(16,2) NOT NULL
        CHECK (forecast_clv >= 0),

    calculation_method VARCHAR(100) NOT NULL,

    UNIQUE (job_id, customer_id)
);

CREATE INDEX idx_clv_customer_job
ON customer_lifetime_values (customer_id, job_id DESC);

CREATE INDEX idx_clv_value
ON customer_lifetime_values (forecast_clv DESC);

-- ================================================================
-- 12. CUSTOMER PROFITABILITY
-- ================================================================

CREATE TABLE customer_profitability (
    profitability_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    job_id BIGINT NOT NULL
        REFERENCES analytics_jobs(job_id)
        ON DELETE CASCADE,

    customer_id BIGINT NOT NULL
        REFERENCES customers(customer_id),

    total_revenue NUMERIC(16,2) NOT NULL,

    product_cost NUMERIC(16,2) NOT NULL,

    service_cost NUMERIC(16,2) NOT NULL,

    acquisition_cost NUMERIC(16,2) NOT NULL,

    gross_profit NUMERIC(16,2) NOT NULL,

    net_profit NUMERIC(16,2) NOT NULL,

    profit_margin NUMERIC(9,4) NOT NULL,

    UNIQUE (job_id, customer_id)
);

CREATE INDEX idx_profitability_job_profit
ON customer_profitability (
    job_id,
    net_profit DESC
);

-- ================================================================
-- 13. DATABASE INTEGRITY TRIGGER
-- ================================================================

CREATE OR REPLACE FUNCTION validate_transaction_date()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_acquisition_date DATE;
BEGIN
    SELECT acquisition_date
    INTO v_acquisition_date
    FROM customers
    WHERE customer_id = NEW.customer_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Customer % does not exist',
            NEW.customer_id;
    END IF;

    IF NEW.transaction_date < v_acquisition_date THEN
        RAISE EXCEPTION
            'Transaction date cannot precede acquisition date';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validate_transaction_date
BEFORE INSERT OR UPDATE OF customer_id, transaction_date
ON customer_transactions
FOR EACH ROW
EXECUTE FUNCTION validate_transaction_date();

-- ================================================================
-- 14. TRANSACTION REVENUE VIEW
-- ================================================================

CREATE OR REPLACE VIEW transaction_financials AS
SELECT
    t.transaction_id,
    t.external_transaction_id,
    t.customer_id,
    t.transaction_date,
    t.transaction_status,

    COALESCE(
        SUM(
            i.quantity * i.unit_price - i.discount_amount
        ),
        0
    )::NUMERIC(16,2) AS revenue,

    COALESCE(
        SUM(i.quantity * i.unit_cost),
        0
    )::NUMERIC(16,2) AS product_cost

FROM customer_transactions t

LEFT JOIN transaction_items i
    ON i.transaction_id = t.transaction_id

GROUP BY
    t.transaction_id,
    t.external_transaction_id,
    t.customer_id,
    t.transaction_date,
    t.transaction_status;

-- ================================================================
-- 15. CUSTOMER FINANCIAL AGGREGATION VIEW
-- ================================================================

CREATE OR REPLACE VIEW customer_financial_summary AS
WITH transaction_totals AS (
    SELECT
        customer_id,

        SUM(revenue) AS total_revenue,

        SUM(product_cost) AS total_product_cost,

        COUNT(*) AS transaction_count,

        MAX(transaction_date) AS last_purchase_date

    FROM transaction_financials

    WHERE transaction_status = 'completed'

    GROUP BY customer_id
),

service_totals AS (
    SELECT
        customer_id,
        SUM(amount) AS service_cost

    FROM customer_service_costs

    GROUP BY customer_id
)

SELECT
    c.customer_id,
    c.external_customer_id,
    c.customer_name,
    c.acquisition_date,
    c.acquisition_cost,

    COALESCE(t.total_revenue, 0)::NUMERIC(16,2)
        AS total_revenue,

    COALESCE(t.total_product_cost, 0)::NUMERIC(16,2)
        AS product_cost,

    COALESCE(s.service_cost, 0)::NUMERIC(16,2)
        AS service_cost,

    COALESCE(t.transaction_count, 0)
        AS transaction_count,

    t.last_purchase_date,

    (
        COALESCE(t.total_revenue, 0)
        - COALESCE(t.total_product_cost, 0)
        - COALESCE(s.service_cost, 0)
    )::NUMERIC(16,2) AS gross_profit,

    (
        COALESCE(t.total_revenue, 0)
        - COALESCE(t.total_product_cost, 0)
        - COALESCE(s.service_cost, 0)
        - c.acquisition_cost
    )::NUMERIC(16,2) AS net_profit

FROM customers c

LEFT JOIN transaction_totals t
    ON t.customer_id = c.customer_id

LEFT JOIN service_totals s
    ON s.customer_id = c.customer_id;

-- ================================================================
-- 16. CLV CALCULATION FUNCTION
-- ================================================================

CREATE OR REPLACE FUNCTION calculate_customer_clv(
    p_annual_margin NUMERIC,
    p_retention_rate NUMERIC,
    p_discount_rate NUMERIC,
    p_forecast_years INTEGER
)
RETURNS NUMERIC
LANGUAGE plpgsql
IMMUTABLE
STRICT
AS $$
DECLARE
    v_year INTEGER;
    v_survival NUMERIC := 1;
    v_clv NUMERIC := 0;
BEGIN
    IF p_annual_margin < 0 THEN
        RAISE EXCEPTION 'Annual margin cannot be negative';
    END IF;

    IF p_retention_rate < 0 OR p_retention_rate > 1 THEN
        RAISE EXCEPTION 'Retention rate must be between 0 and 1';
    END IF;

    IF p_discount_rate < 0 THEN
        RAISE EXCEPTION 'Discount rate cannot be negative';
    END IF;

    IF p_forecast_years NOT BETWEEN 1 AND 50 THEN
        RAISE EXCEPTION 'Forecast years must be between 1 and 50';
    END IF;

    FOR v_year IN 1..p_forecast_years LOOP

        v_survival := v_survival * p_retention_rate;

        v_clv := v_clv +
            (
                p_annual_margin * v_survival
                /
                POWER(1 + p_discount_rate, v_year)
            );

    END LOOP;

    RETURN ROUND(v_clv, 2);
END;
$$;

-- ================================================================
-- 17. CHURN ESTIMATION FUNCTION
-- Rule-based indicator, not a calibrated predictive model.
-- ================================================================

CREATE OR REPLACE FUNCTION estimate_customer_churn(
    p_recency INTEGER,
    p_frequency INTEGER,
    p_inactivity_days INTEGER
)
RETURNS NUMERIC
LANGUAGE plpgsql
IMMUTABLE
STRICT
AS $$
DECLARE
    v_probability NUMERIC;
    v_frequency_component NUMERIC;
BEGIN
    IF p_recency < 0 OR p_frequency < 0 OR p_inactivity_days <= 0 THEN
        RAISE EXCEPTION 'Invalid churn input';
    END IF;

    IF p_frequency = 0 THEN
        RETURN 0.95;
    END IF;

    v_frequency_component := CASE
        WHEN p_frequency = 1 THEN 0.20
        WHEN p_frequency = 2 THEN 0.10
        ELSE 0
    END;

    v_probability :=
        0.10
        + LEAST(
            0.70,
            p_recency::NUMERIC / (p_inactivity_days * 2)
        )
        + v_frequency_component;

    RETURN ROUND(LEAST(0.99, v_probability), 4);
END;
$$;

-- ================================================================
-- 18. RFM SEGMENT CLASSIFICATION FUNCTION
-- ================================================================

CREATE OR REPLACE FUNCTION classify_customer_segment(
    p_recency INTEGER,
    p_frequency INTEGER,
    p_r_score INTEGER,
    p_f_score INTEGER,
    p_m_score INTEGER,
    p_inactivity_days INTEGER
)
RETURNS customer_segment
LANGUAGE plpgsql
IMMUTABLE
STRICT
AS $$
BEGIN
    IF p_recency > p_inactivity_days THEN
        RETURN 'hibernating';
    END IF;

    IF p_r_score >= 4 AND p_f_score >= 4 AND p_m_score >= 4 THEN
        RETURN 'champions';
    END IF;

    IF p_r_score <= 2 AND p_f_score >= 4 AND p_m_score >= 4 THEN
        RETURN 'cannot_lose';
    END IF;

    IF p_r_score <= 2 AND p_f_score >= 3 THEN
        RETURN 'at_risk';
    END IF;

    IF p_r_score >= 3 AND p_f_score >= 4 THEN
        RETURN 'loyal';
    END IF;

    IF p_recency <= 30 AND p_frequency = 1 THEN
        RETURN 'new_customers';
    END IF;

    IF p_r_score >= 3 AND p_f_score >= 2 THEN
        RETURN 'potential_loyalists';
    END IF;

    IF p_r_score >= 3 THEN
        RETURN 'promising';
    END IF;

    RETURN 'needs_attention';
END;
$$;

-- ================================================================
-- 19. ANALYTICS EXECUTION PROCEDURE
-- Computes RFM, churn, CLV and profitability snapshots.
-- ================================================================

CREATE OR REPLACE PROCEDURE run_customer_analytics(
    p_analysis_date DATE
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_policy analytics_policy%ROWTYPE;
    v_job_id BIGINT;

BEGIN
    IF p_analysis_date IS NULL THEN
        RAISE EXCEPTION 'Analysis date is required';
    END IF;

    SELECT *
    INTO STRICT v_policy
    FROM analytics_policy
    WHERE is_active = TRUE;

    INSERT INTO analytics_jobs (
        analysis_date,
        policy_id,
        job_status,
        started_at
    )
    VALUES (
        p_analysis_date,
        v_policy.policy_id,
        'running',
        CURRENT_TIMESTAMP
    )
    RETURNING job_id INTO v_job_id;

    -- Every output snapshot is committed together.
    INSERT INTO customer_rfm (
        job_id,
        customer_id,
        recency_days,
        frequency,
        monetary_value,
        r_score,
        f_score,
        m_score,
        segment
    )
    WITH raw AS (
        SELECT
            c.customer_id,

            COALESCE(
                p_analysis_date - MAX(t.transaction_date),
                v_policy.inactivity_days + 1
            ) AS recency,

            COUNT(t.transaction_id)::INTEGER AS frequency,

            COALESCE(
                SUM(
                    CASE
                        WHEN t.transaction_id IS NOT NULL
                        THEN tf.revenue
                        ELSE 0
                    END
                ),
                0
            )::NUMERIC(16,2) AS monetary

        FROM customers c

        LEFT JOIN customer_transactions t
            ON t.customer_id = c.customer_id
            AND t.transaction_status = 'completed'
            AND t.transaction_date <= p_analysis_date

        LEFT JOIN transaction_financials tf
            ON tf.transaction_id = t.transaction_id

        GROUP BY c.customer_id
    ),

    scored AS (
        SELECT
            raw.*,

            CASE
                WHEN COUNT(*) OVER () = 1 THEN 3
                ELSE LEAST(
                    5,
                    GREATEST(
                        1,
                        1 + FLOOR(
                            (PERCENT_RANK() OVER (
                                ORDER BY recency DESC
                            )) * 5
                        )::INTEGER
                    )
                )
            END AS rs,

            CASE
                WHEN COUNT(*) OVER () = 1 THEN 3
                ELSE LEAST(
                    5,
                    GREATEST(
                        1,
                        1 + FLOOR(
                            PERCENT_RANK() OVER (
                                ORDER BY frequency
                            ) * 5
                        )::INTEGER
                    )
                )
            END AS fs,

            CASE
                WHEN COUNT(*) OVER () = 1 THEN 3
                ELSE LEAST(
                    5,
                    GREATEST(
                        1,
                        1 + FLOOR(
                            PERCENT_RANK() OVER (
                                ORDER BY monetary
                            ) * 5
                        )::INTEGER
                    )
                )
            END AS ms

        FROM raw
    )

    SELECT
        v_job_id,
        customer_id,
        recency,
        frequency,
        monetary,
        rs,
        fs,
        ms,
        classify_customer_segment(
            recency,
            frequency,
            rs,
            fs,
            ms,
            v_policy.inactivity_days
        )

    FROM scored;

    -- Churn estimates use the same RFM snapshot.
    INSERT INTO customer_churn (
        job_id,
        customer_id,
        churn_probability,
        churn_status,
        assessment_method
    )
    SELECT
        v_job_id,
        r.customer_id,

        estimate_customer_churn(
            r.recency_days,
            r.frequency,
            v_policy.inactivity_days
        ),

        CASE
            WHEN estimate_customer_churn(
                r.recency_days,
                r.frequency,
                v_policy.inactivity_days
            ) >= v_policy.high_churn_threshold
                THEN 'high'::churn_level

            WHEN estimate_customer_churn(
                r.recency_days,
                r.frequency,
                v_policy.inactivity_days
            ) >= v_policy.medium_churn_threshold
                THEN 'medium'::churn_level

            ELSE 'low'::churn_level
        END,

        'rule_based_inactivity_model'

    FROM customer_rfm r

    WHERE r.job_id = v_job_id;

    -- Calculate annual contribution and discounted CLV.
    INSERT INTO customer_lifetime_values (
        job_id,
        customer_id,
        historical_revenue,
        annual_contribution_margin,
        retention_rate,
        forecast_clv,
        calculation_method
    )
    SELECT
        v_job_id,
        f.customer_id,
        f.total_revenue,

        ROUND(
            GREATEST(0, f.gross_profit)
            *
            365.0
            /
            GREATEST(
                1,
                p_analysis_date - c.acquisition_date
            ),
            2
        ),

        GREATEST(
            0.05,
            LEAST(
                0.95,
                1 - ch.churn_probability / 2
            )
        ),

        calculate_customer_clv(
            ROUND(
                GREATEST(0, f.gross_profit)
                *
                365.0
                /
                GREATEST(
                    1,
                    p_analysis_date - c.acquisition_date
                ),
                2
            ),

            GREATEST(
                0.05,
                LEAST(
                    0.95,
                    1 - ch.churn_probability / 2
                )
            ),

            v_policy.annual_discount_rate,

            v_policy.forecast_years
        ),

        'discounted_retention_weighted_contribution'

    FROM customer_financial_summary f

    JOIN customers c
        ON c.customer_id = f.customer_id

    JOIN customer_churn ch
        ON ch.customer_id = f.customer_id
        AND ch.job_id = v_job_id;

    -- Customer-level profitability.
    INSERT INTO customer_profitability (
        job_id,
        customer_id,
        total_revenue,
        product_cost,
        service_cost,
        acquisition_cost,
        gross_profit,
        net_profit,
        profit_margin
    )
    SELECT
        v_job_id,
        f.customer_id,
        f.total_revenue,
        f.product_cost,
        f.service_cost,
        f.acquisition_cost,
        f.gross_profit,
        f.net_profit,

        CASE
            WHEN f.total_revenue > 0
                THEN ROUND(
                    f.gross_profit / f.total_revenue * 100,
                    4
                )
            ELSE 0
        END

    FROM customer_financial_summary f;

    -- Update operational lifecycle status.
    UPDATE customers c
    SET customer_status = CASE
        WHEN r.frequency = 0 THEN 'acquired'::customer_status
        WHEN ch.churn_status = 'high' THEN 'churned'::customer_status
        WHEN ch.churn_status = 'medium' THEN 'inactive'::customer_status
        ELSE 'active'::customer_status
    END

    FROM customer_rfm r

    JOIN customer_churn ch
        ON ch.customer_id = r.customer_id
        AND ch.job_id = r.job_id

    WHERE r.job_id = v_job_id
      AND c.customer_id = r.customer_id;

    UPDATE analytics_jobs
    SET
        job_status = 'completed',
        completed_at = CURRENT_TIMESTAMP
    WHERE job_id = v_job_id;

EXCEPTION
    WHEN OTHERS THEN
        -- Propagate the error so the transaction rolls back.
        RAISE;
END;
$$;

-- ================================================================
-- 20. SAMPLE MASTER DATA
-- ================================================================

INSERT INTO products (
    product_code,
    product_name,
    category,
    standard_unit_cost
)
VALUES
    ('P001', 'Enterprise Software License', 'Software', 600),
    ('P002', 'Cloud Subscription', 'Cloud', 350),
    ('P003', 'Security Service', 'Security', 180);

INSERT INTO customers (
    external_customer_id,
    customer_name,
    email,
    acquisition_date,
    acquisition_channel,
    acquisition_cost
)
VALUES
    ('C001', 'Customer Alpha', 'alpha@example.com',
     '2025-01-10', 'Enterprise Sales', 100),

    ('C002', 'Customer Beta', 'beta@example.com',
     '2025-03-15', 'Referral', 150),

    ('C003', 'Customer Gamma', 'gamma@example.com',
     '2025-06-20', 'Digital Marketing', 80),

    ('C004', 'Customer Delta', 'delta@example.com',
     '2026-01-05', 'Enterprise Sales', 120),

    ('C005', 'Customer Epsilon', 'epsilon@example.com',
     '2026-07-01', 'Referral', 90),

    ('C006', 'Customer Zeta', 'zeta@example.com',
     '2026-09-01', 'Digital Marketing', 75),

    ('C007', 'Customer Eta', 'eta@example.com',
     '2026-10-01', 'Organic', 60);

-- ================================================================
-- 21. SAMPLE TRANSACTION DATA
-- ================================================================

INSERT INTO customer_transactions (
    external_transaction_id,
    customer_id,
    transaction_date,
    transaction_status
)
SELECT
    sample.external_id,
    c.customer_id,
    sample.transaction_date,
    sample.status

FROM (
    VALUES
        ('T001', 'C001', DATE '2026-10-10', 'completed'),
        ('T002', 'C001', DATE '2026-11-10', 'completed'),
        ('T003', 'C001', DATE '2026-12-01', 'completed'),
        ('T004', 'C002', DATE '2026-11-15', 'completed'),
        ('T005', 'C002', DATE '2026-12-02', 'completed'),
        ('T006', 'C003', DATE '2026-06-10', 'completed'),
        ('T007', 'C003', DATE '2026-07-15', 'completed'),
        ('T008', 'C004', DATE '2026-11-20', 'completed'),
        ('T009', 'C005', DATE '2026-12-05', 'completed'),
        ('T010', 'C006', DATE '2026-10-15', 'completed')
) AS sample(
    external_id,
    external_customer_id,
    transaction_date,
    status
)

JOIN customers c
    ON c.external_customer_id = sample.external_customer_id;

-- ================================================================
-- 22. SAMPLE TRANSACTION DETAILS
-- ================================================================

INSERT INTO transaction_items (
    transaction_id,
    product_id,
    quantity,
    unit_price,
    unit_cost,
    discount_amount
)
SELECT
    t.transaction_id,
    p.product_id,
    sample.quantity,
    sample.unit_price,
    sample.unit_cost,
    sample.discount_amount

FROM (
    VALUES
        ('T001', 'P001', 2::NUMERIC, 600::NUMERIC, 300::NUMERIC, 0::NUMERIC),
        ('T002', 'P002', 3::NUMERIC, 500::NUMERIC, 700::NUMERIC / 3, 0::NUMERIC),
        ('T003', 'P001', 3::NUMERIC, 600::NUMERIC, 850::NUMERIC / 3, 0::NUMERIC),
        ('T004', 'P002', 2::NUMERIC, 450::NUMERIC, 200::NUMERIC, 0::NUMERIC),
        ('T005', 'P002', 2::NUMERIC, 550::NUMERIC, 250::NUMERIC, 0::NUMERIC),
        ('T006', 'P001', 1::NUMERIC, 700::NUMERIC, 350::NUMERIC, 0::NUMERIC),
        ('T007', 'P001', 1::NUMERIC, 800::NUMERIC, 400::NUMERIC, 0::NUMERIC),
        ('T008', 'P002', 1::NUMERIC, 500::NUMERIC, 200::NUMERIC, 0::NUMERIC),
        ('T009', 'P001', 1::NUMERIC, 600::NUMERIC, 250::NUMERIC, 0::NUMERIC),
        ('T010', 'P003', 1::NUMERIC, 450::NUMERIC, 180::NUMERIC, 0::NUMERIC)
) AS sample(
    external_id,
    product_code,
    quantity,
    unit_price,
    unit_cost,
    discount_amount
)

JOIN customer_transactions t
    ON t.external_transaction_id = sample.external_id

JOIN products p
    ON p.product_code = sample.product_code;

-- ================================================================
-- 23. CUSTOMER SERVICE COSTS
-- ================================================================

INSERT INTO customer_service_costs (
    customer_id,
    cost_date,
    cost_category,
    amount,
    description
)
SELECT
    c.customer_id,
    sample.cost_date,
    sample.category,
    sample.amount,
    sample.description

FROM (
    VALUES
        ('C001', DATE '2026-12-01', 'Customer Support', 80::NUMERIC,
         'Enterprise support'),

        ('C001', DATE '2026-12-02', 'Account Management', 120::NUMERIC,
         'Account management'),

        ('C002', DATE '2026-12-02', 'Customer Support', 110::NUMERIC,
         'Support costs'),

        ('C003', DATE '2026-07-15', 'Customer Support', 90::NUMERIC,
         'Support costs'),

        ('C004', DATE '2026-11-20', 'Customer Support', 30::NUMERIC,
         'Support costs'),

        ('C005', DATE '2026-12-05', 'Customer Support', 40::NUMERIC,
         'Support costs'),

        ('C006', DATE '2026-10-15', 'Customer Support', 25::NUMERIC,
         'Support costs')
) AS sample(
    external_id,
    cost_date,
    category,
    amount,
    description
)

JOIN customers c
    ON c.external_customer_id = sample.external_id;

-- ================================================================
-- 24. RUN ANALYTICS IN A TRANSACTION
-- ================================================================

CALL run_customer_analytics(DATE '2026-12-08');

COMMIT;

-- ================================================================
-- 25. RETRIEVAL: CUSTOMER MASTER AND TRANSACTIONS
-- ================================================================

SELECT
    c.external_customer_id,
    c.customer_name,
    t.external_transaction_id,
    t.transaction_date,
    f.revenue,
    f.product_cost

FROM customers c

LEFT JOIN customer_transactions t
    ON t.customer_id = c.customer_id

LEFT JOIN transaction_financials f
    ON f.transaction_id = t.transaction_id

ORDER BY
    c.external_customer_id,
    t.transaction_date;

-- ================================================================
-- 26. RFM SEGMENT REPORT
-- ================================================================

SELECT
    r.segment,
    COUNT(*) AS customer_count,
    ROUND(AVG(r.recency_days), 2) AS average_recency,
    ROUND(AVG(r.frequency), 2) AS average_frequency,
    ROUND(SUM(r.monetary_value), 2) AS total_monetary_value

FROM customer_rfm r

JOIN analytics_jobs j
    ON j.job_id = r.job_id

WHERE j.analysis_date = DATE '2026-12-08'
  AND j.job_status = 'completed'

GROUP BY r.segment

ORDER BY customer_count DESC;

-- ================================================================
-- 27. CHURN RISK REPORT
-- ================================================================

SELECT
    c.external_customer_id,
    c.customer_name,
    ch.churn_probability,
    ch.churn_status,
    r.recency_days,
    r.frequency

FROM customer_churn ch

JOIN customers c
    ON c.customer_id = ch.customer_id

JOIN customer_rfm r
    ON r.customer_id = ch.customer_id
    AND r.job_id = ch.job_id

JOIN analytics_jobs j
    ON j.job_id = ch.job_id

WHERE j.analysis_date = DATE '2026-12-08'

ORDER BY ch.churn_probability DESC;

-- ================================================================
-- 28. CUSTOMER LIFETIME VALUE REPORT
-- ================================================================

SELECT
    c.external_customer_id,
    c.customer_name,
    clv.historical_revenue,
    clv.annual_contribution_margin,
    clv.retention_rate,
    clv.forecast_clv

FROM customer_lifetime_values clv

JOIN customers c
    ON c.customer_id = clv.customer_id

JOIN analytics_jobs j
    ON j.job_id = clv.job_id

WHERE j.analysis_date = DATE '2026-12-08'

ORDER BY clv.forecast_clv DESC;

-- ================================================================
-- 29. CUSTOMER PROFITABILITY REPORT
-- ================================================================

SELECT
    c.external_customer_id,
    c.customer_name,
    p.total_revenue,
    p.product_cost,
    p.service_cost,
    p.acquisition_cost,
    p.gross_profit,
    p.net_profit,
    p.profit_margin

FROM customer_profitability p

JOIN customers c
    ON c.customer_id = p.customer_id

JOIN analytics_jobs j
    ON j.job_id = p.job_id

WHERE j.analysis_date = DATE '2026-12-08'

ORDER BY p.net_profit DESC;

-- ================================================================
-- 30. ACQUISITION COHORT ANALYSIS
-- ================================================================

SELECT
    DATE_TRUNC(
        'month',
        c.acquisition_date
    )::DATE AS acquisition_cohort,

    c.acquisition_channel,

    COUNT(DISTINCT c.customer_id) AS acquired_customers,

    ROUND(
        SUM(p.total_revenue),
        2
    ) AS cohort_revenue,

    ROUND(
        AVG(p.total_revenue),
        2
    ) AS average_revenue_per_customer

FROM customers c

JOIN customer_profitability p
    ON p.customer_id = c.customer_id

JOIN analytics_jobs j
    ON j.job_id = p.job_id

WHERE j.analysis_date = DATE '2026-12-08'

GROUP BY
    DATE_TRUNC('month', c.acquisition_date),
    c.acquisition_channel

ORDER BY acquisition_cohort, c.acquisition_channel;

-- ================================================================
-- 31. RETENTION REPORT
-- ================================================================

SELECT
    COUNT(*) AS total_customers,

    COUNT(*) FILTER (
        WHERE customer_status = 'active'
    ) AS active_customers,

    COUNT(*) FILTER (
        WHERE customer_status = 'inactive'
    ) AS inactive_customers,

    COUNT(*) FILTER (
        WHERE customer_status = 'churned'
    ) AS churned_customers,

    ROUND(
        100.0 * COUNT(*) FILTER (
            WHERE customer_status = 'active'
        ) / NULLIF(COUNT(*), 0),
        2
    ) AS active_customer_percentage

FROM customers;

-- ================================================================
-- 32. CUSTOMER ACQUISITION COST AND PROFITABILITY
-- ================================================================

SELECT
    acquisition_channel,

    COUNT(*) AS customer_count,

    ROUND(AVG(acquisition_cost), 2) AS average_acquisition_cost,

    ROUND(AVG(net_profit), 2) AS average_net_profit,

    ROUND(
        SUM(net_profit) / NULLIF(SUM(acquisition_cost), 0),
        2
    ) AS profit_to_acquisition_cost_ratio

FROM customers c

JOIN customer_profitability p
    ON p.customer_id = c.customer_id

JOIN analytics_jobs j
    ON j.job_id = p.job_id

WHERE j.analysis_date = DATE '2026-12-08'

GROUP BY acquisition_channel

ORDER BY average_net_profit DESC;

-- ================================================================
-- 33. ELIGIBILITY AND DATA VALIDATION
-- ================================================================

-- Customers without completed transactions.
SELECT
    c.external_customer_id,
    c.customer_name

FROM customers c

WHERE NOT EXISTS (
    SELECT 1

    FROM customer_transactions t

    WHERE t.customer_id = c.customer_id
      AND t.transaction_status = 'completed'
);

-- Customers with negative net profitability.
SELECT
    c.external_customer_id,
    p.net_profit

FROM customer_profitability p

JOIN customers c
    ON c.customer_id = p.customer_id

JOIN analytics_jobs j
    ON j.job_id = p.job_id

WHERE j.analysis_date = DATE '2026-12-08'
  AND p.net_profit < 0;

-- Verify that every customer has a complete analytics snapshot.
SELECT
    c.external_customer_id,

    (r.rfm_id IS NOT NULL) AS has_rfm,

    (ch.churn_id IS NOT NULL) AS has_churn,

    (clv.clv_id IS NOT NULL) AS has_clv,

    (p.profitability_id IS NOT NULL) AS has_profitability

FROM customers c

LEFT JOIN customer_rfm r
    ON r.customer_id = c.customer_id
    AND r.job_id = (
        SELECT job_id
        FROM analytics_jobs
        WHERE analysis_date = DATE '2026-12-08'
          AND job_status = 'completed'
        ORDER BY job_id DESC
        LIMIT 1
    )

LEFT JOIN customer_churn ch
    ON ch.customer_id = c.customer_id
    AND ch.job_id = r.job_id

LEFT JOIN customer_lifetime_values clv
    ON clv.customer_id = c.customer_id
    AND clv.job_id = r.job_id

LEFT JOIN customer_profitability p
    ON p.customer_id = c.customer_id
    AND p.job_id = r.job_id

ORDER BY c.external_customer_id;

-- ================================================================
-- 34. AGGREGATE BUSINESS PERFORMANCE
-- ================================================================

SELECT
    COUNT(*) AS analyzed_customers,

    ROUND(SUM(total_revenue), 2) AS total_revenue,

    ROUND(SUM(gross_profit), 2) AS gross_profit,

    ROUND(SUM(net_profit), 2) AS net_profit,

    ROUND(AVG(profit_margin), 2) AS average_profit_margin,

    ROUND(AVG(net_profit), 2) AS average_net_profit

FROM customer_profitability p

JOIN analytics_jobs j
    ON j.job_id = p.job_id

WHERE j.analysis_date = DATE '2026-12-08'
  AND j.job_status = 'completed';

-- ================================================================
-- 35. REUSABLE REPORTING FUNCTION
-- ================================================================

CREATE OR REPLACE FUNCTION get_customer_analytics_report(
    p_analysis_date DATE
)
RETURNS TABLE (
    external_customer_id VARCHAR,
    customer_name VARCHAR,
    segment customer_segment,
    recency_days INTEGER,
    frequency INTEGER,
    revenue NUMERIC,
    net_profit NUMERIC,
    forecast_clv NUMERIC,
    churn_probability NUMERIC,
    churn_status churn_level
)
LANGUAGE sql
STABLE
AS $$
    SELECT
        c.external_customer_id,
        c.customer_name,
        r.segment,
        r.recency_days,
        r.frequency,
        p.total_revenue,
        p.net_profit,
        clv.forecast_clv,
        ch.churn_probability,
        ch.churn_status

    FROM analytics_jobs j

    JOIN customer_rfm r
        ON r.job_id = j.job_id

    JOIN customers c
        ON c.customer_id = r.customer_id

    JOIN customer_profitability p
        ON p.job_id = j.job_id
        AND p.customer_id = c.customer_id

    JOIN customer_lifetime_values clv
        ON clv.job_id = j.job_id
        AND clv.customer_id = c.customer_id

    JOIN customer_churn ch
        ON ch.job_id = j.job_id
        AND ch.customer_id = c.customer_id

    WHERE j.analysis_date = p_analysis_date
      AND j.job_status = 'completed'
    ORDER BY p.net_profit DESC;
$$;

SELECT *
FROM get_customer_analytics_report(DATE '2026-12-08');

-- ================================================================
-- 36. ANALYTICS JOB AUDIT
-- ================================================================

SELECT
    job_id,
    analysis_date,
    job_status,
    started_at,
    completed_at,
    error_message

FROM analytics_jobs

ORDER BY job_id DESC;

-- ================================================================
-- 37. QUERY PERFORMANCE INVESTIGATION
-- ================================================================

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    customer_id,
    transaction_date

FROM customer_transactions

WHERE customer_id = 1

ORDER BY transaction_date DESC;

-- ================================================================
-- 38. FINANCIAL RECONCILIATION
-- ================================================================

DO $$
DECLARE
    v_revenue NUMERIC;
    v_expected NUMERIC := 9550;
BEGIN
    SELECT SUM(total_revenue)
    INTO v_revenue

    FROM customer_profitability p

    JOIN analytics_jobs j
        ON j.job_id = p.job_id

    WHERE j.analysis_date = DATE '2026-12-08'
      AND j.job_status = 'completed';

    IF v_revenue IS DISTINCT FROM v_expected THEN
        RAISE EXCEPTION
            'Revenue reconciliation failed. Expected %, received %',
            v_expected,
            v_revenue;
    END IF;

    RAISE NOTICE
        'Financial reconciliation passed: %',
        v_revenue;
END;
$$;

-- ================================================================
-- 39. EXAMPLE FAILURE VALIDATION
-- Run separately when testing expected constraint failures.
-- ================================================================

-- Duplicate external customer identifiers are rejected.
-- Negative acquisition costs are rejected.
-- Unknown customer references are rejected.
-- Transactions before acquisition are rejected by the trigger.
-- Negative transaction amounts are rejected by CHECK constraints.
-- CLV parameters outside their permitted ranges are rejected.
-- Inactive analytics policies cannot be selected by the procedure.

-- ================================================================
-- END OF CUSTOMER ANALYTICS DATABASE IMPLEMENTATION
-- ================================================================
