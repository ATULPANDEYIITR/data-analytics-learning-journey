#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <map>
#include <optional>
#include <set>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <utility>
#include <vector>

/*
 * Tableau Data Preparation:
 * Repository-style data preparation and governance engine.
 *
 * C++17 implementation covering:
 * connections, physical joins, relationships, unions,
 * calculated fields, extracts, quality checks.
 *
 * Compile:
 * g++ -std=c++17 -O2 -Wall -Wextra tableau_preparation.cpp -o preparation
 *
 * Run:
 * ./preparation
 */

using namespace std;

class PreparationError : public runtime_error {
public:
    using runtime_error::runtime_error;
};

enum class ConnectionMode {
    Live,
    Extract
};

enum class JoinType {
    Inner,
    Left,
    Right,
    Full
};

enum class ExtractStatus {
    Created,
    Refreshed,
    Failed
};

struct Customer {
    int customerId;
    string name;
    string region;
};

struct Sale {
    int orderId;
    int customerId;
    double sales;
    int quantity;
    int year;
};

struct PreparedSale {
    Sale sale;
    optional<Customer> customer;
    optional<double> salesPerUnit;
    string category;
};

struct Connection {
    string name;
    ConnectionMode mode;
    size_t rowCount;
};

class ConnectionRegistry {
private:
    unordered_map<string, Connection> connections;

public:
    void connect(const Connection& connection) {
        if (connection.name.empty()) {
            throw PreparationError("Empty connection name.");
        }

        if (connection.rowCount == 0) {
            throw PreparationError("Empty data source.");
        }

        if (connections.count(connection.name)) {
            throw PreparationError("Duplicate connection.");
        }

        connections.emplace(connection.name, connection);
    }

    const Connection& get(const string& name) const {
        auto it = connections.find(name);

        if (it == connections.end()) {
            throw PreparationError("Connection not found.");
        }

        return it->second;
    }

    void display() const {
        for (const auto& [name, connection] : connections) {
            cout << name
                 << " | "
                 << (connection.mode == ConnectionMode::Live
                         ? "LIVE"
                         : "EXTRACT")
                 << " | rows=" << connection.rowCount
                 << '\n';
        }
    }
};

class DataPreparationEngine {
private:
    vector<Customer> customers;
    vector<Sale> sales2025;
    vector<Sale> sales2026;

    unordered_map<int, Customer> customerIndex;

    static void validateCustomers(
        const vector<Customer>& records
    ) {
        set<int> identifiers;

        for (const auto& customer : records) {
            if (customer.customerId <= 0) {
                throw PreparationError("Invalid customer ID.");
            }

            if (customer.name.empty()) {
                throw PreparationError("Customer name is empty.");
            }

            if (!identifiers.insert(customer.customerId).second) {
                throw PreparationError("Duplicate customer ID.");
            }
        }
    }

    static void validateSales(const vector<Sale>& records) {
        set<int> orderIds;

        for (const auto& sale : records) {
            if (sale.orderId <= 0 || sale.customerId <= 0) {
                throw PreparationError("Invalid order identifiers.");
            }

            if (!orderIds.insert(sale.orderId).second) {
                throw PreparationError("Duplicate order ID.");
            }

            if (!isfinite(sale.sales) || sale.sales < 0) {
                throw PreparationError("Invalid sales amount.");
            }

            if (sale.quantity < 0) {
                throw PreparationError("Negative quantity.");
            }
        }
    }

public:
    DataPreparationEngine(
        vector<Customer> customerRecords,
        vector<Sale> firstYear,
        vector<Sale> secondYear
    )
        : customers(move(customerRecords)),
          sales2025(move(firstYear)),
          sales2026(move(secondYear)) {

        validateCustomers(customers);
        validateSales(sales2025);
        validateSales(sales2026);

        for (const auto& customer : customers) {
            customerIndex.emplace(
                customer.customerId,
                customer
            );
        }
    }

    vector<PreparedSale> physicalJoin(
        const vector<Sale>& sales,
        JoinType type
    ) const {
        vector<PreparedSale> result;

        for (const auto& sale : sales) {
            auto it = customerIndex.find(sale.customerId);

            if (it != customerIndex.end()) {
                result.push_back({
                    sale,
                    it->second,
                    sale.quantity == 0
                        ? nullopt
                        : optional<double>(
                            sale.sales / sale.quantity
                          ),
                    sale.sales >= 10000
                        ? "High"
                        : "Standard"
                });
            } else if (
                type == JoinType::Left ||
                type == JoinType::Full
            ) {
                result.push_back({
                    sale,
                    nullopt,
                    sale.quantity == 0
                        ? nullopt
                        : optional<double>(
                            sale.sales / sale.quantity
                          ),
                    sale.sales >= 10000
                        ? "High"
                        : "Standard"
                });
            }
        }

        return result;
    }

    map<string, size_t> relationshipAnalysis(
        const vector<Sale>& sales
    ) const {
        set<int> leftKeys;
        set<int> rightKeys;

        for (const auto& sale : sales) {
            leftKeys.insert(sale.customerId);
        }

        for (const auto& customer : customers) {
            rightKeys.insert(customer.customerId);
        }

        size_t matching = 0;
        size_t unmatchedLeft = 0;
        size_t unmatchedRight = 0;

        for (int key : leftKeys) {
            if (rightKeys.count(key)) {
                ++matching;
            } else {
                ++unmatchedLeft;
            }
        }

        for (int key : rightKeys) {
            if (!leftKeys.count(key)) {
                ++unmatchedRight;
            }
        }

        return {
            {"matching_distinct_keys", matching},
            {"unmatched_sales_keys", unmatchedLeft},
            {"unmatched_customer_keys", unmatchedRight}
        };
    }

    vector<Sale> unionData() const {
        vector<Sale> combined;
        combined.reserve(
            sales2025.size() + sales2026.size()
        );

        combined.insert(
            combined.end(),
            sales2025.begin(),
            sales2025.end()
        );

        combined.insert(
            combined.end(),
            sales2026.begin(),
            sales2026.end()
        );

        set<int> orderIds;

        for (const auto& sale : combined) {
            if (!orderIds.insert(sale.orderId).second) {
                throw PreparationError(
                    "Duplicate order after union."
                );
            }
        }

        return combined;
    }

    map<string, double> aggregateByRegion(
        const vector<Sale>& records
    ) const {
        map<string, double> totals;

        for (const auto& sale : records) {
            auto it = customerIndex.find(sale.customerId);

            const string region =
                it == customerIndex.end()
                    ? "Unknown"
                    : it->second.region;

            totals[region] += sale.sales;
        }

        return totals;
    }

    void createExtract(
        const vector<PreparedSale>& records
    ) const {
        if (records.empty()) {
            throw PreparationError("Cannot create empty extract.");
        }

        cout << "\nEXTRACT METADATA\n";
        cout << "Status: CREATED\n";
        cout << "Rows: " << records.size() << '\n';
        cout << "Storage format: in-memory demonstration\n";
    }

    void run() const {
        cout << "\n1. PHYSICAL LEFT JOIN\n";

        auto joined = physicalJoin(
            sales2025,
            JoinType::Left
        );

        for (const auto& row : joined) {
            cout << "Order " << row.sale.orderId
                 << " | Customer: ";

            if (row.customer) {
                cout << row.customer->name
                     << " | Region: " << row.customer->region;
            } else {
                cout << "UNMATCHED";
            }

            cout << " | Sales: " << row.sale.sales
                 << " | Category: " << row.category
                 << " | Sales/unit: ";

            if (row.salesPerUnit) {
                cout << fixed << setprecision(2)
                     << *row.salesPerUnit;
            } else {
                cout << "NULL";
            }

            cout << '\n';
        }

        cout << "\n2. LOGICAL RELATIONSHIP ANALYSIS\n";

        const auto analysis =
            relationshipAnalysis(sales2025);

        for (const auto& [name, count] : analysis) {
            cout << name << ": " << count << '\n';
        }

        cout << "\n3. UNION\n";

        const auto combined = unionData();

        cout << "Combined records: "
             << combined.size() << '\n';

        cout << "\n4. CALCULATED FIELDS\n";

        auto enriched = physicalJoin(
            combined,
            JoinType::Left
        );

        cout << "Calculated records: "
             << enriched.size() << '\n';

        cout << "\n5. REGIONAL AGGREGATION\n";

        const auto regional =
            aggregateByRegion(combined);

        for (const auto& [region, total] : regional) {
            cout << region << ": "
                 << fixed << setprecision(2)
                 << total << '\n';
        }

        cout << "\n6. EXTRACT\n";
        createExtract(enriched);

        cout << "\n7. DATA QUALITY\n";

        size_t unmatched = 0;
        double totalSales = 0;

        for (const auto& row : enriched) {
            if (!row.customer) {
                ++unmatched;
            }

            totalSales += row.sale.sales;
        }

        cout << "Rows: " << enriched.size() << '\n';
        cout << "Unmatched customers: " << unmatched << '\n';
        cout << "Total sales: " << totalSales << '\n';

        if (enriched.size() != 6 || unmatched != 1) {
            throw PreparationError("Quality validation failed.");
        }

        cout << "\nAll validations passed.\n";
    }
};

int main() {
    try {
        vector<Customer> customers = {
            {1, "Aarav", "North"},
            {2, "Diya", "South"},
            {3, "Kabir", "West"},
            {4, "Meera", "East"}
        };

        vector<Sale> sales2025 = {
            {101, 1, 12000, 3, 2025},
            {102, 2, 8500, 2, 2025},
            {103, 1, 5000, 1, 2025}
        };

        vector<Sale> sales2026 = {
            {201, 3, 18000, 4, 2026},
            {202, 2, 9000, 3, 2026},
            {203, 5, 7000, 2, 2026}
        };

        ConnectionRegistry registry;

        registry.connect({
            "customers",
            ConnectionMode::Live,
            customers.size()
        });

        registry.connect({
            "sales_2025",
            ConnectionMode::Live,
            sales2025.size()
        });

        registry.connect({
            "sales_2026",
            ConnectionMode::Extract,
            sales2026.size()
        });

        cout << "TABLEAU DATA PREPARATION ENGINE\n";
        cout << "================================\n";

        cout << "\nCONNECTION REGISTRY\n";
        registry.display();

        DataPreparationEngine engine(
            customers,
            sales2025,
            sales2026
        );

        engine.run();

        return 0;
    } catch (const exception& error) {
        cerr << "Preparation failure: "
             << error.what() << '\n';

        return 1;
    }
}
