import java.io.BufferedReader;
import java.io.BufferedWriter;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Locale;

/*
 * Time Series Analytics Engine
 * Java 17
 *
 * CSV:
 * timestamp,value
 * 2026-01-01,120
 * 2026-01-02,125
 *
 * Run:
 * javac TimeSeriesAnalytics.java
 * java TimeSeriesAnalytics input.csv 7 2
 * java TimeSeriesAnalytics input.csv 7 2 output.json
 */

public class TimeSeriesAnalytics {

    static class TimeSeries {
        final List<String> timestamps = new ArrayList<>();
        final List<Double> values = new ArrayList<>();
    }

    static class Trend {
        double slope;
        double intercept;
        double[] fitted;
        String direction;

        Trend(
            double slope,
            double intercept,
            double[] fitted,
            String direction
        ) {
            this.slope = slope;
            this.intercept = intercept;
            this.fitted = fitted;
            this.direction = direction;
        }
    }

    static double mean(double[] values) {
        if (values.length == 0) return 0.0;

        double sum = 0.0;

        for (double value : values) {
            sum += value;
        }

        return sum / values.length;
    }

    static double variance(double[] values) {
        if (values.length < 2) return 0.0;

        double average = mean(values);
        double sum = 0.0;

        for (double value : values) {
            sum += Math.pow(value - average, 2);
        }

        return sum / (values.length - 1);
    }

    static List<String> parseCSV(String line) {
        List<String> fields = new ArrayList<>();
        StringBuilder current = new StringBuilder();
        boolean quoted = false;

        for (int i = 0; i < line.length(); i++) {
            char c = line.charAt(i);

            if (c == '"') {
                if (
                    quoted &&
                    i + 1 < line.length() &&
                    line.charAt(i + 1) == '"'
                ) {
                    current.append('"');
                    i++;
                } else {
                    quoted = !quoted;
                }
            } else if (c == ',' && !quoted) {
                fields.add(current.toString().trim());
                current.setLength(0);
            } else {
                current.append(c);
            }
        }

        if (quoted) {
            throw new IllegalArgumentException("Unclosed quoted CSV field.");
        }

        fields.add(current.toString().trim());

        return fields;
    }

    static TimeSeries loadCSV(String filename) throws IOException {
        TimeSeries series = new TimeSeries();

        try (BufferedReader reader = Files.newBufferedReader(
            Path.of(filename),
            StandardCharsets.UTF_8
        )) {
            String headerLine = reader.readLine();

            if (headerLine == null) {
                throw new IllegalArgumentException("Empty CSV file.");
            }

            headerLine = headerLine.replace("\uFEFF", "");

            List<String> headers = parseCSV(headerLine);

            int timestampColumn = headers.indexOf("timestamp");
            int valueColumn = headers.indexOf("value");

            if (timestampColumn < 0 || valueColumn < 0) {
                throw new IllegalArgumentException(
                    "CSV must contain timestamp and value columns."
                );
            }

            String line;
            int rowNumber = 1;

            while ((line = reader.readLine()) != null) {
                rowNumber++;

                if (line.isBlank()) continue;

                List<String> fields = parseCSV(line);

                if (fields.size() != headers.size()) {
                    throw new IllegalArgumentException(
                        "Invalid CSV structure at row " + rowNumber
                    );
                }

                String timestamp = fields.get(timestampColumn);

                if (timestamp.isBlank()) {
                    throw new IllegalArgumentException(
                        "Missing timestamp at row " + rowNumber
                    );
                }

                double value;

                try {
                    value = Double.parseDouble(fields.get(valueColumn));
                } catch (NumberFormatException exception) {
                    throw new IllegalArgumentException(
                        "Invalid numeric value at row " + rowNumber
                    );
                }

                if (!Double.isFinite(value)) {
                    throw new IllegalArgumentException(
                        "Non-finite value at row " + rowNumber
                    );
                }

                if (
                    !series.timestamps.isEmpty() &&
                    timestamp.compareTo(
                        series.timestamps.get(series.timestamps.size() - 1)
                    ) <= 0
                ) {
                    throw new IllegalArgumentException(
                        "Timestamps must be strictly increasing."
                    );
                }

                series.timestamps.add(timestamp);
                series.values.add(value);
            }
        }

        if (series.values.size() < 4) {
            throw new IllegalArgumentException(
                "At least four observations are required."
            );
        }

        return series;
    }

    static double autocorrelation(double[] values, int lag) {
        int n = values.length;

        if (lag < 1 || lag >= n) {
            throw new IllegalArgumentException(
                "Invalid autocorrelation lag."
            );
        }

        double average = mean(values);
        double numerator = 0.0;
        double denominator = 0.0;

        for (double value : values) {
            denominator += Math.pow(value - average, 2);
        }

        if (denominator == 0.0) return 0.0;

        for (int i = lag; i < n; i++) {
            numerator +=
                (values[i] - average) *
                (values[i - lag] - average);
        }

        return numerator / denominator;
    }

    static Trend calculateTrend(double[] values) {
        int n = values.length;

        double xMean = (n - 1) / 2.0;
        double yMean = mean(values);

        double numerator = 0.0;
        double denominator = 0.0;

        for (int i = 0; i < n; i++) {
            double difference = i - xMean;

            numerator += difference * (values[i] - yMean);
            denominator += difference * difference;
        }

        double slope = numerator / denominator;
        double intercept = yMean - slope * xMean;

        double[] fitted = new double[n];

        for (int i = 0; i < n; i++) {
            fitted[i] = intercept + slope * i;
        }

        String direction = slope > 0
            ? "increasing"
            : slope < 0
                ? "decreasing"
                : "flat";

        return new Trend(slope, intercept, fitted, direction);
    }

    static double[] calculateSeasonality(
        double[] residuals,
        int period
    ) {
        double[] sums = new double[period];
        int[] counts = new int[period];

        for (int i = 0; i < residuals.length; i++) {
            int phase = i % period;

            sums[phase] += residuals[i];
            counts[phase]++;
        }

        double[] seasonal = new double[period];

        for (int i = 0; i < period; i++) {
            seasonal[i] = sums[i] / counts[i];
        }

        double adjustment = mean(seasonal);

        for (int i = 0; i < period; i++) {
            seasonal[i] -= adjustment;
        }

        return seasonal;
    }

    static class Stationarity {
        double firstMean;
        double secondMean;
        double firstVariance;
        double secondVariance;
        Double varianceRatio;
        boolean meanStable;
        boolean varianceStable;
    }

    static Stationarity analyzeStationarity(double[] values) {
        double[] differences = new double[values.length - 1];

        for (int i = 1; i < values.length; i++) {
            differences[i - 1] = values[i] - values[i - 1];
        }

        int midpoint = differences.length / 2;

        double[] first = Arrays.copyOfRange(
            differences, 0, midpoint
        );

        double[] second = Arrays.copyOfRange(
            differences, midpoint, differences.length
        );

        Stationarity result = new Stationarity();

        result.firstMean = mean(first);
        result.secondMean = mean(second);

        result.firstVariance = variance(first);
        result.secondVariance = variance(second);

        double scale = Math.max(
            Math.max(
                Math.sqrt(result.firstVariance),
                Math.sqrt(result.secondVariance)
            ),
            1e-12
        );

        result.meanStable =
            Math.abs(result.firstMean - result.secondMean)
            <= 0.5 * scale;

        if (result.firstVariance > 0.0) {
            result.varianceRatio =
                result.secondVariance / result.firstVariance;

            result.varianceStable =
                result.varianceRatio >= 0.5 &&
                result.varianceRatio <= 2.0;

        } else if (result.secondVariance == 0.0) {
            result.varianceRatio = 1.0;
            result.varianceStable = true;
        } else {
            result.varianceRatio = null;
            result.varianceStable = false;
        }

        return result;
    }

    static String formatNumber(double value) {
        if (!Double.isFinite(value)) return "null";

        return String.format(Locale.US, "%.12g", value);
    }

    static String jsonArray(double[] values) {
        StringBuilder result = new StringBuilder("[");

        for (int i = 0; i < values.length; i++) {
            if (i > 0) result.append(",");

            result.append(formatNumber(values[i]));
        }

        return result.append("]").toString();
    }

    static String analyze(
        TimeSeries series,
        int period,
        int lag
    ) {
        double[] values = series.values.stream()
            .mapToDouble(Double::doubleValue)
            .toArray();

        int n = values.length;

        if (period < 0 || period == 1 || period > n / 2) {
            throw new IllegalArgumentException(
                "Period must be zero or between 2 and n/2."
            );
        }

        if (lag < 1 || lag >= n) {
            throw new IllegalArgumentException(
                "Lag must be between 1 and n-1."
            );
        }

        Trend trend = calculateTrend(values);

        double[] detrended = new double[n];

        for (int i = 0; i < n; i++) {
            detrended[i] = values[i] - trend.fitted[i];
        }

        double[] seasonal = period >= 2
            ? calculateSeasonality(detrended, period)
            : new double[0];

        double[] seasonalComponent = new double[n];
        double[] remainder = new double[n];

        double reconstructionError = 0.0;

        for (int i = 0; i < n; i++) {
            seasonalComponent[i] =
                period >= 2 ? seasonal[i % period] : 0.0;

            remainder[i] =
                values[i] -
                trend.fitted[i] -
                seasonalComponent[i];

            double reconstructed =
                trend.fitted[i] +
                seasonalComponent[i] +
                remainder[i];

            reconstructionError = Math.max(
                reconstructionError,
                Math.abs(values[i] - reconstructed)
            );
        }

        double minimum = Arrays.stream(values).min().orElseThrow();
        double maximum = Arrays.stream(values).max().orElseThrow();

        double average = mean(values);
        double variance = variance(values);

        Stationarity stationarity =
            analyzeStationarity(values);

        String varianceRatio = stationarity.varianceRatio == null
            ? "null"
            : formatNumber(stationarity.varianceRatio);

        return """
            {
              "observations": %d,
              "date_range": {
                "start": "%s",
                "end": "%s"
              },
              "descriptive_statistics": {
                "mean": %s,
                "variance": %s,
                "standard_deviation": %s,
                "minimum": %s,
                "maximum": %s
              },
              "trend": {
                "slope_per_observation": %s,
                "intercept": %s,
                "direction": "%s",
                "fitted_values": %s
              },
              "seasonality": {
                "period": %d,
                "status": "%s",
                "seasonal_indices": %s
              },
              "cycles": {
                "lag_1_autocorrelation": %s,
                "lag_requested_autocorrelation": %s,
                "limitation": "Autocorrelation alone cannot establish a reliable cycle period."
              },
              "autocorrelation": {
                "lag_%d": %s,
                "detrended_lag_1": %s
              },
              "stationarity": {
                "method": "first-difference split-half heuristic",
                "first_half_mean": %s,
                "second_half_mean": %s,
                "first_half_variance": %s,
                "second_half_variance": %s,
                "variance_ratio": %s,
                "mean_stable": %b,
                "variance_stable": %b,
                "likely_stationary_differences": %b,
                "warning": "Heuristic only; not a formal ADF or KPSS test."
              },
              "decomposition": {
                "method": "additive linear-trend decomposition",
                "trend": %s,
                "seasonal": %s,
                "remainder": %s,
                "reconstruction_error": %s
              }
            }
            """.formatted(
                n,
                escapeJson(series.timestamps.get(0)),
                escapeJson(series.timestamps.get(n - 1)),
                formatNumber(average),
                formatNumber(variance),
                formatNumber(Math.sqrt(variance)),
                formatNumber(minimum),
                formatNumber(maximum),
                formatNumber(trend.slope),
                formatNumber(trend.intercept),
                trend.direction,
                jsonArray(trend.fitted),
                period,
                period >= 2 ? "calculated" : "disabled",
                jsonArray(seasonal),
                formatNumber(autocorrelation(detrended, 1)),
                formatNumber(autocorrelation(detrended, lag)),
                lag,
                formatNumber(autocorrelation(values, lag)),
                formatNumber(autocorrelation(detrended, 1)),
                formatNumber(stationarity.firstMean),
                formatNumber(stationarity.secondMean),
                formatNumber(stationarity.firstVariance),
                formatNumber(stationarity.secondVariance),
                varianceRatio,
                stationarity.meanStable,
                stationarity.varianceStable,
                stationarity.meanStable && stationarity.varianceStable,
                jsonArray(trend.fitted),
                jsonArray(seasonalComponent),
                jsonArray(remainder),
                formatNumber(reconstructionError)
            );
    }

    static String escapeJson(String value) {
        return value
            .replace("\\", "\\\\")
            .replace("\"", "\\\"")
            .replace("\n", "\\n")
            .replace("\r", "\\r")
            .replace("\t", "\\t");
    }

    public static void main(String[] args) {
        try {
            if (args.length < 1 || args.length > 4) {
                throw new IllegalArgumentException(
                    "Usage: java TimeSeriesAnalytics input.csv [period] [lag] [output.json]"
                );
            }

            int period = args.length >= 2
                ? Integer.parseInt(args[1]) : 0;

            int lag = args.length >= 3
                ? Integer.parseInt(args[2]) : 1;

            TimeSeries series = loadCSV(args[0]);

            String report = analyze(series, period, lag) + "\n";

            if (args.length == 4) {
                try (BufferedWriter writer = Files.newBufferedWriter(
                    Path.of(args[3]),
                    StandardCharsets.UTF_8
                )) {
                    writer.write(report);
                }
            } else {
                System.out.print(report);
            }

        } catch (Exception exception) {
            System.err.println("Error: " + exception.getMessage());
            System.exit(1);
        }
    }
}
