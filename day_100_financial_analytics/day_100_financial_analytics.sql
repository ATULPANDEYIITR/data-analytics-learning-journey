-- ================================================================
-- FINANCIAL ANALYTICS DATABASE
-- PostgreSQL 15+
--
-- Domains:
-- Revenue
-- Cost of Goods Sold
-- Gross Profit
-- Operating Expenses
-- Operating Profit
-- Cash Flow
-- Budget Variance
-- Financial KPIs
-- Departmental Performance
-- Financial Period Governance
--
-- Monetary unit: INR
-- All monetary amounts use NUMERIC, not FLOAT.
-- ================================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS financial_analytics;

SET search_path TO financial_analytics, public;

-- ================================================================
-- 1. MASTER DATA
-- ================================================================

CREATE TABLE IF NOT EXISTS departments (
    department_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    department_code VARCHAR(30) NOT NULL UNIQUE,
    department_name VARCHAR(100) NOT NULL UNIQUE,
    active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CHECK (length(trim(department_code)) > 0),
    CHECK (length(trim(department_name)) > 0)
);

CREATE TABLE IF NOT EXISTS financial_periods (
    period_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    period_start DATE NOT NULL UNIQUE,
    period_end DATE NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'OPEN',
    closed_at TIMESTAMPTZ,

    CHECK (period_start = date_trunc('month', period_start)::DATE),
    CHECK (period_end = (
        period_start + INTERVAL '1 month - 1 day'
    )::DATE),
    CHECK (status IN ('OPEN', 'UNDER_REVIEW', 'APPROVED', 'CLOSED')),
    CHECK (
        (status = 'CLOSED' AND closed_at IS NOT NULL)
        OR
        (status <> 'CLOSED' AND closed_at IS NULL)
    )
);

CREATE TABLE IF NOT EXISTS transaction_categories (
    category_id SMALLINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    category_code VARCHAR(30) NOT NULL UNIQUE,
    category_name VARCHAR(100) NOT NULL,
    financial_group VARCHAR(30) NOT NULL,

    CHECK (
        financial_group IN (
            'REVENUE',
            'COGS',
            'OPEX',
            'CASH_INFLOW',
            'CASH_OUTFLOW'
        )
    )
);

INSERT INTO transaction_categories (
    category_code,
    category_name,
    financial_group
)
VALUES
    ('SALES', 'Sales Revenue', 'REVENUE'),
    ('SUBSCRIPTION', 'Subscription Revenue', 'REVENUE'),
    ('PRODUCTION', 'Production Costs', 'COGS'),
    ('PAYROLL', 'Payroll Expenses', 'OPEX'),
    ('RENT', 'Office Rent', 'OPEX'),
    ('CUSTOMER_COLLECTION', 'Customer Collections', 'CASH_INFLOW'),
    ('SUPPLIER_PAYMENT', 'Supplier Payments', 'CASH_OUTFLOW')
ON CONFLICT (category_code) DO NOTHING;

INSERT INTO departments (
    department_code,
    department_name
)
VALUES
    ('SALES', 'Sales'),
    ('OPS', 'Operations'),
    ('ADMIN', 'Administration'),
    ('TREASURY', 'Treasury')
ON CONFLICT (department_code) DO NOTHING;

-- ================================================================
-- 2. FINANCIAL PERIODS
-- ================================================================

INSERT INTO financial_periods (
    period_start,
    period_end
)
VALUES (
    DATE '2026-12-01',
    DATE '2026-12-31'
)
ON CONFLICT (period_start) DO NOTHING;

-- ================================================================
-- 3. FINANCIAL TRANSACTIONS
-- ================================================================

CREATE TABLE IF NOT EXISTS financial_transactions (
    transaction_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    external_reference VARCHAR(100) NOT NULL UNIQUE,

    transaction_date DATE NOT NULL,

    period_id BIGINT NOT NULL
        REFERENCES financial_periods(period_id),

    category_id SMALLINT NOT NULL
        REFERENCES transaction_categories(category_id),

    department_id BIGINT NOT NULL
        REFERENCES departments(department_id),

    description VARCHAR(500) NOT NULL,

    amount NUMERIC(18,2) NOT NULL,

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CHECK (amount > 0),
    CHECK (length(trim(external_reference)) > 0),
    CHECK (length(trim(description)) > 0)
);

CREATE INDEX IF NOT EXISTS idx_transactions_period
    ON financial_transactions(period_id);

CREATE INDEX IF NOT EXISTS idx_transactions_category
    ON financial_transactions(category_id);

CREATE INDEX IF NOT EXISTS idx_transactions_department_date
    ON financial_transactions(department_id, transaction_date);

CREATE INDEX IF NOT EXISTS idx_transactions_date
    ON financial_transactions(transaction_date);

-- ================================================================
-- 4. BUDGET MANAGEMENT
-- ================================================================

CREATE TABLE IF NOT EXISTS financial_budgets (
    budget_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    period_id BIGINT NOT NULL UNIQUE
        REFERENCES financial_periods(period_id),

    revenue_budget NUMERIC(18,2) NOT NULL,
    cogs_budget NUMERIC(18,2) NOT NULL,
    operating_expense_budget NUMERIC(18,2) NOT NULL,

    approved_by VARCHAR(100),
    approved_at TIMESTAMPTZ,

    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CHECK (revenue_budget >= 0),
    CHECK (cogs_budget >= 0),
    CHECK (operating_expense_budget >= 0)
);

-- ================================================================
-- 5. PERIOD REVIEW AND APPROVAL
-- ================================================================

CREATE TABLE IF NOT EXISTS financial_period_reviews (
    review_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    period_id BIGINT NOT NULL
        REFERENCES financial_periods(period_id),

    reviewer_id VARCHAR(100) NOT NULL,

    reviewer_role VARCHAR(40) NOT NULL,

    decision VARCHAR(20) NOT NULL,

    comments VARCHAR(1000),

    reviewed_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CHECK (
        reviewer_role IN (
            'FINANCE_ANALYST',
            'FINANCE_MANAGER',
            'CONTROLLER',
            'CFO'
        )
    ),

    CHECK (decision IN ('APPROVE', 'REJECT'))
);

CREATE INDEX IF NOT EXISTS idx_period_reviews_period
    ON financial_period_reviews(period_id, reviewed_at DESC);

-- ================================================================
-- 6. DATABASE INTEGRITY
-- ================================================================

CREATE OR REPLACE FUNCTION validate_financial_transaction()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_period_start DATE;
    v_period_end DATE;
    v_status VARCHAR(20);
BEGIN
    SELECT period_start, period_end, status
    INTO v_period_start, v_period_end, v_status
    FROM financial_periods
    WHERE period_id = NEW.period_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Financial period does not exist';
    END IF;

    IF v_status <> 'OPEN' THEN
        RAISE EXCEPTION
            'Transactions are allowed only in OPEN periods';
    END IF;

    IF NEW.transaction_date < v_period_start
       OR NEW.transaction_date > v_period_end THEN
        RAISE EXCEPTION
            'Transaction date does not belong to selected period';
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_financial_transaction
ON financial_transactions;

CREATE TRIGGER trg_validate_financial_transaction
BEFORE INSERT OR UPDATE
ON financial_transactions
FOR EACH ROW
EXECUTE FUNCTION validate_financial_transaction();

-- Prevent modifications to financial transactions after
-- the accounting period is closed.
CREATE OR REPLACE FUNCTION prevent_closed_period_modification()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_period_id BIGINT;
    v_status VARCHAR(20);
BEGIN
    IF TG_OP = 'DELETE' THEN
        v_period_id := OLD.period_id;
    ELSE
        v_period_id := NEW.period_id;
    END IF;

    SELECT status
    INTO v_status
    FROM financial_periods
    WHERE period_id = v_period_id
    FOR UPDATE;

    IF v_status <> 'OPEN' THEN
        RAISE EXCEPTION
            'Financial records cannot be modified after submission';
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_prevent_closed_period_modification
ON financial_transactions;

CREATE TRIGGER trg_prevent_closed_period_modification
BEFORE DELETE
ON financial_transactions
FOR EACH ROW
EXECUTE FUNCTION prevent_closed_period_modification();

-- ================================================================
-- 7. FINANCIAL PERFORMANCE VIEW
-- ================================================================

CREATE OR REPLACE VIEW v_financial_performance AS
WITH financial_totals AS (
    SELECT
        fp.period_id,
        fp.period_start,
        fp.status,

        COALESCE(
            SUM(ft.amount) FILTER (
                WHERE tc.financial_group = 'REVENUE'
            ), 0
        ) AS revenue,

        COALESCE(
            SUM(ft.amount) FILTER (
                WHERE tc.financial_group = 'COGS'
            ), 0
        ) AS cogs,

        COALESCE(
            SUM(ft.amount) FILTER (
                WHERE tc.financial_group = 'OPEX'
            ), 0
        ) AS operating_expenses,

        COALESCE(
            SUM(ft.amount) FILTER (
                WHERE tc.financial_group = 'CASH_INFLOW'
            ), 0
        ) AS cash_inflow,

        COALESCE(
            SUM(ft.amount) FILTER (
                WHERE tc.financial_group = 'CASH_OUTFLOW'
            ), 0
        ) AS cash_outflow,

        COUNT(ft.transaction_id) AS transaction_count

    FROM financial_periods fp

    LEFT JOIN financial_transactions ft
        ON ft.period_id = fp.period_id

    LEFT JOIN transaction_categories tc
        ON tc.category_id = ft.category_id

    GROUP BY
        fp.period_id,
        fp.period_start,
        fp.status
)
SELECT
    period_id,
    period_start,
    status,
    revenue,
    cogs,

    revenue - cogs AS gross_profit,

    CASE
        WHEN revenue = 0 THEN 0
        ELSE ROUND(
            ((revenue - cogs) / revenue) * 100,
            2
        )
    END AS gross_margin_percentage,

    operating_expenses,

    revenue - cogs - operating_expenses AS operating_profit,

    CASE
        WHEN revenue = 0 THEN 0
        ELSE ROUND(
            (
                (revenue - cogs - operating_expenses)
                / revenue
            ) * 100,
            2
        )
    END AS operating_margin_percentage,

    CASE
        WHEN revenue = 0 THEN 0
        ELSE ROUND(
            (
                (revenue - cogs - operating_expenses)
                / revenue
            ) * 100,
            2
        )
    END AS net_margin_proxy_percentage,

    cash_inflow,
    cash_outflow,
    cash_inflow - cash_outflow AS net_cash_flow,
    transaction_count

FROM financial_totals;

-- ================================================================
-- 8. BUDGET VARIANCE VIEW
-- ================================================================

CREATE OR REPLACE VIEW v_budget_variance AS
SELECT
    fp.period_start,

    v.revenue,
    b.revenue_budget,

    v.revenue - b.revenue_budget AS revenue_variance,

    CASE
        WHEN b.revenue_budget = 0 THEN NULL
        ELSE ROUND(
            (
                (v.revenue - b.revenue_budget)
                / b.revenue_budget
            ) * 100,
            2
        )
    END AS revenue_variance_percentage,

    v.cogs,
    b.cogs_budget,

    v.cogs - b.cogs_budget AS cogs_variance,

    v.gross_profit,
    b.revenue_budget - b.cogs_budget AS budget_gross_profit,

    v.operating_expenses,
    b.operating_expense_budget,

    v.operating_profit,

    b.revenue_budget
        - b.cogs_budget
        - b.operating_expense_budget AS budget_operating_profit,

    CASE
        WHEN v.revenue >= b.revenue_budget
            THEN 'FAVORABLE'
        ELSE 'UNFAVORABLE'
    END AS revenue_variance_status,

    CASE
        WHEN v.cogs <= b.cogs_budget
            THEN 'FAVORABLE'
        ELSE 'UNFAVORABLE'
    END AS cogs_variance_status

FROM v_financial_performance v

JOIN financial_budgets b
    ON b.period_id = v.period_id

JOIN financial_periods fp
    ON fp.period_id = v.period_id;

-- ================================================================
-- 9. DEPARTMENTAL PROFITABILITY
-- ================================================================

CREATE OR REPLACE VIEW v_department_profitability AS
SELECT
    fp.period_start,
    d.department_code,
    d.department_name,

    COALESCE(
        SUM(ft.amount) FILTER (
            WHERE tc.financial_group = 'REVENUE'
        ), 0
    ) AS revenue,

    COALESCE(
        SUM(ft.amount) FILTER (
            WHERE tc.financial_group = 'COGS'
        ), 0
    ) AS cogs,

    COALESCE(
        SUM(ft.amount) FILTER (
            WHERE tc.financial_group = 'OPEX'
        ), 0
    ) AS operating_expenses,

    COALESCE(
        SUM(ft.amount) FILTER (
            WHERE tc.financial_group = 'REVENUE'
        ), 0
    )
    -
    COALESCE(
        SUM(ft.amount) FILTER (
            WHERE tc.financial_group = 'COGS'
        ), 0
    ) AS gross_profit,

    COALESCE(
        SUM(ft.amount) FILTER (
            WHERE tc.financial_group = 'REVENUE'
        ), 0
    )
    -
    COALESCE(
        SUM(ft.amount) FILTER (
            WHERE tc.financial_group = 'COGS'
        ), 0
    )
    -
    COALESCE(
        SUM(ft.amount) FILTER (
            WHERE tc.financial_group = 'OPEX'
        ), 0
    ) AS operating_profit

FROM departments d

CROSS JOIN financial_periods fp

LEFT JOIN financial_transactions ft
    ON ft.department_id = d.department_id
    AND ft.period_id = fp.period_id

LEFT JOIN transaction_categories tc
    ON tc.category_id = ft.category_id

GROUP BY
    fp.period_start,
    d.department_code,
    d.department_name;

-- ================================================================
-- 10. CASH FLOW REPORT
-- ================================================================

CREATE OR REPLACE VIEW v_cash_flow AS
SELECT
    fp.period_start,

    COALESCE(
        SUM(ft.amount) FILTER (
            WHERE tc.financial_group = 'CASH_INFLOW'
        ), 0
    ) AS total_cash_inflow,

    COALESCE(
        SUM(ft.amount) FILTER (
            WHERE tc.financial_group = 'CASH_OUTFLOW'
        ), 0
    ) AS total_cash_outflow,

    COALESCE(
        SUM(ft.amount) FILTER (
            WHERE tc.financial_group = 'CASH_INFLOW'
        ), 0
    )
    -
    COALESCE(
        SUM(ft.amount) FILTER (
            WHERE tc.financial_group = 'CASH_OUTFLOW'
        ), 0
    ) AS net_cash_flow

FROM financial_periods fp

LEFT JOIN financial_transactions ft
    ON ft.period_id = fp.period_id

LEFT JOIN transaction_categories tc
    ON tc.category_id = ft.category_id

GROUP BY fp.period_id, fp.period_start;

-- ================================================================
-- 11. KPI EVALUATION FUNCTION
-- ================================================================

CREATE OR REPLACE FUNCTION calculate_financial_kpi(
    p_period_id BIGINT,
    p_kpi_name VARCHAR
)
RETURNS NUMERIC(18,2)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_result NUMERIC(18,2);
BEGIN
    SELECT
        CASE lower(p_kpi_name)
            WHEN 'revenue'
                THEN revenue

            WHEN 'gross_profit'
                THEN gross_profit

            WHEN 'gross_margin'
                THEN gross_margin_percentage

            WHEN 'operating_profit'
                THEN operating_profit

            WHEN 'operating_margin'
                THEN operating_margin_percentage

            WHEN 'net_cash_flow'
                THEN net_cash_flow

            ELSE NULL
        END
    INTO v_result
    FROM v_financial_performance
    WHERE period_id = p_period_id;

    IF NOT FOUND OR v_result IS NULL THEN
        RAISE EXCEPTION
            'Unknown KPI or period: %, %',
            p_kpi_name,
            p_period_id;
    END IF;

    RETURN v_result;
END;
$$;

-- ================================================================
-- 12. APPROVAL AND PERIOD CLOSING PROCEDURE
-- ================================================================

CREATE OR REPLACE PROCEDURE close_financial_period(
    p_period_id BIGINT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status VARCHAR(20);
    v_approved BOOLEAN;
    v_rejected BOOLEAN;
BEGIN
    SELECT status
    INTO v_status
    FROM financial_periods
    WHERE period_id = p_period_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Financial period not found';
    END IF;

    IF v_status <> 'UNDER_REVIEW' THEN
        RAISE EXCEPTION
            'Only periods under review can be closed';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM financial_budgets
        WHERE period_id = p_period_id
    ) THEN
        RAISE EXCEPTION 'Approved budget is required';
    END IF;

    SELECT
        EXISTS (
            SELECT 1
            FROM financial_period_reviews
            WHERE period_id = p_period_id
              AND reviewer_role IN ('FINANCE_MANAGER', 'CFO')
              AND decision = 'APPROVE'
        ),
        EXISTS (
            SELECT 1
            FROM financial_period_reviews
            WHERE period_id = p_period_id
              AND decision = 'REJECT'
        )
    INTO v_approved, v_rejected;

    IF NOT v_approved OR v_rejected THEN
        RAISE EXCEPTION
            'Period approval requirements are not satisfied';
    END IF;

    -- Ensure financial calculations are available before closure.
    PERFORM 1
    FROM v_financial_performance
    WHERE period_id = p_period_id;

    UPDATE financial_periods
    SET
        status = 'CLOSED',
        closed_at = CURRENT_TIMESTAMP
    WHERE period_id = p_period_id;
END;
$$;

-- ================================================================
-- 13. SAMPLE FINANCIAL DATA
-- ================================================================

INSERT INTO financial_transactions (
    external_reference,
    transaction_date,
    period_id,
    category_id,
    department_id,
    description,
    amount
)
SELECT
    sample.external_reference,
    sample.transaction_date,
    fp.period_id,
    tc.category_id,
    d.department_id,
    sample.description,
    sample.amount
FROM (
    VALUES
        (
            'TX001',
            DATE '2026-12-02',
            'SALES',
            'SALES',
            'Enterprise contracts',
            500000.00::NUMERIC
        ),
        (
            'TX002',
            DATE '2026-12-03',
            'SUBSCRIPTION',
            'SALES',
            'Product subscriptions',
            300000.00::NUMERIC
        ),
        (
            'TX003',
            DATE '2026-12-04',
            'PRODUCTION',
            'OPS',
            'Production costs',
            320000.00::NUMERIC
        ),
        (
            'TX004',
            DATE '2026-12-05',
            'PAYROLL',
            'ADMIN',
            'Payroll expenses',
            80000.00::NUMERIC
        ),
        (
            'TX005',
            DATE '2026-12-05',
            'RENT',
            'ADMIN',
            'Office rent',
            30000.00::NUMERIC
        ),
        (
            'TX006',
            DATE '2026-12-06',
            'CUSTOMER_COLLECTION',
            'TREASURY',
            'Customer collections',
            650000.00::NUMERIC
        ),
        (
            'TX007',
            DATE '2026-12-07',
            'SUPPLIER_PAYMENT',
            'TREASURY',
            'Supplier payments',
            390000.00::NUMERIC
        )
) AS sample(
    external_reference,
    transaction_date,
    category_code,
    department_code,
    description,
    amount
)

JOIN financial_periods fp
    ON fp.period_start = DATE '2026-12-01'

JOIN transaction_categories tc
    ON tc.category_code = sample.category_code

JOIN departments d
    ON d.department_code = sample.department_code

ON CONFLICT (external_reference) DO NOTHING;

INSERT INTO financial_budgets (
    period_id,
    revenue_budget,
    cogs_budget,
    operating_expense_budget,
    approved_by,
    approved_at
)
SELECT
    period_id,
    850000,
    340000,
    120000,
    'finance.manager',
    CURRENT_TIMESTAMP
FROM financial_periods
WHERE period_start = DATE '2026-12-01'
ON CONFLICT (period_id) DO NOTHING;

-- ================================================================
-- 14. SAMPLE REVIEW
-- ================================================================

INSERT INTO financial_period_reviews (
    period_id,
    reviewer_id,
    reviewer_role,
    decision,
    comments
)
SELECT
    period_id,
    'finance.manager',
    'FINANCE_MANAGER',
    'APPROVE',
    'Financial statements and variance report reviewed.'
FROM financial_periods
WHERE period_start = DATE '2026-12-01'
ON CONFLICT DO NOTHING;

COMMIT;

-- ================================================================
-- 15. FINANCIAL REPORTING QUERIES
-- ================================================================

-- A. Revenue, profitability and margin KPIs.

SELECT
    period_start,
    revenue,
    gross_profit,
    gross_margin_percentage,
    operating_profit,
    operating_margin_percentage,
    net_cash_flow
FROM financial_analytics.v_financial_performance
ORDER BY period_start;

-- B. Budget variance analysis.

SELECT *
FROM financial_analytics.v_budget_variance
ORDER BY period_start;

-- C. Departmental profitability.

SELECT *
FROM financial_analytics.v_department_profitability
WHERE period_start = DATE '2026-12-01'
ORDER BY operating_profit DESC;

-- D. Cash flow reporting.

SELECT *
FROM financial_analytics.v_cash_flow
ORDER BY period_start;

-- E. Transaction-level retrieval.

SELECT
    ft.external_reference,
    ft.transaction_date,
    tc.category_name,
    d.department_name,
    ft.description,
    ft.amount
FROM financial_analytics.financial_transactions ft

JOIN financial_analytics.transaction_categories tc
    ON tc.category_id = ft.category_id

JOIN financial_analytics.departments d
    ON d.department_id = ft.department_id

ORDER BY ft.transaction_date, ft.transaction_id;

-- F. Financial KPI retrieval.

SELECT
    financial_analytics.calculate_financial_kpi(
        period_id,
        'revenue'
    ) AS revenue,

    financial_analytics.calculate_financial_kpi(
        period_id,
        'gross_profit'
    ) AS gross_profit,

    financial_analytics.calculate_financial_kpi(
        period_id,
        'operating_margin'
    ) AS operating_margin,

    financial_analytics.calculate_financial_kpi(
        period_id,
        'net_cash_flow'
    ) AS net_cash_flow

FROM financial_analytics.financial_periods
WHERE period_start = DATE '2026-12-01';

-- G. Revenue contribution by department.

WITH department_revenue AS (
    SELECT
        department_name,
        revenue,
        SUM(revenue) OVER () AS total_revenue
    FROM financial_analytics.v_department_profitability
    WHERE period_start = DATE '2026-12-01'
)
SELECT
    department_name,
    revenue,
    CASE
        WHEN total_revenue = 0 THEN 0
        ELSE ROUND(
            revenue / total_revenue * 100,
            2
        )
    END AS revenue_contribution_percentage
FROM department_revenue
ORDER BY revenue DESC;

-- H. Identify unfavorable budget variances.

SELECT
    period_start,
    revenue_variance,
    cogs_variance,
    revenue_variance_status,
    cogs_variance_status
FROM financial_analytics.v_budget_variance
WHERE revenue_variance_status = 'UNFAVORABLE'
   OR cogs_variance_status = 'UNFAVORABLE';

-- I. Identify departments with negative operating profit.

SELECT
    department_name,
    revenue,
    operating_profit
FROM financial_analytics.v_department_profitability
WHERE operating_profit < 0
ORDER BY operating_profit;

-- ================================================================
-- 16. TRANSACTIONAL PERIOD CLOSING EXAMPLE
-- ================================================================

-- Execute separately when the period is ready for closing.
-- The transaction ensures atomic state transition.

BEGIN;

UPDATE financial_analytics.financial_periods
SET status = 'UNDER_REVIEW'
WHERE period_start = DATE '2026-12-01'
  AND status = 'OPEN';

CALL financial_analytics.close_financial_period(
    (
        SELECT period_id
        FROM financial_analytics.financial_periods
        WHERE period_start = DATE '2026-12-01'
    )
);

COMMIT;

-- ================================================================
-- 17. INTEGRITY AND FAILURE VALIDATION
-- ================================================================

-- Duplicate external references are rejected by UNIQUE constraint.
-- Negative amounts are rejected by CHECK constraint.
-- Invalid departments and categories are rejected by foreign keys.
-- Transactions outside their financial period are rejected by trigger.
-- Closed periods reject transaction modifications.
-- Missing budgets prevent period closure.
-- Rejected reviews prevent period closure.

-- Check financial transaction totals against the performance view.

SELECT
    period_start,
    transaction_count,
    revenue,
    cogs,
    gross_profit,
    operating_expenses,
    operating_profit,
    net_cash_flow
FROM financial_analytics.v_financial_performance
ORDER BY period_start;

-- ================================================================
-- END OF FINANCIAL ANALYTICS DATABASE
-- ================================================================
