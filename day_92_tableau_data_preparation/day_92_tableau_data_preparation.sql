/*
 * TABLEAU DATA PREPARATION
 *
 * PostgreSQL relational model:
 * - Data connections
 * - Source metadata and columns
 * - Physical joins
 * - Logical relationships
 * - Unions
 * - Extracts and refresh history
 * - Calculated fields
 * - Data quality checks
 * - Preparation workflow
 *
 * Compatible with PostgreSQL 14+
 *
 * Run in a dedicated database.
 */

BEGIN;

CREATE SCHEMA IF NOT EXISTS tableau_prep;

SET search_path TO tableau_prep, public;

-- =========================================================
-- 1. ENUM TYPES
-- =========================================================

CREATE TYPE connection_mode AS ENUM (
    'LIVE',
    'EXTRACT'
);

CREATE TYPE source_status AS ENUM (
    'CONNECTED',
    'DISCONNECTED',
    'FAILED'
);

CREATE TYPE join_type AS ENUM (
    'INNER',
    'LEFT',
    'RIGHT',
    'FULL'
);

CREATE TYPE extract_status AS ENUM (
    'CREATED',
    'REFRESHED',
    'FAILED'
);

CREATE TYPE workflow_status AS ENUM (
    'INITIALIZED',
    'CONNECTED',
    'PREPARED',
    'VALIDATED',
    'EXTRACTED',
    'FAILED'
);

CREATE TYPE calculation_type AS ENUM (
    'ROW_LEVEL',
    'AGGREGATE',
    'TABLE_CALCULATION'
);

-- =========================================================
-- 2. DATA SOURCES AND CONNECTIONS
-- =========================================================

CREATE TABLE data_sources (
    source_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    source_name VARCHAR(150) NOT NULL UNIQUE,
    source_type VARCHAR(50) NOT NULL,
    connection_mode connection_mode NOT NULL,
    connection_status source_status NOT NULL
        DEFAULT 'CONNECTED',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_connected_at TIMESTAMPTZ,
    CONSTRAINT valid_source_type CHECK (
        source_type IN (
            'POSTGRESQL',
            'CSV',
            'EXCEL',
            'JSON',
            'OTHER'
        )
    )
);

CREATE TABLE source_columns (
    column_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    source_id BIGINT NOT NULL
        REFERENCES data_sources(source_id)
        ON DELETE CASCADE,
    column_name VARCHAR(150) NOT NULL,
    data_type VARCHAR(50) NOT NULL,
    is_nullable BOOLEAN NOT NULL DEFAULT TRUE,
    is_key BOOLEAN NOT NULL DEFAULT FALSE,
    UNIQUE(source_id, column_name)
);

-- =========================================================
-- 3. SAMPLE BUSINESS TABLES
-- =========================================================

CREATE TABLE customers (
    customer_id INTEGER PRIMARY KEY,
    customer_name VARCHAR(100) NOT NULL,
    region VARCHAR(50) NOT NULL
);

CREATE TABLE sales_2025 (
    order_id INTEGER PRIMARY KEY,
    customer_id INTEGER NOT NULL,
    sales NUMERIC(14,2) NOT NULL CHECK (sales >= 0),
    quantity INTEGER NOT NULL CHECK (quantity >= 0),
    order_date DATE NOT NULL
);

CREATE TABLE sales_2026 (
    order_id INTEGER PRIMARY KEY,
    customer_id INTEGER NOT NULL,
    sales NUMERIC(14,2) NOT NULL CHECK (sales >= 0),
    quantity INTEGER NOT NULL CHECK (quantity >= 0),
    order_date DATE NOT NULL
);

CREATE INDEX idx_sales_2025_customer
    ON sales_2025(customer_id);

CREATE INDEX idx_sales_2026_customer
    ON sales_2026(customer_id);

CREATE INDEX idx_sales_2025_date
    ON sales_2025(order_date);

CREATE INDEX idx_sales_2026_date
    ON sales_2026(order_date);

-- =========================================================
-- 4. RELATIONSHIP METADATA
-- =========================================================

CREATE TABLE data_relationships (
    relationship_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    left_source_id BIGINT NOT NULL
        REFERENCES data_sources(source_id),
    right_source_id BIGINT NOT NULL
        REFERENCES data_sources(source_id),
    left_key VARCHAR(150) NOT NULL,
    right_key VARCHAR(150) NOT NULL,
    cardinality VARCHAR(20) NOT NULL,
    referential_integrity VARCHAR(30) NOT NULL
        DEFAULT 'SOME_MATCH',
    created_at TIMESTAMPTZ DEFAULT NOW(),

    CONSTRAINT valid_cardinality CHECK (
        cardinality IN (
            'ONE_TO_ONE',
            'ONE_TO_MANY',
            'MANY_TO_ONE',
            'MANY_TO_MANY'
        )
    ),

    CONSTRAINT valid_referential_integrity CHECK (
        referential_integrity IN (
            'ALL_MATCH',
            'SOME_MATCH',
            'NO_MATCH'
        )
    ),

    CONSTRAINT different_sources CHECK (
        left_source_id <> right_source_id
    )
);

-- =========================================================
-- 5. PHYSICAL JOIN CONFIGURATION
-- =========================================================

CREATE TABLE join_definitions (
    join_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    left_source_id BIGINT NOT NULL
        REFERENCES data_sources(source_id),
    right_source_id BIGINT NOT NULL
        REFERENCES data_sources(source_id),
    left_key VARCHAR(150) NOT NULL,
    right_key VARCHAR(150) NOT NULL,
    join_operation join_type NOT NULL,
    description TEXT,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- =========================================================
-- 6. UNION CONFIGURATION
-- =========================================================

CREATE TABLE union_definitions (
    union_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    union_name VARCHAR(150) NOT NULL UNIQUE,
    strict_schema BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE TABLE union_members (
    union_id BIGINT NOT NULL
        REFERENCES union_definitions(union_id)
        ON DELETE CASCADE,
    source_id BIGINT NOT NULL
        REFERENCES data_sources(source_id),
    sequence_number INTEGER NOT NULL CHECK (
        sequence_number > 0
    ),
    PRIMARY KEY(union_id, source_id),
    UNIQUE(union_id, sequence_number)
);

-- =========================================================
-- 7. EXTRACT MANAGEMENT
-- =========================================================

CREATE TABLE extracts (
    extract_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    extract_name VARCHAR(150) NOT NULL UNIQUE,
    source_id BIGINT NOT NULL
        REFERENCES data_sources(source_id),
    extract_status extract_status NOT NULL DEFAULT 'CREATED',
    row_count BIGINT NOT NULL DEFAULT 0 CHECK(row_count >= 0),
    storage_location TEXT NOT NULL,
    generated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    refreshed_at TIMESTAMPTZ
);

CREATE TABLE extract_refresh_history (
    refresh_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    extract_id BIGINT NOT NULL
        REFERENCES extracts(extract_id)
        ON DELETE CASCADE,
    refresh_status extract_status NOT NULL,
    previous_row_count BIGINT NOT NULL DEFAULT 0,
    new_row_count BIGINT NOT NULL DEFAULT 0,
    started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    completed_at TIMESTAMPTZ,
    error_message TEXT
);

CREATE INDEX idx_extract_refresh_history
    ON extract_refresh_history(extract_id, started_at DESC);

-- =========================================================
-- 8. CALCULATED FIELDS
-- =========================================================

CREATE TABLE calculated_fields (
    calculation_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    source_id BIGINT NOT NULL
        REFERENCES data_sources(source_id),
    field_name VARCHAR(150) NOT NULL,
    expression_text TEXT NOT NULL,
    calculation_category calculation_type NOT NULL,
    result_type VARCHAR(50) NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(source_id, field_name)
);

-- =========================================================
-- 9. WORKFLOW AND DATA QUALITY
-- =========================================================

CREATE TABLE preparation_workflows (
    workflow_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    workflow_name VARCHAR(150) NOT NULL,
    workflow_status workflow_status NOT NULL
        DEFAULT 'INITIALIZED',
    started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    completed_at TIMESTAMPTZ,
    error_message TEXT
);

CREATE TABLE data_quality_results (
    quality_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    workflow_id BIGINT NOT NULL
        REFERENCES preparation_workflows(workflow_id)
        ON DELETE CASCADE,
    check_name VARCHAR(150) NOT NULL,
    passed BOOLEAN NOT NULL,
    records_checked BIGINT NOT NULL CHECK(records_checked >= 0),
    failed_records BIGINT NOT NULL CHECK(failed_records >= 0),
    details JSONB NOT NULL DEFAULT '{}'::JSONB,
    checked_at TIMESTAMPTZ DEFAULT NOW(),

    CONSTRAINT valid_quality_counts CHECK (
        failed_records <= records_checked
    )
);

CREATE INDEX idx_quality_workflow
    ON data_quality_results(workflow_id, checked_at DESC);

-- =========================================================
-- 10. TRIGGER: EXTRACT REFRESH HISTORY
-- =========================================================

CREATE OR REPLACE FUNCTION record_extract_refresh()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.row_count <> OLD.row_count
       OR NEW.extract_status <> OLD.extract_status THEN

        INSERT INTO extract_refresh_history (
            extract_id,
            refresh_status,
            previous_row_count,
            new_row_count,
            completed_at
        )
        VALUES (
            NEW.extract_id,
            NEW.extract_status,
            OLD.row_count,
            NEW.row_count,
            NOW()
        );
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_extract_refresh_history
AFTER UPDATE ON extracts
FOR EACH ROW
EXECUTE FUNCTION record_extract_refresh();

-- =========================================================
-- 11. TRIGGER: WORKFLOW STATE VALIDATION
-- =========================================================

CREATE OR REPLACE FUNCTION validate_workflow_transition()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.workflow_status = OLD.workflow_status THEN
        RETURN NEW;
    END IF;

    IF NOT (
        (OLD.workflow_status = 'INITIALIZED'
            AND NEW.workflow_status IN ('CONNECTED', 'FAILED'))
        OR
        (OLD.workflow_status = 'CONNECTED'
            AND NEW.workflow_status IN ('PREPARED', 'FAILED'))
        OR
        (OLD.workflow_status = 'PREPARED'
            AND NEW.workflow_status IN ('VALIDATED', 'FAILED'))
        OR
        (OLD.workflow_status = 'VALIDATED'
            AND NEW.workflow_status IN ('EXTRACTED', 'FAILED'))
    ) THEN
        RAISE EXCEPTION
            'Invalid workflow transition: % -> %',
            OLD.workflow_status,
            NEW.workflow_status;
    END IF;

    IF NEW.workflow_status IN ('EXTRACTED', 'FAILED') THEN
        NEW.completed_at = NOW();
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_workflow_transition
BEFORE UPDATE OF workflow_status ON preparation_workflows
FOR EACH ROW
EXECUTE FUNCTION validate_workflow_transition();

-- =========================================================
-- 12. SAMPLE CONNECTIONS
-- =========================================================

INSERT INTO data_sources (
    source_name,
    source_type,
    connection_mode,
    connection_status,
    last_connected_at
)
VALUES
    ('customers', 'POSTGRESQL', 'LIVE', 'CONNECTED', NOW()),
    ('sales_2025', 'CSV', 'LIVE', 'CONNECTED', NOW()),
    ('sales_2026', 'CSV', 'EXTRACT', 'CONNECTED', NOW());

INSERT INTO source_columns (
    source_id,
    column_name,
    data_type,
    is_nullable,
    is_key
)
SELECT
    source_id,
    column_name,
    data_type,
    is_nullable,
    is_key
FROM (
    SELECT
        source_name,
        'customer_id' AS column_name,
        'INTEGER' AS data_type,
        FALSE AS is_nullable,
        TRUE AS is_key
    FROM data_sources
    WHERE source_name = 'customers'

    UNION ALL

    SELECT
        source_name,
        'customer_name',
        'VARCHAR',
        FALSE,
        FALSE
    FROM data_sources
    WHERE source_name = 'customers'

    UNION ALL

    SELECT
        source_name,
        'region',
        'VARCHAR',
        FALSE,
        FALSE
    FROM data_sources
    WHERE source_name = 'customers'

    UNION ALL

    SELECT
        source_name,
        'order_id',
        'INTEGER',
        FALSE,
        TRUE
    FROM data_sources
    WHERE source_name IN ('sales_2025', 'sales_2026')

    UNION ALL

    SELECT
        source_name,
        'sales',
        'NUMERIC',
        FALSE,
        FALSE
    FROM data_sources
    WHERE source_name IN ('sales_2025', 'sales_2026')
) AS column_definitions
JOIN data_sources USING(source_name);

-- =========================================================
-- 13. SAMPLE BUSINESS RECORDS
-- =========================================================

INSERT INTO customers VALUES
    (1, 'Aarav', 'North'),
    (2, 'Diya', 'South'),
    (3, 'Kabir', 'West'),
    (4, 'Meera', 'East');

INSERT INTO sales_2025 VALUES
    (101, 1, 12000.00, 3, '2025-01-10'),
    (102, 2, 8500.00, 2, '2025-02-15'),
    (103, 1, 5000.00, 1, '2025-03-20');

INSERT INTO sales_2026 VALUES
    (201, 3, 18000.00, 4, '2026-01-05'),
    (202, 2, 9000.00, 3, '2026-02-12'),
    (203, 5, 7000.00, 2, '2026-03-18');

-- =========================================================
-- 14. RELATIONSHIP CONFIGURATION
-- =========================================================

INSERT INTO data_relationships (
    left_source_id,
    right_source_id,
    left_key,
    right_key,
    cardinality,
    referential_integrity
)
SELECT
    l.source_id,
    r.source_id,
    'customer_id',
    'customer_id',
    'MANY_TO_ONE',
    'SOME_MATCH'
FROM data_sources l
CROSS JOIN data_sources r
WHERE l.source_name = 'sales_2025'
  AND r.source_name = 'customers';

-- =========================================================
-- 15. PHYSICAL JOIN CONFIGURATION
-- =========================================================

INSERT INTO join_definitions (
    left_source_id,
    right_source_id,
    left_key,
    right_key,
    join_operation,
    description
)
SELECT
    l.source_id,
    r.source_id,
    'customer_id',
    'customer_id',
    'LEFT',
    'Preserve sales even when customer details are unavailable.'
FROM data_sources l
CROSS JOIN data_sources r
WHERE l.source_name = 'sales_2025'
  AND r.source_name = 'customers';

-- =========================================================
-- 16. UNION CONFIGURATION
-- =========================================================

INSERT INTO union_definitions (
    union_name,
    strict_schema
)
VALUES ('all_sales', TRUE);

INSERT INTO union_members (
    union_id,
    source_id,
    sequence_number
)
SELECT
    u.union_id,
    s.source_id,
    CASE s.source_name
        WHEN 'sales_2025' THEN 1
        WHEN 'sales_2026' THEN 2
    END
FROM union_definitions u
CROSS JOIN data_sources s
WHERE u.union_name = 'all_sales'
  AND s.source_name IN ('sales_2025', 'sales_2026');

-- =========================================================
-- 17. CALCULATED FIELD DEFINITIONS
-- =========================================================

INSERT INTO calculated_fields (
    source_id,
    field_name,
    expression_text,
    calculation_category,
    result_type
)
SELECT
    source_id,
    'sales_per_unit',
    'sales / NULLIF(quantity, 0)',
    'ROW_LEVEL',
    'NUMERIC'
FROM data_sources
WHERE source_name IN ('sales_2025', 'sales_2026');

INSERT INTO calculated_fields (
    source_id,
    field_name,
    expression_text,
    calculation_category,
    result_type
)
SELECT
    source_id,
    'sales_category',
    'CASE WHEN sales >= 10000 THEN High ELSE Standard END',
    'ROW_LEVEL',
    'VARCHAR'
FROM data_sources
WHERE source_name IN ('sales_2025', 'sales_2026');

-- =========================================================
-- 18. REUSABLE UNION VIEW
-- =========================================================

CREATE OR REPLACE VIEW v_all_sales AS
SELECT
    order_id,
    customer_id,
    sales,
    quantity,
    order_date,
    2025 AS sales_year
FROM sales_2025

UNION ALL

SELECT
    order_id,
    customer_id,
    sales,
    quantity,
    order_date,
    2026 AS sales_year
FROM sales_2026;

-- =========================================================
-- 19. PHYSICAL JOIN VIEW
-- =========================================================

CREATE OR REPLACE VIEW v_sales_with_customers AS
SELECT
    s.order_id,
    s.customer_id,
    c.customer_name,
    c.region,
    s.sales,
    s.quantity,
    s.order_date
FROM v_all_sales s
LEFT JOIN customers c
    ON s.customer_id = c.customer_id;

-- =========================================================
-- 20. CALCULATED FIELDS VIEW
-- =========================================================

CREATE OR REPLACE VIEW v_calculated_sales AS
SELECT
    order_id,
    customer_id,
    customer_name,
    region,
    sales,
    quantity,
    order_date,
    sales_year,

    sales / NULLIF(quantity, 0) AS sales_per_unit,

    CASE
        WHEN sales >= 10000 THEN 'High'
        WHEN sales >= 8000 THEN 'Medium'
        ELSE 'Standard'
    END AS sales_category,

    EXTRACT(YEAR FROM order_date)::INTEGER AS order_year

FROM v_sales_with_customers
JOIN v_all_sales USING (
    order_id,
    customer_id,
    sales,
    quantity,
    order_date
);

-- =========================================================
-- 21. EXTRACT RECORD
-- =========================================================

INSERT INTO extracts (
    extract_name,
    source_id,
    extract_status,
    row_count,
    storage_location
)
SELECT
    'sales_extract',
    source_id,
    'CREATED',
    (SELECT COUNT(*) FROM v_calculated_sales),
    'local://tableau/sales_extract'
FROM data_sources
WHERE source_name = 'sales_2025';

-- =========================================================
-- 22. WORKFLOW FUNCTIONS
-- =========================================================

CREATE OR REPLACE FUNCTION relationship_quality(
    p_left_source TEXT,
    p_right_source TEXT
)
RETURNS TABLE (
    matching_keys BIGINT,
    unmatched_left_keys BIGINT,
    unmatched_right_keys BIGINT
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_left_source = 'sales'
       AND p_right_source = 'customers' THEN

        RETURN QUERY
        WITH left_keys AS (
            SELECT DISTINCT customer_id
            FROM v_all_sales
        ),
        right_keys AS (
            SELECT DISTINCT customer_id
            FROM customers
        )
        SELECT
            COUNT(*) FILTER (
                WHERE r.customer_id IS NOT NULL
            ),
            COUNT(*) FILTER (
                WHERE r.customer_id IS NULL
            ),
            (
                SELECT COUNT(*)
                FROM right_keys r2
                LEFT JOIN left_keys l2
                    USING(customer_id)
                WHERE l2.customer_id IS NULL
            )
        FROM left_keys l
        LEFT JOIN right_keys r
            USING(customer_id);

    ELSE
        RAISE EXCEPTION
            'Unsupported relationship: % -> %',
            p_left_source,
            p_right_source;
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION validate_sales_data()
RETURNS TABLE (
    total_rows BIGINT,
    missing_customers BIGINT,
    duplicate_order_ids BIGINT,
    total_sales NUMERIC
)
LANGUAGE SQL
STABLE
AS $$
    SELECT
        COUNT(*),
        COUNT(*) FILTER (
            WHERE customer_id NOT IN (
                SELECT customer_id FROM customers
            )
        ),
        COUNT(*) - COUNT(DISTINCT order_id),
        COALESCE(SUM(sales), 0)
    FROM v_all_sales;
$$;

-- =========================================================
-- 23. SAMPLE WORKFLOW EXECUTION
-- =========================================================

INSERT INTO preparation_workflows (
    workflow_name,
    workflow_status
)
VALUES ('Annual Sales Preparation', 'INITIALIZED');

UPDATE preparation_workflows
SET workflow_status = 'CONNECTED'
WHERE workflow_name = 'Annual Sales Preparation';

UPDATE preparation_workflows
SET workflow_status = 'PREPARED'
WHERE workflow_name = 'Annual Sales Preparation';

-- =========================================================
-- 24. QUALITY CHECK EXECUTION
-- =========================================================

INSERT INTO data_quality_results (
    workflow_id,
    check_name,
    passed,
    records_checked,
    failed_records,
    details
)
SELECT
    w.workflow_id,
    'CUSTOMER_REFERENTIAL_INTEGRITY',
    q.missing_customers = 0,
    q.total_rows,
    q.missing_customers,
    jsonb_build_object(
        'total_sales', q.total_sales,
        'duplicate_orders', q.duplicate_order_ids
    )
FROM preparation_workflows w
CROSS JOIN validate_sales_data() q
WHERE w.workflow_name = 'Annual Sales Preparation';

INSERT INTO data_quality_results (
    workflow_id,
    check_name,
    passed,
    records_checked,
    failed_records,
    details
)
SELECT
    workflow_id,
    'UNIQUE_ORDER_IDS',
    q.duplicate_order_ids = 0,
    q.total_rows,
    q.duplicate_order_ids,
    jsonb_build_object(
        'duplicate_order_ids', q.duplicate_order_ids
    )
FROM preparation_workflows
CROSS JOIN validate_sales_data() q
WHERE workflow_name = 'Annual Sales Preparation';

UPDATE preparation_workflows w
SET workflow_status = 'VALIDATED'
WHERE workflow_name = 'Annual Sales Preparation'
  AND NOT EXISTS (
      SELECT 1
      FROM data_quality_results q
      WHERE q.workflow_id = w.workflow_id
        AND NOT q.passed
  );

UPDATE preparation_workflows
SET workflow_status = 'EXTRACTED'
WHERE workflow_name = 'Annual Sales Preparation'
  AND workflow_status = 'VALIDATED';

-- =========================================================
-- 25. REPORTING QUERIES
-- =========================================================

-- Query A: All prepared records.

SELECT *
FROM v_calculated_sales
ORDER BY order_date, order_id;

-- Query B: Regional sales aggregation.

SELECT
    COALESCE(region, 'Unknown') AS region,
    COUNT(*) AS order_count,
    SUM(sales) AS total_sales,
    AVG(sales) AS average_sales
FROM v_calculated_sales
GROUP BY region
ORDER BY total_sales DESC;

-- Query C: Relationship evaluation.

SELECT *
FROM relationship_quality('sales', 'customers');

-- Query D: Data quality report.

SELECT *
FROM validate_sales_data();

-- Query E: Annual performance.

SELECT
    sales_year,
    COUNT(*) AS orders,
    SUM(sales) AS total_sales,
    AVG(sales) AS average_order_value
FROM v_all_sales
GROUP BY sales_year
ORDER BY sales_year;

-- Query F: Unmatched customer records.

SELECT *
FROM v_sales_with_customers
WHERE customer_name IS NULL;

-- Query G: Extract metadata.

SELECT
    extract_name,
    extract_status,
    row_count,
    generated_at,
    refreshed_at
FROM extracts;

-- Query H: Workflow status.

SELECT
    workflow_name,
    workflow_status,
    started_at,
    completed_at
FROM preparation_workflows;

-- Query I: Data quality history.

SELECT
    w.workflow_name,
    q.check_name,
    q.passed,
    q.records_checked,
    q.failed_records,
    q.details
FROM data_quality_results q
JOIN preparation_workflows w
    USING(workflow_id)
ORDER BY q.quality_id;

-- =========================================================
-- 26. TRANSACTIONAL EXTRACT REFRESH EXAMPLE
-- =========================================================

-- A refresh is recorded atomically. A failed transaction
-- rolls back both the extract update and its history record.

SAVEPOINT before_extract_refresh;

UPDATE extracts
SET
    row_count = (SELECT COUNT(*) FROM v_calculated_sales),
    extract_status = 'REFRESHED',
    refreshed_at = NOW()
WHERE extract_name = 'sales_extract';

RELEASE SAVEPOINT before_extract_refresh;

COMMIT;

-- =========================================================
-- 27. OPTIONAL CLEANUP
-- =========================================================
-- To remove the complete demonstration:
-- DROP SCHEMA tableau_prep CASCADE;
