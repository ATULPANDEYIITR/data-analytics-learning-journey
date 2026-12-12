/*
 * Experimentation and A/B Testing
 * PostgreSQL implementation.
 *
 * Includes:
 * 1. Experiment configuration.
 * 2. Participant randomization.
 * 3. Conversion event storage.
 * 4. Sample size calculation.
 * 5. Statistical significance testing.
 * 6. Practical significance evaluation.
 *
 * Compatible with PostgreSQL 14+.
 */

BEGIN;

CREATE SCHEMA IF NOT EXISTS experimentation;

CREATE TABLE IF NOT EXISTS experimentation.experiments (
    experiment_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    experiment_name VARCHAR(200) NOT NULL,
    baseline_rate NUMERIC(12,10) NOT NULL,
    minimum_detectable_effect NUMERIC(12,10) NOT NULL,
    significance_level NUMERIC(8,6) NOT NULL DEFAULT 0.05,
    statistical_power NUMERIC(8,6) NOT NULL DEFAULT 0.80,
    treatment_ratio NUMERIC(8,6) NOT NULL DEFAULT 0.50,
    randomization_seed TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CHECK (baseline_rate > 0 AND baseline_rate < 1),
    CHECK (minimum_detectable_effect > 0),
    CHECK (baseline_rate + minimum_detectable_effect < 1),
    CHECK (significance_level > 0 AND significance_level < 1),
    CHECK (statistical_power > 0 AND statistical_power < 1),
    CHECK (treatment_ratio > 0 AND treatment_ratio < 1),
    CHECK (length(trim(experiment_name)) > 0),
    CHECK (length(randomization_seed) > 0)
);

CREATE TABLE IF NOT EXISTS experimentation.participants (
    experiment_id BIGINT NOT NULL
        REFERENCES experimentation.experiments(experiment_id)
        ON DELETE CASCADE,

    user_id TEXT NOT NULL,
    variant VARCHAR(10) NOT NULL,
    assigned_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (experiment_id, user_id),
    CHECK (length(trim(user_id)) > 0),
    CHECK (variant IN ('control', 'treatment'))
);

CREATE TABLE IF NOT EXISTS experimentation.conversions (
    conversion_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,

    experiment_id BIGINT NOT NULL,
    user_id TEXT NOT NULL,
    converted BOOLEAN NOT NULL,
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,

    FOREIGN KEY (experiment_id, user_id)
        REFERENCES experimentation.participants(experiment_id, user_id)
        ON DELETE CASCADE,

    UNIQUE (experiment_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_participants_variant
ON experimentation.participants(experiment_id, variant);

CREATE INDEX IF NOT EXISTS idx_conversions_experiment
ON experimentation.conversions(experiment_id);

-- Reproducible hash-based participant assignment.
-- SHA-256 produces a stable assignment for a seed and user ID.
CREATE OR REPLACE FUNCTION experimentation.assign_variant(
    p_user_id TEXT,
    p_seed TEXT,
    p_treatment_ratio NUMERIC DEFAULT 0.5
)
RETURNS TEXT
LANGUAGE plpgsql
IMMUTABLE
STRICT
AS $$
DECLARE
    v_hash TEXT;
    v_value NUMERIC;
BEGIN
    IF length(trim(p_user_id)) = 0 THEN
        RAISE EXCEPTION 'User ID cannot be empty.';
    END IF;

    IF p_treatment_ratio <= 0 OR p_treatment_ratio >= 1 THEN
        RAISE EXCEPTION 'Treatment ratio must be between 0 and 1.';
    END IF;

    v_hash := encode(
        digest(p_seed || ':' || p_user_id, 'sha256'),
        'hex'
    );

    -- Use the first 13 hexadecimal digits for a safe numeric conversion.
    v_value := ('x' || substring(v_hash, 1, 13))::bit(52)::bigint;

    v_value := v_value / 4503599627370496.0;

    RETURN CASE
        WHEN v_value < p_treatment_ratio THEN 'treatment'
        ELSE 'control'
    END;
END;
$$;

-- Requires pgcrypto for SHA-256.
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- Assign a participant once.
CREATE OR REPLACE FUNCTION experimentation.register_participant(
    p_experiment_id BIGINT,
    p_user_id TEXT
)
RETURNS TEXT
LANGUAGE plpgsql
AS $$
DECLARE
    v_experiment experimentation.experiments%ROWTYPE;
    v_variant TEXT;
BEGIN
    IF p_user_id IS NULL OR length(trim(p_user_id)) = 0 THEN
        RAISE EXCEPTION 'User ID is required.';
    END IF;

    SELECT *
    INTO v_experiment
    FROM experimentation.experiments
    WHERE experiment_id = p_experiment_id
    FOR SHARE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Experiment does not exist.';
    END IF;

    v_variant := experimentation.assign_variant(
        p_user_id,
        v_experiment.randomization_seed,
        v_experiment.treatment_ratio
    );

    INSERT INTO experimentation.participants(
        experiment_id, user_id, variant
    )
    VALUES (
        p_experiment_id, p_user_id, v_variant
    )
    ON CONFLICT (experiment_id, user_id)
    DO NOTHING;

    SELECT variant
    INTO v_variant
    FROM experimentation.participants
    WHERE experiment_id = p_experiment_id
      AND user_id = p_user_id;

    RETURN v_variant;
END;
$$;

-- Record one conversion outcome per participant.
CREATE OR REPLACE FUNCTION experimentation.record_conversion(
    p_experiment_id BIGINT,
    p_user_id TEXT,
    p_converted BOOLEAN
)
RETURNS VOID
LANGUAGE plpgsql
AS $$
BEGIN
    IF p_converted IS NULL THEN
        RAISE EXCEPTION 'Conversion outcome cannot be NULL.';
    END IF;

    INSERT INTO experimentation.conversions(
        experiment_id, user_id, converted
    )
    VALUES (
        p_experiment_id, p_user_id, p_converted
    )
    ON CONFLICT (experiment_id, user_id)
    DO UPDATE SET
        converted = EXCLUDED.converted,
        recorded_at = CURRENT_TIMESTAMP;
END;
$$;

-- Sample size using the normal approximation for two proportions.
CREATE OR REPLACE FUNCTION experimentation.calculate_sample_size(
    p_baseline NUMERIC,
    p_mde NUMERIC,
    p_alpha NUMERIC DEFAULT 0.05,
    p_power NUMERIC DEFAULT 0.80
)
RETURNS BIGINT
LANGUAGE plpgsql
IMMUTABLE
AS $$
DECLARE
    v_treatment DOUBLE PRECISION;
    v_pooled DOUBLE PRECISION;
    v_za DOUBLE PRECISION;
    v_zp DOUBLE PRECISION;
    v_result DOUBLE PRECISION;
BEGIN
    IF p_baseline <= 0 OR p_baseline >= 1 THEN
        RAISE EXCEPTION 'Baseline must be between 0 and 1.';
    END IF;

    IF p_mde <= 0 OR p_baseline + p_mde >= 1 THEN
        RAISE EXCEPTION 'Invalid minimum detectable effect.';
    END IF;

    IF p_alpha <= 0 OR p_alpha >= 1
       OR p_power <= 0 OR p_power >= 1 THEN
        RAISE EXCEPTION 'Alpha and power must be between 0 and 1.';
    END IF;

    v_treatment := (p_baseline + p_mde)::DOUBLE PRECISION;
    v_pooled := (
        (p_baseline + p_treatment) / 2
    )::DOUBLE PRECISION;

    -- Quantiles for the standard normal distribution.
    v_za := abs(
        (SELECT quantile
         FROM (
            SELECT 1 - p_alpha/2 AS probability
         ) q
         CROSS JOIN LATERAL (
            SELECT CASE
                WHEN probability = 0.975 THEN 1.959963984540054
                ELSE experimentation.normal_quantile(probability)
            END AS quantile
         ) z)
    );

    v_zp := experimentation.normal_quantile(p_power);

    v_result := power(
        v_za * sqrt(2*v_pooled*(1-v_pooled))
        + v_zp * sqrt(
            p_baseline::DOUBLE PRECISION *
            (1-p_baseline::DOUBLE PRECISION)
            + v_treatment*(1-v_treatment)
        ),
        2
    ) / power(p_mde::DOUBLE PRECISION, 2);

    IF v_result > 9223372036854775807::DOUBLE PRECISION THEN
        RAISE EXCEPTION 'Sample size overflow.';
    END IF;

    RETURN ceil(v_result)::BIGINT;
END;
$$;

-- Approximation to the inverse standard normal distribution.
CREATE OR REPLACE FUNCTION experimentation.normal_quantile(p DOUBLE PRECISION)
RETURNS DOUBLE PRECISION
LANGUAGE plpgsql
IMMUTABLE
STRICT
AS $$
DECLARE
    a DOUBLE PRECISION[] := ARRAY[
        -39.69683028665376, 220.9460984245205,
        -275.9285104469687, 138.357751867269,
        -30.66479806614716, 2.506628277459239
    ];

    b DOUBLE PRECISION[] := ARRAY[
        -54.47609879822406, 161.5858368580409,
        -155.6989798598866, 66.80131188771972,
        -13.28068155288572
    ];

    c DOUBLE PRECISION[] := ARRAY[
        -0.007784894002430293, -0.3223964580411365,
        -2.400758277161838, -2.549732539343734,
        4.374664141464968, 2.938163982698783
    ];

    d DOUBLE PRECISION[] := ARRAY[
        0.007784695709041462, 0.3224671290700398,
        2.445134137142996, 3.754408661907416
    ];

    q DOUBLE PRECISION;
    r DOUBLE PRECISION;
BEGIN
    IF p <= 0 OR p >= 1 THEN
        RAISE EXCEPTION 'Probability must be between 0 and 1.';
    END IF;

    IF p < 0.02425 THEN
        q := sqrt(-2*ln(p));

        RETURN (((((c[1]*q+c[2])*q+c[3])*q+c[4])*q+c[5])*q+c[6]) /
               ((((d[1]*q+d[2])*q+d[3])*q+d[4])*q+1);
    END IF;

    IF p > 0.97575 THEN
        q := sqrt(-2*ln(1-p));

        RETURN -(((((c[1]*q+c[2])*q+c[3])*q+c[4])*q+c[5])*q+c[6]) /
                ((((d[1]*q+d[2])*q+d[3])*q+d[4])*q+1);
    END IF;

    q := p - 0.5;
    r := q*q;

    RETURN (((((a[1]*r+a[2])*r+a[3])*r+a[4])*r+a[5])*r+a[6])*q /
           (((((b[1]*r+b[2])*r+b[3])*r+b[4])*r+b[5])*r+1);
END;
$$;

-- Statistical analysis using a two-sided pooled two-proportion z-test.
CREATE OR REPLACE FUNCTION experimentation.analyze_experiment(
    p_experiment_id BIGINT
)
RETURNS TABLE (
    control_sample BIGINT,
    treatment_sample BIGINT,
    control_conversions BIGINT,
    treatment_conversions BIGINT,
    control_rate NUMERIC,
    treatment_rate NUMERIC,
    absolute_lift NUMERIC,
    relative_lift NUMERIC,
    z_score NUMERIC,
    p_value NUMERIC,
    ci_lower NUMERIC,
    ci_upper NUMERIC,
    statistically_significant BOOLEAN,
    practically_significant BOOLEAN,
    successful_experiment BOOLEAN,
    required_per_group BIGINT
)
LANGUAGE plpgsql
AS $$
DECLARE
    e experimentation.experiments%ROWTYPE;
    cn BIGINT;
    tn BIGINT;
    cc BIGINT;
    tc BIGINT;
    p1 DOUBLE PRECISION;
    p2 DOUBLE PRECISION;
    pooled DOUBLE PRECISION;
    difference DOUBLE PRECISION;
    se DOUBLE PRECISION;
    unpooled_se DOUBLE PRECISION;
    z DOUBLE PRECISION;
    pv DOUBLE PRECISION;
    margin DOUBLE PRECISION;
    req BIGINT;
BEGIN
    SELECT *
    INTO e
    FROM experimentation.experiments
    WHERE experiment_id = p_experiment_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Experiment not found.';
    END IF;

    SELECT
        count(*) FILTER (WHERE p.variant = 'control'),
        count(*) FILTER (WHERE p.variant = 'treatment'),
        count(*) FILTER (
            WHERE p.variant = 'control' AND c.converted = TRUE
        ),
        count(*) FILTER (
            WHERE p.variant = 'treatment' AND c.converted = TRUE
        )
    INTO cn, tn, cc, tc
    FROM experimentation.participants p
    LEFT JOIN experimentation.conversions c
      ON c.experiment_id = p.experiment_id
     AND c.user_id = p.user_id
    WHERE p.experiment_id = p_experiment_id;

    IF cn = 0 OR tn = 0 THEN
        RAISE EXCEPTION 'Both groups must contain participants.';
    END IF;

    p1 := cc::DOUBLE PRECISION / cn;
    p2 := tc::DOUBLE PRECISION / tn;

    difference := p2 - p1;

    pooled := (cc + tc)::DOUBLE PRECISION / (cn + tn);

    se := sqrt(
        pooled * (1-pooled) *
        (1.0/cn + 1.0/tn)
    );

    IF se = 0 THEN
        z := CASE WHEN difference = 0 THEN 0
                  ELSE sign(difference) * 'Infinity'::DOUBLE PRECISION
             END;

        pv := CASE WHEN difference = 0 THEN 1 ELSE 0 END;
    ELSE
        z := difference / se;

        pv := CASE
            WHEN abs(z) > 8 THEN 0
            ELSE 2 * (1 - (
                0.5 * (1 + erf(z / sqrt(2.0)))
            ))
        END;

        pv := greatest(0, least(1, pv));
    END IF;

    unpooled_se := sqrt(
        p1*(1-p1)/cn + p2*(1-p2)/tn
    );

    margin := experimentation.normal_quantile(
        1-e.significance_level/2
    ) * unpooled_se;

    req := experimentation.calculate_sample_size(
        e.baseline_rate,
        e.minimum_detectable_effect,
        e.significance_level,
        e.statistical_power
    );

    RETURN QUERY SELECT
        cn, tn, cc, tc,
        p1::NUMERIC,
        p2::NUMERIC,
        difference::NUMERIC,
        CASE WHEN p1 > 0 THEN (difference/p1)::NUMERIC
             ELSE NULL END,
        z::NUMERIC,
        pv::NUMERIC,
        (difference-margin)::NUMERIC,
        (difference+margin)::NUMERIC,
        (pv < e.significance_level),
        (difference >= e.minimum_detectable_effect),
        (pv < e.significance_level
         AND difference >= e.minimum_detectable_effect),
        req;
END;
$$;

COMMIT;

/*
 * Example usage.
 *
 * CREATE EXPERIMENT
 *
 * INSERT INTO experimentation.experiments (
 *     experiment_name,
 *     baseline_rate,
 *     minimum_detectable_effect,
 *     significance_level,
 *     statistical_power,
 *     treatment_ratio,
 *     randomization_seed
 * )
 * VALUES (
 *     'Checkout Optimization',
 *     0.10,
 *     0.01,
 *     0.05,
 *     0.80,
 *     0.50,
 *     'experiment-2026'
 * )
 * RETURNING experiment_id;
 *
 * REGISTER PARTICIPANTS
 *
 * SELECT experimentation.register_participant(1, 'user-001');
 * SELECT experimentation.register_participant(1, 'user-002');
 *
 * RECORD OUTCOMES
 *
 * SELECT experimentation.record_conversion(1, 'user-001', TRUE);
 * SELECT experimentation.record_conversion(1, 'user-002', FALSE);
 *
 * SAMPLE SIZE
 *
 * SELECT experimentation.calculate_sample_size(
 *     0.10, 0.01, 0.05, 0.80
 * );
 *
 * ANALYZE
 *
 * SELECT * FROM experimentation.analyze_experiment(1);
 */
