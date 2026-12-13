import java.io.BufferedReader;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

/*
 * Advanced Experimentation Analysis Toolkit
 * Java 17 implementation.
 *
 * Features:
 * - Welch's two-sample t-test
 * - Holm-Bonferroni correction
 * - Bonferroni sequential-testing correction
 * - CUPED adjustment
 * - Power and sample-size analysis
 * - Input and experiment-quality validation
 *
 * CSV:
 * experiment,look,variant,outcome,pre_period
 */

public class AdvancedExperimentation {

    record Observation(
        String experiment,
        int look,
        String variant,
        double outcome,
        Double pre
    ) {}

    static class Result {
        String name;
        int controlN;
        int treatmentN;
        double controlMean;
        double treatmentMean;
        double effect;
        double standardError;
        double pValue;
        double adjustedP;
        double theta;
        double reduction;
        List<String> warnings = new ArrayList<>();
    }

    record TestResult(
        double effect,
        double standardError,
        double pValue
    ) {}

    record CupedResult(
        double[] control,
        double[] treatment,
        double theta,
        double reduction
    ) {}

    static void validateProbability(double value, String name) {
        if (!(value > 0 && value < 1)) {
            throw new IllegalArgumentException(
                name + " must be between zero and one."
            );
        }
    }

    static double mean(double[] values) {
        if (values.length == 0) {
            throw new IllegalArgumentException("Empty data.");
        }

        return Arrays.stream(values).average().orElseThrow();
    }

    static double variance(double[] values) {
        if (values.length < 2) {
            throw new IllegalArgumentException(
                "At least two observations are required."
            );
        }

        double m = mean(values);
        double sum = 0;

        for (double value : values) {
            sum += Math.pow(value - m, 2);
        }

        return sum / (values.length - 1);
    }

    static double normalQuantile(double p) {
        validateProbability(p, "Probability");

        double[] a = {
            -39.6968302866538, 220.946098424521,
            -275.928510447, 138.357751867,
            -30.6647980661, 2.50662827746
        };

        double[] b = {
            -54.4760987982, 161.585836858,
            -155.69897986, 66.8013118877,
            -13.2806815529
        };

        double[] c = {
            -0.00778489400243, -0.322396458041,
            -2.40075827716, -2.54973253934,
            4.37466414146, 2.9381639827
        };

        double[] d = {
            0.00778469570904, 0.322467129070,
            2.44513413714, 3.75440866191
        };

        double low = 0.02425;
        double high = 1 - low;

        if (p < low) {
            double q = Math.sqrt(-2 * Math.log(p));

            return (((((c[0]*q+c[1])*q+c[2])*q+c[3])*q+c[4])*q+c[5])
                / ((((d[0]*q+d[1])*q+d[2])*q+d[3])*q+1);
        }

        if (p > high) {
            return -normalQuantile(1 - p);
        }

        double q = p - 0.5;
        double r = q * q;

        return (((((a[0]*r+a[1])*r+a[2])*r+a[3])*r+a[4])*r+a[5])*q
            / (((((b[0]*r+b[1])*r+b[2])*r+b[3])*r+b[4])*r+1);
    }

    static double logGamma(double z) {
        double[] coefficients = {
            676.5203681218851, -1259.1392167224028,
            771.3234287776531, -176.6150291621406,
            12.507343278686905, -0.13857109526572012,
            9.984369578019572e-6, 1.5056327351493116e-7
        };

        if (z < 0.5) {
            return Math.log(Math.PI)
                - Math.log(Math.sin(Math.PI * z))
                - logGamma(1 - z);
        }

        z -= 1;
        double x = 0.99999999999980993;

        for (int i = 0; i < coefficients.length; i++) {
            x += coefficients[i] / (z + i + 1);
        }

        double t = z + 7.5;

        return 0.5 * Math.log(2 * Math.PI)
            + (z + 0.5) * Math.log(t) - t + Math.log(x);
    }

    static double betaFraction(double a, double b, double x) {
        double qab = a + b;
        double qap = a + 1;
        double qam = a - 1;

        double c = 1;
        double d = 1 - qab * x / qap;

        if (Math.abs(d) < 1e-300) d = 1e-300;

        d = 1 / d;
        double h = d;

        for (int m = 1; m <= 200; m++) {
            int m2 = 2 * m;

            double aa = m * (b - m) * x
                / ((qam + m2) * (a + m2));

            d = 1 + aa * d;
            if (Math.abs(d) < 1e-300) d = 1e-300;

            c = 1 + aa / c;
            if (Math.abs(c) < 1e-300) c = 1e-300;

            d = 1 / d;
            h *= d * c;

            aa = -(a + m) * (qab + m) * x
                / ((a + m2) * (qap + m2));

            d = 1 + aa * d;
            if (Math.abs(d) < 1e-300) d = 1e-300;

            c = 1 + aa / c;
            if (Math.abs(c) < 1e-300) c = 1e-300;

            d = 1 / d;

            double delta = d * c;
            h *= delta;

            if (Math.abs(delta - 1) < 3e-14) break;
        }

        return h;
    }

    static double regularizedBeta(double x, double a, double b) {
        if (x <= 0) return 0;
        if (x >= 1) return 1;

        double bt = Math.exp(
            logGamma(a + b) - logGamma(a) - logGamma(b)
            + a * Math.log(x) + b * Math.log1p(-x)
        );

        if (x < (a + 1) / (a + b + 2)) {
            return bt * betaFraction(a, b, x) / a;
        }

        return 1 - bt * betaFraction(b, a, 1 - x) / b;
    }

    static TestResult welchTest(
        double[] control,
        double[] treatment
    ) {
        double mx = mean(control);
        double my = mean(treatment);

        double vx = variance(control);
        double vy = variance(treatment);

        double effect = my - mx;

        double seSquared =
            vx / control.length + vy / treatment.length;

        if (seSquared == 0) {
            return new TestResult(
                effect,
                0,
                effect == 0 ? 1 : 0
            );
        }

        double se = Math.sqrt(seSquared);

        double numerator = seSquared * seSquared;

        double denominator =
            Math.pow(vx / control.length, 2) / (control.length - 1)
            + Math.pow(vy / treatment.length, 2)
                / (treatment.length - 1);

        double df = numerator / denominator;
        double t = Math.abs(effect) / se;

        double p = regularizedBeta(
            df / (df + t * t),
            df / 2,
            0.5
        );

        return new TestResult(
            effect,
            se,
            Math.max(0, Math.min(1, p))
        );
    }

    static CupedResult cuped(
        List<Observation> control,
        List<Observation> treatment
    ) {
        List<Observation> all = new ArrayList<>();
        all.addAll(control);
        all.addAll(treatment);

        boolean complete = all.stream()
            .allMatch(row -> row.pre() != null);

        if (!complete) {
            return new CupedResult(
                control.stream().mapToDouble(Observation::outcome).toArray(),
                treatment.stream().mapToDouble(Observation::outcome).toArray(),
                0,
                0
            );
        }

        double[] outcomes = all.stream()
            .mapToDouble(Observation::outcome).toArray();

        double[] pre = all.stream()
            .mapToDouble(Observation::pre).toArray();

        double preMean = mean(pre);
        double outcomeMean = mean(outcomes);

        double preVariance = variance(pre);

        if (preVariance == 0) {
            return new CupedResult(
                control.stream().mapToDouble(Observation::outcome).toArray(),
                treatment.stream().mapToDouble(Observation::outcome).toArray(),
                0,
                0
            );
        }

        double covariance = 0;

        for (int i = 0; i < outcomes.length; i++) {
            covariance +=
                (pre[i] - preMean) * (outcomes[i] - outcomeMean);
        }

        covariance /= outcomes.length;

        double theta = covariance / preVariance;

        double[] adjusted = new double[outcomes.length];

        for (int i = 0; i < outcomes.length; i++) {
            adjusted[i] = outcomes[i]
                - theta * (pre[i] - preMean);
        }

        double originalVariance = variance(outcomes);
        double adjustedVariance = variance(adjusted);

        double reduction = originalVariance > 0
            ? Math.max(0, 1 - adjustedVariance / originalVariance)
            : 0;

        return new CupedResult(
            Arrays.copyOfRange(adjusted, 0, control.size()),
            Arrays.copyOfRange(adjusted, control.size(), adjusted.length),
            theta,
            reduction
        );
    }

    static List<Observation> loadCSV(Path path) throws IOException {
        List<Observation> observations = new ArrayList<>();

        try (BufferedReader reader = Files.newBufferedReader(
            path, StandardCharsets.UTF_8
        )) {
            String headerLine = reader.readLine();

            if (headerLine == null) {
                throw new IllegalArgumentException("CSV is empty.");
            }

            String[] headers = headerLine.replace("\uFEFF", "")
                .split(",", -1);

            Map<String, Integer> columns = new HashMap<>();

            for (int i = 0; i < headers.length; i++) {
                columns.put(headers[i].trim(), i);
            }

            List<String> required = List.of(
                "experiment", "look", "variant",
                "outcome", "pre_period"
            );

            for (String column : required) {
                if (!columns.containsKey(column)) {
                    throw new IllegalArgumentException(
                        "Missing CSV column: " + column
                    );
                }
            }

            String line;
            int lineNumber = 1;

            while ((line = reader.readLine()) != null) {
                lineNumber++;

                if (line.isBlank()) continue;

                String[] fields = line.split(",", -1);

                if (fields.length != headers.length) {
                    throw new IllegalArgumentException(
                        "Invalid CSV row " + lineNumber
                    );
                }

                try {
                    String experiment =
                        fields[columns.get("experiment")].trim();

                    String variant =
                        fields[columns.get("variant")].trim()
                            .toLowerCase();

                    int look = Integer.parseInt(
                        fields[columns.get("look")].trim()
                    );

                    double outcome = Double.parseDouble(
                        fields[columns.get("outcome")].trim()
                    );

                    String preText =
                        fields[columns.get("pre_period")].trim();

                    Double pre = preText.isEmpty()
                        ? null
                        : Double.parseDouble(preText);

                    if (experiment.isEmpty()) {
                        throw new IllegalArgumentException(
                            "Empty experiment name."
                        );
                    }

                    if (!variant.equals("control")
                        && !variant.equals("treatment")) {
                        throw new IllegalArgumentException(
                            "Invalid variant."
                        );
                    }

                    if (look < 1 || !Double.isFinite(outcome)
                        || (pre != null && !Double.isFinite(pre))) {
                        throw new IllegalArgumentException(
                            "Invalid numeric data."
                        );
                    }

                    observations.add(new Observation(
                        experiment, look, variant, outcome, pre
                    ));

                } catch (RuntimeException exception) {
                    throw new IllegalArgumentException(
                        "Invalid row " + lineNumber + ": "
                            + exception.getMessage(),
                        exception
                    );
                }
            }
        }

        if (observations.isEmpty()) {
            throw new IllegalArgumentException("No observations found.");
        }

        return observations;
    }

    static void holmCorrection(List<Result> results) {
        List<Result> sorted = new ArrayList<>(results);

        sorted.sort(Comparator.comparingDouble(r -> r.pValue));

        double previous = 0;

        for (int i = 0; i < sorted.size(); i++) {
            Result result = sorted.get(i);

            double adjusted = Math.min(
                1,
                (sorted.size() - i) * result.pValue
            );

            previous = Math.max(previous, adjusted);
            result.adjustedP = previous;
        }
    }

    static List<Result> analyze(
        List<Observation> observations,
        int plannedLooks
    ) {
        Map<String, List<Observation>> groups = new TreeMap<>();

        for (Observation row : observations) {
            groups.computeIfAbsent(
                row.experiment(),
                key -> new ArrayList<>()
            ).add(row);
        }

        List<Result> results = new ArrayList<>();

        for (Map.Entry<String, List<Observation>> entry : groups.entrySet()) {
            List<Observation> rows = entry.getValue();

            int latestLook = rows.stream()
                .mapToInt(Observation::look)
                .max().orElseThrow();

            List<Observation> control = rows.stream()
                .filter(r -> r.look() == latestLook
                    && r.variant().equals("control"))
                .toList();

            List<Observation> treatment = rows.stream()
                .filter(r -> r.look() == latestLook
                    && r.variant().equals("treatment"))
                .toList();

            if (control.size() < 2 || treatment.size() < 2) {
                System.err.println(
                    "WARNING: " + entry.getKey()
                        + ": insufficient observations."
                );
                continue;
            }

            CupedResult adjusted = cuped(control, treatment);

            TestResult test = welchTest(
                adjusted.control(),
                adjusted.treatment()
            );

            Result result = new Result();

            result.name = entry.getKey();
            result.controlN = control.size();
            result.treatmentN = treatment.size();
            result.controlMean = mean(adjusted.control());
            result.treatmentMean = mean(adjusted.treatment());
            result.effect = test.effect();
            result.standardError = test.standardError();
            result.pValue = Math.min(1, test.pValue() * plannedLooks);
            result.theta = adjusted.theta();
            result.reduction = adjusted.reduction();

            if (latestLook > plannedLooks) {
                result.warnings.add(
                    "Observed look exceeds planned looks."
                );
            }

            if (latestLook < plannedLooks) {
                result.warnings.add(
                    "Not all planned looks completed."
                );
            }

            if (rows.stream().anyMatch(r -> r.pre() == null)) {
                result.warnings.add(
                    "Missing pre-period data; CUPED unavailable."
                );
            }

            if (control.size() != treatment.size()) {
                result.warnings.add("Unequal group sizes.");
            }

            results.add(result);
        }

        holmCorrection(results);
        return results;
    }

    static long requiredSampleSize(
        double sigma,
        double mde,
        double alpha,
        double power,
        int looks
    ) {
        if (sigma <= 0 || mde <= 0 || looks < 1) {
            throw new IllegalArgumentException(
                "Invalid power analysis parameters."
            );
        }

        double adjustedAlpha = alpha / looks;

        double zAlpha = normalQuantile(1 - adjustedAlpha / 2);
        double zPower = normalQuantile(power);

        return (long) Math.ceil(
            2 * sigma * sigma
                * Math.pow(zAlpha + zPower, 2)
                / (mde * mde)
        );
    }

    static Map<String, String> parseArguments(String[] args) {
        Map<String, String> options = new HashMap<>();

        for (int i = 0; i < args.length; i++) {
            String key = args[i];

            if (!List.of(
                "--input", "--alpha", "--power",
                "--mde", "--sigma", "--looks"
            ).contains(key)) {
                throw new IllegalArgumentException(
                    "Unknown argument: " + key
                );
            }

            if (i + 1 >= args.length) {
                throw new IllegalArgumentException(
                    "Missing value for " + key
                );
            }

            options.put(key, args[++i]);
        }

        if (!options.containsKey("--input")) {
            throw new IllegalArgumentException(
                "Usage: java AdvancedExperimentation "
                    + "--input data.csv"
            );
        }

        return options;
    }

    public static void main(String[] args) {
        try {
            Map<String, String> options = parseArguments(args);

            double alpha = Double.parseDouble(
                options.getOrDefault("--alpha", "0.05")
            );

            double power = Double.parseDouble(
                options.getOrDefault("--power", "0.80")
            );

            double mde = Double.parseDouble(
                options.getOrDefault("--mde", "1.0")
            );

            double sigma = Double.parseDouble(
                options.getOrDefault("--sigma", "5.0")
            );

            int looks = Integer.parseInt(
                options.getOrDefault("--looks", "1")
            );

            validateProbability(alpha, "Alpha");
            validateProbability(power, "Power");

            if (looks < 1 || mde <= 0 || sigma <= 0) {
                throw new IllegalArgumentException(
                    "Invalid analysis parameters."
                );
            }

            List<Observation> observations = loadCSV(
                Path.of(options.get("--input"))
            );

            List<Result> results = analyze(observations, looks);

            System.out.println("\nADVANCED EXPERIMENTATION REPORT");
            System.out.println("=".repeat(75));

            for (Result result : results) {
                System.out.println("\nExperiment: " + result.name);
                System.out.println("Control n: " + result.controlN);
                System.out.println("Treatment n: " + result.treatmentN);
                System.out.printf(
                    "Control mean: %.6f%n", result.controlMean
                );
                System.out.printf(
                    "Treatment mean: %.6f%n", result.treatmentMean
                );
                System.out.printf(
                    "Treatment effect: %.6f%n", result.effect
                );
                System.out.printf(
                    "Standard error: %.6f%n", result.standardError
                );
                System.out.printf(
                    "Sequential p-value: %.6f%n", result.pValue
                );
                System.out.printf(
                    "Holm-adjusted p-value: %.6f%n", result.adjustedP
                );
                System.out.printf(
                    "CUPED theta: %.6f%n", result.theta
                );
                System.out.printf(
                    "Variance reduction: %.2f%%%n",
                    result.reduction * 100
                );

                System.out.println(
                    "Significant: " + (result.adjustedP < alpha)
                );

                for (String warning : result.warnings) {
                    System.out.println("WARNING: " + warning);
                }
            }

            long required = requiredSampleSize(
                sigma, mde, alpha, power, looks
            );

            System.out.println("\nPOWER ANALYSIS");
            System.out.println("MDE: " + mde);
            System.out.println("Standard deviation: " + sigma);
            System.out.println("Target power: " + power);
            System.out.println("Family alpha: " + alpha);
            System.out.println("Planned looks: " + looks);
            System.out.println("Required sample per group: " + required);
            System.out.println("Total required sample: " + 2 * required);

            System.out.println("\nTECHNICAL LIMITATIONS");
            System.out.println("- Sequential correction uses Bonferroni spending.");
            System.out.println("- Holm correction controls family-wise error.");
            System.out.println("- CUPED requires pre-treatment covariates.");
            System.out.println("- Power analysis uses normal approximation.");
            System.out.println("- Significance alone does not establish causality.");

        } catch (Exception exception) {
            System.err.println("ERROR: " + exception.getMessage());
            System.exit(1);
        }
    }
}
