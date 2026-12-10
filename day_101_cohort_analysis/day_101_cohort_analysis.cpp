#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <map>
#include <set>
#include <stdexcept>
#include <string>
#include <vector>

using namespace std;

/*
 * COHORT ANALYSIS AND RETENTION ENGINE
 *
 * C++17
 *
 * Models customer acquisition cohorts, activity, revenue,
 * retention, revenue per customer, and acquisition channels.
 *
 * Time is represented by integer month indices to avoid
 * timezone and calendar arithmetic errors.
 */

enum class EventType {
    Activity,
    Purchase,
    Refund
};

struct Customer {
    string id;
    int acquisitionMonth;
    string channel;
};

struct Event {
    string id;
    string customerId;
    int month;
    EventType type;
    double amount;
};

struct CohortPeriod {
    int cohortMonth;
    int period;

    bool operator<(const CohortPeriod& other) const {
        if (cohortMonth != other.cohortMonth) {
            return cohortMonth < other.cohortMonth;
        }

        return period < other.period;
    }
};

struct Metrics {
    int cohortSize = 0;
    int activeCustomers = 0;
    double retentionRate = 0.0;
    double revenue = 0.0;
    double revenuePerCustomer = 0.0;
};

struct ChannelMetrics {
    int customers = 0;
    int activeCustomers = 0;
    double revenue = 0.0;
};

class CohortEngine {
private:
    map<string, Customer> customers;
    map<string, Event> events;

    map<int, set<string>> cohorts;

    map<CohortPeriod, set<string>> activeUsers;
    map<CohortPeriod, double> revenue;

    int latestMonth = 0;

    static void validateMonth(int month) {
        if (month < 0) {
            throw invalid_argument("Month index cannot be negative.");
        }
    }

    void validateCustomer(const Customer& customer) const {
        if (customer.id.empty()) {
            throw invalid_argument("Customer ID cannot be empty.");
        }

        if (customer.channel.empty()) {
            throw invalid_argument("Acquisition channel is required.");
        }

        validateMonth(customer.acquisitionMonth);
    }

    void validateEvent(const Event& event) const {
        if (event.id.empty()) {
            throw invalid_argument("Event ID cannot be empty.");
        }

        if (event.customerId.empty()) {
            throw invalid_argument("Event customer is required.");
        }

        validateMonth(event.month);

        if (!isfinite(event.amount) || event.amount < 0) {
            throw invalid_argument("Invalid monetary amount.");
        }

        if (event.type == EventType::Purchase && event.amount <= 0) {
            throw invalid_argument("Purchase must be positive.");
        }

        if (event.type == EventType::Refund && event.amount <= 0) {
            throw invalid_argument("Refund must be positive.");
        }

        if (event.type == EventType::Activity && event.amount != 0) {
            throw invalid_argument("Activity cannot contain revenue.");
        }
    }

    int cohortSize(int month) const {
        auto it = cohorts.find(month);

        if (it == cohorts.end()) {
            return 0;
        }

        return static_cast<int>(it->second.size());
    }

public:
    void addCustomer(const Customer& customer) {
        validateCustomer(customer);

        if (customers.count(customer.id)) {
            throw invalid_argument("Duplicate customer ID.");
        }

        customers.emplace(customer.id, customer);
        cohorts[customer.acquisitionMonth].insert(customer.id);

        latestMonth = max(latestMonth, customer.acquisitionMonth);
    }

    void addEvent(const Event& event) {
        validateEvent(event);

        if (events.count(event.id)) {
            throw invalid_argument("Duplicate event ID.");
        }

        auto customerIt = customers.find(event.customerId);

        if (customerIt == customers.end()) {
            throw invalid_argument("Unknown customer.");
        }

        const Customer& customer = customerIt->second;

        if (event.month < customer.acquisitionMonth) {
            throw invalid_argument("Event predates acquisition.");
        }

        const int period = event.month - customer.acquisitionMonth;

        CohortPeriod key{
            customer.acquisitionMonth,
            period
        };

        if (event.type == EventType::Activity ||
            event.type == EventType::Purchase) {
            activeUsers[key].insert(event.customerId);
        }

        if (event.type == EventType::Purchase) {
            revenue[key] += event.amount;
        } else if (event.type == EventType::Refund) {
            revenue[key] -= event.amount;
        }

        events.emplace(event.id, event);

        latestMonth = max(latestMonth, event.month);
    }

    Metrics calculate(int cohortMonth, int period) const {
        if (period < 0) {
            throw invalid_argument("Period cannot be negative.");
        }

        Metrics result;
        result.cohortSize = cohortSize(cohortMonth);

        if (result.cohortSize == 0) {
            throw invalid_argument("Unknown acquisition cohort.");
        }

        CohortPeriod key{cohortMonth, period};

        auto activeIt = activeUsers.find(key);

        if (activeIt != activeUsers.end()) {
            result.activeCustomers =
                static_cast<int>(activeIt->second.size());
        }

        if (result.activeCustomers > result.cohortSize) {
            throw logic_error("Active customer count exceeds cohort size.");
        }

        result.retentionRate =
            static_cast<double>(result.activeCustomers) /
            result.cohortSize * 100.0;

        auto revenueIt = revenue.find(key);

        if (revenueIt != revenue.end()) {
            result.revenue = revenueIt->second;
        }

        result.revenuePerCustomer =
            result.revenue / result.cohortSize;

        return result;
    }

    vector<int> cohortMonths() const {
        vector<int> months;

        for (const auto& [month, members] : cohorts) {
            months.push_back(month);
        }

        return months;
    }

    void printRetentionMatrix() const {
        cout << "\nRETENTION MATRIX (%)\n";
        cout << left << setw(16) << "Cohort";

        for (int period = 0;
             period <= latestMonth - cohorts.begin()->first;
             ++period) {
            cout << right << setw(10) << ("M" + to_string(period));
        }

        cout << '\n';

        for (int month : cohortMonths()) {
            cout << left << setw(16) << ("Month " + to_string(month));

            for (int period = 0;
                 month + period <= latestMonth;
                 ++period) {
                Metrics m = calculate(month, period);

                cout << right << setw(9)
                     << fixed << setprecision(2)
                     << m.retentionRate << "%";
            }

            cout << '\n';
        }
    }

    void printRevenueMatrix() const {
        cout << "\nREVENUE MATRIX\n";
        cout << left << setw(16) << "Cohort";

        for (int period = 0;
             period <= latestMonth - cohorts.begin()->first;
             ++period) {
            cout << right << setw(12) << ("M" + to_string(period));
        }

        cout << '\n';

        for (int month : cohortMonths()) {
            cout << left << setw(16) << ("Month " + to_string(month));

            for (int period = 0;
                 month + period <= latestMonth;
                 ++period) {
                Metrics m = calculate(month, period);

                cout << right << setw(12)
                     << fixed << setprecision(2)
                     << m.revenue;
            }

            cout << '\n';
        }
    }

    map<string, ChannelMetrics> channelReport() const {
        map<string, ChannelMetrics> report;

        for (const auto& [id, customer] : customers) {
            report[customer.channel].customers++;
        }

        for (const auto& [key, users] : activeUsers) {
            for (const string& id : users) {
                report[customers.at(id).channel].activeCustomers++;
            }
        }

        // Count each customer once in the active-customer measure.
        for (auto& [channel, metrics] : report) {
            set<string> activeByChannel;

            for (const auto& [key, users] : activeUsers) {
                for (const string& id : users) {
                    if (customers.at(id).channel == channel) {
                        activeByChannel.insert(id);
                    }
                }
            }

            metrics.activeCustomers =
                static_cast<int>(activeByChannel.size());
        }

        for (const auto& [id, event] : events) {
            const string channel =
                customers.at(event.customerId).channel;

            if (event.type == EventType::Purchase) {
                report[channel].revenue += event.amount;
            } else if (event.type == EventType::Refund) {
                report[channel].revenue -= event.amount;
            }
        }

        return report;
    }

    void printChannelReport() const {
        cout << "\nACQUISITION CHANNEL PERFORMANCE\n";

        for (const auto& [channel, metrics] : channelReport()) {
            double rate = metrics.customers == 0
                ? 0.0
                : static_cast<double>(metrics.activeCustomers) /
                  metrics.customers * 100.0;

            double arpc = metrics.customers == 0
                ? 0.0
                : metrics.revenue / metrics.customers;

            cout << channel
                 << " | Customers: " << metrics.customers
                 << " | Active: " << metrics.activeCustomers
                 << " | Retention: " << fixed << setprecision(2)
                 << rate << "%"
                 << " | Revenue: " << metrics.revenue
                 << " | Revenue/customer: " << arpc
                 << '\n';
        }
    }

    void printDetailedMetrics() const {
        cout << "\nDETAILED COHORT METRICS\n";

        for (int month : cohortMonths()) {
            for (int period = 0;
                 month + period <= latestMonth;
                 ++period) {
                Metrics m = calculate(month, period);

                cout << "Cohort " << month
                     << " | Period " << period
                     << " | Size " << m.cohortSize
                     << " | Active " << m.activeCustomers
                     << " | Retention " << fixed << setprecision(2)
                     << m.retentionRate << "%"
                     << " | Revenue " << m.revenue
                     << " | Revenue/customer "
                     << m.revenuePerCustomer
                     << '\n';
            }
        }
    }
};

void runTests(const CohortEngine& engine) {
    for (int month : engine.cohortMonths()) {
        Metrics initial = engine.calculate(month, 0);

        if (initial.cohortSize <= 0) {
            throw logic_error("Invalid cohort size.");
        }

        if (initial.retentionRate < 0 ||
            initial.retentionRate > 100) {
            throw logic_error("Invalid retention percentage.");
        }
    }

    cout << "\nAll cohort validation tests passed.\n";
}

int main() {
    try {
        CohortEngine engine;

        vector<Customer> customers = {
            {"C001", 312, "Organic"},
            {"C002", 312, "Paid Search"},
            {"C003", 312, "Referral"},
            {"C004", 313, "Organic"},
            {"C005", 313, "Paid Search"},
            {"C006", 313, "Referral"},
            {"C007", 314, "Organic"},
            {"C008", 314, "Paid Search"},
            {"C009", 314, "Referral"},
            {"C010", 314, "Organic"},
            {"C011", 315, "Paid Search"},
            {"C012", 315, "Referral"}
        };

        for (const auto& customer : customers) {
            engine.addCustomer(customer);
        }

        vector<Event> events = {
            {"E001", "C001", 312, EventType::Purchase, 300},
            {"E002", "C001", 313, EventType::Activity, 0},
            {"E003", "C001", 313, EventType::Purchase, 150},
            {"E004", "C001", 314, EventType::Activity, 0},
            {"E005", "C002", 312, EventType::Purchase, 200},
            {"E006", "C002", 313, EventType::Activity, 0},
            {"E007", "C003", 312, EventType::Purchase, 450},
            {"E008", "C003", 313, EventType::Refund, 50},
            {"E009", "C004", 313, EventType::Purchase, 250},
            {"E010", "C004", 314, EventType::Activity, 0},
            {"E011", "C004", 314, EventType::Purchase, 125},
            {"E012", "C005", 313, EventType::Purchase, 180},
            {"E013", "C005", 314, EventType::Activity, 0},
            {"E014", "C006", 313, EventType::Purchase, 350},
            {"E015", "C007", 314, EventType::Purchase, 275},
            {"E016", "C007", 315, EventType::Activity, 0},
            {"E017", "C008", 314, EventType::Purchase, 220},
            {"E018", "C009", 314, EventType::Purchase, 400},
            {"E019", "C010", 314, EventType::Purchase, 175},
            {"E020", "C011", 315, EventType::Purchase, 325},
            {"E021", "C012", 315, EventType::Purchase, 240}
        };

        for (const auto& event : events) {
            engine.addEvent(event);
        }

        runTests(engine);

        engine.printRetentionMatrix();
        engine.printRevenueMatrix();
        engine.printDetailedMetrics();
        engine.printChannelReport();

        // Demonstrate validation of an invalid event.
        try {
            engine.addEvent({
                "E022", "UNKNOWN", 316,
                EventType::Activity, 0
            });
        } catch (const invalid_argument& error) {
            cout << "\nExpected validation failure: "
                 << error.what() << '\n';
        }

    } catch (const exception& error) {
        cerr << "Cohort engine error: " << error.what() << '\n';
        return 1;
    }

    return 0;
}
