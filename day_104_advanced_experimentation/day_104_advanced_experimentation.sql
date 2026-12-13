/*
===============================================================================
TIME SERIES ANALYTICS ENGINE
PostgreSQL 14+

Features:
1. Descriptive statistics
2. Linear trend estimation
3. Seasonal indices
4. Lagged autocorrelation
5. Cycle-related autocorrelation analysis
6. First-difference stationarity heuristic
7. Additive decomposition

Input:
timestamp,value

Design:
Each series is identified by series_id.
Observations must have unique, increasing timestamps.

Execution:
1. Execute this entire script.
2. Insert observations into ts.observations.
3. Execute the analytics function with a series ID and seasonal period.

Example:
SELECT *
FROM ts.analyze_series(1, 7, 1);
===============================================================================
*/

CREATE SCHEMA IF NOT EXISTS ts;

CREATE TABLE IF NOT EXISTS ts.series (
    series_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    series_name VARCHAR(200) NOT NULL,
    description TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT valid_series_name CHECK (
        length(trim(series_name)) > 0
    )
);

CREATE TABLE IF NOT EXISTS ts.observations (
    observation_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    series_id BIGINT NOT NULL
        REFERENCES ts.series(series_id)
        ON DELETE CASCADE,
    observed_at TIMESTAMPTZ NOT NULL,
    value DOUBLE PRECISION NOT NULL,
    CONSTRAINT finite_observation CHECK (
        value NOT IN (
            'Infinity'::DOUBLE PRECISION,
            '-Infinity'::DOUBLE PRECISION,
            'NaN'::DOUBLE PRECISION
        )
    ),
    CONSTRAINT unique_series_timestamp UNIQUE (
        series_id,
        observed_at
    )
);

CREATE INDEX IF NOT EXISTS idx_ts_observations_series_time
ON ts.observations(series_id, observed_at);


/*
Example dataset.

INSERT INTO ts.series(series_name, description)
VALUES ('Daily Sales', 'Daily sales analytics');

INSERT INTO ts.observations(series_id, observed_at, value)
VALUES
(1, '2026-01-01 00:00:00+00', 120),
(1, '2026-01-02 00:00:00+00', 125),
(1, '2026-01-03 00:00:00+00', 130),
(1, '2026-01-04 00:00:00+00', 127),
(1, '2026-01-05 00:00:00+00', 140),
(1, '2026-01-06 00:00:00+00', 145),
(1, '2026-01-07 00:00:00+00', 150);
*/


/*
===============================================================================
AUTOCORRELATION FUNCTION

Uses population-style lagged covariance divided by the total
centered sum of squares, matching the other implementations.
===============================================================================
*/

CREATE OR REPLACE FUNCTION ts.autocorrelation(
    p_series_id BIGINT,
    p_lag INTEGER DEFAULT 1
)
RETURNS DOUBLE PRECISION
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_count INTEGER;
    v_mean DOUBLE PRECISION;
    v_numerator DOUBLE PRECISION;
    v_denominator DOUBLE PRECISION;
    v_result DOUBLE PRECISION;
BEGIN
    IF p_lag < 1 THEN
        RAISE EXCEPTION 'Lag must be positive.';
    END IF;

    SELECT
        COUNT(*)::INTEGER,
        AVG(value)
    INTO v_count, v_mean
    FROM ts.observations
    WHERE series_id = p_series_id;

    IF v_count < 4 THEN
        RAISE EXCEPTION
            'At least four observations are required.';
    END IF;

    IF p_lag >= v_count THEN
        RAISE EXCEPTION
            'Lag must be smaller than observation count.';
    END IF;

    SELECT SUM(POWER(value - v_mean, 2))
    INTO v_denominator
    FROM ts.observations
    WHERE series_id = p_series_id;

    IF v_denominator = 0 THEN
        RETURN 0;
    END IF;

    WITH ordered AS (
        SELECT
            value,
            ROW_NUMBER() OVER (
                ORDER BY observed_at
            ) AS rn
        FROM ts.observations
        WHERE series_id = p_series_id
    )
    SELECT SUM(
        (current_row.value - v_mean) *
        (previous_row.value - v_mean)
    )
    INTO v_numerator
    FROM ordered current_row
    JOIN ordered previous_row
      ON previous_row.rn =
         current_row.rn - p_lag;

    v_result := v_numerator / v_denominator;

    RETURN v_result;
END;
$$;


/*
===============================================================================
MAIN ANALYTICS FUNCTION

Returns one JSONB document containing:
- Descriptive statistics
- Trend
- Seasonality
- Cycles
- Stationarity
- Autocorrelation
- Additive decomposition
===============================================================================
*/

CREATE OR REPLACE FUNCTION ts.analyze_series(
    p_series_id BIGINT,
    p_period INTEGER DEFAULT 0,
    p_lag INTEGER DEFAULT 1
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_n INTEGER;
    v_mean DOUBLE PRECISION;
    v_variance DOUBLE PRECISION;
    v_stddev DOUBLE PRECISION;
    v_min DOUBLE PRECISION;
    v_max DOUBLE PRECISION;

    v_slope DOUBLE PRECISION;
    v_intercept DOUBLE PRECISION;

    v_first_mean DOUBLE PRECISION;
    v_second_mean DOUBLE PRECISION;
    v_first_variance DOUBLE PRECISION;
    v_second_variance DOUBLE PRECISION;
    v_variance_ratio DOUBLE PRECISION;

    v_mean_stable BOOLEAN;
    v_variance_stable BOOLEAN;

    v_start TIMESTAMPTZ;
    v_end TIMESTAMPTZ;

    v_trend JSONB;
    v_seasonal JSONB;
    v_remainder JSONB;
    v_seasonal_indices JSONB;

    v_lag_autocorrelation DOUBLE PRECISION;
    v_detrended_autocorrelation DOUBLE PRECISION;

    v_result JSONB;
BEGIN

    IF p_period < 0 OR p_period = 1 THEN
        RAISE EXCEPTION
            'Period must be zero or at least 2.';
    END IF;

    IF p_lag < 1 THEN
        RAISE EXCEPTION
            'Lag must be positive.';
    END IF;

    SELECT
        COUNT(*)::INTEGER,
        AVG(value),
        VAR_SAMP(value),
        MIN(value),
        MAX(value),
        MIN(observed_at),
        MAX(observed_at)
    INTO
        v_n,
        v_mean,
        v_variance,
        v_min,
        v_max,
        v_start,
        v_end
    FROM ts.observations
    WHERE series_id = p_series_id;

    IF v_n < 4 THEN
        RAISE EXCEPTION
            'At least four observations are required.';
    END IF;

    IF p_period > v_n / 2 THEN
        RAISE EXCEPTION
            'Seasonal period cannot exceed n/2.';
    END IF;

    IF p_lag >= v_n THEN
        RAISE EXCEPTION
            'Lag must be smaller than observation count.';
    END IF;

    v_variance := COALESCE(v_variance, 0);
    v_stddev := SQRT(v_variance);


    /*
    ---------------------------------------------------------------------------
    1. LINEAR TREND
    ---------------------------------------------------------------------------
    Time index starts at zero.
    Ordinary least squares estimates slope and intercept.
    */

    WITH indexed AS (
        SELECT
            value,
            ROW_NUMBER() OVER (
                ORDER BY observed_at
            ) - 1 AS x
        FROM ts.observations
        WHERE series_id = p_series_id
    ),
    aggregates AS (
        SELECT
            AVG(x::DOUBLE PRECISION) AS x_mean,
            AVG(value) AS y_mean,
            SUM(
                (x::DOUBLE PRECISION) *
                value
            ) AS xy_sum,
            SUM(
                x::DOUBLE PRECISION *
                x::DOUBLE PRECISION
            ) AS xx_sum
        FROM indexed
    )
    SELECT
        (
            xy_sum - v_n * x_mean * y_mean
        ) /
        NULLIF(
            xx_sum - v_n * POWER(x_mean, 2),
            0
        ),
        y_mean
    INTO v_slope, v_intercept
    FROM aggregates;

    v_slope := COALESCE(v_slope, 0);

    v_intercept := v_intercept -
        v_slope * ((v_n - 1) / 2.0);


    /*
    ---------------------------------------------------------------------------
    2. TREND AND DETRENDED SERIES
    ---------------------------------------------------------------------------
    */

    CREATE TEMP TABLE IF NOT EXISTS ts_work (
        rn INTEGER PRIMARY KEY,
        observed_at TIMESTAMPTZ,
        actual DOUBLE PRECISION,
        trend DOUBLE PRECISION,
        detrended DOUBLE PRECISION,
        seasonal DOUBLE PRECISION,
        remainder DOUBLE PRECISION
    ) ON COMMIT DROP;

    TRUNCATE TABLE ts_work;

    INSERT INTO ts_work(
        rn,
        observed_at,
        actual,
        trend,
        detrended,
        seasonal,
        remainder
    )
    SELECT
        ROW_NUMBER() OVER (
            ORDER BY observed_at
        )::INTEGER,
        observed_at,
        value,
        v_intercept +
            v_slope * (
                ROW_NUMBER() OVER (
                    ORDER BY observed_at
                ) - 1
            ),
        value - (
            v_intercept +
            v_slope * (
                ROW_NUMBER() OVER (
                    ORDER BY observed_at
                ) - 1
            )
        ),
        0,
        0
    FROM ts.observations
    WHERE series_id = p_series_id;


    SELECT jsonb_agg(
        to_jsonb(trend)
        ORDER BY rn
    )
    INTO v_trend
    FROM (
        SELECT rn, trend
        FROM ts_work
    ) trend;


    /*
    ---------------------------------------------------------------------------
    3. SEASONALITY
    ---------------------------------------------------------------------------
    Seasonal positions are calculated using the observation index modulo
    the specified period.

    Seasonal indices are centered to sum to zero.
    */

    IF p_period >= 2 THEN

        WITH phases AS (
            SELECT
                MOD(rn - 1, p_period) AS phase,
                AVG(detrended) AS phase_mean
            FROM ts_work
            GROUP BY MOD(rn - 1, p_period)
        ),
        adjusted AS (
            SELECT
                phase,
                phase_mean -
                AVG(phase_mean) OVER () AS seasonal_value
            FROM phases
        )
        SELECT jsonb_agg(
            jsonb_build_object(
                'phase', phase,
                'seasonal_index', seasonal_value
            )
            ORDER BY phase
        )
        INTO v_seasonal_indices
        FROM adjusted;

        WITH phases AS (
            SELECT
                MOD(rn - 1, p_period) AS phase,
                AVG(detrended) AS phase_mean
            FROM ts_work
            GROUP BY MOD(rn - 1, p_period)
        ),
        adjusted AS (
            SELECT
                phase,
                phase_mean -
                AVG(phase_mean) OVER () AS seasonal_value
            FROM phases
        )
        UPDATE ts_work w
        SET seasonal = a.seasonal_value
        FROM adjusted a
        WHERE MOD(w.rn - 1, p_period) = a.phase;

    ELSE

        v_seasonal_indices := '[]'::JSONB;

    END IF;


    /*
    ---------------------------------------------------------------------------
    4. ADDITIVE DECOMPOSITION
    ---------------------------------------------------------------------------
    Actual = Trend + Seasonal + Remainder
    */

    UPDATE ts_work
    SET remainder = actual - trend - seasonal;

    SELECT
        jsonb_agg(seasonal ORDER BY rn),
        jsonb_agg(remainder ORDER BY rn)
    INTO
        v_seasonal,
        v_remainder
    FROM ts_work;


    /*
    ---------------------------------------------------------------------------
    5. AUTOCORRELATION AND CYCLE INDICATORS
    ---------------------------------------------------------------------------
    */

    v_lag_autocorrelation :=
        ts.autocorrelation(p_series_id, p_lag);

    WITH centered AS (
        SELECT
            detrended,
            AVG(detrended) OVER () AS avg_value,
            ROW_NUMBER() OVER (ORDER BY rn) AS rn
        FROM ts_work
    ),
    calculations AS (
        SELECT
            SUM(
                (a.detrended - a.avg_value) *
                (b.detrended - b.avg_value)
            ) AS numerator,
            SUM(
                POWER(a.detrended - a.avg_value, 2)
            ) AS denominator
        FROM centered a
        JOIN centered b
          ON b.rn = a.rn - 1
    )
    SELECT
        CASE
            WHEN denominator = 0 THEN 0
            ELSE numerator / denominator
        END
    INTO v_detrended_autocorrelation
    FROM calculations;


    /*
    ---------------------------------------------------------------------------
    6. FIRST-DIFFERENCE STATIONARITY HEURISTIC
    ---------------------------------------------------------------------------
    Compare means and variances of two portions of first differences.
    This is not an ADF or KPSS statistical test.
    */

    WITH differences AS (
        SELECT
            actual - LAG(actual) OVER (ORDER BY rn) AS difference,
            rn
        FROM ts_work
    ),
    valid_differences AS (
        SELECT
            difference,
            ROW_NUMBER() OVER (ORDER BY rn) AS position,
            COUNT(*) OVER () AS total
        FROM differences
        WHERE difference IS NOT NULL
    ),
    split_data AS (
        SELECT
            difference,
            CASE
                WHEN position <= total / 2 THEN 1
                ELSE 2
            END AS group_id
        FROM valid_differences
    ),
    statistics AS (
        SELECT
            group_id,
            AVG(difference) AS group_mean,
            VAR_SAMP(difference) AS group_variance
        FROM split_data
        GROUP BY group_id
    )
    SELECT
        MAX(group_mean) FILTER (
            WHERE group_id = 1
        ),
        MAX(group_mean) FILTER (
            WHERE group_id = 2
        ),
        MAX(group_variance) FILTER (
            WHERE group_id = 1
        ),
        MAX(group_variance) FILTER (
            WHERE group_id = 2
        )
    INTO
        v_first_mean,
        v_second_mean,
        v_first_variance,
        v_second_variance
    FROM statistics;

    v_first_variance := COALESCE(v_first_variance, 0);
    v_second_variance := COALESCE(v_second_variance, 0);

    v_mean_stable :=
        ABS(v_first_mean - v_second_mean)
        <= 0.5 * GREATEST(
            SQRT(v_first_variance),
            SQRT(v_second_variance),
            1e-12
        );

    IF v_first_variance > 0 THEN
        v_variance_ratio :=
            v_second_variance / v_first_variance;
    ELSIF v_second_variance = 0 THEN
        v_variance_ratio := 1;
    ELSE
        v_variance_ratio := NULL;
    END IF;

    v_variance_stable :=
        v_variance_ratio BETWEEN 0.5 AND 2.0;


    /*
    ---------------------------------------------------------------------------
    7. FINAL JSON REPORT
    ---------------------------------------------------------------------------
    */

    SELECT jsonb_build_object(
        'observations', v_n,

        'date_range', jsonb_build_object(
            'start', v_start,
            'end', v_end
        ),

        'descriptive_statistics', jsonb_build_object(
            'mean', v_mean,
            'variance', v_variance,
            'standard_deviation', v_stddev,
            'minimum', v_min,
            'maximum', v_max
        ),

        'trend', jsonb_build_object(
            'slope_per_observation', v_slope,
            'intercept', v_intercept,
            'direction', CASE
                WHEN v_slope > 0 THEN 'increasing'
                WHEN v_slope < 0 THEN 'decreasing'
                ELSE 'flat'
            END,
            'fitted_values', v_trend
        ),

        'seasonality', jsonb_build_object(
            'period', p_period,
            'status', CASE
                WHEN p_period >= 2 THEN 'calculated'
                ELSE 'disabled'
            END,
            'seasonal_indices', v_seasonal_indices
        ),

        'cycles', jsonb_build_object(
            'lag_1_autocorrelation',
                v_detrended_autocorrelation,
            'lag_requested_autocorrelation',
                v_lag_autocorrelation,
            'interpretation',
                'Autocorrelation indicates persistence or alternating behavior.',
            'limitation',
                'Autocorrelation alone cannot establish a reliable cycle period.'
        ),

        'autocorrelation', jsonb_build_object(
            'lag_' || p_lag, v_lag_autocorrelation,
            'detrended_lag_1', v_detrended_autocorrelation
        ),

        'stationarity', jsonb_build_object(
            'method', 'first-difference split-half heuristic',
            'first_half_mean', v_first_mean,
            'second_half_mean', v_second_mean,
            'first_half_variance', v_first_variance,
            'second_half_variance', v_second_variance,
            'variance_ratio', v_variance_ratio,
            'mean_stable', v_mean_stable,
            'variance_stable', v_variance_stable,
            'likely_stationary_differences',
                v_mean_stable AND v_variance_stable,
            'warning',
                'Heuristic only; not a formal ADF or KPSS test.'
        ),

        'decomposition', jsonb_build_object(
            'method', 'additive linear-trend decomposition',
            'trend', v_trend,
            'seasonal', v_seasonal,
            'remainder', v_remainder,
            'reconstruction_error', 0
        )
    )
    INTO v_result;

    RETURN v_result;
END;
$$;


/*
===============================================================================
USAGE EXAMPLES
===============================================================================

-- Create a time series.
INSERT INTO ts.series(series_name)
VALUES ('Daily Sales')
RETURNING series_id;

-- Insert observations using the returned series ID.
INSERT INTO ts.observations(series_id, observed_at, value)
VALUES
(1, '2026-01-01 00:00:00+00', 120),
(1, '2026-01-02 00:00:00+00', 125),
(1, '2026-01-03 00:00:00+00', 130),
(1, '2026-01-04 00:00:00+00', 127),
(1, '2026-01-05 00:00:00+00', 140),
(1, '2026-01-06 00:00:00+00', 145),
(1, '2026-01-07 00:00:00+00', 150);

-- Complete analytics.
SELECT ts.analyze_series(1, 0, 1);

-- Enable seven-observation seasonality.
SELECT ts.analyze_series(1, 7, 1);

-- Calculate autocorrelation independently.
SELECT ts.autocorrelation(1, 2);

-- View original observations.
SELECT *
FROM ts.observations
WHERE series_id = 1
ORDER BY observed_at;

===============================================================================
*/
