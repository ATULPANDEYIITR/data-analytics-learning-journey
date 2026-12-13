/*
 * ADVANCED EXPERIMENTATION ANALYSIS TOOLKIT
 * PostgreSQL 14+
 *
 * Features:
 * 1. Experiment data storage and validation.
 * 2. Welch two-sample test using Student's t distribution.
 * 3. CUPED variance reduction.
 * 4. Holm-Bonferroni multiple-testing correction.
 * 5. Bonferroni sequential-testing correction.
 * 6. Approximate statistical power analysis.
 * 7. Experiment quality diagnostics.
 *
 * Input observations are stored at participant level.
 *
 * IMPORTANT:
 * This script uses independent participant observations at each look.
 * The latest look is analyzed for each experiment.
 */

CREATE SCHEMA IF NOT EXISTS experimentation;

SET search_path TO experimentation, public;

-- ============================================================
-- 1. EXPERIMENT TABLE
-- ============================================================

CREATE TABLE IF NOT EXISTS experiments (
    experiment_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    experiment_name VARCHAR(200) NOT NULL UNIQUE,
    description TEXT,
    planned_looks INTEGER NOT NULL DEFAULT 1,
    alpha DOUBLE PRECISION NOT NULL DEFAULT 0.05,
    target_power DOUBLE PRECISION NOT NULL DEFAULT 0.80,
    minimum_detectable_effect DOUBLE PRECISION NOT NULL DEFAULT 1.0,
    assumed_standard_deviation DOUBLE PRECISION NOT NULL DEFAULT 5.0,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT valid_planned_looks CHECK (planned_looks >= 1),
    CONSTRAINT valid_alpha CHECK (alpha > 0 AND alpha < 1),
    CONSTRAINT valid_power CHECK (target_power > 0 AND target_power < 1),
    CONSTRAINT valid_mde CHECK (minimum_detectable_effect > 0),
    CONSTRAINT valid_sigma CHECK (assumed_standard_deviation > 0)
);

-- ============================================================
-- 2. OBSERVATION TABLE
-- ============================================================

CREATE TABLE IF NOT EXISTS observations (
    observation_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    experiment_id BIGINT NOT NULL REFERENCES experiments(experiment_id)
        ON DELETE CASCADE,
    participant_key VARCHAR(200) NOT NULL,
    look_number INTEGER NOT NULL,
    variant VARCHAR(20) NOT NULL,
    outcome DOUBLE PRECISION NOT NULL,
    pre_period DOUBLE PRECISION,
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT valid_variant
        CHECK (variant IN ('control', 'treatment')),

    CONSTRAINT valid_look
        CHECK (look_number >= 1),

    CONSTRAINT unique_participant_look
        UNIQUE (experiment_id, participant_key, look_number),

    CONSTRAINT finite_outcome
        CHECK (
            outcome > '-Infinity'::DOUBLE PRECISION
            AND outcome < 'Infinity'::DOUBLE PRECISION
            AND outcome = outcome
        ),

    CONSTRAINT finite_pre_period
        CHECK (
            pre_period IS NULL OR (
                pre_period > '-Infinity'::DOUBLE PRECISION
                AND pre_period < 'Infinity'::DOUBLE PRECISION
                AND pre_period = pre_period
            )
        )
);

CREATE INDEX IF NOT EXISTS idx_observations_experiment_look
ON observations(experiment_id, look_number);

CREATE INDEX IF NOT EXISTS idx_observations_variant
ON observations(experiment_id, look_number, variant);

-- ============================================================
-- 3. STATISTICAL FUNCTIONS
-- ============================================================

CREATE OR REPLACE FUNCTION normal_quantile(p DOUBLE PRECISION)
RETURNS DOUBLE PRECISION
LANGUAGE plpgsql
IMMUTABLE
STRICT
AS $$
DECLARE
    a DOUBLE PRECISION[] := ARRAY[
        -39.6968302866538, 220.946098424521,
        -275.928510447, 138.357751867,
        -30.6647980661, 2.50662827746
    ];

    b DOUBLE PRECISION[] := ARRAY[
        -54.4760987982, 161.585836858,
        -155.69897986, 66.8013118877,
        -13.2806815529
    ];

    c DOUBLE PRECISION[] := ARRAY[
        -0.00778489400243, -0.322396458041,
        -2.40075827716, -2.54973253934,
        4.37466414146, 2.9381639827
    ];

    d DOUBLE PRECISION[] := ARRAY[
        0.00778469570904, 0.322467129070,
        2.44513413714, 3.75440866191
    ];

    q DOUBLE PRECISION;
    r DOUBLE PRECISION;
    result_value DOUBLE PRECISION;
BEGIN
    IF p <= 0 OR p >= 1 THEN
        RAISE EXCEPTION 'Probability must be between zero and one.';
    END IF;

    IF p < 0.02425 THEN
        q := SQRT(-2 * LN(p));

        result_value :=
            (((((c[1]*q+c[2])*q+c[3])*q+c[4])*q+c[5])*q+c[6])
            / ((((d[1]*q+d[2])*q+d[3])*q+d[4])*q+1);

        RETURN result_value;
    END IF;

    IF p > 0.97575 THEN
        RETURN -normal_quantile(1 - p);
    END IF;

    q := p - 0.5;
    r := q * q;

    result_value :=
        (((((a[1]*r+a[2])*r+a[3])*r+a[4])*r+a[5])*r+a[6])*q
        / (((((b[1]*r+b[2])*r+b[3])*r+b[4])*r+b[5])*r+1);

    RETURN result_value;
END;
$$;

-- Log gamma using the Lanczos approximation.

CREATE OR REPLACE FUNCTION log_gamma(z DOUBLE PRECISION)
RETURNS DOUBLE PRECISION
LANGUAGE plpgsql
IMMUTABLE
STRICT
AS $$
DECLARE
    coefficients DOUBLE PRECISION[] := ARRAY[
        676.5203681218851,
        -1259.1392167224028,
        771.3234287776531,
        -176.6150291621406,
        12.507343278686905,
        -0.13857109526572012,
        0.000009984369578019572,
        0.00000015056327351493116
    ];

    x DOUBLE PRECISION := 0.99999999999980993;
    adjusted DOUBLE PRECISION;
    t DOUBLE PRECISION;
    i INTEGER;
BEGIN
    IF z <= 0 THEN
        RAISE EXCEPTION 'Log gamma requires positive input.';
    END IF;

    IF z < 0.5 THEN
        RETURN LN(PI())
            - LN(SIN(PI() * z))
            - log_gamma(1 - z);
    END IF;

    adjusted := z - 1;

    FOR i IN 1..8 LOOP
        x := x + coefficients[i] / (adjusted + i);
    END LOOP;

    t := adjusted + 7.5;

    RETURN 0.9189385332046727
        + (adjusted + 0.5) * LN(t)
        - t + LN(x);
END;
$$;

-- Continued fraction for incomplete beta.

CREATE OR REPLACE FUNCTION beta_fraction(
    a DOUBLE PRECISION,
    b DOUBLE PRECISION,
    x DOUBLE PRECISION
)
RETURNS DOUBLE PRECISION
LANGUAGE plpgsql
IMMUTABLE
STRICT
AS $$
DECLARE
    qab DOUBLE PRECISION := a + b;
    qap DOUBLE PRECISION := a + 1;
    qam DOUBLE PRECISION := a - 1;
    c DOUBLE PRECISION := 1;
    d DOUBLE PRECISION;
    h DOUBLE PRECISION;
    aa DOUBLE PRECISION;
    delta DOUBLE PRECISION;
    m INTEGER;
    m2 INTEGER;
BEGIN
    d := 1 - qab * x / qap;

    IF ABS(d) < 1e-300 THEN
        d := 1e-300;
    END IF;

    d := 1 / d;
    h := d;

    FOR m IN 1..200 LOOP
        m2 := 2 * m;

        aa := m * (b - m) * x
            / ((qam + m2) * (a + m2));

        d := 1 + aa * d;
        IF ABS(d) < 1e-300 THEN d := 1e-300; END IF;

        c := 1 + aa / c;
        IF ABS(c) < 1e-300 THEN c := 1e-300; END IF;

        d := 1 / d;
        h := h * d * c;

        aa := -(a + m) * (qab + m) * x
            / ((a + m2) * (qap + m2));

        d := 1 + aa * d;
        IF ABS(d) < 1e-300 THEN d := 1e-300; END IF;

        c := 1 + aa / c;
        IF ABS(c) < 1e-300 THEN c := 1e-300; END IF;

        d := 1 / d;

        delta := d * c;
        h := h * delta;

        EXIT WHEN ABS(delta - 1) < 3e-14;
    END LOOP;

    RETURN h;
END;
$$;

CREATE OR REPLACE FUNCTION regularized_beta(
    x DOUBLE PRECISION,
    a DOUBLE PRECISION,
    b DOUBLE PRECISION
)
RETURNS DOUBLE PRECISION
LANGUAGE plpgsql
IMMUTABLE
STRICT
AS $$
DECLARE
    bt DOUBLE PRECISION;
BEGIN
    IF x <= 0 THEN RETURN 0; END IF;
    IF x >= 1 THEN RETURN 1; END IF;

    bt := EXP(
        log_gamma(a + b)
        - log_gamma(a)
        - log_gamma(b)
        + a * LN(x)
        + b * LN(1 - x)
    );

    IF x < (a + 1) / (a + b + 2) THEN
        RETURN bt * beta_fraction(a, b, x) / a;
    END IF;

    RETURN 1 - bt * beta_fraction(b, a, 1 - x) / b;
END;
$$;

-- Two-sided Student t-test p-value.

CREATE OR REPLACE FUNCTION student_t_pvalue(
    t_statistic DOUBLE PRECISION,
    degrees_freedom DOUBLE PRECISION
)
RETURNS DOUBLE PRECISION
LANGUAGE plpgsql
IMMUTABLE
STRICT
AS $$
BEGIN
    IF degrees_freedom <= 0 THEN
        RAISE EXCEPTION 'Degrees of freedom must be positive.';
    END IF;

    RETURN regularized_beta(
        degrees_freedom /
            (degrees_freedom + t_statistic * t_statistic),
        degrees_freedom / 2,
        0.5
    );
END;
$$;

-- ============================================================
-- 4. CUPED AND WELCH ANALYSIS
-- ============================================================

CREATE OR REPLACE VIEW experiment_raw_statistics AS
WITH latest AS (
    SELECT
        experiment_id,
        MAX(look_number) AS latest_look
    FROM observations
    GROUP BY experiment_id
),
base AS (
    SELECT
        o.experiment_id,
        o.look_number,
        o.variant,
        o.outcome,
        o.pre_period,
        e.experiment_name,
        e.alpha,
        e.planned_looks
    FROM observations o
    JOIN latest l
        ON l.experiment_id = o.experiment_id
        AND l.latest_look = o.look_number
    JOIN experiments e
        ON e.experiment_id = o.experiment_id
),
group_statistics AS (
    SELECT
        experiment_id,
        experiment_name,
        alpha,
        planned_looks,
        look_number,

        COUNT(*) FILTER (
            WHERE variant = 'control'
        ) AS control_n,

        COUNT(*) FILTER (
            WHERE variant = 'treatment'
        ) AS treatment_n,

        AVG(outcome) FILTER (
            WHERE variant = 'control'
        ) AS control_mean,

        AVG(outcome) FILTER (
            WHERE variant = 'treatment'
        ) AS treatment_mean,

        VAR_SAMP(outcome) FILTER (
            WHERE variant = 'control'
        ) AS control_variance,

        VAR_SAMP(outcome) FILTER (
            WHERE variant = 'treatment'
        ) AS treatment_variance,

        COUNT(*) FILTER (
            WHERE pre_period IS NULL
        ) AS missing_pre_count,

        VAR_SAMP(pre_period) AS pre_variance,

        AVG(pre_period) AS pre_mean,

        AVG(outcome) AS overall_mean,

        AVG(pre_period * outcome)
            - AVG(pre_period) * AVG(outcome) AS covariance_pre_outcome,

        AVG(outcome * outcome)
            - AVG(outcome) * AVG(outcome) AS overall_variance,

        COUNT(*) AS total_n

    FROM base
    GROUP BY
        experiment_id,
        experiment_name,
        alpha,
        planned_looks,
        look_number
),
cuped AS (
    SELECT
        *,
        CASE
            WHEN missing_pre_count = 0
                AND pre_variance > 0
            THEN covariance_pre_outcome / pre_variance
            ELSE 0
        END AS theta
    FROM group_statistics
),
adjusted AS (
    SELECT
        c.*,

        CASE
            WHEN missing_pre_count = 0
                AND pre_variance > 0
            THEN control_mean - theta * (
                AVG(pre_period) FILTER (
                    WHERE variant = 'control'
                ) - pre_mean
            )
            ELSE control_mean
        END AS adjusted_control_mean,

        CASE
            WHEN missing_pre_count = 0
                AND pre_variance > 0
            THEN treatment_mean - theta * (
                AVG(pre_period) FILTER (
                    WHERE variant = 'treatment'
                ) - pre_mean
            )
            ELSE treatment_mean
        END AS adjusted_treatment_mean

    FROM cuped c
    JOIN base b USING (experiment_id, look_number)
    GROUP BY
        c.experiment_id,
        c.experiment_name,
        c.alpha,
        c.planned_looks,
        c.look_number,
        c.control_n,
        c.treatment_n,
        c.control_mean,
        c.treatment_mean,
        c.control_variance,
        c.treatment_variance,
        c.missing_pre_count,
        c.pre_variance,
        c.pre_mean,
        c.overall_mean,
        c.covariance_pre_outcome,
        c.overall_variance,
        c.total_n,
        c.theta
),
adjusted_variance AS (
    SELECT
        experiment_id,

        VAR_SAMP(
            outcome - theta * (pre_period - pre_mean)
        ) FILTER (
            WHERE pre_period IS NOT NULL
        ) AS adjusted_variance

    FROM base
    JOIN cuped USING (experiment_id)
    GROUP BY experiment_id
),
final_statistics AS (
    SELECT
        a.*,
        av.adjusted_variance,

        CASE
            WHEN a.missing_pre_count = 0
                AND a.overall_variance > 0
            THEN GREATEST(
                0,
                1 - av.adjusted_variance / a.overall_variance
            )
            ELSE 0
        END AS variance_reduction

    FROM adjusted a
    LEFT JOIN adjusted_variance av USING (experiment_id)
)
SELECT
    *,
    adjusted_treatment_mean - adjusted_control_mean AS effect,

    CASE
        WHEN missing_pre_count = 0
            AND adjusted_variance IS NOT NULL
        THEN adjusted_variance / control_n
            + adjusted_variance / treatment_n

        ELSE control_variance / control_n
            + treatment_variance / treatment_n
    END AS se_squared

FROM final_statistics;

-- ============================================================
-- 5. FINAL EXPERIMENT ANALYSIS
-- ============================================================

CREATE OR REPLACE VIEW experiment_analysis AS
WITH valid AS (
    SELECT
        *,
        SQRT(se_squared) AS standard_error
    FROM experiment_raw_statistics
    WHERE control_n >= 2
      AND treatment_n >= 2
),
welch AS (
    SELECT
        *,
        CASE
            WHEN se_squared = 0 THEN
                CASE WHEN effect = 0 THEN 1.0 ELSE 0.0 END

            ELSE
                student_t_pvalue(
                    ABS(effect / SQRT(se_squared)),

                    POWER(se_squared, 2) /
                    (
                        POWER(control_variance / control_n, 2)
                            / (control_n - 1)
                        +
                        POWER(treatment_variance / treatment_n, 2)
                            / (treatment_n - 1)
                    )
                )
        END AS raw_p_value
    FROM valid
),
sequential AS (
    SELECT
        *,
        LEAST(
            1.0,
            raw_p_value * planned_looks
        ) AS sequential_p_value
    FROM welch
),
holm AS (
    SELECT
        *,
        COUNT(*) OVER () AS family_size,

        ROW_NUMBER() OVER (
            ORDER BY sequential_p_value, experiment_id
        ) AS p_rank

    FROM sequential
),
holm_values AS (
    SELECT
        *,
        LEAST(
            1.0,
            sequential_p_value * (family_size - p_rank + 1)
        ) AS unbounded_holm_p
    FROM holm
)
SELECT
    *,

    MAX(unbounded_holm_p) OVER (
        ORDER BY p_rank
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS holm_adjusted_p_value,

    (
        MAX(unbounded_holm_p) OVER (
            ORDER BY p_rank
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) < alpha
    ) AS statistically_significant

FROM holm_values;

-- ============================================================
-- 6. EXPERIMENT QUALITY DIAGNOSTICS
-- ============================================================

CREATE OR REPLACE VIEW experiment_quality AS
WITH latest AS (
    SELECT
        experiment_id,
        MAX(look_number) AS latest_look
    FROM observations
    GROUP BY experiment_id
)
SELECT
    e.experiment_id,
    e.experiment_name,
    e.planned_looks,
    l.latest_look,

    COUNT(*) FILTER (
        WHERE o.variant = 'control'
    ) AS control_n,

    COUNT(*) FILTER (
        WHERE o.variant = 'treatment'
    ) AS treatment_n,

    COUNT(*) FILTER (
        WHERE o.pre_period IS NULL
    ) AS missing_pre_period,

    COUNT(DISTINCT o.participant_key) AS unique_participants,

    ARRAY_REMOVE(ARRAY[
        CASE
            WHEN COUNT(*) FILTER (
                WHERE o.variant = 'control'
            ) < 2
            THEN 'Insufficient control observations'
        END,

        CASE
            WHEN COUNT(*) FILTER (
                WHERE o.variant = 'treatment'
            ) < 2
            THEN 'Insufficient treatment observations'
        END,

        CASE
            WHEN COUNT(*) FILTER (
                WHERE o.variant = 'control'
            ) <>
            COUNT(*) FILTER (
                WHERE o.variant = 'treatment'
            )
            THEN 'Unequal group sizes'
        END,

        CASE
            WHEN COUNT(*) FILTER (
                WHERE o.pre_period IS NULL
            ) > 0
            THEN 'Missing CUPED covariates'
        END,

        CASE
            WHEN l.latest_look > e.planned_looks
            THEN 'Observed look exceeds planned looks'
        END,

        CASE
            WHEN l.latest_look < e.planned_looks
            THEN 'Not all planned looks completed'
        END

    ], NULL) AS warnings

FROM experiments e
JOIN latest l USING (experiment_id)
JOIN observations o
    ON o.experiment_id = e.experiment_id
    AND o.look_number = l.latest_look

GROUP BY
    e.experiment_id,
    e.experiment_name,
    e.planned_looks,
    l.latest_look;

-- ============================================================
-- 7. POWER ANALYSIS
-- ============================================================

CREATE OR REPLACE FUNCTION required_sample_size(
    p_sigma DOUBLE PRECISION,
    p_mde DOUBLE PRECISION,
    p_alpha DOUBLE PRECISION,
    p_power DOUBLE PRECISION,
    p_looks INTEGER DEFAULT 1
)
RETURNS BIGINT
LANGUAGE plpgsql
IMMUTABLE
STRICT
AS $$
DECLARE
    adjusted_alpha DOUBLE PRECISION;
    z_alpha DOUBLE PRECISION;
    z_power DOUBLE PRECISION;
BEGIN
    IF p_sigma <= 0 OR p_mde <= 0 OR p_looks < 1 THEN
        RAISE EXCEPTION 'Invalid sample size parameters.';
    END IF;

    IF p_alpha <= 0 OR p_alpha >= 1
        OR p_power <= 0 OR p_power >= 1 THEN
        RAISE EXCEPTION 'Alpha and power must be between zero and one.';
    END IF;

    adjusted_alpha := p_alpha / p_looks;

    z_alpha := normal_quantile(1 - adjusted_alpha / 2);
    z_power := normal_quantile(p_power);

    RETURN CEIL(
        2 * POWER(p_sigma, 2)
        * POWER(z_alpha + z_power, 2)
        / POWER(p_mde, 2)
    )::BIGINT;
END;
$$;

CREATE OR REPLACE VIEW experiment_power_analysis AS
SELECT
    experiment_id,
    experiment_name,
    alpha,
    target_power,
    minimum_detectable_effect,
    assumed_standard_deviation,
    planned_looks,

    required_sample_size(
        assumed_standard_deviation,
        minimum_detectable_effect,
        alpha,
        target_power,
        planned_looks
    ) AS required_sample_per_group,

    2 * required_sample_size(
        assumed_standard_deviation,
        minimum_detectable_effect,
        alpha,
        target_power,
        planned_looks
    ) AS required_total_sample

FROM experiments;

-- ============================================================
-- 8. REPORTING QUERIES
-- ============================================================

-- Register an experiment.
INSERT INTO experiments (
    experiment_name,
    description,
    planned_looks,
    alpha,
    target_power,
    minimum_detectable_effect,
    assumed_standard_deviation
)
VALUES (
    'checkout_experiment',
    'Checkout conversion improvement experiment',
    3,
    0.05,
    0.80,
    1.0,
    5.0
)
ON CONFLICT (experiment_name) DO NOTHING;

-- Example participant observations.
-- Replace the participant identifiers and measurements with real data.

INSERT INTO observations (
    experiment_id,
    participant_key,
    look_number,
    variant,
    outcome,
    pre_period
)
SELECT
    e.experiment_id,
    v.participant_key,
    v.look_number,
    v.variant,
    v.outcome,
    v.pre_period
FROM experiments e
CROSS JOIN (
    VALUES
        ('participant_001', 1, 'control', 10.2, 9.8),
        ('participant_002', 1, 'control', 10.5, 10.0),
        ('participant_003', 1, 'control', 9.9, 9.5),
        ('participant_004', 1, 'control', 10.7, 10.2),
        ('participant_005', 1, 'treatment', 11.4, 10.1),
        ('participant_006', 1, 'treatment', 11.8, 10.3),
        ('participant_007', 1, 'treatment', 11.2, 9.9),
        ('participant_008', 1, 'treatment', 12.0, 10.5)
) AS v(
    participant_key,
    look_number,
    variant,
    outcome,
    pre_period
)
WHERE e.experiment_name = 'checkout_experiment'
ON CONFLICT (
    experiment_id,
    participant_key,
    look_number
) DO NOTHING;

-- Main experiment report.
SELECT
    experiment_name,
    look_number,
    control_n,
    treatment_n,
    adjusted_control_mean,
    adjusted_treatment_mean,
    effect,
    standard_error,
    raw_p_value,
    sequential_p_value,
    holm_adjusted_p_value,
    theta,
    variance_reduction,
    statistically_significant
FROM experiment_analysis
ORDER BY holm_adjusted_p_value;

-- Quality report.
SELECT *
FROM experiment_quality
ORDER BY experiment_name;

-- Power report.
SELECT *
FROM experiment_power_analysis
ORDER BY experiment_name;

-- ============================================================
-- 9. TECHNICAL LIMITATIONS
-- ============================================================

/*
1. Sequential testing:
   Bonferroni correction multiplies the raw p-value by the planned
   number of looks. It is conservative and is not a formal
   information-based group-sequential design.

2. Multiple testing:
   Holm-Bonferroni controls family-wise error across experiments
   included in the analysis view.

3. CUPED:
   Uses pre-treatment covariates and a pooled linear adjustment.
   Covariate values must be measured before treatment assignment.
   The adjusted variance estimate is pooled and should be checked
   for variance heterogeneity in production applications.

4. Power analysis:
   Uses a normal approximation for two independent groups.
   It assumes equal allocation and does not model attrition,
   clustering, repeated measurements, or noncompliance.

5. Randomization:
   Statistical adjustment cannot repair invalid randomization,
   sample-ratio mismatch, interference, or selection bias.

6. Production:
   Protect participant identifiers, restrict table access,
   establish an immutable analysis plan, and audit experiment changes.
*/
