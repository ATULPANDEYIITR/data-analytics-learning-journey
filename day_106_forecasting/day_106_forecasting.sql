/*
=========================================================
TIME SERIES FORECASTING
PostgreSQL 14+

Includes:
1. Moving Average
2. Weighted Moving Average
3. Simple Exponential Smoothing
4. ARIMA(1,1,1) educational fundamentals
5. Forecast Evaluation
=========================================================
*/

CREATE SCHEMA IF NOT EXISTS forecasting;

-- -------------------------------------------------------
-- 1. Observation storage
-- -------------------------------------------------------

CREATE TABLE IF NOT EXISTS forecasting.observations (
    observation_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    series_name VARCHAR(100) NOT NULL,
    period_number INTEGER NOT NULL CHECK (period_number >= 0),
    observed_value DOUBLE PRECISION NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT valid_observation
        CHECK (
            observed_value > '-Infinity'::DOUBLE PRECISION
            AND observed_value < 'Infinity'::DOUBLE PRECISION
        ),

    CONSTRAINT unique_series_period
        UNIQUE (series_name, period_number)
);

CREATE INDEX IF NOT EXISTS idx_forecasting_series_period
ON forecasting.observations(series_name, period_number);

-- -------------------------------------------------------
-- 2. Forecast results
-- -------------------------------------------------------

CREATE TABLE IF NOT EXISTS forecasting.forecast_results (
    forecast_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    series_name VARCHAR(100) NOT NULL,
    method VARCHAR(30) NOT NULL,
    forecast_period INTEGER NOT NULL CHECK (forecast_period > 0),
    predicted_value DOUBLE PRECISION NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CHECK (
        predicted_value > '-Infinity'::DOUBLE PRECISION
        AND predicted_value < 'Infinity'::DOUBLE PRECISION
    )
);

-- -------------------------------------------------------
-- 3. Evaluation results
-- -------------------------------------------------------

CREATE TABLE IF NOT EXISTS forecasting.evaluation_results (
    evaluation_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    series_name VARCHAR(100) NOT NULL,
    method VARCHAR(30) NOT NULL,
    mae DOUBLE PRECISION NOT NULL CHECK (mae >= 0),
    mse DOUBLE PRECISION NOT NULL CHECK (mse >= 0),
    rmse DOUBLE PRECISION NOT NULL CHECK (rmse >= 0),
    mape DOUBLE PRECISION,
    evaluated_count INTEGER NOT NULL CHECK (evaluated_count > 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- -------------------------------------------------------
-- 4. Simple Moving Average
-- -------------------------------------------------------

CREATE OR REPLACE FUNCTION forecasting.simple_moving_average(
    p_series VARCHAR,
    p_window INTEGER
)
RETURNS DOUBLE PRECISION
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    result DOUBLE PRECISION;
    observation_count INTEGER;
BEGIN
    IF p_window IS NULL OR p_window < 1 THEN
        RAISE EXCEPTION 'Window must be positive.';
    END IF;

    SELECT COUNT(*)
    INTO observation_count
    FROM (
        SELECT observed_value
        FROM forecasting.observations
        WHERE series_name = p_series
        ORDER BY period_number DESC
        LIMIT p_window
    ) recent;

    IF observation_count < p_window THEN
        RAISE EXCEPTION 'Insufficient observations for SMA.';
    END IF;

    SELECT AVG(observed_value)
    INTO result
    FROM (
        SELECT observed_value
        FROM forecasting.observations
        WHERE series_name = p_series
        ORDER BY period_number DESC
        LIMIT p_window
    ) recent;

    RETURN result;
END;
$$;

-- -------------------------------------------------------
-- 5. Weighted Moving Average
-- -------------------------------------------------------

CREATE OR REPLACE FUNCTION forecasting.weighted_moving_average(
    p_series VARCHAR,
    p_weights DOUBLE PRECISION[]
)
RETURNS DOUBLE PRECISION
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    result DOUBLE PRECISION;
    weight_sum DOUBLE PRECISION;
    weight_count INTEGER;
    observation_count INTEGER;
BEGIN
    IF p_weights IS NULL OR CARDINALITY(p_weights) = 0 THEN
        RAISE EXCEPTION 'Weights cannot be empty.';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM UNNEST(p_weights) AS w(value)
        WHERE value < 0
           OR value IS NULL
           OR value = 'Infinity'::DOUBLE PRECISION
           OR value = '-Infinity'::DOUBLE PRECISION
           OR value = 'NaN'::DOUBLE PRECISION
    ) THEN
        RAISE EXCEPTION 'Weights must be finite and non-negative.';
    END IF;

    weight_count := CARDINALITY(p_weights);
    weight_sum := (
        SELECT SUM(value)
        FROM UNNEST(p_weights) AS w(value)
    );

    IF weight_sum <= 0 THEN
        RAISE EXCEPTION 'Weight sum must be positive.';
    END IF;

    SELECT COUNT(*)
    INTO observation_count
    FROM (
        SELECT observed_value
        FROM forecasting.observations
        WHERE series_name = p_series
        ORDER BY period_number DESC
        LIMIT weight_count
    ) recent;

    IF observation_count < weight_count THEN
        RAISE EXCEPTION 'Insufficient observations for WMA.';
    END IF;

    SELECT SUM(
        recent.observed_value * weights.weight
    ) / weight_sum
    INTO result
    FROM (
        SELECT observed_value,
               ROW_NUMBER() OVER (ORDER BY period_number ASC) AS rn
        FROM (
            SELECT observed_value, period_number
            FROM forecasting.observations
            WHERE series_name = p_series
            ORDER BY period_number DESC
            LIMIT weight_count
        ) selected
    ) recent
    JOIN (
        SELECT value AS weight,
               ROW_NUMBER() OVER () AS rn
        FROM UNNEST(p_weights) AS w(value)
    ) weights USING (rn);

    RETURN result;
END;
$$;

-- -------------------------------------------------------
-- 6. Simple Exponential Smoothing
-- -------------------------------------------------------

CREATE OR REPLACE FUNCTION forecasting.exponential_smoothing(
    p_series VARCHAR,
    p_alpha DOUBLE PRECISION
)
RETURNS DOUBLE PRECISION
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    current_level DOUBLE PRECISION;
    current_value DOUBLE PRECISION;
    item RECORD;
BEGIN
    IF p_alpha <= 0 OR p_alpha > 1 THEN
        RAISE EXCEPTION 'Alpha must be in (0,1].';
    END IF;

    FOR item IN
        SELECT observed_value
        FROM forecasting.observations
        WHERE series_name = p_series
        ORDER BY period_number ASC
    LOOP
        current_value := item.observed_value;

        IF current_level IS NULL THEN
            current_level := current_value;
        ELSE
            current_level :=
                p_alpha * current_value
                + (1 - p_alpha) * current_level;
        END IF;
    END LOOP;

    IF current_level IS NULL THEN
        RAISE EXCEPTION 'No observations found.';
    END IF;

    RETURN current_level;
END;
$$;

-- -------------------------------------------------------
-- 7. ARIMA(1,1,1) educational approximation
-- -------------------------------------------------------

CREATE OR REPLACE FUNCTION forecasting.arima_111(
    p_series VARCHAR,
    p_horizon INTEGER
)
RETURNS TABLE (
    forecast_period INTEGER,
    predicted_value DOUBLE PRECISION
)
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    observations DOUBLE PRECISION[];
    differences DOUBLE PRECISION[];
    residuals DOUBLE PRECISION[];
    observation_count INTEGER;

    scale_value DOUBLE PRECISION;
    intercept DOUBLE PRECISION;
    phi DOUBLE PRECISION := 0;
    theta DOUBLE PRECISION := 0;

    gc DOUBLE PRECISION;
    gp DOUBLE PRECISION;
    gt DOUBLE PRECISION;
    error_value DOUBLE PRECISION;
    next_difference DOUBLE PRECISION;
    last_value DOUBLE PRECISION;

    learning_rate DOUBLE PRECISION := 0.01;
    previous_error DOUBLE PRECISION;
    previous_difference DOUBLE PRECISION;

    iteration INTEGER;
    i INTEGER;
BEGIN
    IF p_horizon IS NULL OR p_horizon < 1 THEN
        RAISE EXCEPTION 'Forecast horizon must be positive.';
    END IF;

    SELECT ARRAY_AGG(observed_value ORDER BY period_number)
    INTO observations
    FROM forecasting.observations
    WHERE series_name = p_series;

    observation_count := COALESCE(CARDINALITY(observations), 0);

    IF observation_count < 8 THEN
        RAISE EXCEPTION 'ARIMA requires at least 8 observations.';
    END IF;

    differences := ARRAY[]::DOUBLE PRECISION[];

    FOR i IN 2..observation_count LOOP
        differences := ARRAY_APPEND(
            differences,
            observations[i] - observations[i - 1]
        );
    END LOOP;

    SELECT SQRT(AVG(value * value))
    INTO scale_value
    FROM UNNEST(differences) AS d(value);

    IF scale_value < 1e-12 THEN
        scale_value := 1;
    END IF;

    FOR i IN 1..CARDINALITY(differences) LOOP
        differences[i] := differences[i] / scale_value;
    END LOOP;

    SELECT AVG(value)
    INTO intercept
    FROM UNNEST(differences) AS d(value);

    residuals := ARRAY_FILL(
        0.0::DOUBLE PRECISION,
        ARRAY[CARDINALITY(differences)]
    );

    -- Conditional least-squares gradient descent.
    FOR iteration IN 1..1500 LOOP
        residuals := ARRAY_FILL(
            0.0::DOUBLE PRECISION,
            ARRAY[CARDINALITY(differences)]
        );

        FOR i IN 2..CARDINALITY(differences) LOOP
            residuals[i] :=
                differences[i]
                - intercept
                - phi * differences[i - 1]
                - theta * residuals[i - 1];
        END LOOP;

        gc := 0;
        gp := 0;
        gt := 0;

        FOR i IN 2..CARDINALITY(differences) LOOP
            error_value := residuals[i];

            gc := gc - 2 * error_value;
            gp := gp - 2 * error_value * differences[i - 1];
            gt := gt - 2 * error_value * residuals[i - 1];
        END LOOP;

        intercept := intercept
            - learning_rate * gc / (CARDINALITY(differences) - 1);

        phi := GREATEST(
            -0.95,
            LEAST(
                0.95,
                phi - learning_rate * gp / (CARDINALITY(differences) - 1)
            )
        );

        theta := GREATEST(
            -0.95,
            LEAST(
                0.95,
                theta - learning_rate * gt / (CARDINALITY(differences) - 1)
            )
        );
    END LOOP;

    last_value := observations[observation_count];
    previous_difference := differences[CARDINALITY(differences)];
    previous_error := residuals[CARDINALITY(residuals)];

    FOR i IN 1..p_horizon LOOP
        next_difference :=
            intercept
            + phi * previous_difference
            + theta * previous_error;

        last_value := last_value + next_difference * scale_value;

        forecast_period := i;
        predicted_value := last_value;

        RETURN NEXT;

        previous_difference := next_difference;
        previous_error := 0;
    END LOOP;
END;
$$;

-- -------------------------------------------------------
-- 8. Forecast evaluation
-- -------------------------------------------------------

CREATE OR REPLACE FUNCTION forecasting.evaluate_forecast(
    p_actual DOUBLE PRECISION[],
    p_predicted DOUBLE PRECISION[]
)
RETURNS TABLE (
    mae DOUBLE PRECISION,
    mse DOUBLE PRECISION,
    rmse DOUBLE PRECISION,
    mape DOUBLE PRECISION
)
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    i INTEGER;
    n INTEGER;
    error_value DOUBLE PRECISION;
    absolute_sum DOUBLE PRECISION := 0;
    squared_sum DOUBLE PRECISION := 0;
    percentage_sum DOUBLE PRECISION := 0;
    percentage_count INTEGER := 0;
BEGIN
    IF p_actual IS NULL OR p_predicted IS NULL
       OR CARDINALITY(p_actual) = 0
       OR CARDINALITY(p_actual) <> CARDINALITY(p_predicted) THEN
        RAISE EXCEPTION 'Invalid evaluation arrays.';
    END IF;

    n := CARDINALITY(p_actual);

    FOR i IN 1..n LOOP
        IF p_actual[i] IS NULL OR p_predicted[i] IS NULL
           OR p_actual[i] IN (
               'Infinity'::DOUBLE PRECISION,
               '-Infinity'::DOUBLE PRECISION,
               'NaN'::DOUBLE PRECISION
           )
           OR p_predicted[i] IN (
               'Infinity'::DOUBLE PRECISION,
               '-Infinity'::DOUBLE PRECISION,
               'NaN'::DOUBLE PRECISION
           ) THEN
            RAISE EXCEPTION 'Evaluation values must be finite.';
        END IF;

        error_value := p_actual[i] - p_predicted[i];

        absolute_sum := absolute_sum + ABS(error_value);
        squared_sum := squared_sum + error_value * error_value;

        IF p_actual[i] <> 0 THEN
            percentage_sum :=
                percentage_sum
                + ABS(error_value / p_actual[i]) * 100;

            percentage_count := percentage_count + 1;
        END IF;
    END LOOP;

    mae := absolute_sum / n;
    mse := squared_sum / n;
    rmse := SQRT(mse);

    mape := CASE
        WHEN percentage_count = 0 THEN NULL
        ELSE percentage_sum / percentage_count
    END;

    RETURN NEXT;
END;
$$;

-- -------------------------------------------------------
-- 9. Demonstration dataset
-- -------------------------------------------------------

INSERT INTO forecasting.observations (
    series_name,
    period_number,
    observed_value
)
VALUES
('sales_demo', 1, 120),
('sales_demo', 2, 125),
('sales_demo', 3, 123),
('sales_demo', 4, 130),
('sales_demo', 5, 135),
('sales_demo', 6, 132),
('sales_demo', 7, 140),
('sales_demo', 8, 145),
('sales_demo', 9, 143),
('sales_demo', 10, 150),
('sales_demo', 11, 155),
('sales_demo', 12, 153),
('sales_demo', 13, 160),
('sales_demo', 14, 165),
('sales_demo', 15, 163),
('sales_demo', 16, 170),
('sales_demo', 17, 175),
('sales_demo', 18, 173),
('sales_demo', 19, 180),
('sales_demo', 20, 185)
ON CONFLICT (series_name, period_number)
DO UPDATE SET observed_value = EXCLUDED.observed_value;

-- -------------------------------------------------------
-- 10. Execute forecasting methods
-- -------------------------------------------------------

SELECT forecasting.simple_moving_average(
    'sales_demo', 4
) AS sma;

SELECT forecasting.weighted_moving_average(
    'sales_demo',
    ARRAY[1, 2, 3, 4]::DOUBLE PRECISION[]
) AS wma;

SELECT forecasting.exponential_smoothing(
    'sales_demo',
    0.3
) AS ses;

SELECT *
FROM forecasting.arima_111('sales_demo', 5);

-- Example evaluation.
SELECT *
FROM forecasting.evaluate_forecast(
    ARRAY[100, 110, 120]::DOUBLE PRECISION[],
    ARRAY[98, 112, 118]::DOUBLE PRECISION[]
);

-- -------------------------------------------------------
-- 11. Forecast storage example
-- -------------------------------------------------------

INSERT INTO forecasting.forecast_results (
    series_name,
    method,
    forecast_period,
    predicted_value
)
SELECT
    'sales_demo',
    'ARIMA_1_1_1',
    forecast_period,
    predicted_value
FROM forecasting.arima_111('sales_demo', 5);

-- Retrieve stored forecasts.
SELECT *
FROM forecasting.forecast_results
WHERE series_name = 'sales_demo'
ORDER BY forecast_id, forecast_period;
