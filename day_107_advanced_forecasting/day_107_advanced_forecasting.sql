/*
 Advanced Forecasting
 PostgreSQL 14+

 Features:
 1. Time-series validation and storage.
 2. First-order and seasonal differencing.
 3. Prophet-style additive trend and seasonal forecasting.
 4. Forecast intervals.
 5. Rolling-origin backtesting.
 6. Hierarchical bottom-up reconciliation.
 7. MAE, RMSE, MAPE and bias.

 All forecasting calculations are implemented using
 native PostgreSQL SQL and PL/pgSQL.
*/

CREATE SCHEMA IF NOT EXISTS advanced_forecasting;

SET search_path TO advanced_forecasting, public;


/* =========================================================
   1. INPUT DATA
   ========================================================= */

CREATE TABLE IF NOT EXISTS time_series (
    series_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    series_name VARCHAR(150) NOT NULL,
    period_index INTEGER NOT NULL,
    actual_value DOUBLE PRECISION NOT NULL,

    CONSTRAINT valid_period CHECK (period_index >= 1),
    CONSTRAINT finite_value CHECK (
        actual_value NOT IN (
            'Infinity'::DOUBLE PRECISION,
            '-Infinity'::DOUBLE PRECISION
        )
        AND actual_value = actual_value
    ),

    CONSTRAINT unique_series_period
        UNIQUE (series_name, period_index)
);

CREATE INDEX IF NOT EXISTS idx_time_series_lookup
ON time_series(series_name, period_index);


/* =========================================================
   2. FORECAST RESULTS
   ========================================================= */

CREATE TABLE IF NOT EXISTS forecast_results (
    forecast_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    series_name VARCHAR(150) NOT NULL,
    model_name VARCHAR(100) NOT NULL,
    forecast_period INTEGER NOT NULL,
    forecast_value DOUBLE PRECISION NOT NULL,
    lower_bound DOUBLE PRECISION NOT NULL,
    upper_bound DOUBLE PRECISION NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT valid_forecast_bounds
        CHECK (lower_bound <= forecast_value
               AND forecast_value <= upper_bound)
);


/* =========================================================
   3. DIFFERENCING
   ========================================================= */

CREATE OR REPLACE FUNCTION difference_series(
    input_series DOUBLE PRECISION[],
    differencing_order INTEGER DEFAULT 1
)
RETURNS DOUBLE PRECISION[]
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    current_values DOUBLE PRECISION[] := input_series;
    next_values DOUBLE PRECISION[];
    n INTEGER;
    j INTEGER;
    i INTEGER;
BEGIN
    IF input_series IS NULL OR cardinality(input_series) = 0 THEN
        RAISE EXCEPTION 'Input series cannot be empty';
    END IF;

    IF differencing_order < 0 OR differencing_order > 10 THEN
        RAISE EXCEPTION 'Invalid differencing order';
    END IF;

    FOREACH n IN ARRAY current_values LOOP
        IF n IS NULL OR n IN (
            'Infinity'::DOUBLE PRECISION,
            '-Infinity'::DOUBLE PRECISION
        ) THEN
            RAISE EXCEPTION 'Series must contain finite values';
        END IF;
    END LOOP;

    FOR j IN 1..differencing_order LOOP
        n := cardinality(current_values);

        IF n <= 1 THEN
            RAISE EXCEPTION 'Insufficient observations';
        END IF;

        next_values := ARRAY[]::DOUBLE PRECISION[];

        FOR i IN 2..n LOOP
            next_values := array_append(
                next_values,
                current_values[i] - current_values[i - 1]
            );
        END LOOP;

        current_values := next_values;
    END LOOP;

    RETURN current_values;
END;
$$;


/* =========================================================
   4. SEASONAL DIFFERENCING
   ========================================================= */

CREATE OR REPLACE FUNCTION seasonal_difference(
    input_series DOUBLE PRECISION[],
    seasonal_period INTEGER,
    differencing_order INTEGER DEFAULT 1
)
RETURNS DOUBLE PRECISION[]
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    current_values DOUBLE PRECISION[] := input_series;
    next_values DOUBLE PRECISION[];
    n INTEGER;
    j INTEGER;
    i INTEGER;
BEGIN
    IF seasonal_period < 2 THEN
        RAISE EXCEPTION 'Seasonal period must be at least 2';
    END IF;

    IF differencing_order < 0 OR differencing_order > 10 THEN
        RAISE EXCEPTION 'Invalid seasonal differencing order';
    END IF;

    IF input_series IS NULL
       OR cardinality(input_series) = 0 THEN
        RAISE EXCEPTION 'Input series cannot be empty';
    END IF;

    FOR j IN 1..differencing_order LOOP
        n := cardinality(current_values);

        IF n <= seasonal_period THEN
            RAISE EXCEPTION 'Insufficient seasonal observations';
        END IF;

        next_values := ARRAY[]::DOUBLE PRECISION[];

        FOR i IN seasonal_period + 1..n LOOP
            next_values := array_append(
                next_values,
                current_values[i]
                - current_values[i - seasonal_period]
            );
        END LOOP;

        current_values := next_values;
    END LOOP;

    RETURN current_values;
END;
$$;


/* =========================================================
   5. FORECAST METRICS
   ========================================================= */

CREATE OR REPLACE FUNCTION forecasting_metrics(
    actual_values DOUBLE PRECISION[],
    predicted_values DOUBLE PRECISION[]
)
RETURNS TABLE (
    mae DOUBLE PRECISION,
    rmse DOUBLE PRECISION,
    mape DOUBLE PRECISION,
    bias DOUBLE PRECISION
)
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    n INTEGER;
BEGIN
    IF actual_values IS NULL OR predicted_values IS NULL THEN
        RAISE EXCEPTION 'Metric inputs cannot be NULL';
    END IF;

    n := cardinality(actual_values);

    IF n = 0 OR n <> cardinality(predicted_values) THEN
        RAISE EXCEPTION 'Metric inputs must have equal nonzero lengths';
    END IF;

    RETURN QUERY
    SELECT
        AVG(ABS(a - p)),
        SQRT(AVG(POWER(a - p, 2))),
        AVG(
            CASE
                WHEN ABS(a) > 1e-12
                THEN ABS((a - p) / a) * 100
                ELSE NULL
            END
        ),
        AVG(a - p)
    FROM unnest(actual_values, predicted_values) AS t(a, p);
END;
$$;


/* =========================================================
   6. PROPHET-STYLE ADDITIVE FORECAST
   =========================================================

   Mathematical structure:

   y(t) = trend(t) + seasonality(t) + error(t)

   Trend:
       y(t) = intercept + slope * t

   Seasonality:
       Average residual by seasonal phase.

   This is an educational additive baseline, not
   the official Prophet implementation.
   ========================================================= */

CREATE OR REPLACE FUNCTION prophet_style_forecast(
    input_series DOUBLE PRECISION[],
    forecast_horizon INTEGER,
    seasonal_period INTEGER DEFAULT 12,
    interval_z DOUBLE PRECISION DEFAULT 1.96
)
RETURNS TABLE (
    forecast_period INTEGER,
    forecast_value DOUBLE PRECISION,
    lower_bound DOUBLE PRECISION,
    upper_bound DOUBLE PRECISION
)
LANGUAGE plpgsql
AS $$
DECLARE
    n INTEGER;
    x_mean DOUBLE PRECISION;
    y_mean DOUBLE PRECISION;
    numerator DOUBLE PRECISION := 0;
    denominator DOUBLE PRECISION := 0;
    slope DOUBLE PRECISION;
    intercept DOUBLE PRECISION;
    seasonal DOUBLE PRECISION[];
    counts INTEGER[];
    seasonal_mean DOUBLE PRECISION;
    residual_sigma DOUBLE PRECISION;
    residual_variance DOUBLE PRECISION;
    residual_count INTEGER;
    phase INTEGER;
    i INTEGER;
    j INTEGER;
    step INTEGER;
    uncertainty DOUBLE PRECISION;
    prediction DOUBLE PRECISION;
BEGIN
    IF input_series IS NULL THEN
        RAISE EXCEPTION 'Input series cannot be NULL';
    END IF;

    n := cardinality(input_series);

    IF n < 4 THEN
        RAISE EXCEPTION 'At least four observations are required';
    END IF;

    IF forecast_horizon < 1 OR forecast_horizon > 10000 THEN
        RAISE EXCEPTION 'Invalid forecasting horizon';
    END IF;

    IF seasonal_period < 2 OR seasonal_period > n THEN
        RAISE EXCEPTION 'Invalid seasonal period';
    END IF;

    IF interval_z <= 0 OR interval_z > 10 THEN
        RAISE EXCEPTION 'Invalid interval multiplier';
    END IF;

    FOR i IN 1..n LOOP
        IF input_series[i] IS NULL
           OR input_series[i] IN (
               'Infinity'::DOUBLE PRECISION,
               '-Infinity'::DOUBLE PRECISION
           ) THEN
            RAISE EXCEPTION 'Series must contain finite values';
        END IF;
    END LOOP;

    SELECT AVG(value)
    INTO y_mean
    FROM unnest(input_series) AS t(value);

    x_mean := (n - 1)::DOUBLE PRECISION / 2;

    FOR i IN 0..n - 1 LOOP
        numerator := numerator
            + (i - x_mean) * (input_series[i + 1] - y_mean);

        denominator := denominator + POWER(i - x_mean, 2);
    END LOOP;

    slope := numerator / denominator;
    intercept := y_mean - slope * x_mean;

    seasonal := array_fill(
        0::DOUBLE PRECISION,
        ARRAY[seasonal_period]
    );

    counts := array_fill(
        0,
        ARRAY[seasonal_period]
    );

    FOR i IN 0..n - 1 LOOP
        phase := (i % seasonal_period) + 1;

        seasonal[phase] := seasonal[phase]
            + input_series[i + 1]
            - (intercept + slope * i);

        counts[phase] := counts[phase] + 1;
    END LOOP;

    FOR i IN 1..seasonal_period LOOP
        IF counts[i] > 0 THEN
            seasonal[i] := seasonal[i] / counts[i];
        END IF;
    END LOOP;

    SELECT AVG(value)
    INTO seasonal_mean
    FROM unnest(seasonal) AS t(value);

    FOR i IN 1..seasonal_period LOOP
        seasonal[i] := seasonal[i] - seasonal_mean;
    END LOOP;

    /*
       Estimate historical residual uncertainty using
       expanding-mean forecast errors.
    */

    SELECT
        SQRT(AVG(POWER(actual_value - running_mean, 2))),
        COUNT(*)
    INTO residual_sigma, residual_count
    FROM (
        SELECT
            actual_value,
            AVG(actual_value) OVER (
                ORDER BY position
                ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
            ) AS running_mean
        FROM unnest(input_series)
             WITH ORDINALITY AS t(actual_value, position)
    ) historical
    WHERE running_mean IS NOT NULL;

    residual_sigma := GREATEST(
        COALESCE(residual_sigma, 0),
        1e-9
    );

    FOR step IN 1..forecast_horizon LOOP
        i := n + step - 1;
        phase := (i % seasonal_period) + 1;

        prediction :=
            intercept
            + slope * i
            + seasonal[phase];

        uncertainty :=
            interval_z * residual_sigma * SQRT(step::DOUBLE PRECISION);

        RETURN QUERY SELECT
            n + step,
            prediction,
            prediction - uncertainty,
            prediction + uncertainty;
    END LOOP;
END;
$$;


/* =========================================================
   7. FORECAST PERSISTENCE
   ========================================================= */

CREATE OR REPLACE FUNCTION save_forecast(
    p_series_name VARCHAR,
    p_model_name VARCHAR,
    p_horizon INTEGER DEFAULT 12,
    p_seasonal_period INTEGER DEFAULT 12
)
RETURNS INTEGER
LANGUAGE plpgsql
AS $$
DECLARE
    input_values DOUBLE PRECISION[];
    inserted_count INTEGER;
BEGIN
    SELECT array_agg(
        actual_value ORDER BY period_index
    )
    INTO input_values
    FROM time_series
    WHERE series_name = p_series_name;

    IF input_values IS NULL THEN
        RAISE EXCEPTION 'Series not found: %', p_series_name;
    END IF;

    IF p_model_name <> 'PROPHET_STYLE' THEN
        RAISE EXCEPTION 'Unsupported model: %', p_model_name;
    END IF;

    INSERT INTO forecast_results (
        series_name,
        model_name,
        forecast_period,
        forecast_value,
        lower_bound,
        upper_bound
    )
    SELECT
        p_series_name,
        p_model_name,
        forecast_period,
        forecast_value,
        lower_bound,
        upper_bound
    FROM prophet_style_forecast(
        input_values,
        p_horizon,
        p_seasonal_period,
        1.96
    );

    GET DIAGNOSTICS inserted_count = ROW_COUNT;

    RETURN inserted_count;
END;
$$;


/* =========================================================
   8. ROLLING-ORIGIN BACKTESTING
   ========================================================= */

CREATE OR REPLACE FUNCTION rolling_backtest(
    p_series_name VARCHAR,
    p_initial_train_size INTEGER,
    p_horizon INTEGER DEFAULT 1,
    p_step INTEGER DEFAULT 1,
    p_seasonal_period INTEGER DEFAULT 12
)
RETURNS TABLE (
    origin INTEGER,
    forecast_period INTEGER,
    actual DOUBLE PRECISION,
    predicted DOUBLE PRECISION,
    absolute_error DOUBLE PRECISION
)
LANGUAGE plpgsql
AS $$
DECLARE
    values_array DOUBLE PRECISION[];
    n INTEGER;
    origin_index INTEGER;
    training DOUBLE PRECISION[];
    prediction RECORD;
BEGIN
    SELECT array_agg(
        actual_value ORDER BY period_index
    )
    INTO values_array
    FROM time_series
    WHERE series_name = p_series_name;

    IF values_array IS NULL THEN
        RAISE EXCEPTION 'Series not found';
    END IF;

    n := cardinality(values_array);

    IF p_initial_train_size < 4
       OR p_horizon <= 0
       OR p_step <= 0
       OR p_initial_train_size + p_horizon > n THEN
        RAISE EXCEPTION 'Invalid backtesting configuration';
    END IF;

    FOR origin_index IN
        p_initial_train_size..n - p_horizon
        BY p_step
    LOOP
        training := values_array[1:origin_index];

        FOR prediction IN
            SELECT *
            FROM prophet_style_forecast(
                training,
                p_horizon,
                p_seasonal_period,
                1.96
            )
        LOOP
            RETURN QUERY
            SELECT
                origin_index,
                prediction.forecast_period,
                values_array[prediction.forecast_period],
                prediction.forecast_value,
                ABS(
                    values_array[prediction.forecast_period]
                    - prediction.forecast_value
                );
        END LOOP;
    END LOOP;
END;
$$;


/* =========================================================
   9. HIERARCHICAL FORECASTING
   ========================================================= */

CREATE TABLE IF NOT EXISTS forecast_hierarchy (
    hierarchy_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    parent_node VARCHAR(150) NOT NULL,
    child_node VARCHAR(150) NOT NULL,

    CONSTRAINT unique_parent_child
        UNIQUE(parent_node, child_node),

    CONSTRAINT no_self_reference
        CHECK(parent_node <> child_node)
);

CREATE INDEX IF NOT EXISTS idx_hierarchy_parent
ON forecast_hierarchy(parent_node);

CREATE TABLE IF NOT EXISTS hierarchical_forecasts (
    node_name VARCHAR(150) NOT NULL,
    forecast_period INTEGER NOT NULL,
    forecast_value DOUBLE PRECISION NOT NULL,
    PRIMARY KEY(node_name, forecast_period)
);


/*
 Bottom-up reconciliation.

 Each parent forecast equals the sum of its children.
 The function repeatedly resolves parents whose children
 are already available.
*/

CREATE OR REPLACE FUNCTION reconcile_hierarchy(
    p_forecast_period INTEGER
)
RETURNS INTEGER
LANGUAGE plpgsql
AS $$
DECLARE
    changed INTEGER;
    total_inserted INTEGER := 0;
BEGIN
    IF p_forecast_period < 1 THEN
        RAISE EXCEPTION 'Forecast period must be positive';
    END IF;

    LOOP
        WITH resolved AS (
            SELECT
                h.parent_node,
                SUM(f.forecast_value) AS total_value,
                COUNT(*) AS child_count,
                COUNT(h.child_node) AS expected_count
            FROM forecast_hierarchy h
            JOIN hierarchical_forecasts f
              ON f.node_name = h.child_node
             AND f.forecast_period = p_forecast_period
            GROUP BY h.parent_node
            HAVING COUNT(*) = (
                SELECT COUNT(*)
                FROM forecast_hierarchy h2
                WHERE h2.parent_node = h.parent_node
            )
        ),
        inserted AS (
            INSERT INTO hierarchical_forecasts (
                node_name,
                forecast_period,
                forecast_value
            )
            SELECT
                parent_node,
                p_forecast_period,
                total_value
            FROM resolved
            WHERE NOT EXISTS (
                SELECT 1
                FROM hierarchical_forecasts existing
                WHERE existing.node_name = resolved.parent_node
                  AND existing.forecast_period = p_forecast_period
            )
            ON CONFLICT (node_name, forecast_period)
            DO NOTHING
            RETURNING 1
        )
        SELECT COUNT(*) INTO changed
        FROM inserted;

        total_inserted := total_inserted + changed;

        EXIT WHEN changed = 0;
    END LOOP;

    RETURN total_inserted;
END;
$$;


/* =========================================================
   10. SAMPLE DATA
   ========================================================= */

INSERT INTO time_series (
    series_name,
    period_index,
    actual_value
)
SELECT
    'DEMO_SALES',
    i,
    100
    + 1.5 * i
    + 15 * SIN(2 * PI() * i / 12.0)
    + (
        RANDOM() - 0.5
    ) * 6
FROM generate_series(1, 72) AS i
ON CONFLICT (series_name, period_index)
DO NOTHING;


/* =========================================================
   11. RUN FORECAST
   ========================================================= */

SELECT save_forecast(
    'DEMO_SALES',
    'PROPHET_STYLE',
    12,
    12
);


/* =========================================================
   12. DISPLAY FORECAST
   ========================================================= */

SELECT
    series_name,
    model_name,
    forecast_period,
    ROUND(forecast_value::NUMERIC, 2) AS forecast,
    ROUND(lower_bound::NUMERIC, 2) AS lower_bound,
    ROUND(upper_bound::NUMERIC, 2) AS upper_bound
FROM forecast_results
WHERE series_name = 'DEMO_SALES'
ORDER BY forecast_id, forecast_period;


/* =========================================================
   13. RUN BACKTEST
   ========================================================= */

SELECT *
FROM rolling_backtest(
    'DEMO_SALES',
    48,
    1,
    1,
    12
)
ORDER BY origin, forecast_period;


/* =========================================================
   14. HIERARCHICAL SAMPLE
   ========================================================= */

INSERT INTO forecast_hierarchy (
    parent_node,
    child_node
)
VALUES
    ('Domestic', 'North'),
    ('Domestic', 'South'),
    ('International', 'East'),
    ('International', 'West'),
    ('Total', 'Domestic'),
    ('Total', 'International')
ON CONFLICT DO NOTHING;

INSERT INTO hierarchical_forecasts (
    node_name,
    forecast_period,
    forecast_value
)
VALUES
    ('North', 73, 120),
    ('South', 73, 150),
    ('East', 73, 90),
    ('West', 73, 110)
ON CONFLICT (node_name, forecast_period)
DO UPDATE SET forecast_value = EXCLUDED.forecast_value;

SELECT reconcile_hierarchy(73);

SELECT
    node_name,
    forecast_period,
    forecast_value
FROM hierarchical_forecasts
WHERE forecast_period = 73
ORDER BY node_name;


/* =========================================================
   15. DIFFERENCING EXAMPLES
   ========================================================= */

SELECT difference_series(
    ARRAY[100, 110, 125, 140, 160]::DOUBLE PRECISION[],
    1
);

SELECT seasonal_difference(
    ARRAY[
        100, 110, 120, 130,
        105, 115, 125, 135,
        110, 120, 130, 140
    ]::DOUBLE PRECISION[],
    4,
    1
);
