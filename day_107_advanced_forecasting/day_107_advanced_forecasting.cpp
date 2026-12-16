#include <algorithm>
#include <cmath>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <map>
#include <numeric>
#include <random>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

using namespace std;

class AdvancedForecaster {
private:
    int seasonalPeriod;
    double intervalZ;

    static double mean(const vector<double>& values) {
        if (values.empty()) {
            throw invalid_argument("Cannot calculate empty mean.");
        }

        return accumulate(
            values.begin(), values.end(), 0.0
        ) / static_cast<double>(values.size());
    }

    static double variance(const vector<double>& values) {
        if (values.size() < 2) {
            return 0.0;
        }

        double average = mean(values);
        double total = 0.0;

        for (double value : values) {
            total += pow(value - average, 2);
        }

        return total / static_cast<double>(values.size() - 1);
    }

    static void validate(const vector<double>& values) {
        if (values.empty()) {
            throw invalid_argument("Time series cannot be empty.");
        }

        for (double value : values) {
            if (!isfinite(value)) {
                throw invalid_argument("Non-finite observation detected.");
            }
        }
    }

public:
    struct Forecast {
        int period;
        double forecast;
        double lower;
        double upper;
    };

    struct Metrics {
        double mae;
        double rmse;
        double mape;
        double bias;
    };

    explicit AdvancedForecaster(
        int period = 12,
        double z = 1.96
    ) : seasonalPeriod(period), intervalZ(z) {
        if (period < 2) {
            throw invalid_argument("Seasonal period must be >= 2.");
        }

        if (!isfinite(z) || z <= 0) {
            throw invalid_argument("Invalid interval multiplier.");
        }
    }

    vector<double> difference(
        const vector<double>& values,
        int order = 1
    ) const {
        validate(values);

        if (order < 0) {
            throw invalid_argument("Differencing order cannot be negative.");
        }

        vector<double> result = values;

        for (int j = 0; j < order; ++j) {
            vector<double> next;

            for (size_t i = 1; i < result.size(); ++i) {
                next.push_back(result[i] - result[i - 1]);
            }

            result = move(next);
        }

        return result;
    }

    vector<double> prophetStyleForecast(
        const vector<double>& values,
        int horizon
    ) const {
        validate(values);

        if (horizon <= 0 || values.size() < 4) {
            throw invalid_argument("Invalid forecasting configuration.");
        }

        const int n = static_cast<int>(values.size());

        double xMean = (n - 1) / 2.0;
        double yMean = mean(values);

        double numerator = 0.0;
        double denominator = 0.0;

        for (int i = 0; i < n; ++i) {
            numerator += (i - xMean) * (values[i] - yMean);
            denominator += pow(i - xMean, 2);
        }

        double slope = numerator / denominator;
        double intercept = yMean - slope * xMean;

        vector<double> residuals(n);

        for (int i = 0; i < n; ++i) {
            residuals[i] = values[i] - (intercept + slope * i);
        }

        vector<double> seasonal(seasonalPeriod, 0.0);
        vector<int> counts(seasonalPeriod, 0);

        for (int i = 0; i < n; ++i) {
            int phase = i % seasonalPeriod;
            seasonal[phase] += residuals[i];
            counts[phase]++;
        }

        for (int i = 0; i < seasonalPeriod; ++i) {
            if (counts[i] > 0) {
                seasonal[i] /= counts[i];
            }
        }

        double seasonalMean = mean(seasonal);

        for (double& value : seasonal) {
            value -= seasonalMean;
        }

        vector<double> forecasts;

        for (int step = 0; step < horizon; ++step) {
            int index = n + step;

            double trend = intercept + slope * index;
            double seasonalComponent =
                seasonal[index % seasonalPeriod];

            forecasts.push_back(trend + seasonalComponent);
        }

        return forecasts;
    }

    vector<double> sarimaConceptForecast(
        const vector<double>& values,
        int horizon,
        int p = 1,
        int d = 0,
        int q = 1,
        int P = 1,
        int D = 0,
        int Q = 1
    ) const {
        validate(values);

        if (horizon <= 0 || p < 0 || d < 0 || q < 0
            || P < 0 || D < 0 || Q < 0) {
            throw invalid_argument("Invalid SARIMA configuration.");
        }

        if (d != 0 || D != 0) {
            throw invalid_argument(
                "Integrated SARIMA demonstration requires d=0 and D=0."
            );
        }

        if (static_cast<int>(values.size()) < seasonalPeriod) {
            throw invalid_argument("Insufficient seasonal observations.");
        }

        int recentSize = min(12, static_cast<int>(values.size()));

        vector<double> recent(
            values.end() - recentSize,
            values.end()
        );

        double change = recentSize > 1
            ? (recent.back() - recent.front()) / (recentSize - 1)
            : 0.0;

        double correction = 0.0;

        if (q + Q > 0) {
            vector<double> residuals;

            for (size_t i = 1; i < values.size(); ++i) {
                residuals.push_back(values[i] - values[i - 1]);
            }

            int count = min(
                static_cast<int>(residuals.size()),
                q + Q
            );

            vector<double> last(
                residuals.end() - count,
                residuals.end()
            );

            correction = mean(last) * 0.1;
        }

        double current = values.back();
        vector<double> result;

        for (int step = 0; step < horizon; ++step) {
            double seasonalAdjustment = 0.0;

            if (P > 0) {
                seasonalAdjustment = 0.1 * (
                    values[values.size() - seasonalPeriod] - current
                );
            }

            current += change + seasonalAdjustment;

            if (q + Q > 0) {
                current += correction * pow(0.5, step);
            }

            result.push_back(current);
        }

        return result;
    }

    vector<Forecast> forecastWithIntervals(
        const vector<double>& values,
        int horizon
    ) const {
        validate(values);

        vector<double> predictions =
            prophetStyleForecast(values, horizon);

        vector<double> residuals;

        for (size_t i = 1; i < values.size(); ++i) {
            vector<double> previous(
                values.begin(),
                values.begin() + i
            );

            residuals.push_back(
                values[i] - mean(previous)
            );
        }

        double sigma = max(
            sqrt(variance(residuals)),
            1e-9
        );

        vector<Forecast> result;

        for (int i = 0; i < horizon; ++i) {
            double margin =
                intervalZ * sigma * sqrt(i + 1.0);

            result.push_back({
                static_cast<int>(values.size()) + i + 1,
                predictions[i],
                predictions[i] - margin,
                predictions[i] + margin
            });
        }

        return result;
    }

    Metrics evaluate(
        const vector<double>& actual,
        const vector<double>& predicted
    ) const {
        if (
            actual.empty()
            || actual.size() != predicted.size()
        ) {
            throw invalid_argument("Invalid metric inputs.");
        }

        double absoluteError = 0.0;
        double squaredError = 0.0;
        double percentageError = 0.0;
        double bias = 0.0;
        int percentageCount = 0;

        for (size_t i = 0; i < actual.size(); ++i) {
            if (!isfinite(actual[i]) || !isfinite(predicted[i])) {
                throw invalid_argument("Non-finite metric input.");
            }

            double error = actual[i] - predicted[i];

            absoluteError += abs(error);
            squaredError += error * error;
            bias += error;

            if (abs(actual[i]) > 1e-12) {
                percentageError += abs(error / actual[i]) * 100;
                percentageCount++;
            }
        }

        double n = static_cast<double>(actual.size());

        return {
            absoluteError / n,
            sqrt(squaredError / n),
            percentageCount
                ? percentageError / percentageCount
                : numeric_limits<double>::quiet_NaN(),
            bias / n
        };
    }

    map<string, double> hierarchicalForecast(
        const map<string, double>& bottomLevel,
        const map<string, vector<string>>& hierarchy
    ) const {
        if (bottomLevel.empty()) {
            throw invalid_argument("Bottom-level forecasts are empty.");
        }

        map<string, double> result = bottomLevel;

        for (const auto& item : result) {
            if (!isfinite(item.second)) {
                throw invalid_argument("Forecast must be finite.");
            }
        }

        map<string, vector<string>> pending = hierarchy;

        while (!pending.empty()) {
            bool progress = false;

            for (auto it = pending.begin(); it != pending.end();) {
                const string parent = it->first;
                const vector<string>& children = it->second;

                if (children.empty() || result.count(parent)) {
                    throw invalid_argument("Invalid hierarchy node.");
                }

                bool ready = true;

                for (const string& child : children) {
                    if (!result.count(child)) {
                        ready = false;
                        break;
                    }
                }

                if (ready) {
                    double total = 0.0;

                    for (const string& child : children) {
                        total += result.at(child);
                    }

                    result[parent] = total;
                    it = pending.erase(it);
                    progress = true;
                } else {
                    ++it;
                }
            }

            if (!progress) {
                throw invalid_argument(
                    "Hierarchy contains missing nodes or cycles."
                );
            }
        }

        return result;
    }
};

vector<double> generateSampleData(int periods = 72) {
    if (periods < 4) {
        throw invalid_argument("At least four periods are required.");
    }

    mt19937 generator(42);
    normal_distribution<double> noise(0.0, 3.0);

    vector<double> values;

    for (int i = 0; i < periods; ++i) {
        double value =
            100
            + 1.5 * i
            + 15 * sin(2 * M_PI * i / 12.0)
            + noise(generator);

        values.push_back(value);
    }

    return values;
}

vector<double> readCsvColumn(
    const string& filename,
    const string& column
) {
    ifstream file(filename);

    if (!file.is_open()) {
        throw runtime_error("Unable to open CSV file.");
    }

    string line;

    if (!getline(file, line)) {
        throw runtime_error("CSV file is empty.");
    }

    stringstream headerStream(line);
    vector<string> headers;
    string field;

    while (getline(headerStream, field, ',')) {
        headers.push_back(field);
    }

    auto position = find(headers.begin(), headers.end(), column);

    if (position == headers.end()) {
        throw runtime_error("Required CSV column not found.");
    }

    size_t index = distance(headers.begin(), position);
    vector<double> values;

    int rowNumber = 1;

    while (getline(file, line)) {
        rowNumber++;

        stringstream rowStream(line);
        vector<string> fields;

        while (getline(rowStream, field, ',')) {
            fields.push_back(field);
        }

        if (index >= fields.size()) {
            throw runtime_error("Invalid CSV row.");
        }

        size_t consumed = 0;
        double value = stod(fields[index], &consumed);

        if (consumed != fields[index].size() || !isfinite(value)) {
            throw runtime_error("Invalid numeric CSV value.");
        }

        values.push_back(value);
    }

    if (values.empty()) {
        throw runtime_error("CSV contains no observations.");
    }

    return values;
}

int main(int argc, char* argv[]) {
    try {
        string inputFile;
        string column = "value";
        int horizon = 12;
        int seasonalPeriod = 12;
        int trainSize = 48;

        for (int i = 1; i < argc; ++i) {
            string argument = argv[i];

            if (argument == "--input" && i + 1 < argc) {
                inputFile = argv[++i];
            } else if (argument == "--column" && i + 1 < argc) {
                column = argv[++i];
            } else if (argument == "--horizon" && i + 1 < argc) {
                horizon = stoi(argv[++i]);
            } else if (
                argument == "--seasonal-period" && i + 1 < argc
            ) {
                seasonalPeriod = stoi(argv[++i]);
            } else if (argument == "--train-size" && i + 1 < argc) {
                trainSize = stoi(argv[++i]);
            } else {
                throw invalid_argument("Unknown or incomplete argument.");
            }
        }

        vector<double> values = inputFile.empty()
            ? generateSampleData()
            : readCsvColumn(inputFile, column);

        AdvancedForecaster model(seasonalPeriod);

        auto forecast = model.forecastWithIntervals(
            values,
            horizon
        );

        cout << fixed << setprecision(3);

        cout << "{\n";
        cout << "  \"model\": \"Prophet-style additive baseline\",\n";
        cout << "  \"observations\": " << values.size() << ",\n";
        cout << "  \"forecast\": [\n";

        for (size_t i = 0; i < forecast.size(); ++i) {
            const auto& item = forecast[i];

            cout << "    {"
                 << "\"period\": " << item.period << ", "
                 << "\"forecast\": " << item.forecast << ", "
                 << "\"lower\": " << item.lower << ", "
                 << "\"upper\": " << item.upper
                 << "}";

            if (i + 1 < forecast.size()) {
                cout << ",";
            }

            cout << "\n";
        }

        cout << "  ],\n";

        if (trainSize >= 4 && trainSize + 1 <= values.size()) {
            vector<double> training(
                values.begin(),
                values.begin() + trainSize
            );

            vector<double> actual;
            vector<double> predicted;

            for (
                size_t origin = trainSize;
                origin < values.size();
                ++origin
            ) {
                vector<double> currentTraining(
                    values.begin(),
                    values.begin() + origin
                );

                auto prediction = model.prophetStyleForecast(
                    currentTraining,
                    1
                );

                actual.push_back(values[origin]);
                predicted.push_back(prediction[0]);
            }

            auto metrics = model.evaluate(actual, predicted);

            cout << "  \"backtesting\": {"
                 << "\"MAE\": " << metrics.mae << ", "
                 << "\"RMSE\": " << metrics.rmse << ", "
                 << "\"MAPE\": " << metrics.mape << ", "
                 << "\"Bias\": " << metrics.bias
                 << "},\n";
        } else {
            cout << "  \"backtesting\": null,\n";
        }

        auto hierarchy = model.hierarchicalForecast(
            {
                {"North", 120},
                {"South", 150},
                {"East", 90},
                {"West", 110}
            },
            {
                {"Domestic", {"North", "South"}},
                {"International", {"East", "West"}},
                {"Total", {"Domestic", "International"}}
            }
        );

        cout << "  \"hierarchical_forecast\": {\n";

        size_t count = 0;

        for (const auto& item : hierarchy) {
            cout << "    \"" << item.first << "\": "
                 << item.second;

            if (++count < hierarchy.size()) {
                cout << ",";
            }

            cout << "\n";
        }

        cout << "  }\n";
        cout << "}\n";

    } catch (const exception& error) {
        cerr << "Error: " << error.what() << "\n";
        return 1;
    }

    return 0;
}
