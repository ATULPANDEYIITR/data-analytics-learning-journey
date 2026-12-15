import java.util.ArrayList;
import java.util.List;

public class TimeSeriesForecasting {

    private TimeSeriesForecasting() {}

    static void validateSeries(double[] data, int minimum) {
        if (data == null || data.length < minimum) {
            throw new IllegalArgumentException(
                "Insufficient time series observations."
            );
        }

        for (double value : data) {
            if (!Double.isFinite(value)) {
                throw new IllegalArgumentException(
                    "Time series contains non-finite values."
                );
            }
        }
    }

    static double mean(double[] values) {
        if (values.length == 0) {
            throw new IllegalArgumentException("Empty array.");
        }

        double sum = 0;

        for (double value : values) {
            sum += value;
        }

        return sum / values.length;
    }

    static double movingAverage(double[] data, int window) {
        if (window < 1 || window > data.length) {
            throw new IllegalArgumentException("Invalid window.");
        }

        double sum = 0;

        for (int i = data.length - window; i < data.length; i++) {
            sum += data[i];
        }

        return sum / window;
    }

    static double weightedMovingAverage(
        double[] data,
        double[] weights
    ) {
        if (weights == null || weights.length == 0 ||
            weights.length > data.length) {
            throw new IllegalArgumentException("Invalid weights.");
        }

        double numerator = 0;
        double denominator = 0;

        int start = data.length - weights.length;

        for (int i = 0; i < weights.length; i++) {
            if (!Double.isFinite(weights[i]) || weights[i] < 0) {
                throw new IllegalArgumentException(
                    "Weights must be finite and non-negative."
                );
            }

            numerator += data[start + i] * weights[i];
            denominator += weights[i];
        }

        if (denominator <= 0) {
            throw new IllegalArgumentException(
                "Weight sum must be positive."
            );
        }

        return numerator / denominator;
    }

    record SmoothingResult(double level, double[] fitted) {}

    static SmoothingResult exponentialSmoothing(
        double[] data,
        double alpha
    ) {
        if (!Double.isFinite(alpha) || alpha <= 0 || alpha > 1) {
            throw new IllegalArgumentException("Alpha must be in (0,1].");
        }

        double level = data[0];
        double[] fitted = new double[data.length];

        fitted[0] = level;

        for (int i = 1; i < data.length; i++) {
            level = alpha * data[i] + (1 - alpha) * level;
            fitted[i] = level;
        }

        return new SmoothingResult(level, fitted);
    }

    record ArimaResult(
        double[] forecasts,
        double intercept,
        double phi,
        double theta,
        double mse
    ) {}

    static ArimaResult arima111(
        double[] data,
        int horizon,
        double learningRate,
        int iterations
    ) {
        validateSeries(data, 8);

        if (horizon < 1 || learningRate <= 0 ||
            learningRate > 0.1 || iterations < 1) {
            throw new IllegalArgumentException(
                "Invalid ARIMA parameters."
            );
        }

        double[] differences = new double[data.length - 1];

        double sumSquares = 0;

        for (int i = 1; i < data.length; i++) {
            differences[i - 1] = data[i] - data[i - 1];
            sumSquares += differences[i - 1] * differences[i - 1];
        }

        double scale = Math.sqrt(sumSquares / differences.length);

        if (scale < 1e-12) {
            scale = 1;
        }

        double[] normalized = new double[differences.length];

        for (int i = 0; i < differences.length; i++) {
            normalized[i] = differences[i] / scale;
        }

        double c = mean(normalized);
        double phi = 0;
        double theta = 0;

        double[] residuals = new double[normalized.length];

        for (int iteration = 0; iteration < iterations; iteration++) {
            calculateLoss(normalized, c, phi, theta, residuals);

            double gc = 0;
            double gp = 0;
            double gt = 0;

            for (int i = 1; i < normalized.length; i++) {
                double error = residuals[i];

                gc -= 2 * error;
                gp -= 2 * error * normalized[i - 1];
                gt -= 2 * error * residuals[i - 1];
            }

            int count = normalized.length - 1;

            c -= learningRate * gc / count;
            phi -= learningRate * gp / count;
            theta -= learningRate * gt / count;

            phi = Math.max(-0.95, Math.min(0.95, phi));
            theta = Math.max(-0.95, Math.min(0.95, theta));
        }

        double mse = calculateLoss(
            normalized, c, phi, theta, residuals
        );

        double previousDifference = normalized[normalized.length - 1];
        double previousError = residuals[residuals.length - 1];
        double lastValue = data[data.length - 1];

        double[] forecasts = new double[horizon];

        for (int i = 0; i < horizon; i++) {
            double nextDifference =
                c +
                phi * previousDifference +
                theta * previousError;

            lastValue += nextDifference * scale;
            forecasts[i] = lastValue;

            previousDifference = nextDifference;
            previousError = 0;
        }

        return new ArimaResult(
            forecasts,
            c * scale,
            phi,
            theta,
            mse
        );
    }

    private static double calculateLoss(
        double[] data,
        double c,
        double phi,
        double theta,
        double[] residuals
    ) {
        java.util.Arrays.fill(residuals, 0);

        double loss = 0;

        for (int i = 1; i < data.length; i++) {
            residuals[i] =
                data[i] -
                c -
                phi * data[i - 1] -
                theta * residuals[i - 1];

            loss += residuals[i] * residuals[i];
        }

        return loss / (data.length - 1);
    }

    record Evaluation(
        double mae,
        double mse,
        double rmse,
        Double mape
    ) {}

    static Evaluation evaluateForecast(
        double[] actual,
        double[] predicted
    ) {
        if (actual == null || predicted == null ||
            actual.length == 0 ||
            actual.length != predicted.length) {
            throw new IllegalArgumentException(
                "Evaluation arrays must have equal non-zero lengths."
            );
        }

        double absoluteError = 0;
        double squaredError = 0;
        double percentageError = 0;
        int percentageCount = 0;

        for (int i = 0; i < actual.length; i++) {
            if (!Double.isFinite(actual[i]) ||
                !Double.isFinite(predicted[i])) {
                throw new IllegalArgumentException(
                    "Evaluation values must be finite."
                );
            }

            double error = actual[i] - predicted[i];

            absoluteError += Math.abs(error);
            squaredError += error * error;

            if (actual[i] != 0) {
                percentageError += Math.abs(error / actual[i]) * 100;
                percentageCount++;
            }
        }

        double n = actual.length;

        Double mape = percentageCount == 0
            ? null
            : percentageError / percentageCount;

        return new Evaluation(
            absoluteError / n,
            squaredError / n,
            Math.sqrt(squaredError / n),
            mape
        );
    }

    public static void main(String[] args) {
        try {
            double[] data = {
                120, 125, 123, 130, 135,
                132, 140, 145, 143, 150,
                155, 153, 160, 165, 163,
                170, 175, 173, 180, 185
            };

            validateSeries(data, 3);

            double sma = movingAverage(data, 4);

            double wma = weightedMovingAverage(
                data,
                new double[]{1, 2, 3, 4}
            );

            SmoothingResult ses = exponentialSmoothing(data, 0.3);

            ArimaResult arima = arima111(
                data, 5, 0.01, 1500
            );

            double[] actual = new double[5];
            double[] predicted = new double[5];

            System.arraycopy(data, data.length - 5, actual, 0, 5);
            System.arraycopy(
                ses.fitted(),
                ses.fitted().length - 5,
                predicted,
                0,
                5
            );

            Evaluation evaluation = evaluateForecast(actual, predicted);

            System.out.println("TIME SERIES FORECASTING");
            System.out.printf("SMA: %.4f%n", sma);
            System.out.printf("WMA: %.4f%n", wma);
            System.out.printf("SES Level: %.4f%n", ses.level());

            System.out.println("\nARIMA(1,1,1) Forecasts:");

            for (double forecast : arima.forecasts()) {
                System.out.printf("%.4f%n", forecast);
            }

            System.out.println("\nEvaluation:");
            System.out.printf("MAE: %.4f%n", evaluation.mae());
            System.out.printf("MSE: %.4f%n", evaluation.mse());
            System.out.printf("RMSE: %.4f%n", evaluation.rmse());

            if (evaluation.mape() != null) {
                System.out.printf(
                    "MAPE: %.4f%%%n",
                    evaluation.mape()
                );
            } else {
                System.out.println("MAPE: Undefined");
            }

        } catch (IllegalArgumentException error) {
            System.err.println("Error: " + error.getMessage());
            System.exit(1);
        }
    }
}
