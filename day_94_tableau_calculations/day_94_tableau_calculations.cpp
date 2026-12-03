#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <map>
#include <numeric>
#include <set>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>

using namespace std;

/*
 * C++17 Tableau Calculations and Analytical Governance Engine.
 *
 * Models:
 * 1. Aggregation and analytical dimensions
 * 2. Table calculations and partitioning
 * 3. FIXED, INCLUDE, and EXCLUDE LOD expressions
 * 4. Parameter-driven analytical behavior
 * 5. Static and dynamic sets
 * 6. Merge-independent calculation of analytical results
 */

// ============================================================
// DOMAIN TYPES
// ============================================================

enum class Region {
    East,
    West,
    North,
    South
};

enum class Segment {
    Consumer,
    Corporate,
    HomeOffice
};

string toString(Region region) {
    switch (region) {
        case Region::East: return "East";
        case Region::West: return "West";
        case Region::North: return "North";
        case Region::South: return "South";
    }

    throw invalid_argument("Unknown region.");
}

string toString(Segment segment) {
    switch (segment) {
        case Segment::Consumer: return "Consumer";
        case Segment::Corporate: return "Corporate";
        case Segment::HomeOffice: return "Home Office";
    }

    throw invalid_argument("Unknown segment.");
}

struct Sale {
    string orderId;
    string month;
    Region region;
    string category;
    string customerId;
    Segment segment;
    double sales;
    double profit;
    int quantity;
};

// ============================================================
// SAMPLE DATA
// ============================================================

vector<Sale> createSales() {
    return {
        {"O001", "2026-01", Region::East, "Technology", "C01", Segment::Consumer, 1200, 240, 2},
        {"O002", "2026-01", Region::East, "Furniture", "C02", Segment::Corporate, 800, 120, 4},
        {"O003", "2026-01", Region::West, "Technology", "C01", Segment::Consumer, 2500, 500, 1},
        {"O004", "2026-01", Region::West, "Office Supplies", "C03", Segment::HomeOffice, 300, 60, 10},
        {"O005", "2026-02", Region::North, "Technology", "C04", Segment::Corporate, 1800, 360, 3},
        {"O006", "2026-02", Region::North, "Furniture", "C02", Segment::Consumer, 1400, 140, 2},
        {"O007", "2026-02", Region::South, "Technology", "C05", Segment::Consumer, 3200, 640, 2},
        {"O008", "2026-02", Region::South, "Office Supplies", "C06", Segment::Corporate, 450, 90, 15},
        {"O009", "2026-03", Region::East, "Technology", "C03", Segment::Consumer, 1600, 320, 2},
        {"O010", "2026-03", Region::West, "Furniture", "C07", Segment::HomeOffice, 900, 135, 3},
        {"O011", "2026-03", Region::North, "Office Supplies", "C01", Segment::Consumer, 250, 50, 8},
        {"O012", "2026-03", Region::South, "Technology", "C08", Segment::Corporate, 4000, 800, 2}
    };
}

// ============================================================
// VALIDATION
// ============================================================

void validateDataset(const vector<Sale>& records) {
    if (records.empty()) {
        throw invalid_argument("Dataset cannot be empty.");
    }

    unordered_set<string> ids;

    for (const auto& record : records) {
        if (record.orderId.empty() || record.customerId.empty()) {
            throw invalid_argument("Missing identifier.");
        }

        if (!ids.insert(record.orderId).second) {
            throw invalid_argument("Duplicate order identifier.");
        }

        if (!isfinite(record.sales) || record.sales < 0) {
            throw invalid_argument("Invalid sales value.");
        }

        if (!isfinite(record.profit) || record.quantity <= 0) {
            throw invalid_argument("Invalid profit or quantity.");
        }
    }
}

// ============================================================
// PARAMETERS
// ============================================================

class ParameterStore {
private:
    double minimumSales = 500.0;
    double profitTarget = 200.0;
    int topN = 3;
    string selectedRegion = "All";

public:
    void setMinimumSales(double value) {
        if (!isfinite(value) || value < 0) {
            throw invalid_argument("Invalid minimum sales.");
        }

        minimumSales = value;
    }

    void setProfitTarget(double value) {
        if (!isfinite(value) || value < 0) {
            throw invalid_argument("Invalid profit target.");
        }

        profitTarget = value;
    }

    void setTopN(int value) {
        if (value < 1 || value > 100) {
            throw invalid_argument("Top N must be between 1 and 100.");
        }

        topN = value;
    }

    void setRegion(const string& value) {
        static const set<string> validRegions = {
            "All", "East", "West", "North", "South"
        };

        if (!validRegions.count(value)) {
            throw invalid_argument("Invalid region parameter.");
        }

        selectedRegion = value;
    }

    double getMinimumSales() const { return minimumSales; }
    double getProfitTarget() const { return profitTarget; }
    int getTopN() const { return topN; }
    string getRegion() const { return selectedRegion; }
};

// ============================================================
// AGGREGATION ENGINE
// ============================================================

class AggregationEngine {
private:
    const vector<Sale>& records;

public:
    explicit AggregationEngine(const vector<Sale>& data)
        : records(data) {}

    template<typename KeyFunction>
    map<string, double> sumBy(
        KeyFunction keyFunction,
        bool useProfit = false
    ) const {
        map<string, double> result;

        for (const auto& record : records) {
            const string key = keyFunction(record);

            result[key] += useProfit
                ? record.profit
                : record.sales;
        }

        return result;
    }

    map<string, double> salesByRegion() const {
        return sumBy([](const Sale& record) {
            return toString(record.region);
        });
    }

    map<string, double> salesByCustomer() const {
        return sumBy([](const Sale& record) {
            return record.customerId;
        });
    }

    map<string, double> salesByCategory() const {
        return sumBy([](const Sale& record) {
            return record.category;
        });
    }
};

// ============================================================
// TABLE CALCULATION ENGINE
// ============================================================

class TableCalculationEngine {
public:
    static vector<double> runningSum(
        const vector<double>& values
    ) {
        vector<double> result;
        result.reserve(values.size());

        double total = 0.0;

        for (double value : values) {
            total += value;
            result.push_back(total);
        }

        return result;
    }

    static vector<double> percentOfTotal(
        const vector<double>& values
    ) {
        const double total = accumulate(
            values.begin(), values.end(), 0.0
        );

        vector<double> result;
        result.reserve(values.size());

        for (double value : values) {
            result.push_back(
                total == 0.0 ? 0.0 : value / total * 100.0
            );
        }

        return result;
    }

    static vector<int> competitionRank(
        const vector<double>& values
    ) {
        vector<pair<double, int>> ordered;

        for (int i = 0; i < static_cast<int>(values.size()); ++i) {
            ordered.push_back({values[i], i});
        }

        sort(
            ordered.begin(),
            ordered.end(),
            [](const auto& a, const auto& b) {
                return a.first > b.first;
            }
        );

        vector<int> ranks(values.size());

        for (int i = 0; i < static_cast<int>(ordered.size()); ++i) {
            if (i == 0 || ordered[i].first != ordered[i - 1].first) {
                ranks[ordered[i].second] = i + 1;
            } else {
                ranks[ordered[i].second] =
                    ranks[ordered[i - 1].second];
            }
        }

        return ranks;
    }

    static vector<double> movingAverage(
        const vector<double>& values,
        size_t window
    ) {
        if (window == 0) {
            throw invalid_argument("Window must be positive.");
        }

        vector<double> result;
        double running = 0.0;

        for (size_t i = 0; i < values.size(); ++i) {
            running += values[i];

            if (i >= window) {
                running -= values[i - window];
            }

            const size_t count = min(i + 1, window);
            result.push_back(running / count);
        }

        return result;
    }

    static vector<double> lookupPrevious(
        const vector<double>& values
    ) {
        vector<double> result(values.size(), 0.0);

        for (size_t i = 1; i < values.size(); ++i) {
            result[i] = values[i - 1];
        }

        return result;
    }
};

// ============================================================
// LEVEL OF DETAIL ENGINE
// ============================================================

class LODEngine {
private:
    const vector<Sale>& records;

    template<typename KeyFunction>
    map<string, double> group(
        KeyFunction keyFunction
    ) const {
        map<string, double> result;

        for (const auto& record : records) {
            result[keyFunction(record)] += record.sales;
        }

        return result;
    }

public:
    explicit LODEngine(const vector<Sale>& data)
        : records(data) {}

    // FIXED [Region] : SUM([Sales])
    map<string, double> fixedRegion() const {
        return group([](const Sale& record) {
            return toString(record.region);
        });
    }

    // FIXED [Customer ID] : SUM([Sales])
    map<string, double> fixedCustomer() const {
        return group([](const Sale& record) {
            return record.customerId;
        });
    }

    // INCLUDE [Region] in a Category-level view.
    map<string, double> includeRegionCategory() const {
        return group([](const Sale& record) {
            return toString(record.region) + "|" + record.category;
        });
    }

    // EXCLUDE [Region] from a Region + Category view.
    map<string, double> excludeRegion() const {
        return group([](const Sale& record) {
            return record.category;
        });
    }

    // FIXED [Customer ID] : AVG([Sales])
    map<string, double> fixedCustomerAverage() const {
        map<string, double> totals;
        map<string, int> counts;

        for (const auto& record : records) {
            totals[record.customerId] += record.sales;
            counts[record.customerId]++;
        }

        for (auto& item : totals) {
            item.second /= counts[item.first];
        }

        return totals;
    }
};

// ============================================================
// SET ENGINE
// ============================================================

class AnalyticalSet {
private:
    string name;
    set<string> members;

public:
    AnalyticalSet(string setName, set<string> values)
        : name(move(setName)), members(move(values)) {}

    const set<string>& getMembers() const {
        return members;
    }

    bool contains(const string& value) const {
        return members.count(value) > 0;
    }

    AnalyticalSet unite(const AnalyticalSet& other) const {
        set<string> result;

        set_union(
            members.begin(), members.end(),
            other.members.begin(), other.members.end(),
            inserter(result, result.begin())
        );

        return AnalyticalSet("Union", result);
    }

    AnalyticalSet intersect(const AnalyticalSet& other) const {
        set<string> result;

        set_intersection(
            members.begin(), members.end(),
            other.members.begin(), other.members.end(),
            inserter(result, result.begin())
        );

        return AnalyticalSet("Intersection", result);
    }

    AnalyticalSet difference(const AnalyticalSet& other) const {
        set<string> result;

        set_difference(
            members.begin(), members.end(),
            other.members.begin(), other.members.end(),
            inserter(result, result.begin())
        );

        return AnalyticalSet("Difference", result);
    }
};

// ============================================================
// MERGE-ELIGIBILITY-STYLE ANALYTICAL REPORT
// ============================================================

class AnalyticsApplication {
private:
    vector<Sale> records;
    ParameterStore parameters;

public:
    explicit AnalyticsApplication(vector<Sale> data)
        : records(move(data)) {
        validateDataset(records);
    }

    ParameterStore& getParameters() {
        return parameters;
    }

    vector<Sale> filteredRecords() const {
        vector<Sale> result;

        for (const auto& record : records) {
            if (record.sales < parameters.getMinimumSales()) {
                continue;
            }

            if (
                parameters.getRegion() != "All" &&
                toString(record.region) != parameters.getRegion()
            ) {
                continue;
            }

            result.push_back(record);
        }

        return result;
    }

    void run() const {
        AggregationEngine aggregation(records);
        LODEngine lod(records);

        const auto regionSales = aggregation.salesByRegion();

        vector<string> regions;
        vector<double> sales;

        for (const auto& item : regionSales) {
            regions.push_back(item.first);
            sales.push_back(item.second);
        }

        const auto running =
            TableCalculationEngine::runningSum(sales);

        const auto percentages =
            TableCalculationEngine::percentOfTotal(sales);

        const auto ranks =
            TableCalculationEngine::competitionRank(sales);

        cout << fixed << setprecision(2);

        cout << "\nTABLEAU CALCULATIONS ENGINE\n";
        cout << "===========================\n";

        cout << "\n1. Regional Aggregation\n";

        for (const auto& item : regionSales) {
            cout << item.first << ": " << item.second << '\n';
        }

        cout << "\n2. Table Calculations\n";

        for (size_t i = 0; i < regions.size(); ++i) {
            cout << regions[i]
                 << " | Rank: " << ranks[i]
                 << " | Running Total: " << running[i]
                 << " | Percent: " << percentages[i] << "%\n";
        }

        cout << "\n3. FIXED Customer Sales\n";

        for (const auto& item : lod.fixedCustomer()) {
            cout << item.first << ": " << item.second << '\n';
        }

        cout << "\n4. INCLUDE Region and Category\n";

        for (const auto& item : lod.includeRegionCategory()) {
            cout << item.first << ": " << item.second << '\n';
        }

        cout << "\n5. EXCLUDE Region\n";

        for (const auto& item : lod.excludeRegion()) {
            cout << item.first << ": " << item.second << '\n';
        }

        cout << "\n6. Parameter-Driven Top Regions\n";

        vector<pair<string, double>> ordered(
            regionSales.begin(), regionSales.end()
        );

        sort(
            ordered.begin(), ordered.end(),
            [](const auto& a, const auto& b) {
                return a.second > b.second;
            }
        );

        for (
            int i = 0;
            i < parameters.getTopN() &&
            i < static_cast<int>(ordered.size());
            ++i
        ) {
            cout << ordered[i].first
                 << ": " << ordered[i].second << '\n';
        }

        cout << "\n7. Profit Target Status\n";

        map<string, double> regionalProfit;

        for (const auto& record : records) {
            regionalProfit[toString(record.region)] += record.profit;
        }

        for (const auto& item : regionalProfit) {
            cout << item.first << ": "
                 << (
                     item.second >= parameters.getProfitTarget()
                     ? "TARGET MET"
                     : "BELOW TARGET"
                 ) << '\n';
        }

        cout << "\n8. Set Operations\n";

        AnalyticalSet highValue(
            "HighValue", {"C01", "C05", "C08"}
        );

        AnalyticalSet corporate(
            "Corporate", {"C02", "C04", "C05", "C06", "C08"}
        );

        auto unionSet = highValue.unite(corporate);
        auto intersection = highValue.intersect(corporate);
        auto difference = highValue.difference(corporate);

        auto printSet = [](const string& name, const AnalyticalSet& set) {
            cout << name << ": ";

            for (const auto& member : set.getMembers()) {
                cout << member << " ";
            }

            cout << '\n';
        };

        printSet("Union", unionSet);
        printSet("Intersection", intersection);
        printSet("Difference", difference);

        cout << "\n9. Dynamic Profitable Customer Set\n";

        map<string, double> customerProfit;

        for (const auto& record : records) {
            customerProfit[record.customerId] += record.profit;
        }

        for (const auto& item : customerProfit) {
            if (item.second >= parameters.getProfitTarget()) {
                cout << item.first << ": " << item.second << '\n';
            }
        }

        cout << "\n10. Parameter Filtering\n";
        cout << "Filtered records: "
             << filteredRecords().size() << '\n';
    }
};

// ============================================================
// TESTS
// ============================================================

void runTests() {
    const vector<double> values = {10, 20, 30};

    const auto running =
        TableCalculationEngine::runningSum(values);

    if (running != vector<double>{10, 30, 60}) {
        throw runtime_error("Running sum test failed.");
    }

    const auto average =
        TableCalculationEngine::movingAverage(values, 2);

    if (average != vector<double>{10, 15, 25}) {
        throw runtime_error("Moving average test failed.");
    }

    const auto percentages =
        TableCalculationEngine::percentOfTotal({25, 75});

    if (
        abs(percentages[0] - 25.0) > 0.000001 ||
        abs(percentages[1] - 75.0) > 0.000001
    ) {
        throw runtime_error("Percentage test failed.");
    }

    const auto ranks =
        TableCalculationEngine::competitionRank({100, 100, 50});

    if (ranks != vector<int>{1, 1, 3}) {
        throw runtime_error("Ranking test failed.");
    }

    AnalyticalSet first("A", {"C01", "C02"});
    AnalyticalSet second("B", {"C02", "C03"});

    if (first.intersect(second).getMembers() != set<string>{"C02"}) {
        throw runtime_error("Set intersection test failed.");
    }

    ParameterStore parameters;

    try {
        parameters.setTopN(0);
        throw runtime_error("Invalid parameter was accepted.");
    } catch (const invalid_argument&) {
        // Expected validation failure.
    }

    cout << "All C++17 tests passed.\n";
}

// ============================================================
// MAIN
// ============================================================

int main() {
    try {
        runTests();

        AnalyticsApplication application(createSales());

        application.run();

        application.getParameters().setTopN(2);
        application.getParameters().setMinimumSales(1000);
        application.getParameters().setRegion("East");

        cout << "\nUpdated parameter results:\n";
        cout << "Filtered records: "
             << application.filteredRecords().size() << '\n';

    } catch (const exception& error) {
        cerr << "Execution error: " << error.what() << '\n';
        return 1;
    }

    return 0;
}
