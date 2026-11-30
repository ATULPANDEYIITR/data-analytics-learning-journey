#include <algorithm>
#include <iomanip>
#include <iostream>
#include <map>
#include <set>
#include <stdexcept>
#include <string>
#include <vector>

using namespace std;

/*
 * Executive BI Portfolio Governance Engine
 *
 * C++17 implementation featuring:
 * - Immutable-style transaction records
 * - Domain validation
 * - KPI calculation
 * - Regional and product drilldowns
 * - Monthly reporting
 * - Management insight generation
 * - Filtered analytics
 * - Merge-free analytical aggregation
 */

enum class Region {
    North,
    South,
    East,
    West
};

enum class BusinessUnit {
    Technology,
    Consulting,
    Services
};

string toString(Region region) {
    switch (region) {
        case Region::North: return "North";
        case Region::South: return "South";
        case Region::East: return "East";
        case Region::West: return "West";
    }
    throw invalid_argument("Unknown region");
}

string toString(BusinessUnit unit) {
    switch (unit) {
        case BusinessUnit::Technology: return "Technology";
        case BusinessUnit::Consulting: return "Consulting";
        case BusinessUnit::Services: return "Services";
    }
    throw invalid_argument("Unknown business unit");
}

struct Transaction {
    string id;
    string month;
    Region region;
    BusinessUnit unit;
    string product;
    double revenue;
    double cost;
    int units;
    double target;
};

struct KPI {
    size_t transactions = 0;
    double revenue = 0;
    double cost = 0;
    double profit = 0;
    double margin = 0;
    int units = 0;
    double averageTransaction = 0;
    double target = 0;
    double targetAchievement = 0;
};

class Portfolio {
private:
    vector<Transaction> records;
    set<string> transactionIds;

    static bool validMonth(const string& month) {
        if (month.size() != 7 || month[4] != '-') {
            return false;
        }

        try {
            int year = stoi(month.substr(0, 4));
            int monthNumber = stoi(month.substr(5, 2));
            return year >= 2000 && monthNumber >= 1 &&
                   monthNumber <= 12;
        } catch (...) {
            return false;
        }
    }

    static void validate(const Transaction& t) {
        if (t.id.empty() || t.product.empty()) {
            throw invalid_argument("ID and product are required");
        }

        if (!validMonth(t.month)) {
            throw invalid_argument("Invalid transaction month");
        }

        if (t.revenue < 0 || t.cost < 0 ||
            t.cost > t.revenue || t.target <= 0 ||
            t.units <= 0) {
            throw invalid_argument("Invalid transaction metrics");
        }
    }

public:
    void addTransaction(const Transaction& transaction) {
        validate(transaction);

        if (transactionIds.count(transaction.id)) {
            throw invalid_argument("Duplicate transaction ID");
        }

        transactionIds.insert(transaction.id);
        records.push_back(transaction);
    }

    vector<Transaction> filter(
        const string& region = "",
        const string& product = "",
        const string& month = ""
    ) const {
        vector<Transaction> result;

        for (const auto& record : records) {
            if (!region.empty() &&
                toString(record.region) != region) {
                continue;
            }

            if (!product.empty() &&
                record.product != product) {
                continue;
            }

            if (!month.empty() &&
                record.month != month) {
                continue;
            }

            result.push_back(record);
        }

        return result;
    }

    static KPI calculate(const vector<Transaction>& data) {
        KPI kpi;

        kpi.transactions = data.size();

        for (const auto& record : data) {
            kpi.revenue += record.revenue;
            kpi.cost += record.cost;
            kpi.units += record.units;
            kpi.target += record.target;
        }

        kpi.profit = kpi.revenue - kpi.cost;

        if (kpi.revenue > 0) {
            kpi.margin = kpi.profit / kpi.revenue * 100;
        }

        if (kpi.transactions > 0) {
            kpi.averageTransaction =
                kpi.revenue / kpi.transactions;
        }

        if (kpi.target > 0) {
            kpi.targetAchievement =
                kpi.revenue / kpi.target * 100;
        }

        return kpi;
    }

    template<typename KeyFunction>
    static map<string, KPI> groupBy(
        const vector<Transaction>& data,
        KeyFunction keyFunction
    ) {
        map<string, vector<Transaction>> groups;

        for (const auto& record : data) {
            groups[keyFunction(record)].push_back(record);
        }

        map<string, KPI> result;

        for (const auto& [key, values] : groups) {
            result[key] = calculate(values);
        }

        return result;
    }

    void printKPI(const KPI& kpi) const {
        cout << fixed << setprecision(2);

        cout << "\nEXECUTIVE KPIs\n";
        cout << "Transactions: "
             << kpi.transactions << '\n';
        cout << "Revenue: "
             << kpi.revenue << '\n';
        cout << "Cost: "
             << kpi.cost << '\n';
        cout << "Profit: "
             << kpi.profit << '\n';
        cout << "Profit Margin: "
             << kpi.margin << "%\n";
        cout << "Units Sold: "
             << kpi.units << '\n';
        cout << "Average Transaction: "
             << kpi.averageTransaction << '\n';
        cout << "Target Achievement: "
             << kpi.targetAchievement << "%\n";
    }

    static void printDrilldown(
        const map<string, KPI>& groups,
        const string& heading
    ) {
        cout << "\n" << heading << '\n';
        cout << string(65, '-') << '\n';

        cout << left << setw(25) << "Dimension"
             << right << setw(15) << "Revenue"
             << setw(15) << "Profit"
             << setw(10) << "Margin" << '\n';

        vector<pair<string, KPI>> sorted(
            groups.begin(), groups.end()
        );

        sort(
            sorted.begin(),
            sorted.end(),
            [](const auto& a, const auto& b) {
                return a.second.revenue > b.second.revenue;
            }
        );

        for (const auto& [name, kpi] : sorted) {
            cout << left << setw(25) << name
                 << right << setw(15) << kpi.revenue
                 << setw(15) << kpi.profit
                 << setw(9) << kpi.margin << "%\n";
        }
    }

    static vector<string> insights(
        const KPI& kpi,
        const map<string, KPI>& regions
    ) {
        vector<string> output;

        if (kpi.targetAchievement < 100) {
            output.push_back(
                "Revenue is below the aggregate target."
            );
        } else {
            output.push_back(
                "Aggregate revenue target achieved."
            );
        }

        if (kpi.margin < 20) {
            output.push_back(
                "Profit margin requires management attention."
            );
        }

        if (!regions.empty()) {
            auto best = max_element(
                regions.begin(), regions.end(),
                [](const auto& a, const auto& b) {
                    return a.second.revenue < b.second.revenue;
                }
            );

            auto worst = min_element(
                regions.begin(), regions.end(),
                [](const auto& a, const auto& b) {
                    return a.second.revenue < b.second.revenue;
                }
            );

            output.push_back(
                "Leading region: " + best->first
            );

            output.push_back(
                "Lowest revenue region: " + worst->first
            );
        }

        return output;
    }

    size_t size() const {
        return records.size();
    }
};

vector<Transaction> sampleData() {
    return {
        {"TX001", "2026-01", Region::North,
         BusinessUnit::Technology, "Cloud Platform",
         150000, 90000, 15, 140000},

        {"TX002", "2026-01", Region::South,
         BusinessUnit::Consulting, "Analytics Consulting",
         95000, 57000, 10, 110000},

        {"TX003", "2026-02", Region::East,
         BusinessUnit::Services, "Managed Services",
         120000, 72000, 12, 115000},

        {"TX004", "2026-02", Region::West,
         BusinessUnit::Technology, "Cloud Platform",
         180000, 99000, 18, 170000},

        {"TX005", "2026-03", Region::North,
         BusinessUnit::Consulting, "Analytics Consulting",
         135000, 81000, 14, 130000},

        {"TX006", "2026-03", Region::South,
         BusinessUnit::Technology, "Cybersecurity Suite",
         200000, 120000, 20, 190000},

        {"TX007", "2026-04", Region::East,
         BusinessUnit::Technology, "Cloud Platform",
         165000, 99000, 16, 160000},

        {"TX008", "2026-04", Region::West,
         BusinessUnit::Services, "Managed Services",
         110000, 66000, 11, 120000}
    };
}

int main() {
    try {
        Portfolio portfolio;

        for (const auto& transaction : sampleData()) {
            portfolio.addTransaction(transaction);
        }

        cout << "EXECUTIVE BUSINESS INTELLIGENCE PORTFOLIO\n";

        const auto allRecords = portfolio.filter();
        const KPI executive = Portfolio::calculate(allRecords);

        portfolio.printKPI(executive);

        const auto regional = Portfolio::groupBy(
            allRecords,
            [](const Transaction& t) {
                return toString(t.region);
            }
        );

        Portfolio::printDrilldown(
            regional,
            "REGIONAL PERFORMANCE"
        );

        const auto products = Portfolio::groupBy(
            allRecords,
            [](const Transaction& t) {
                return t.product;
            }
        );

        Portfolio::printDrilldown(
            products,
            "PRODUCT PERFORMANCE"
        );

        const auto monthly = Portfolio::groupBy(
            allRecords,
            [](const Transaction& t) {
                return t.month;
            }
        );

        Portfolio::printDrilldown(
            monthly,
            "MONTHLY PERFORMANCE"
        );

        cout << "\nMANAGEMENT INSIGHTS\n";

        for (const auto& insight :
             Portfolio::insights(executive, regional)) {
            cout << "- " << insight << '\n';
        }

        cout << "\nREGIONAL FILTER: NORTH\n";

        const auto north = portfolio.filter("North");
        portfolio.printKPI(Portfolio::calculate(north));

        cout << "\nVALIDATION TESTS\n";

        try {
            portfolio.addTransaction(sampleData().front());
            throw runtime_error("Duplicate validation failed");
        } catch (const invalid_argument&) {
            cout << "Duplicate transaction rejected.\n";
        }

        try {
            portfolio.addTransaction({
                "TX009", "2026-05", Region::North,
                BusinessUnit::Technology, "Invalid Product",
                100, 150, 1, 100
            });
            throw runtime_error("Cost validation failed");
        } catch (const invalid_argument&) {
            cout << "Invalid cost-to-revenue ratio rejected.\n";
        }

        cout << "Records processed: " << portfolio.size() << '\n';

    } catch (const exception& error) {
        cerr << "Portfolio execution error: "
             << error.what() << '\n';
        return 1;
    }

    return 0;
}
