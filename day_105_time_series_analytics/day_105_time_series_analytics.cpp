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

/*
 * Advanced Experimentation Analysis Toolkit
 * C++17 implementation.
 *
 * Statistical methods:
 * 1. Welch two-sample t-test.
 * 2. Holm-Bonferroni multiple-testing correction.
 * 3. Bonferroni sequential-testing correction.
 * 4. CUPED adjustment.
 * 5. Approximate power and sample-size analysis.
 *
 * CSV:
 * experiment,look,variant,outcome,pre_period
 */

struct Observation {
    std::string experiment;
    int look;
    std::string variant;
    double outcome;
    double pre;
    bool hasPre;
};

struct Result {
    std::string name;
    int controlN = 0;
    int treatmentN = 0;
    double controlMean = 0;
    double treatmentMean = 0;
    double effect = 0;
    double se = 0;
    double p = 1;
    double adjustedP = 1;
    double theta = 0;
    double reduction = 0;
    std::vector<std::string> warnings;
};

void validateProbability(double value, const std::string& name) {
    if (!(value > 0 && value < 1)) {
        throw std::invalid_argument(
            name + " must be between zero and one."
        );
    }
}

double mean(const std::vector<double>& values) {
    if (values.empty()) {
        throw std::invalid_argument("Cannot calculate empty mean.");
    }

    return std::accumulate(
        values.begin(), values.end(), 0.0
    ) / values.size();
}

double variance(const std::vector<double>& values) {
    if (values.size() < 2) {
        throw std::invalid_argument(
            "At least two observations are required."
        );
    }

    const double m = mean(values);
    double sum = 0;

    for (double value : values) {
        sum += (value - m) * (value - m);
    }

    return sum / (values.size() - 1);
}

double normalCDF(double x) {
    return 0.5 * std::erfc(-x / std::sqrt(2.0));
}

double normalQuantile(double p) {
    validateProbability(p, "Probability");

    const double a[] = {
        -39.6968302866538, 220.946098424521,
        -275.928510447, 138.357751867,
        -30.6647980661, 2.50662827746
    };

    const double b[] = {
        -54.4760987982, 161.585836858,
        -155.69897986, 66.8013118877,
        -13.2806815529
    };

    const double c[] = {
        -0.00778489400243, -0.322396458041,
        -2.40075827716, -2.54973253934,
        4.37466414146, 2.9381639827
    };

    const double d[] = {
        0.00778469570904, 0.322467129070,
        2.44513413714, 3.75440866191
    };

    const double low = 0.02425;
    const double high = 1 - low;

    if (p < low) {
        double q = std::sqrt(-2 * std::log(p));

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

double logGamma(double z) {
    static const double coefficients[] = {
        676.5203681218851, -1259.1392167224028,
        771.3234287776531, -176.6150291621406,
        12.507343278686905, -0.13857109526572012,
        9.984369578019572e-6, 1.5056327351493116e-7
    };

    if (z < 0.5) {
        return std::log(M_PI)
            - std::log(std::sin(M_PI * z))
            - logGamma(1 - z);
    }

    z -= 1;
    double x = 0.99999999999980993;

    for (int i = 0; i < 8; ++i) {
        x += coefficients[i] / (z + i + 1);
    }

    double t = z + 7.5;

    return 0.5 * std::log(2 * M_PI)
        + (z + 0.5) * std::log(t) - t + std::log(x);
}

double betaFraction(double a, double b, double x) {
    const double qab = a + b;
    const double qap = a + 1;
    const double qam = a - 1;

    double c = 1;
    double d = 1 - qab * x / qap;

    if (std::abs(d) < 1e-300) d = 1e-300;

    d = 1 / d;
    double h = d;

    for (int m = 1; m <= 200; ++m) {
        int m2 = 2 * m;

        double aa = m * (b - m) * x
            / ((qam + m2) * (a + m2));

        d = 1 + aa * d;
        if (std::abs(d) < 1e-300) d = 1e-300;

        c = 1 + aa / c;
        if (std::abs(c) < 1e-300) c = 1e-300;

        d = 1 / d;
        h *= d * c;

        aa = -(a + m) * (a + b + m) * x
            / ((a + m2) * (a + 1 + m2));

        d = 1 + aa * d;
        if (std::abs(d) < 1e-300) d = 1e-300;

        c = 1 + aa / c;
        if (std::abs(c) < 1e-300) c = 1e-300;

        d = 1 / d;

        double delta = d * c;
        h *= delta;

        if (std::abs(delta - 1) < 3e-14) break;
    }

    return h;
}

double regularizedBeta(double x, double a, double b) {
    if (x <= 0) return 0;
    if (x >= 1) return 1;

    double bt = std::exp(
        logGamma(a + b) - logGamma(a) - logGamma(b)
        + a * std::log(x) + b * std::log1p(-x)
    );

    if (x < (a + 1) / (a + b + 2)) {
        return bt * betaFraction(a, b, x) / a;
    }

    return 1 - bt * betaFraction(b, a, 1 - x) / b;
}

struct TestResult {
    double effect;
    double se;
    double p;
};

TestResult welchTest(
    const std::vector<double>& control,
    const std::vector<double>& treatment
) {
    if (control.size() < 2 || treatment.size() < 2) {
        throw std::invalid_argument(
            "Each group requires at least two observations."
        );
    }

    double mx = mean(control);
    double my = mean(treatment);
    double vx = variance(control);
    double vy = variance(treatment);

    double effect = my - mx;

    double seSquared =
        vx / control.size() + vy / treatment.size();

    if (seSquared == 0) {
        return {effect, 0, effect == 0 ? 1.0 : 0.0};
    }

    double se = std::sqrt(seSquared);

    double numerator = seSquared * seSquared;

    double denominator =
        std::pow(vx / control.size(), 2) / (control.size() - 1)
        + std::pow(vy / treatment.size(), 2)
            / (treatment.size() - 1);

    double df = numerator / denominator;
    double t = std::abs(effect) / se;

    double p = regularizedBeta(
        df / (df + t * t),
        df / 2,
        0.5
    );

    return {effect, se, std::clamp(p, 0.0, 1.0)};
}

struct CupedResult {
    std::vector<double> control;
    std::vector<double> treatment;
    double theta;
    double reduction;
};

CupedResult cuped(
    const std::vector<Observation>& control,
    const std::vector<Observation>& treatment
) {
    std::vector<double> outcomes;
    std::vector<double> pre;

    for (const auto& row : control) {
        if (!row.hasPre) {
            return {{}, {}, 0, 0};
        }

        outcomes.push_back(row.outcome);
        pre.push_back(row.pre);
    }

    for (const auto& row : treatment) {
        if (!row.hasPre) {
            return {{}, {}, 0, 0};
        }

        outcomes.push_back(row.outcome);
        pre.push_back(row.pre);
    }

    double meanPre = mean(pre);
    double meanOutcome = mean(outcomes);
    double varPre = variance(pre);

    if (varPre == 0) {
        std::vector<double> cx, tx;

        for (const auto& row : control) cx.push_back(row.outcome);
        for (const auto& row : treatment) tx.push_back(row.outcome);

        return {cx, tx, 0, 0};
    }

    double covariance = 0;

    for (std::size_t i = 0; i < outcomes.size(); ++i) {
        covariance +=
            (pre[i] - meanPre) * (outcomes[i] - meanOutcome);
    }

    covariance /= outcomes.size();

    double theta = covariance / varPre;

    std::vector<double> adjusted;

    for (std::size_t i = 0; i < outcomes.size(); ++i) {
        adjusted.push_back(
            outcomes[i] - theta * (pre[i] - meanPre)
        );
    }

    double originalVariance = variance(outcomes);
    double adjustedVariance = variance(adjusted);

    double reduction = originalVariance > 0
        ? std::max(0.0, 1 - adjustedVariance / originalVariance)
        : 0.0;

    std::vector<double> cx(
        adjusted.begin(),
        adjusted.begin() + control.size()
    );

    std::vector<double> tx(
        adjusted.begin() + control.size(),
        adjusted.end()
    );

    return {cx, tx, theta, reduction};
}

std::vector<std::string> splitCSV(const std::string& line) {
    std::vector<std::string> fields;
    std::stringstream stream(line);
    std::string field;

    while (std::getline(stream, field, ',')) {
        fields.push_back(field);
    }

    if (!line.empty() && line.back() == ',') {
        fields.emplace_back();
    }

    return fields;
}

std::string trim(std::string value) {
    const auto start = value.find_first_not_of(" \t\r\n");

    if (start == std::string::npos) return "";

    const auto end = value.find_last_not_of(" \t\r\n");

    return value.substr(start, end - start + 1);
}

std::vector<Observation> loadCSV(const std::string& path) {
    std::ifstream file(path);

    if (!file) {
        throw std::runtime_error("Cannot open input file.");
    }

    std::string line;

    if (!std::getline(file, line)) {
        throw std::runtime_error("CSV is empty.");
    }

    auto headers = splitCSV(line);

    std::map<std::string, std::size_t> columns;

    for (std::size_t i = 0; i < headers.size(); ++i) {
        columns[trim(headers[i])] = i;
    }

    const std::vector<std::string> required = {
        "experiment", "look", "variant", "outcome", "pre_period"
    };

    for (const auto& name : required) {
        if (!columns.count(name)) {
            throw std::runtime_error("Missing CSV column: " + name);
        }
    }

    std::vector<Observation> observations;
    int lineNumber = 1;

    while (std::getline(file, line)) {
        ++lineNumber;

        if (trim(line).empty()) continue;

        auto fields = splitCSV(line);

        if (fields.size() != headers.size()) {
            throw std::runtime_error(
                "Incorrect number of fields at row "
                + std::to_string(lineNumber)
            );
        }

        try {
            std::string experiment =
                trim(fields[columns["experiment"]]);

            std::string variant =
                trim(fields[columns["variant"]]);

            std::transform(
                variant.begin(), variant.end(),
                variant.begin(),
                [](unsigned char c) { return std::tolower(c); }
            );

            if (experiment.empty()) {
                throw std::runtime_error("Empty experiment name.");
            }

            if (variant != "control" && variant != "treatment") {
                throw std::runtime_error("Invalid variant.");
            }

            int look = std::stoi(fields[columns["look"]]);
            double outcome = std::stod(fields[columns["outcome"]]);

            if (look < 1 || !std::isfinite(outcome)) {
                throw std::runtime_error("Invalid numeric data.");
            }

            std::string preText =
                trim(fields[columns["pre_period"]]);

            bool hasPre = !preText.empty();
            double pre = hasPre ? std::stod(preText) : 0;

            if (hasPre && !std::isfinite(pre)) {
                throw std::runtime_error("Invalid pre-period value.");
            }

            observations.push_back({
                experiment, look, variant, outcome, pre, hasPre
            });

        } catch (const std::exception& e) {
            throw std::runtime_error(
                "CSV row " + std::to_string(lineNumber)
                + ": " + e.what()
            );
        }
    }

    if (observations.empty()) {
        throw std::runtime_error("No valid observations.");
    }

    return observations;
}

void holmCorrection(std::vector<Result>& results) {
    std::vector<std::size_t> indices(results.size());

    std::iota(indices.begin(), indices.end(), 0);

    std::sort(
        indices.begin(), indices.end(),
        [&](std::size_t a, std::size_t b) {
            return results[a].p < results[b].p;
        }
    );

    double previous = 0;

    for (std::size_t i = 0; i < indices.size(); ++i) {
        double adjusted = std::min(
            1.0,
            (indices.size() - i) * results[indices[i]].p
        );

        previous = std::max(previous, adjusted);
        results[indices[i]].adjustedP = previous;
    }
}

std::vector<Result> analyze(
    const std::vector<Observation>& observations,
    int plannedLooks
) {
    std::map<std::string, std::vector<Observation>> groups;

    for (const auto& row : observations) {
        groups[row.experiment].push_back(row);
    }

    std::vector<Result> results;

    for (const auto& [name, rows] : groups) {
        int latestLook = 0;

        for (const auto& row : rows) {
            latestLook = std::max(latestLook, row.look);
        }

        std::vector<Observation> control;
        std::vector<Observation> treatment;

        for (const auto& row : rows) {
            if (row.look != latestLook) continue;

            if (row.variant == "control") {
                control.push_back(row);
            } else {
                treatment.push_back(row);
            }
        }

        if (control.size() < 2 || treatment.size() < 2) {
            std::cerr << "WARNING: " << name
                      << ": insufficient observations.\n";
            continue;
        }

        auto adjusted = cuped(control, treatment);

        if (adjusted.control.empty()) {
            for (const auto& row : control) {
                adjusted.control.push_back(row.outcome);
            }

            for (const auto& row : treatment) {
                adjusted.treatment.push_back(row.outcome);
            }

            adjusted.theta = 0;
            adjusted.reduction = 0;
        }

        auto test = welchTest(
            adjusted.control,
            adjusted.treatment
        );

        Result result;

        result.name = name;
        result.controlN = static_cast<int>(control.size());
        result.treatmentN = static_cast<int>(treatment.size());
        result.controlMean = mean(adjusted.control);
        result.treatmentMean = mean(adjusted.treatment);
        result.effect = test.effect;
        result.se = test.se;
        result.p = std::min(1.0, test.p * plannedLooks);
        result.theta = adjusted.theta;
        result.reduction = adjusted.reduction;

        if (latestLook > plannedLooks) {
            result.warnings.push_back(
                "Observed look exceeds planned looks."
            );
        }

        if (latestLook < plannedLooks) {
            result.warnings.push_back(
                "Not all planned looks completed."
            );
        }

        if (control.size() != treatment.size()) {
            result.warnings.push_back("Unequal group sizes.");
        }

        results.push_back(result);
    }

    holmCorrection(results);
    return results;
}

int sampleSize(
    double sigma,
    double mde,
    double alpha,
    double power,
    int looks
) {
    if (sigma <= 0 || mde <= 0 || looks < 1) {
        throw std::invalid_argument("Invalid power analysis parameters.");
    }

    double adjustedAlpha = alpha / looks;

    double za = normalQuantile(1 - adjustedAlpha / 2);
    double zp = normalQuantile(power);

    return static_cast<int>(std::ceil(
        2 * sigma * sigma * std::pow(za + zp, 2)
        / (mde * mde)
    ));
}

int main(int argc, char* argv[]) {
    try {
        std::string input;
        double alpha = 0.05;
        double power = 0.80;
        double mde = 1.0;
        double sigma = 5.0;
        int looks = 1;

        for (int i = 1; i < argc; ++i) {
            std::string key = argv[i];

            if (i + 1 >= argc) {
                throw std::invalid_argument(
                    "Missing value for " + key
                );
            }

            std::string value = argv[++i];

            if (key == "--input") input = value;
            else if (key == "--alpha") alpha = std::stod(value);
            else if (key == "--power") power = std::stod(value);
            else if (key == "--mde") mde = std::stod(value);
            else if (key == "--sigma") sigma = std::stod(value);
            else if (key == "--looks") looks = std::stoi(value);
            else throw std::invalid_argument("Unknown argument: " + key);
        }

        if (input.empty()) {
            throw std::invalid_argument(
                "Usage: ./experiment --input data.csv"
            );
        }

        validateProbability(alpha, "Alpha");
        validateProbability(power, "Power");

        if (looks < 1 || mde <= 0 || sigma <= 0) {
            throw std::invalid_argument("Invalid analysis parameters.");
        }

        auto observations = loadCSV(input);
        auto results = analyze(observations, looks);

        std::cout << std::fixed << std::setprecision(6);

        std::cout << "\nADVANCED EXPERIMENTATION REPORT\n";
        std::cout << std::string(75, '=') << "\n";

        for (const auto& result : results) {
            std::cout << "\nExperiment: " << result.name << "\n";
            std::cout << "Control n: " << result.controlN << "\n";
            std::cout << "Treatment n: " << result.treatmentN << "\n";
            std::cout << "Control mean: " << result.controlMean << "\n";
            std::cout << "Treatment mean: " << result.treatmentMean << "\n";
            std::cout << "Treatment effect: " << result.effect << "\n";
            std::cout << "Standard error: " << result.se << "\n";
            std::cout << "Sequential p-value: " << result.p << "\n";
            std::cout << "Holm-adjusted p-value: "
                      << result.adjustedP << "\n";
            std::cout << "CUPED theta: " << result.theta << "\n";
            std::cout << "Variance reduction: "
                      << result.reduction * 100 << "%\n";
            std::cout << "Significant: "
                      << (result.adjustedP < alpha ? "YES" : "NO")
                      << "\n";

            for (const auto& warning : result.warnings) {
                std::cout << "WARNING: " << warning << "\n";
            }
        }

        int required = sampleSize(
            sigma, mde, alpha, power, looks
        );

        std::cout << "\nPOWER ANALYSIS\n";
        std::cout << "MDE: " << mde << "\n";
        std::cout << "Standard deviation: " << sigma << "\n";
        std::cout << "Target power: " << power << "\n";
        std::cout << "Family alpha: " << alpha << "\n";
        std::cout << "Planned looks: " << looks << "\n";
        std::cout << "Required sample per group: "
                  << required << "\n";
        std::cout << "Total required sample: "
                  << 2 * required << "\n";

        std::cout << "\nTECHNICAL LIMITATIONS\n";
        std::cout << "- Sequential correction uses Bonferroni spending.\n";
        std::cout << "- Holm correction controls family-wise error.\n";
        std::cout << "- CUPED requires pre-treatment covariates.\n";
        std::cout << "- Power calculation uses normal approximation.\n";
        std::cout << "- Statistical significance does not establish causality.\n";

        return 0;

    } catch (const std::exception& e) {
        std::cerr << "ERROR: " << e.what() << "\n";
        return 1;
    }
}
