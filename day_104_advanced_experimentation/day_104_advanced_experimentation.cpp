// Time Series Analytics Engine
// Standard: C++17
//
// CSV format:
// timestamp,value
// 2026-01-01,120
// 2026-01-02,125
//
// Compile:
// g++ -std=c++17 -O2 -Wall -Wextra -pedantic time_series.cpp -o time_series
//
// Run:
// ./time_series input.csv 7 2
// ./time_series input.csv 7 2 output.json

#include <algorithm>
#include <cmath>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <limits>
#include <map>
#include <numeric>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

using namespace std;

struct TimeSeries {
    vector<string> timestamps;
    vector<double> values;
};

struct Trend {
    double slope;
    double intercept;
    vector<double> fitted;
    string direction;
};

double average(const vector<double>& values) {
    if (values.empty()) return 0.0;

    return accumulate(
        values.begin(),
        values.end(),
        0.0
    ) / static_cast<double>(values.size());
}

double variance(const vector<double>& values) {
    if (values.size() < 2) return 0.0;

    const double avg = average(values);
    double sum = 0.0;

    for (double value : values) {
        sum += (value - avg) * (value - avg);
    }

    return sum / static_cast<double>(values.size() - 1);
}

vector<string> parseCSV(const string& line) {
    vector<string> fields;
    string current;
    bool quoted = false;

    for (size_t i = 0; i < line.size(); ++i) {
        char c = line[i];

        if (c == '"') {
            if (quoted && i + 1 < line.size() && line[i + 1] == '"') {
                current += '"';
                ++i;
            } else {
                quoted = !quoted;
            }
        } else if (c == ',' && !quoted) {
            fields.push_back(current);
            current.clear();
        } else {
            current += c;
        }
    }

    if (quoted) {
        throw runtime_error("Unclosed quoted CSV field.");
    }

    fields.push_back(current);
    return fields;
}

TimeSeries loadCSV(const string& filename) {
    ifstream file(filename);

    if (!file.is_open()) {
        throw runtime_error("Unable to open input CSV file.");
    }

    string line;

    if (!getline(file, line)) {
        throw runtime_error("Empty CSV file.");
    }

    if (!line.empty() && line[0] == '\xEF') {
        line.erase(0, 3);
    }

    const vector<string> headers = parseCSV(line);

    int timestampColumn = -1;
    int valueColumn = -1;

    for (size_t i = 0; i < headers.size(); ++i) {
        if (headers[i] == "timestamp") {
            timestampColumn = static_cast<int>(i);
        }

        if (headers[i] == "value") {
            valueColumn = static_cast<int>(i);
        }
    }

    if (timestampColumn < 0 || valueColumn < 0) {
        throw runtime_error(
            "CSV must contain timestamp and value columns."
        );
    }

    TimeSeries series;

    size_t rowNumber = 1;

    while (getline(file, line)) {
        ++rowNumber;

        if (!line.empty() && line.back() == '\r') {
            line.pop_back();
        }

        if (line.empty()) continue;

        const auto fields = parseCSV(line);

        if (fields.size() != headers.size()) {
            throw runtime_error(
                "Invalid CSV structure at row " + to_string(rowNumber)
            );
        }

        const string timestamp = fields[timestampColumn];

        if (timestamp.empty()) {
            throw runtime_error("Missing timestamp.");
        }

        size_t parsed = 0;
        double value;

        try {
            value = stod(fields[valueColumn], &parsed);
        } catch (...) {
            throw runtime_error("Invalid numeric observation.");
        }

        if (parsed != fields[valueColumn].size() || !isfinite(value)) {
            throw runtime_error("Invalid or non-finite observation.");
        }

        if (
            !series.timestamps.empty() &&
            timestamp <= series.timestamps.back()
        ) {
            throw runtime_error(
                "Timestamps must be strictly increasing."
            );
        }

        series.timestamps.push_back(timestamp);
        series.values.push_back(value);
    }

    if (series.values.size() < 4) {
        throw runtime_error(
            "At least four observations are required."
        );
    }

    return series;
}

double autocorrelation(const vector<double>& values, int lag) {
    const int n = static_cast<int>(values.size());

    if (lag < 1 || lag >= n) {
        throw runtime_error("Invalid autocorrelation lag.");
    }

    const double avg = average(values);

    double numerator = 0.0;
    double denominator = 0.0;

    for (double value : values) {
        denominator += (value - avg) * (value - avg);
    }

    if (denominator == 0.0) return 0.0;

    for (int i = lag; i < n; ++i) {
        numerator +=
            (values[i] - avg) * (values[i - lag] - avg);
    }

    return numerator / denominator;
}

Trend calculateTrend(const vector<double>& values) {
    const int n = static_cast<int>(values.size());

    const double xMean = (n - 1) / 2.0;
    const double yMean = average(values);

    double numerator = 0.0;
    double denominator = 0.0;

    for (int i = 0; i < n; ++i) {
        const double xDifference = i - xMean;

        numerator +=
            xDifference * (values[i] - yMean);

        denominator += xDifference * xDifference;
    }

    const double slope = numerator / denominator;
    const double intercept = yMean - slope * xMean;

    vector<double> fitted(n);

    for (int i = 0; i < n; ++i) {
        fitted[i] = intercept + slope * i;
    }

    string direction =
        slope > 0 ? "increasing" :
        slope < 0 ? "decreasing" : "flat";

    return {slope, intercept, fitted, direction};
}

vector<double> calculateSeasonality(
    const vector<double>& residuals,
    int period
) {
    vector<vector<double>> groups(period);

    for (size_t i = 0; i < residuals.size(); ++i) {
        groups[i % period].push_back(residuals[i]);
    }

    vector<double> seasonal(period);

    for (int i = 0; i < period; ++i) {
        seasonal[i] = average(groups[i]);
    }

    const double adjustment = average(seasonal);

    for (double& value : seasonal) {
        value -= adjustment;
    }

    return seasonal;
}

struct Stationarity {
    double firstMean;
    double secondMean;
    double firstVariance;
    double secondVariance;
    double varianceRatio;
    bool meanStable;
    bool varianceStable;
};

Stationarity analyzeStationarity(const vector<double>& values) {
    vector<double> differences;

    for (size_t i = 1; i < values.size(); ++i) {
        differences.push_back(values[i] - values[i - 1]);
    }

    const size_t midpoint = differences.size() / 2;

    vector<double> first(
        differences.begin(),
        differences.begin() + midpoint
    );

    vector<double> second(
        differences.begin() + midpoint,
        differences.end()
    );

    const double firstMean = average(first);
    const double secondMean = average(second);

    const double firstVariance = variance(first);
    const double secondVariance = variance(second);

    const double scale = max({
        sqrt(firstVariance),
        sqrt(secondVariance),
        1e-12
    });

    const bool meanStable =
        abs(firstMean - secondMean) <= 0.5 * scale;

    double ratio = 0.0;
    bool varianceStable = false;

    if (firstVariance > 0.0) {
        ratio = secondVariance / firstVariance;
        varianceStable = ratio >= 0.5 && ratio <= 2.0;
    } else if (secondVariance == 0.0) {
        ratio = 1.0;
        varianceStable = true;
    } else {
        ratio = numeric_limits<double>::infinity();
    }

    return {
        firstMean,
        secondMean,
        firstVariance,
        secondVariance,
        ratio,
        meanStable,
        varianceStable
    };
}

string jsonNumber(double value) {
    if (!isfinite(value)) return "null";

    ostringstream output;
    output << setprecision(12) << value;
    return output.str();
}

void writeArray(
    ostream& output,
    const vector<double>& values
) {
    output << "[";

    for (size_t i = 0; i < values.size(); ++i) {
        if (i > 0) output << ",";
        output << jsonNumber(values[i]);
    }

    output << "]";
}

void generateReport(
    ostream& output,
    const TimeSeries& series,
    int period,
    int lag
) {
    const auto& values = series.values;
    const int n = static_cast<int>(values.size());

    const Trend trend = calculateTrend(values);

    vector<double> detrended(n);

    for (int i = 0; i < n; ++i) {
        detrended[i] = values[i] - trend.fitted[i];
    }

    vector<double> seasonal;
    vector<double> seasonalComponent(n, 0.0);

    if (period >= 2) {
        seasonal = calculateSeasonality(detrended, period);

        for (int i = 0; i < n; ++i) {
            seasonalComponent[i] = seasonal[i % period];
        }
    }

    vector<double> remainder(n);
    double reconstructionError = 0.0;

    for (int i = 0; i < n; ++i) {
        remainder[i] =
            values[i] - trend.fitted[i] - seasonalComponent[i];

        const double reconstructed =
            trend.fitted[i] + seasonalComponent[i] + remainder[i];

        reconstructionError = max(
            reconstructionError,
            abs(values[i] - reconstructed)
        );
    }

    const double avg = average(values);
    const double var = variance(values);

    const Stationarity stationarity =
        analyzeStationarity(values);

    output << fixed << setprecision(10);

    output << "{\n";

    output << "\"observations\":" << n << ",\n";

    output << "\"date_range\":{";
    output << "\"start\":\"" << series.timestamps.front() << "\",";
    output << "\"end\":\"" << series.timestamps.back() << "\"},\n";

    output << "\"descriptive_statistics\":{";
    output << "\"mean\":" << jsonNumber(avg) << ",";
    output << "\"variance\":" << jsonNumber(var) << ",";
    output << "\"standard_deviation\":" << jsonNumber(sqrt(var)) << ",";
    output << "\"minimum\":" << jsonNumber(
        *min_element(values.begin(), values.end())
    ) << ",";
    output << "\"maximum\":" << jsonNumber(
        *max_element(values.begin(), values.end())
    ) << "},\n";

    output << "\"trend\":{";
    output << "\"slope_per_observation\":"
           << jsonNumber(trend.slope) << ",";
    output << "\"intercept\":" << jsonNumber(trend.intercept) << ",";
    output << "\"direction\":\"" << trend.direction << "\",";
    output << "\"fitted_values\":";
    writeArray(output, trend.fitted);
    output << "},\n";

    output << "\"seasonality\":{";
    output << "\"period\":" << period << ",";
    output << "\"status\":\""
           << (period >= 2 ? "calculated" : "disabled") << "\",";
    output << "\"seasonal_indices\":";
    writeArray(output, seasonal);
    output << "},\n";

    output << "\"cycles\":{";
    output << "\"lag_1_autocorrelation\":"
           << jsonNumber(autocorrelation(detrended, 1)) << ",";
    output << "\"lag_requested_autocorrelation\":"
           << jsonNumber(autocorrelation(detrended, lag)) << ",";
    output << "\"limitation\":\"Autocorrelation alone cannot establish a reliable cycle period.\"},\n";

    output << "\"autocorrelation\":{";
    output << "\"lag_" << lag << "\":"
           << jsonNumber(autocorrelation(values, lag)) << ",";
    output << "\"detrended_lag_1\":"
           << jsonNumber(autocorrelation(detrended, 1)) << "},\n";

    output << "\"stationarity\":{";
    output << "\"method\":\"first-difference split-half heuristic\",";
    output << "\"first_half_mean\":" << jsonNumber(stationarity.firstMean) << ",";
    output << "\"second_half_mean\":" << jsonNumber(stationarity.secondMean) << ",";
    output << "\"first_half_variance\":" << jsonNumber(stationarity.firstVariance) << ",";
    output << "\"second_half_variance\":" << jsonNumber(stationarity.secondVariance) << ",";
    output << "\"variance_ratio\":" << jsonNumber(stationarity.varianceRatio) << ",";
    output << "\"mean_stable\":" << (stationarity.meanStable ? "true" : "false") << ",";
    output << "\"variance_stable\":" << (stationarity.varianceStable ? "true" : "false") << ",";
    output << "\"likely_stationary_differences\":"
           << (stationarity.meanStable && stationarity.varianceStable
                   ? "true" : "false") << ",";
    output << "\"warning\":\"Heuristic only; not a formal ADF or KPSS test.\"},\n";

    output << "\"decomposition\":{";
    output << "\"method\":\"additive linear-trend decomposition\",";
    output << "\"trend\":";
    writeArray(output, trend.fitted);
    output << ",\"seasonal\":";
    writeArray(output, seasonalComponent);
    output << ",\"remainder\":";
    writeArray(output, remainder);
    output << ",\"reconstruction_error\":"
           << jsonNumber(reconstructionError);
    output << "}\n";

    output << "}\n";
}

int main(int argc, char* argv[]) {
    try {
        if (argc < 2 || argc > 5) {
            throw runtime_error(
                "Usage: time_series input.csv [period] [lag] [output.json]"
            );
        }

        const string inputFile = argv[1];

        const int period = argc >= 3 ? stoi(argv[2]) : 0;
        const int lag = argc >= 4 ? stoi(argv[3]) : 1;

        if (period < 0 || period == 1) {
            throw runtime_error("Period must be zero or at least 2.");
        }

        if (lag < 1) {
            throw runtime_error("Lag must be positive.");
        }

        TimeSeries series = loadCSV(inputFile);

        const int n = static_cast<int>(series.values.size());

        if (period > n / 2 || lag >= n) {
            throw runtime_error("Period or lag exceeds valid limits.");
        }

        if (argc == 5) {
            ofstream file(argv[4]);

            if (!file) {
                throw runtime_error("Cannot create output file.");
            }

            generateReport(file, series, period, lag);
        } else {
            generateReport(cout, series, period, lag);
        }

        return 0;

    } catch (const exception& error) {
        cerr << "Error: " << error.what() << '\n';
        return 1;
    }
}
