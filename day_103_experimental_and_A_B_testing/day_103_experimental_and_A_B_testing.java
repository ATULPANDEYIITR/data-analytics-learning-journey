/*
 * Experimentation and A/B Testing
 * Java 17 independent implementation.
 *
 * Compile: javac ABTesting.java
 * Run:     java ABTesting
 */

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HashMap;
import java.util.Map;

public class ABTesting {

    private static void validateProbability(double value, String name) {
        if (!Double.isFinite(value) || value <= 0 || value >= 1) {
            throw new IllegalArgumentException(
                name + " must be between 0 and 1."
            );
        }
    }

    private static double normalCDF(double x) {
        return 0.5 * (1 + erf(x / Math.sqrt(2)));
    }

    private static double erf(double x) {
        double sign = Math.signum(x);
        x = Math.abs(x);

        double t = 1.0 / (1.0 + 0.3275911 * x);

        double polynomial =
            (((((1.061405429 * t - 1.453152027) * t
            + 1.421413741) * t - 0.284496736) * t
            + 0.254829592) * t);

        return sign * (1 - polynomial * Math.exp(-x*x));
    }

    private static double inverseNormal(double p) {
        validateProbability(p, "Probability");

        double[] a = {
            -39.69683028665376, 220.9460984245205,
            -275.9285104469687, 138.357751867269,
            -30.66479806614716, 2.506628277459239
        };

        double[] b = {
            -54.47609879822406, 161.5858368580409,
            -155.6989798598866, 66.80131188771972,
            -13.28068155288572
        };

        double[] c = {
            -0.007784894002430293, -0.3223964580411365,
            -2.400758277161838, -2.549732539343734,
            4.374664141464968, 2.938163982698783
        };

        double[] d = {
            0.007784695709041462, 0.3224671290700398,
            2.445134137142996, 3.754408661907416
        };

        if (p < 0.02425) {
            double q = Math.sqrt(-2 * Math.log(p));
            return (((((c[0]*q+c[1])*q+c[2])*q+c[3])*q+c[4])*q+c[5]) /
                ((((d[0]*q+d[1])*q+d[2])*q+d[3])*q+1);
        }

        if (p > 0.97575) {
            double q = Math.sqrt(-2 * Math.log(1-p));
            return -(((((c[0]*q+c[1])*q+c[2])*q+c[3])*q+c[4])*q+c[5]) /
                ((((d[0]*q+d[1])*q+d[2])*q+d[3])*q+1);
        }

        double q = p - 0.5;
        double r = q*q;

        return (((((a[0]*r+a[1])*r+a[2])*r+a[3])*r+a[4])*r+a[5])*q /
            (((((b[0]*r+b[1])*r+b[2])*r+b[3])*r+b[4])*r+1);
    }

    public static String randomize(
        String userId, String seed, double treatmentRatio
    ) throws NoSuchAlgorithmException {

        if (userId == null || userId.isBlank()) {
            throw new IllegalArgumentException("User ID cannot be empty.");
        }

        if (!Double.isFinite(treatmentRatio) ||
            treatmentRatio <= 0 || treatmentRatio >= 1) {
            throw new IllegalArgumentException("Invalid treatment ratio.");
        }

        MessageDigest digest = MessageDigest.getInstance("SHA-256");

        byte[] hash = digest.digest(
            (seed + ":" + userId).getBytes(StandardCharsets.UTF_8)
        );

        long bits = 0;

        for (int i = 0; i < 8; i++) {
            bits = (bits << 8) | (hash[i] & 0xffL);
        }

        double value = (double) (bits >>> 1) /
                       (double) Long.MAX_VALUE;

        return value < treatmentRatio ? "treatment" : "control";
    }

    public static long calculateSampleSize(
        double baseline, double mde, double alpha, double power
    ) {
        validateProbability(baseline, "Baseline");
        validateProbability(alpha, "Alpha");
        validateProbability(power, "Power");

        if (!Double.isFinite(mde) || mde <= 0 || baseline + mde >= 1) {
            throw new IllegalArgumentException("Invalid MDE.");
        }

        double treatment = baseline + mde;
        double pooled = (baseline + treatment) / 2;

        double za = inverseNormal(1-alpha/2);
        double zp = inverseNormal(power);

        double numerator = Math.pow(
            za * Math.sqrt(2 * pooled * (1-pooled)) +
            zp * Math.sqrt(
                baseline * (1-baseline) +
                treatment * (1-treatment)
            ), 2
        );

        double result = Math.ceil(numerator / (mde*mde));

        if (!Double.isFinite(result) || result > Long.MAX_VALUE) {
            throw new ArithmeticException("Sample size overflow.");
        }

        return (long) result;
    }

    static class Result {
        double controlRate;
        double treatmentRate;
        double absoluteLift;
        double relativeLift;
        double zScore;
        double pValue;
        double ciLow;
        double ciHigh;
        boolean relativeDefined;
        boolean statisticallySignificant;
        boolean practicallySignificant;

        Result(double p1, double p2, double difference,
               double relativeLift, double z, double pValue,
               double ciLow, double ciHigh, boolean relativeDefined,
               boolean statisticallySignificant,
               boolean practicallySignificant) {

            this.controlRate = p1;
            this.treatmentRate = p2;
            this.absoluteLift = difference;
            this.relativeLift = relativeLift;
            this.zScore = z;
            this.pValue = pValue;
            this.ciLow = ciLow;
            this.ciHigh = ciHigh;
            this.relativeDefined = relativeDefined;
            this.statisticallySignificant = statisticallySignificant;
            this.practicallySignificant = practicallySignificant;
        }
    }

    public static Result analyze(
        long cn, long cc, long tn, long tc,
        double alpha, double mde
    ) {
        if (cn <= 0 || tn <= 0 || cc < 0 || cc > cn ||
            tc < 0 || tc > tn) {
            throw new IllegalArgumentException("Invalid sample data.");
        }

        validateProbability(alpha, "Alpha");

        if (!Double.isFinite(mde) || mde <= 0) {
            throw new IllegalArgumentException("MDE must be positive.");
        }

        double p1 = (double) cc / cn;
        double p2 = (double) tc / tn;
        double difference = p2 - p1;

        double pooled = ((double) cc + tc) / ((double) cn + tn);

        double se = Math.sqrt(
            pooled * (1-pooled) * (1.0/cn + 1.0/tn)
        );

        double z;
        double pValue;

        if (se == 0) {
            z = difference == 0 ? 0 : Math.copySign(
                Double.POSITIVE_INFINITY, difference
            );
            pValue = difference == 0 ? 1 : 0;
        } else {
            z = difference / se;
            pValue = Math.min(1, 2 * (1-normalCDF(Math.abs(z))));
        }

        double unpooledSE = Math.sqrt(
            p1*(1-p1)/cn + p2*(1-p2)/tn
        );

        double margin = inverseNormal(1-alpha/2) * unpooledSE;

        return new Result(
            p1, p2, difference,
            p1 > 0 ? difference/p1 : 0,
            z, pValue,
            difference-margin, difference+margin,
            p1 > 0,
            pValue < alpha,
            difference >= mde
        );
    }

    private static Map<String, String> parseArguments(String[] args) {
        Map<String, String> values = new HashMap<>();

        values.put("--control-n", "10000");
        values.put("--control-conversions", "1000");
        values.put("--treatment-n", "10000");
        values.put("--treatment-conversions", "1150");
        values.put("--baseline", "0.10");
        values.put("--mde", "0.01");
        values.put("--alpha", "0.05");
        values.put("--power", "0.80");
        values.put("--seed", "experiment-2026");
        values.put("--user-id", "user-001");

        for (int i = 0; i < args.length; i++) {
            String key = args[i];

            if (!values.containsKey(key)) {
                throw new IllegalArgumentException("Unknown argument: " + key);
            }

            if (i + 1 >= args.length || args[i+1].startsWith("--")) {
                throw new IllegalArgumentException("Missing value: " + key);
            }

            values.put(key, args[++i]);
        }

        return values;
    }

    private static long getLong(Map<String, String> values, String key) {
        return Long.parseLong(values.get(key));
    }

    private static double getDouble(Map<String, String> values, String key) {
        double value = Double.parseDouble(values.get(key));

        if (!Double.isFinite(value)) {
            throw new IllegalArgumentException("Invalid number: " + key);
        }

        return value;
    }

    private static String percent(double value) {
        return String.format("%.4f%%", value * 100);
    }

    public static void main(String[] args) {
        try {
            Map<String, String> options = parseArguments(args);

            Result result = analyze(
                getLong(options, "--control-n"),
                getLong(options, "--control-conversions"),
                getLong(options, "--treatment-n"),
                getLong(options, "--treatment-conversions"),
                getDouble(options, "--alpha"),
                getDouble(options, "--mde")
            );

            long required = calculateSampleSize(
                getDouble(options, "--baseline"),
                getDouble(options, "--mde"),
                getDouble(options, "--alpha"),
                getDouble(options, "--power")
            );

            System.out.println("\n========== A/B TESTING REPORT ==========");
            System.out.println("Control conversion rate:   " + percent(result.controlRate));
            System.out.println("Treatment conversion rate: " + percent(result.treatmentRate));
            System.out.println("Absolute lift:             " + percent(result.absoluteLift));
            System.out.println("Relative lift:             " +
                (result.relativeDefined ? percent(result.relativeLift) : "Undefined"));
            System.out.println("Z-score:                   " + result.zScore);
            System.out.printf("P-value:                   %.6f%n", result.pValue);
            System.out.println("Confidence interval:       [" +
                percent(result.ciLow) + ", " + percent(result.ciHigh) + "]");
            System.out.println("Statistically significant: " +
                result.statisticallySignificant);
            System.out.println("Practically significant:   " +
                result.practicallySignificant);
            System.out.println("Successful experiment:     " +
                (result.statisticallySignificant &&
                 result.practicallySignificant));

            System.out.println("\n========== SAMPLE SIZE PLANNING ==========");
            System.out.println("Required per group:        " + required);
            System.out.println("Required total:            " + Math.multiplyExact(required, 2));

            System.out.println("\n========== RANDOMIZATION ==========");
            System.out.println("User ID:                   " + options.get("--user-id"));
            System.out.println("Assigned group:            " +
                randomize(options.get("--user-id"),
                          options.get("--seed"), 0.5));

        } catch (Exception error) {
            System.err.println("Error: " + error.getMessage());
            System.exit(1);
        }
    }
}
