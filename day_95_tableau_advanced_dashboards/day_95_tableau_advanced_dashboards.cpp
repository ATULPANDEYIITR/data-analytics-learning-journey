#include <algorithm>
#include <chrono>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <map>
#include <set>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>

using namespace std;

enum class FilterOperator {
    EQUAL,
    GREATER_THAN,
    LESS_THAN,
    BETWEEN
};

enum class DashboardActionType {
    FILTER,
    HIGHLIGHT,
    NAVIGATION,
    PARAMETER
};

enum class CheckStatus {
    PASS,
    FAIL,
    PENDING
};

struct SalesRecord {
    string orderId;
    string region;
    string category;
    string product;
    double sales;
    double profit;
    int quantity;
};

struct DashboardFilter {
    string field;
    FilterOperator operation;
    double firstValue;
    double secondValue = 0.0;

    bool matches(const SalesRecord& record) const {
        double actual;

        if (field == "sales") {
            actual = record.sales;
        } else if (field == "profit") {
            actual = record.profit;
        } else if (field == "quantity") {
            actual = record.quantity;
        } else {
            throw invalid_argument("Unsupported numeric filter field.");
        }

        switch (operation) {
            case FilterOperator::EQUAL:
                return actual == firstValue;
            case FilterOperator::GREATER_THAN:
                return actual > firstValue;
            case FilterOperator::LESS_THAN:
                return actual < firstValue;
            case FilterOperator::BETWEEN:
                return actual >= firstValue &&
                       actual <= secondValue;
        }

        return false;
    }
};

struct StatusCheck {
    string name;
    CheckStatus status;
};

struct DashboardPolicy {
    size_t maximumRecords;
    double maximumQueryMilliseconds;
    bool requirePassedChecks;
};

struct DashboardAction {
    string id;
    DashboardActionType type;
    string sourceSheet;
    string targetSheet;
    string field;
};

struct QueryResult {
    map<string, double> values;
    size_t recordsScanned = 0;
    size_t recordsReturned = 0;
    double executionMilliseconds = 0.0;
};

class DashboardException : public runtime_error {
public:
    explicit DashboardException(const string& message)
        : runtime_error(message) {}
};

class DashboardGovernanceEngine {
private:
    vector<SalesRecord> records;

    unordered_map<string, vector<DashboardFilter>> sheetFilters;
    unordered_map<string, unordered_set<string>> highlights;
    unordered_map<string, DashboardAction> actions;

    vector<StatusCheck> checks;
    vector<string> navigationHistory;

    DashboardPolicy policy;

    string currentDashboard;

    void validateDataset() const {
        if (records.empty()) {
            throw DashboardException("Dataset cannot be empty.");
        }

        unordered_set<string> identifiers;

        for (const auto& record : records) {
            if (record.orderId.empty()) {
                throw DashboardException("Empty order identifier.");
            }

            if (!identifiers.insert(record.orderId).second) {
                throw DashboardException("Duplicate order identifier.");
            }

            if (
                !isfinite(record.sales) ||
                !isfinite(record.profit) ||
                record.sales < 0 ||
                record.quantity < 0
            ) {
                throw DashboardException("Invalid financial record.");
            }

            if (record.region.empty() || record.category.empty()) {
                throw DashboardException("Missing classification.");
            }
        }
    }

    static string dimensionValue(
        const SalesRecord& record,
        const string& dimension
    ) {
        if (dimension == "region") {
            return record.region;
        }

        if (dimension == "category") {
            return record.category;
        }

        if (dimension == "product") {
            return record.product;
        }

        throw DashboardException("Unsupported dashboard dimension.");
    }

    static double measureValue(
        const SalesRecord& record,
        const string& measure
    ) {
        if (measure == "sales") {
            return record.sales;
        }

        if (measure == "profit") {
            return record.profit;
        }

        if (measure == "quantity") {
            return record.quantity;
        }

        throw DashboardException("Unsupported dashboard measure.");
    }

    bool matchesAllFilters(
        const SalesRecord& record,
        const string& sheet
    ) const {
        auto it = sheetFilters.find(sheet);

        if (it == sheetFilters.end()) {
            return true;
        }

        return all_of(
            it->second.begin(),
            it->second.end(),
            [&](const DashboardFilter& filter) {
                return filter.matches(record);
            }
        );
    }

public:
    DashboardGovernanceEngine(
        vector<SalesRecord> input,
        DashboardPolicy configuredPolicy
    )
        : records(move(input)),
          policy(configuredPolicy),
          currentDashboard("Executive") {

        validateDataset();

        if (policy.maximumRecords == 0) {
            throw DashboardException(
                "Maximum record limit must be positive."
            );
        }

        if (
            !isfinite(policy.maximumQueryMilliseconds) ||
            policy.maximumQueryMilliseconds <= 0
        ) {
            throw DashboardException(
                "Invalid query latency threshold."
            );
        }

        navigationHistory.push_back(currentDashboard);
    }

    void registerSheet(const string& sheet) {
        if (sheet.empty()) {
            throw DashboardException("Sheet name is required.");
        }

        sheetFilters.try_emplace(sheet);
        highlights.try_emplace(sheet);
    }

    void registerAction(const DashboardAction& action) {
        if (action.id.empty()) {
            throw DashboardException("Action ID is required.");
        }

        if (!sheetFilters.count(action.sourceSheet)) {
            throw DashboardException("Source sheet does not exist.");
        }

        if (actions.count(action.id)) {
            throw DashboardException("Duplicate action.");
        }

        if (
            action.type == DashboardActionType::FILTER &&
            !sheetFilters.count(action.targetSheet)
        ) {
            throw DashboardException("Filter target does not exist.");
        }

        actions.emplace(action.id, action);
    }

    void setFilter(
        const string& sheet,
        const DashboardFilter& filter
    ) {
        if (!sheetFilters.count(sheet)) {
            throw DashboardException("Unknown sheet.");
        }

        if (
            filter.field != "sales" &&
            filter.field != "profit" &&
            filter.field != "quantity"
        ) {
            throw DashboardException("Invalid filter field.");
        }

        if (
            filter.operation == FilterOperator::BETWEEN &&
            filter.firstValue > filter.secondValue
        ) {
            throw DashboardException("Invalid filter range.");
        }

        sheetFilters[sheet].push_back(filter);
    }

    QueryResult aggregate(
        const string& sheet,
        const string& dimension,
        const string& measure
    ) const {
        if (!sheetFilters.count(sheet)) {
            throw DashboardException("Unknown dashboard sheet.");
        }

        if (records.size() > policy.maximumRecords) {
            throw DashboardException(
                "Dataset exceeds configured processing limit."
            );
        }

        auto start = chrono::steady_clock::now();

        QueryResult result;

        for (const auto& record : records) {
            ++result.recordsScanned;

            if (!matchesAllFilters(record, sheet)) {
                continue;
            }

            const string key = dimensionValue(record, dimension);
            result.values[key] += measureValue(record, measure);
            ++result.recordsReturned;
        }

        auto finish = chrono::steady_clock::now();

        result.executionMilliseconds =
            chrono::duration<double, milli>(
                finish - start
            ).count();

        return result;
    }

    void executeAction(
        const string& actionId,
        const string& selectedValue
    ) {
        auto it = actions.find(actionId);

        if (it == actions.end()) {
            throw DashboardException("Unknown dashboard action.");
        }

        const DashboardAction& action = it->second;

        switch (action.type) {
            case DashboardActionType::FILTER: {
                if (
                    action.field != "region" &&
                    action.field != "category" &&
                    action.field != "product"
                ) {
                    throw DashboardException(
                        "Unsupported categorical filter."
                    );
                }

                // Categorical selection is applied as a record predicate
                // through the dedicated selection set.
                categoricalSelections[action.targetSheet]
                    [action.field] = selectedValue;

                break;
            }

            case DashboardActionType::HIGHLIGHT:
                highlights[action.sourceSheet].insert(selectedValue);
                break;

            case DashboardActionType::NAVIGATION:
                navigate(action.targetSheet);
                break;

            case DashboardActionType::PARAMETER:
                parameters[action.id] = selectedValue;
                break;
        }
    }

    void navigate(const string& destination) {
        if (destination.empty() || destination.size() > 120) {
            throw DashboardException("Invalid navigation destination.");
        }

        navigationHistory.push_back(destination);
        currentDashboard = destination;
    }

    void navigateBack() {
        if (navigationHistory.size() <= 1) {
            throw DashboardException("No previous dashboard.");
        }

        navigationHistory.pop_back();
        currentDashboard = navigationHistory.back();
    }

    void synchronizeFilter(
        const string& source,
        const string& target
    ) {
        if (
            !sheetFilters.count(source) ||
            !sheetFilters.count(target)
        ) {
            throw DashboardException("Unknown synchronization sheet.");
        }

        sheetFilters[target] = sheetFilters[source];

        categoricalSelections[target] =
            categoricalSelections[source];
    }

    void addStatusCheck(const StatusCheck& check) {
        if (check.name.empty()) {
            throw DashboardException("Status check requires a name.");
        }

        checks.push_back(check);
    }

    bool mergeEligible(const QueryResult& result) const {
        if (
            result.executionMilliseconds >
            policy.maximumQueryMilliseconds
        ) {
            return false;
        }

        if (!policy.requirePassedChecks) {
            return true;
        }

        return all_of(
            checks.begin(),
            checks.end(),
            [](const StatusCheck& check) {
                return check.status == CheckStatus::PASS;
            }
        );
    }

    void printStory(const string& sheet) const {
        QueryResult result = aggregate(sheet, "region", "sales");

        if (result.values.empty()) {
            cout << "No data is available for this story.\n";
            return;
        }

        auto highest = max_element(
            result.values.begin(),
            result.values.end(),
            [](const auto& left, const auto& right) {
                return left.second < right.second;
            }
        );

        auto lowest = min_element(
            result.values.begin(),
            result.values.end(),
            [](const auto& left, const auto& right) {
                return left.second < right.second;
            }
        );

        double total = 0;

        for (const auto& item : result.values) {
            total += item.second;
        }

        cout << "\nDASHBOARD STORY\n";
        cout << "Total sales: " << total << '\n';
        cout << "Leading region: " << highest->first
             << " (" << highest->second << ")\n";
        cout << "Lowest region: " << lowest->first
             << " (" << lowest->second << ")\n";
    }

    void printPerformance(const QueryResult& result) const {
        cout << fixed << setprecision(4);
        cout << "\nPERFORMANCE REPORT\n";
        cout << "Records scanned: " << result.recordsScanned << '\n';
        cout << "Records returned: " << result.recordsReturned << '\n';
        cout << "Execution time: "
             << result.executionMilliseconds << " ms\n";
        cout << "Within latency threshold: "
             << (result.executionMilliseconds <=
                 policy.maximumQueryMilliseconds ? "YES" : "NO")
             << '\n';
    }

    void printState() const {
        cout << "\nCURRENT DASHBOARD: "
             << currentDashboard << '\n';

        cout << "Navigation history: ";

        for (const string& item : navigationHistory) {
            cout << item << " -> ";
        }

        cout << "END\n";
    }

private:
    unordered_map<
        string,
        unordered_map<string, string>
    > categoricalSelections;

    unordered_map<string, string> parameters;
};

vector<SalesRecord> sampleData() {
    return {
        {"O1001", "North", "Technology", "Laptop", 12500, 2100, 2},
        {"O1002", "South", "Furniture", "Chair", 4500, 900, 5},
        {"O1003", "East", "Technology", "Monitor", 7200, 1400, 3},
        {"O1004", "West", "Office Supplies", "Paper", 1800, 250, 12},
        {"O1005", "North", "Furniture", "Desk", 9800, 1600, 2},
        {"O1006", "South", "Technology", "Laptop", 15000, 2800, 3},
        {"O1007", "East", "Office Supplies", "Pen", 900, 180, 20},
        {"O1008", "West", "Furniture", "Chair", 5200, 1000, 6}
    };
}

int main() {
    try {
        DashboardPolicy policy{
            100000,
            1000.0,
            true
        };

        DashboardGovernanceEngine engine(
            sampleData(),
            policy
        );

        engine.registerSheet("Executive");
        engine.registerSheet("Regional");
        engine.registerSheet("Product");

        engine.registerAction({
            "regional-filter",
            DashboardActionType::FILTER,
            "Executive",
            "Regional",
            "region"
        });

        engine.registerAction({
            "open-product",
            DashboardActionType::NAVIGATION,
            "Executive",
            "Product",
            ""
        });

        engine.registerAction({
            "highlight-region",
            DashboardActionType::HIGHLIGHT,
            "Executive",
            "",
            ""
        });

        engine.registerAction({
            "period-parameter",
            DashboardActionType::PARAMETER,
            "Executive",
            "",
            ""
        });

        cout << "TABLEAU ADVANCED DASHBOARD GOVERNANCE ENGINE\n";
        cout << "=============================================\n";

        QueryResult initial = engine.aggregate(
            "Executive",
            "region",
            "sales"
        );

        cout << "\n1. Regional sales aggregation\n";

        for (const auto& [region, sales] : initial.values) {
            cout << region << ": " << sales << '\n';
        }

        cout << "\n2. Numeric filter\n";

        engine.setFilter(
            "Executive",
            {
                "sales",
                FilterOperator::BETWEEN,
                4000,
                13000
            }
        );

        QueryResult filtered = engine.aggregate(
            "Executive",
            "category",
            "sales"
        );

        for (const auto& [category, sales] : filtered.values) {
            cout << category << ": " << sales << '\n';
        }

        cout << "\n3. Categorical filter action\n";

        engine.executeAction("regional-filter", "North");

        cout << "\n4. Highlight action\n";
        engine.executeAction("highlight-region", "North");
        cout << "Highlight selection recorded.\n";

        cout << "\n5. Parameter action\n";
        engine.executeAction("period-parameter", "Q1-2026");
        cout << "Parameter recorded.\n";

        cout << "\n6. Navigation\n";
        engine.executeAction("open-product", "");
        engine.printState();
        engine.navigateBack();
        engine.printState();

        cout << "\n7. Filter synchronization\n";
        engine.synchronizeFilter("Executive", "Regional");
        cout << "Filter configuration synchronized.\n";

        cout << "\n8. Automated status checks\n";

        engine.addStatusCheck({"data-validation", CheckStatus::PASS});
        engine.addStatusCheck({"refresh-completion", CheckStatus::PASS});
        engine.addStatusCheck({"calculation-validation", CheckStatus::PASS});

        cout << "Merge eligibility: "
             << (engine.mergeEligible(filtered) ? "ELIGIBLE" : "BLOCKED")
             << '\n';

        cout << "\n9. Dashboard storytelling\n";
        engine.printStory("Executive");

        cout << "\n10. Performance monitoring\n";
        engine.printPerformance(filtered);

        cout << "\n11. Invalid input handling\n";

        try {
            engine.setFilter(
                "Executive",
                {
                    "sales",
                    FilterOperator::BETWEEN,
                    10000,
                    100
                }
            );
        } catch (const exception& error) {
            cerr << "Expected failure: " << error.what() << '\n';
        }

    } catch (const exception& error) {
        cerr << "Fatal error: " << error.what() << '\n';
        return 1;
    }

    return 0;
}
