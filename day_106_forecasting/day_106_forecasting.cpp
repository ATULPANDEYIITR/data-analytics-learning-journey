#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <numeric>
#include <stdexcept>
#include <string>
#include <vector>

using namespace std;

using Series = vector<double>;

void validateSeries(const Series& data, size_t minimum = 3) {
    if (data.size() < minimum) {
        throw invalid_argument("Insufficient observations.");
    }

    for (double value : data) {
        if (!isfinite(value)) {
            throw invalid_argument("Series contains non-finite values.");
        }
    }
}

double mean(const Series& values) {
    if (values.empty()) {
        throw invalid_argument("Cannot calculate mean of empty data.");
    }

    return accumulate(values.begin(), values.end(), 0.0)
        / static_cast<double>(values.size());
}

double movingAverage(const Series& data, size_t window) {
    if (window == 0 || window > data.size()) {
        throw invalid_argument("Invalid moving average window.");
    }

    return mean(Series(
        data.end() - static_cast<long>(window),
        data.end()
    ));
}

double weightedMovingAverage(
    const Series& data,
    const Series& weights
) {
    if (weights.empty() || weights.size() > data.size()) {
        throw invalid_argument("Invalid weights.");
    }

    double numerator = 0.0;
    double denominator = 0.0;

    size_t start = data.size() - weights.size();

    for (size_t i = 0; i < weights.size(); i++) {
        if (!isfinite(weights[i]) || weights[i] < 0) {
            throw invalid_argument("Weights must be finite and non-negative.");
        }

        numerator += data[start + i] * weights[i];
        denominator += weights[i];
    }

    if (denominator <= 0) {
        throw invalid_argument("Weight sum must be positive.");
    }

    return numerator / denominator;
}

struct SmoothingResult {
    double level;
    Series fitted;
};

SmoothingResult exponentialSmoothing(
    const Series& data,
    double alpha
) {
    if (alpha <= 0 || alpha > 1 || !isfinite(alpha)) {
        throw invalid_argument("Alpha must be in (0, 1].");
    }

    double level = data.front();
    Series fitted = {level};

    for (size_t i = 1; i < data.size(); i++) {
        level = alpha * data[i] + (1 - alpha) * level;
        fitted.push_back(level);
    }

    return {level, fitted};
}

struct ArimaResult {
    Series forecasts;
    double intercept;
    double phi;
    double theta;
    double mse;
};

ArimaResult arima111(
    const Series& data,
    size_t horizon,
    double learningRate = 0.01,
    int iterations = 1500
) {
    validateSeries(data, 8);

    if (horizon == 0 || learningRate <= 0 ||
        learningRate > 0.1 || iterations < 1) {
        throw invalid_argument("Invalid ARIMA parameters.");
    }

    Series differences;

    for (size_t i = 1; i < data.size(); i++) {
        differences.push_back(data[i] - data[i - 1]);
    }

    double scale = 0.0;

    for (double value : differences) {
        scale += value * value;
    }

    scale = sqrt(scale / differences.size());

    if (scale < 1e-12) {
        scale = 1.0;
    }

    Series normalized;

    for (double value : differences) {
        normalized.push_back(value / scale);
    }

    double c = mean(normalized);
    double phi = 0.0;
    double theta = 0.0;

    auto calculateLoss = [&](double intercept,
                             double ar,
                             double ma,
                             Series& residuals) {
        residuals.assign(normalized.size(), 0.0);
        double loss = 0.0;

        for (size_t i = 1; i < normalized.size(); i++) {
            residuals[i] =
                normalized[i] -
                intercept -
                ar * normalized[i - 1] -
                ma * residuals[i - 1];

            loss += residuals[i] * residuals[i];
        }

        return loss / (normalized.size() - 1);
    };

    Series residuals;

    for (int iteration = 0; iteration < iterations; iteration++) {
        calculateLoss(c, phi, theta, residuals);

        double gc = 0.0;
        double gp = 0.0;
        double gt = 0.0;

        for (size_t i = 1; i < normalized.size(); i++) {
            double error = residuals[i];

            gc -= 2 * error;
            gp -= 2 * error * normalized[i - 1];
            gt -= 2 * error * residuals[i - 1];
        }

        double count = static_cast<double>(normalized.size() - 1);

        c -= learningRate * gc / count;
        phi -= learningRate * gp / count;
        theta -= learningRate * gt / count;

        phi = clamp(phi, -0.95, 0.95);
        theta = clamp(theta, -0.95, 0.95);
    }

    double mse = calculateLoss(c, phi, theta, residuals);

    double previousDifference = normalized.back();
    double previousError = residuals.back();
    double lastValue = data.back();

    Series forecasts;

    for (size_t i = 0; i < horizon; i++) {
        double nextDifference =
            c +
            phi * previousDifference +
            theta * previousError;

        lastValue += nextDifference * scale;
        forecasts.push_back(lastValue);

        previousDifference = nextDifference;
        previousError = 0.0;
    }

    return {
        forecasts,
        c * scale,
        phi,
        theta,
        mse
    };
}

struct Evaluation {
    double mae;
    double mse;
    double rmse;
    double mape;
    size_t mapeCount;
};

Evaluation evaluateForecast(
    const Series& actual,
    const Series& predicted
) {
    if (actual.empty() || actual.size() != predicted.size()) {
        throw invalid_argument("Evaluation arrays must have equal non-zero lengths.");
    }

    double absoluteError = 0.0;
    double squaredError = 0.0;
    double percentageError = 0.0;
    size_t count = 0;

    for (size_t i = 0; i < actual.size(); i++) {
        if (!isfinite(actual[i]) || !isfinite(predicted[i])) {
            throw invalid_argument("Invalid evaluation values.");
        }

        double error = actual[i] - predicted[i];

        absoluteError += abs(error);
        squaredError += error * error;

        if (actual[i] != 0.0) {
            percentageError += abs(error / actual[i]) * 100;
            count++;
        }
    }

    double n = static_cast<double>(actual.size());

    return {
        absoluteError / n,
        squaredError / n,
        sqrt(squaredError / n),
        count ? percentageError / count : 0.0,
        count
    };
}

int main() {
    try {
        Series data = {
            120, 125, 123, 130, 135,
            132, 140, 145, 143, 150,
            155, 153, 160, 165, 163,
            170, 175, 173, 180, 185
        };

        validateSeries(data);

        double sma = movingAverage(data, 4);

        double wma = weightedMovingAverage(
            data,
            {1, 2, 3, 4}
        );

        auto ses = exponentialSmoothing(data, 0.3);

        auto arima = arima111(data, 5);

        Series actual(data.end() - 5, data.end());
        Series predicted(ses.fitted.end() - 5, ses.fitted.end());

        auto metrics = evaluateForecast(actual, predicted);

        cout << fixed << setprecision(4);

        cout << "TIME SERIES FORECASTING\n\n";

        cout << "SMA: " << sma << '\n';
        cout << "WMA: " << wma << '\n';
        cout << "SES level: " << ses.level << '\n';

        cout << "\nARIMA(1,1,1) forecasts:\n";

        for (double value : arima.forecasts) {
            cout << value << '\n';
        }

        cout << "\nARIMA parameters:\n";
        cout << "Intercept: " << arima.intercept << '\n';
        cout << "Phi: " << arima.phi << '\n';
        cout << "Theta: " << arima.theta << '\n';

        cout << "\nEvaluation:\n";
        cout << "MAE: " << metrics.mae << '\n';
        cout << "MSE: " << metrics.mse << '\n';
        cout << "RMSE: " << metrics.rmse << '\n';

        if (metrics.mapeCount > 0) {
            cout << "MAPE: " << metrics.mape << "%\n";
        } else {
            cout << "MAPE: Undefined\n";
        }

    } catch (const exception& error) {
        cerr << "Error: " << error.what() << '\n';
        return 1;
    }

    return 0;
}
