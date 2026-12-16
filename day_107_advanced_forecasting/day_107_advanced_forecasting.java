import java.io.BufferedReader;
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Random;
import java.util.TreeMap;

/**
 * Advanced Forecasting
 *
 * Demonstrates:
 * 1. SARIMA-inspired forecasting.
 * 2. Prophet-style additive trend and seasonality.
 * 3. Forecast uncertainty intervals.
 * 4. Rolling-origin backtesting.
 * 5. Hierarchical bottom-up reconciliation.
 *
 * Java 17, no external dependencies.
 */
public class AdvancedForecasting {

    private final int seasonalPeriod;
    private final double intervalZ;

    public AdvancedForecasting(
            int seasonalPeriod,
            double intervalZ
    ) {
        if (seasonalPeriod < 2) {
            throw new IllegalArgumentException(
                "Seasonal period must be at least 2."
            );
        }

        if (!Double.isFinite(intervalZ) || intervalZ <= 0) {
            throw new IllegalArgumentException(
                "Invalid interval multiplier."
            );
        }

        this.seasonalPeriod = seasonalPeriod;
        this.intervalZ = intervalZ;
    }

    private static double[] validate(double[] values) {
        if (values == null || values.length == 0) {
            throw new IllegalArgumentException(
                "Time series cannot be empty."
            );
        }

        double[] copy = values.clone();

        for (double value : copy) {
            if (!Double.isFinite(value)) {
                throw new IllegalArgumentException(
                    "Observations must be finite."
                );
            }
        }

        return copy;
    }

    private static double mean(double[] values) {
        if (values.length == 0) {
            throw new IllegalArgumentException(
                "Cannot calculate empty mean."
            );
        }

        double sum = 0;

        for (double value : values) {
            sum += value;
        }

        return sum / values.length;
    }

    private static double variance(double[] values) {
        if (values.length < 2) {
            return 0;
        }

        double average = mean(values);
        double total = 0;

        for (double value : values) {
            total += Math.pow(value - average, 2);
        }

        return total / (values.length - 1);
    }

    public double[] difference(double[] values, int order) {
        double[] result = validate(values);

        if (order < 0) {
            throw new IllegalArgumentException(
                "Differencing order cannot be negative."
            );
        }

        for (int j = 0; j < order; j++) {
            double[] next = new double[result.length - 1];

            for (int i = 1; i < result.length; i++) {
                next[i - 1] = result[i] - result[i - 1];
            }

            result = next;
        }

        return result;
    }

    public double[] inverseDifference(
            double[] original,
            double[] differences
    ) {
        double[] source = validate(original);

        double last = source[source.length - 1];
        double[] result = new double[differences.length];

        for (int i = 0; i < differences.length; i++) {
            if (!Double.isFinite(differences[i])) {
                throw new IllegalArgumentException(
                    "Differences must be finite."
                );
            }

            last += differences[i];
            result[i] = last;
        }

        return result;
    }

    public double[] prophetStyleForecast(
            double[] values,
            int horizon
    ) {
        double[] series = validate(values);

        if (series.length < 4 || horizon <= 0) {
            throw new IllegalArgumentException(
                "Invalid forecasting configuration."
            );
        }

        int n = series.length;
        double xMean = (n - 1) / 2.0;
        double yMean = mean(series);

        double numerator = 0;
        double denominator = 0;

        for (int i = 0; i < n; i++) {
            numerator += (i - xMean) * (series[i] - yMean);
            denominator += Math.pow(i - xMean, 2);
        }

        double slope = numerator / denominator;
        double intercept = yMean - slope * xMean;

        double[] seasonal = new double[seasonalPeriod];
        int[] counts = new int[seasonalPeriod];

        for (int i = 0; i < n; i++) {
            int phase = i % seasonalPeriod;

            seasonal[phase] +=
                series[i] - (intercept + slope * i);

            counts[phase]++;
        }

        for (int i = 0; i < seasonalPeriod; i++) {
            if (counts[i] > 0) {
                seasonal[i] /= counts[i];
            }
        }

        double seasonalMean = mean(seasonal);

        for (int i = 0; i < seasonalPeriod; i++) {
            seasonal[i] -= seasonalMean;
        }

        double[] forecasts = new double[horizon];

        for (int step = 0; step < horizon; step++) {
            int index = n + step;

            double trend = intercept + slope * index;

            forecasts[step] =
                trend + seasonal[index % seasonalPeriod];
        }

        return forecasts;
    }

    public double[] sarimaConceptForecast(
            double[] values,
            int horizon,
            int p,
            int d,
            int q,
            int P,
            int D,
            int Q
    ) {
        double[] series = validate(values);

        if (
            horizon <= 0 || p < 0 || d < 0 || q < 0
            || P < 0 || D < 0 || Q < 0
        ) {
            throw new IllegalArgumentException(
                "Invalid SARIMA orders."
            );
        }

        if (d != 0 || D != 0) {
            throw new IllegalArgumentException(
                "Integrated SARIMA demonstration requires d=0 and D=0."
            );
        }

        if (series.length < seasonalPeriod) {
            throw new IllegalArgumentException(
                "Insufficient seasonal observations."
            );
        }

        int recentSize = Math.min(12, series.length);

        double change = (
            series[series.length - 1]
            - series[series.length - recentSize]
        ) / Math.max(1, recentSize - 1);

        List<Double> residuals = new ArrayList<>();

        for (int i = 1; i < series.length; i++) {
            residuals.add(series[i] - series[i - 1]);
        }

        double correction = 0;

        if (q + Q > 0) {
            int count = Math.min(q + Q, residuals.size());

            double sum = 0;

            for (
                int i = residuals.size() - count;
                i < residuals.size();
                i++
            ) {
                sum += residuals.get(i);
            }

            correction = (sum / count) * 0.1;
        }

        double current = series[series.length - 1];
        double[] result = new double[horizon];

        for (int step = 0; step < horizon; step++) {
            double seasonalAdjustment = 0;

            if (P > 0) {
                seasonalAdjustment = 0.1 * (
                    series[series.length - seasonalPeriod] - current
                );
            }

            current += change + seasonalAdjustment;

            if (q + Q > 0) {
                current += correction * Math.pow(0.5, step);
            }

            result[step] = current;
        }

        return result;
    }

    public record Forecast(
        int period,
        double forecast,
        double lower,
        double upper
    ) {}

    public record Metrics(
        double mae,
        double rmse,
        double mape,
        double bias
    ) {}

    public record BacktestFold(
        int origin,
        double[] actual,
        double[] forecast,
        Metrics metrics
    ) {}

    public record BacktestResult(
        Metrics aggregateMetrics,
        List<BacktestFold> folds,
        int observationsEvaluated
    ) {}

    public List<Forecast> forecastWithIntervals(
            double[] values,
            int horizon
    ) {
        double[] series = validate(values);

        double[] predictions =
            prophetStyleForecast(series, horizon);

        double[] residuals = new double[series.length - 1];

        for (int i = 1; i < series.length; i++) {
            double[] previous = Arrays.copyOfRange(
                series, 0, i
            );

            residuals[i - 1] =
                series[i] - mean(previous);
        }

        double sigma = Math.max(
            Math.sqrt(variance(residuals)),
            1e-9
        );

        List<Forecast> result = new ArrayList<>();

        for (int i = 0; i < horizon; i++) {
            double margin =
                intervalZ * sigma * Math.sqrt(i + 1);

            result.add(new Forecast(
                series.length + i + 1,
                predictions[i],
                predictions[i] - margin,
                predictions[i] + margin
            ));
        }

        return result;
    }

    public Metrics evaluate(
            double[] actual,
            double[] predicted
    ) {
        if (
            actual == null || predicted == null
            || actual.length == 0
            || actual.length != predicted.length
        ) {
            throw new IllegalArgumentException(
                "Metric inputs must have equal nonzero lengths."
            );
        }

        double absoluteError = 0;
        double squaredError = 0;
        double percentageError = 0;
        double bias = 0;
        int percentageCount = 0;

        for (int i = 0; i < actual.length; i++) {
            if (
                !Double.isFinite(actual[i])
                || !Double.isFinite(predicted[i])
            ) {
                throw new IllegalArgumentException(
                    "Metric values must be finite."
                );
            }

            double error = actual[i] - predicted[i];

            absoluteError += Math.abs(error);
            squaredError += error * error;
            bias += error;

            if (Math.abs(actual[i]) > 1e-12) {
                percentageError +=
                    Math.abs(error / actual[i]) * 100;

                percentageCount++;
            }
        }

        int n = actual.length;

        return new Metrics(
            absoluteError / n,
            Math.sqrt(squaredError / n),
            percentageCount > 0
                ? percentageError / percentageCount
                : Double.NaN,
            bias / n
        );
    }

    public BacktestResult backtest(
            double[] values,
            int initialTrainSize,
            int horizon,
            int step
    ) {
        double[] series = validate(values);

        if (
            initialTrainSize < 4
            || horizon <= 0
            || step <= 0
            || initialTrainSize + horizon > series.length
        ) {
            throw new IllegalArgumentException(
                "Invalid backtesting configuration."
            );
        }

        List<BacktestFold> folds = new ArrayList<>();
        List<Double> actualAll = new ArrayList<>();
        List<Double> predictedAll = new ArrayList<>();

        for (
            int origin = initialTrainSize;
            origin + horizon <= series.length;
            origin += step
        ) {
            double[] training = Arrays.copyOfRange(
                series, 0, origin
            );

            double[] actual = Arrays.copyOfRange(
                series, origin, origin + horizon
            );

            double[] prediction =
                prophetStyleForecast(training, horizon);

            folds.add(new BacktestFold(
                origin,
                actual,
                prediction,
                evaluate(actual, prediction)
            ));

            for (double value : actual) {
                actualAll.add(value);
            }

            for (double value : prediction) {
                predictedAll.add(value);
            }
        }

        double[] allActual = actualAll.stream()
            .mapToDouble(Double::doubleValue)
            .toArray();

        double[] allPredicted = predictedAll.stream()
            .mapToDouble(Double::doubleValue)
            .toArray();

        return new BacktestResult(
            evaluate(allActual, allPredicted),
            folds,
            allActual.length
        );
    }

    public Map<String, Double> hierarchicalForecast(
            Map<String, Double> bottomLevel,
            Map<String, List<String>> hierarchy
    ) {
        if (bottomLevel == null || bottomLevel.isEmpty()) {
            throw new IllegalArgumentException(
                "Bottom-level forecasts cannot be empty."
            );
        }

        Map<String, Double> result = new TreeMap<>();

        bottomLevel.forEach((name, value) -> {
            if (value == null || !Double.isFinite(value)) {
                throw new IllegalArgumentException(
                    "Forecast values must be finite."
                );
            }

            result.put(name, value);
        });

        Map<String, List<String>> pending =
            new LinkedHashMap<>(hierarchy);

        while (!pending.isEmpty()) {
            boolean progress = false;

            var iterator = pending.entrySet().iterator();

            while (iterator.hasNext()) {
                var entry = iterator.next();

                String parent = entry.getKey();
                List<String> children = entry.getValue();

                if (
                    children == null || children.isEmpty()
                    || result.containsKey(parent)
                ) {
                    throw new IllegalArgumentException(
                        "Invalid hierarchy node: " + parent
                    );
                }

                boolean ready = children.stream()
                    .allMatch(result::containsKey);

                if (ready) {
                    double total = 0;

                    for (String child : children) {
                        total += result.get(child);
                    }

                    result.put(parent, total);
                    iterator.remove();
                    progress = true;
                }
            }

            if (!progress) {
                throw new IllegalArgumentException(
                    "Hierarchy has missing nodes or cycles."
                );
            }
        }

        return result;
    }

    private static double[] generateSampleData(int periods) {
        if (periods < 4) {
            throw new IllegalArgumentException(
                "At least four periods are required."
            );
        }

        Random random = new Random(42);
        double[] values = new double[periods];

        for (int i = 0; i < periods; i++) {
            values[i] =
                100
                + 1.5 * i
                + 15 * Math.sin(2 * Math.PI * i / 12)
                + random.nextGaussian() * 3;
        }

        return values;
    }

    private static double[] readCsvColumn(
            String filename,
            String column
    ) throws IOException {
        try (BufferedReader reader =
                Files.newBufferedReader(Path.of(filename))) {

            String header = reader.readLine();

            if (header == null) {
                throw new IllegalArgumentException(
                    "CSV file is empty."
                );
            }

            String[] headers = header.split(",", -1);
            int index = -1;

            for (int i = 0; i < headers.length; i++) {
                if (headers[i].trim().equals(column)) {
                    index = i;
                    break;
                }
            }

            if (index < 0) {
                throw new IllegalArgumentException(
                    "Required CSV column not found."
                );
            }

            List<Double> values = new ArrayList<>();
            String line;
            int row = 1;

            while ((line = reader.readLine()) != null) {
                row++;

                String[] fields = line.split(",", -1);

                if (fields.length != headers.length) {
                    throw new IllegalArgumentException(
                        "Invalid CSV row: " + row
                    );
                }

                double value;

                try {
                    value = Double.parseDouble(
                        fields[index].trim()
                    );
                } catch (NumberFormatException exception) {
                    throw new IllegalArgumentException(
                        "Invalid numeric value on row " + row
                    );
                }

                if (!Double.isFinite(value)) {
                    throw new IllegalArgumentException(
                        "Non-finite value on row " + row
                    );
                }

                values.add(value);
            }

            return values.stream()
                .mapToDouble(Double::doubleValue)
                .toArray();
        }
    }

    private static void printMetrics(Metrics metrics) {
        System.out.printf(
            "\"MAE\": %.4f, \"RMSE\": %.4f, "
            + "\"MAPE\": %.4f, \"Bias\": %.4f",
            metrics.mae(),
            metrics.rmse(),
            metrics.mape(),
            metrics.bias()
        );
    }

    public static void main(String[] args) {
        try {
            String input = null;
            String column = "value";
            int horizon = 12;
            int seasonalPeriod = 12;
            int trainSize = 48;

            for (int i = 0; i < args.length; i++) {
                switch (args[i]) {
                    case "--input" -> input = args[++i];
                    case "--column" -> column = args[++i];
                    case "--horizon" -> horizon =
                        Integer.parseInt(args[++i]);
                    case "--seasonal-period" -> seasonalPeriod =
                        Integer.parseInt(args[++i]);
                    case "--train-size" -> trainSize =
                        Integer.parseInt(args[++i]);
                    default -> throw new IllegalArgumentException(
                        "Unknown argument: " + args[i]
                    );
                }
            }

            if (horizon <= 0) {
                throw new IllegalArgumentException(
                    "Horizon must be positive."
                );
            }

            double[] values = input == null
                ? generateSampleData(72)
                : readCsvColumn(input, column);

            AdvancedForecasting model =
                new AdvancedForecasting(seasonalPeriod, 1.96);

            List<Forecast> forecasts =
                model.forecastWithIntervals(values, horizon);

            System.out.println("{");
            System.out.println(
                "  \"model\": \"Prophet-style additive baseline\","
            );
            System.out.println(
                "  \"observations\": " + values.length + ","
            );
            System.out.println("  \"forecast\": [");

            for (int i = 0; i < forecasts.size(); i++) {
                Forecast f = forecasts.get(i);

                System.out.printf(
                    "    {\"period\": %d, \"forecast\": %.4f, "
                    + "\"lower\": %.4f, \"upper\": %.4f}%s%n",
                    f.period(),
                    f.forecast(),
                    f.lower(),
                    f.upper(),
                    i + 1 < forecasts.size() ? "," : ""
                );
            }

            System.out.println("  ],");

            if (trainSize >= 4 && trainSize + 1 <= values.length) {
                BacktestResult result = model.backtest(
                    values,
                    trainSize,
                    1,
                    1
                );

                System.out.print("  \"backtesting\": {");
                printMetrics(result.aggregateMetrics());
                System.out.println("},");
            } else {
                System.out.println("  \"backtesting\": null,");
            }

            Map<String, Double> hierarchy =
                model.hierarchicalForecast(
                    Map.of(
                        "North", 120.0,
                        "South", 150.0,
                        "East", 90.0,
                        "West", 110.0
                    ),
                    Map.of(
                        "Domestic", List.of("North", "South"),
                        "International", List.of("East", "West"),
                        "Total", List.of(
                            "Domestic", "International"
                        )
                    )
                );

            System.out.println("  \"hierarchical_forecast\": {");

            int count = 0;

            for (var entry : hierarchy.entrySet()) {
                System.out.printf(
                    "    \"%s\": %.2f%s%n",
                    entry.getKey(),
                    entry.getValue(),
                    ++count < hierarchy.size() ? "," : ""
                );
            }

            System.out.println("  }");
            System.out.println("}");

        } catch (Exception exception) {
            System.err.println("Error: " + exception.getMessage());
            System.exit(1);
        }
    }
}
