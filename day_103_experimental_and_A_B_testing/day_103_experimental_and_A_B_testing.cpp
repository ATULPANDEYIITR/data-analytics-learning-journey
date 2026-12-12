/*
 * Experimentation and A/B Testing
 * C++17 independent implementation.
 *
 * Compile:
 * g++ -std=c++17 -O2 -Wall -Wextra -pedantic ab_testing.cpp -o ab_testing
 */

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <iomanip>
#include <iostream>
#include <limits>
#include <stdexcept>
#include <string>
#include <unordered_map>

using namespace std;

constexpr double PI = 3.14159265358979323846;

void validateProbability(double value, const string& name) {
    if (!isfinite(value) || value <= 0 || value >= 1)
        throw invalid_argument(name + " must be between 0 and 1.");
}

double normalCDF(double x) {
    return 0.5 * erfc(-x / sqrt(2.0));
}

double inverseNormal(double p) {
    validateProbability(p, "Probability");

    const double a[] = {
        -39.69683028665376, 220.9460984245205,
        -275.9285104469687, 138.357751867269,
        -30.66479806614716, 2.506628277459239
    };

    const double b[] = {
        -54.47609879822406, 161.5858368580409,
        -155.6989798598866, 66.80131188771972,
        -13.28068155288572
    };

    const double c[] = {
        -0.007784894002430293, -0.3223964580411365,
        -2.400758277161838, -2.549732539343734,
        4.374664141464968, 2.938163982698783
    };

    const double d[] = {
        0.007784695709041462, 0.3224671290700398,
        2.445134137142996, 3.754408661907416
    };

    if (p < 0.02425) {
        double q = sqrt(-2 * log(p));
        return (((((c[0]*q+c[1])*q+c[2])*q+c[3])*q+c[4])*q+c[5]) /
               ((((d[0]*q+d[1])*q+d[2])*q+d[3])*q+1);
    }

    if (p > 0.97575) {
        double q = sqrt(-2 * log(1-p));
        return -(((((c[0]*q+c[1])*q+c[2])*q+c[3])*q+c[4])*q+c[5]) /
                ((((d[0]*q+d[1])*q+d[2])*q+d[3])*q+1);
    }

    double q = p - 0.5;
    double r = q*q;

    return (((((a[0]*r+a[1])*r+a[2])*r+a[3])*r+a[4])*r+a[5])*q /
           (((((b[0]*r+b[1])*r+b[2])*r+b[3])*r+b[4])*r+1);
}

uint64_t fnv1a(const string& input) {
    uint64_t hash = 14695981039346656037ULL;

    for (unsigned char ch : input) {
        hash ^= ch;
        hash *= 1099511628211ULL;
    }

    return hash;
}

string randomize(const string& userId, const string& seed,
                 double treatmentRatio = 0.5) {
    if (userId.empty())
        throw invalid_argument("User ID cannot be empty.");

    if (!isfinite(treatmentRatio) ||
        treatmentRatio <= 0 || treatmentRatio >= 1)
        throw invalid_argument("Invalid treatment allocation ratio.");

    uint64_t hash = fnv1a(seed + ":" + userId);

    long double value =
        static_cast<long double>(hash) /
        static_cast<long double>(numeric_limits<uint64_t>::max());

    return value < treatmentRatio ? "treatment" : "control";
}

uint64_t calculateSampleSize(double baseline, double mde,
                             double alpha, double power) {
    validateProbability(baseline, "Baseline");
    validateProbability(alpha, "Alpha");
    validateProbability(power, "Power");

    if (!isfinite(mde) || mde <= 0 || baseline + mde >= 1)
        throw invalid_argument("Invalid minimum detectable effect.");

    double treatment = baseline + mde;
    double pooled = (baseline + treatment) / 2;

    double za = inverseNormal(1-alpha/2);
    double zp = inverseNormal(power);

    double numerator = pow(
        za * sqrt(2 * pooled * (1-pooled)) +
        zp * sqrt(
            baseline * (1-baseline) +
            treatment * (1-treatment)
        ), 2
    );

    double result = ceil(numerator / (mde*mde));

    if (!isfinite(result) ||
        result > static_cast<double>(numeric_limits<uint64_t>::max()))
        throw overflow_error("Sample size exceeds supported range.");

    return static_cast<uint64_t>(result);
}

struct Result {
    double controlRate;
    double treatmentRate;
    double absoluteLift;
    double relativeLift;
    double zScore;
    double pValue;
    double ciLow;
    double ciHigh;
    bool relativeDefined;
    bool statisticallySignificant;
    bool practicallySignificant;
};

Result analyze(uint64_t cn, uint64_t cc,
               uint64_t tn, uint64_t tc,
               double alpha, double mde) {

    if (cn == 0 || tn == 0 || cc > cn || tc > tn)
        throw invalid_argument("Invalid sample sizes or conversions.");

    validateProbability(alpha, "Alpha");

    if (!isfinite(mde) || mde <= 0)
        throw invalid_argument("MDE must be positive.");

    double p1 = static_cast<double>(cc) / cn;
    double p2 = static_cast<double>(tc) / tn;
    double difference = p2 - p1;

    double pooled = static_cast<double>(cc + tc) /
                    (static_cast<long double>(cn) + tn);

    double se = sqrt(
        pooled * (1-pooled) *
        (1.0L/cn + 1.0L/tn)
    );

    double z = 0;
    double pValue = 1;

    if (se == 0) {
        if (difference != 0) {
            z = copysign(numeric_limits<double>::infinity(), difference);
            pValue = 0;
        }
    } else {
        z = difference / se;
        pValue = min(1.0, 2 * (1-normalCDF(abs(z))));
    }

    double unpooledSE = sqrt(
        p1*(1-p1)/cn + p2*(1-p2)/tn
    );

    double margin = inverseNormal(1-alpha/2) * unpooledSE;

    return {
        p1, p2, difference,
        p1 > 0 ? difference/p1 : 0,
        z, pValue,
        difference-margin, difference+margin,
        p1 > 0,
        pValue < alpha,
        difference >= mde
    };
}

int main(int argc, char* argv[]) {
    try {
        unordered_map<string, string> arguments = {
            {"--control-n", "10000"},
            {"--control-conversions", "1000"},
            {"--treatment-n", "10000"},
            {"--treatment-conversions", "1150"},
            {"--baseline", "0.10"},
            {"--mde", "0.01"},
            {"--alpha", "0.05"},
            {"--power", "0.80"},
            {"--seed", "experiment-2026"},
            {"--user-id", "user-001"}
        };

        for (int i = 1; i < argc; ++i) {
            string key = argv[i];

            if (arguments.find(key) == arguments.end())
                throw invalid_argument("Unknown argument: " + key);

            if (i+1 >= argc)
                throw invalid_argument("Missing value for " + key);

            arguments[key] = argv[++i];
        }

        auto number = [&](const string& key) {
            size_t position = 0;
            double value = stod(arguments.at(key), &position);

            if (position != arguments.at(key).size() || !isfinite(value))
                throw invalid_argument("Invalid numeric value: " + key);

            return value;
        };

        auto integer = [&](const string& key) -> uint64_t {
            string value = arguments.at(key);

            if (value.empty() || value[0] == '-')
                throw invalid_argument("Invalid integer: " + key);

            size_t position = 0;
            unsigned long long parsed = stoull(value, &position);

            if (position != value.size())
                throw invalid_argument("Invalid integer: " + key);

            return parsed;
        };

        uint64_t cn = integer("--control-n");
        uint64_t cc = integer("--control-conversions");
        uint64_t tn = integer("--treatment-n");
        uint64_t tc = integer("--treatment-conversions");

        double baseline = number("--baseline");
        double mde = number("--mde");
        double alpha = number("--alpha");
        double power = number("--power");

        Result r = analyze(cn, cc, tn, tc, alpha, mde);
        uint64_t required = calculateSampleSize(
            baseline, mde, alpha, power
        );

        cout << fixed << setprecision(4);

        cout << "\n========== A/B TESTING REPORT ==========\n";
        cout << "Control sample size:       " << cn << '\n';
        cout << "Treatment sample size:     " << tn << '\n';
        cout << "Control conversion rate:   " << r.controlRate*100 << "%\n";
        cout << "Treatment conversion rate: " << r.treatmentRate*100 << "%\n";
        cout << "Absolute lift:             " << r.absoluteLift*100 << "%\n";

        if (r.relativeDefined)
            cout << "Relative lift:             " << r.relativeLift*100 << "%\n";
        else
            cout << "Relative lift:             Undefined\n";

        cout << "Z-score:                   " << r.zScore << '\n';
        cout << "P-value:                   " << setprecision(6) << r.pValue << '\n';

        cout << setprecision(4);
        cout << "Confidence interval:       ["
             << r.ciLow*100 << "%, " << r.ciHigh*100 << "%]\n";

        cout << boolalpha;
        cout << "Statistically significant: "
             << r.statisticallySignificant << '\n';
        cout << "Practically significant:   "
             << r.practicallySignificant << '\n';
        cout << "Successful experiment:     "
             << (r.statisticallySignificant &&
                 r.practicallySignificant) << '\n';

        cout << "\n========== SAMPLE SIZE PLANNING ==========\n";
        cout << "Required per group:        " << required << '\n';
        cout << "Required total:            " << required * 2 << '\n';

        cout << "\n========== RANDOMIZATION ==========\n";
        cout << "User ID:                   " << arguments["--user-id"] << '\n';
        cout << "Assigned group:            "
             << randomize(arguments["--user-id"], arguments["--seed"])
             << '\n';

    } catch (const exception& error) {
        cerr << "Error: " << error.what() << '\n';
        return 1;
    }

    return 0;
}
