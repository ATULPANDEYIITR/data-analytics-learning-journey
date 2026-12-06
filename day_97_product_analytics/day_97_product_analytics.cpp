#include <algorithm>
#include <chrono>
#include <cmath>
#include <ctime>
#include <iomanip>
#include <iostream>
#include <map>
#include <set>
#include <sstream>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>

using namespace std;

enum class EventType {
    Signup,
    Onboarding,
    Activation,
    Login,
    Feature,
    Purchase,
    Cancellation
};

string eventName(EventType type) {
    switch (type) {
        case EventType::Signup: return "signup";
        case EventType::Onboarding: return "onboarding_completed";
        case EventType::Activation: return "activation";
        case EventType::Login: return "login";
        case EventType::Feature: return "feature_used";
        case EventType::Purchase: return "purchase";
        case EventType::Cancellation: return "subscription_cancelled";
    }
    throw runtime_error("Unknown event type");
}

struct Event {
    string id;
    string userId;
    EventType type;
    int day;
    string feature;
};

struct FunnelResult {
    vector<int> counts;
    double conversion;
};

class ProductAnalytics {
private:
    vector<Event> events;
    unordered_set<string> eventIds;
    unordered_map<string, vector<Event>> userEvents;
    int inactivityDays;

    static bool isActiveEvent(EventType type) {
        return type == EventType::Login ||
               type == EventType::Feature ||
               type == EventType::Purchase;
    }

public:
    explicit ProductAnalytics(int inactivity = 30)
        : inactivityDays(inactivity) {
        if (inactivity < 1) {
            throw invalid_argument("Inactivity threshold must be positive");
        }
    }

    bool ingest(const Event& event) {
        if (event.id.empty() || event.userId.empty()) {
            throw invalid_argument("Event ID and user ID are required");
        }

        if (event.day < 0 || event.day > 1000000) {
            throw invalid_argument("Invalid event day");
        }

        if (event.type == EventType::Feature && event.feature.empty()) {
            throw invalid_argument("Feature name is required");
        }

        if (!eventIds.insert(event.id).second) {
            return false;
        }

        events.push_back(event);
        userEvents[event.userId].push_back(event);

        return true;
    }

    size_t userCount() const {
        return userEvents.size();
    }

    size_t eventCount() const {
        return events.size();
    }

    double activationRate() const {
        unordered_set<string> signups;
        unordered_set<string> activated;

        for (const auto& event : events) {
            if (event.type == EventType::Signup) {
                signups.insert(event.userId);
            }
            if (event.type == EventType::Activation) {
                activated.insert(event.userId);
            }
        }

        size_t count = 0;
        for (const auto& user : signups) {
            if (activated.count(user)) ++count;
        }

        return signups.empty()
            ? 0.0
            : static_cast<double>(count) / signups.size();
    }

    FunnelResult funnel(const vector<EventType>& steps) const {
        if (steps.empty()) {
            throw invalid_argument("Funnel requires at least one step");
        }

        set<EventType> uniqueSteps(steps.begin(), steps.end());

        if (uniqueSteps.size() != steps.size()) {
            throw invalid_argument("Funnel steps must be unique");
        }

        vector<int> counts(steps.size(), 0);

        for (const auto& [user, history] : userEvents) {
            size_t position = 0;

            // Per-user events are processed in insertion order.
            for (const auto& event : history) {
                if (event.type == steps[position]) {
                    ++counts[position];

                    if (++position == steps.size()) {
                        break;
                    }
                }
            }
        }

        double conversion = counts.front() == 0
            ? 0.0
            : static_cast<double>(counts.back()) / counts.front();

        return {counts, conversion};
    }

    map<string, double> featureAdoption() const {
        unordered_map<string, unordered_set<string>> featureUsers;

        for (const auto& event : events) {
            if (event.type == EventType::Feature) {
                featureUsers[event.feature].insert(event.userId);
            }
        }

        map<string, double> result;

        for (const auto& [feature, users] : featureUsers) {
            result[feature] = userCount() == 0
                ? 0.0
                : static_cast<double>(users.size()) / userCount();
        }

        return result;
    }

    map<int, pair<int, double>> weeklyRetention(int periods) const {
        if (periods < 1 || periods > 52) {
            throw invalid_argument("Retention periods must be 1 through 52");
        }

        unordered_map<string, int> signupWeek;
        unordered_map<int, unordered_set<string>> cohortUsers;
        unordered_map<int, unordered_set<string>> activeUsers;

        for (const auto& event : events) {
            int week = event.day / 7;

            if (event.type == EventType::Signup) {
                auto it = signupWeek.find(event.userId);
                if (it == signupWeek.end()) {
                    signupWeek[event.userId] = week;
                } else {
                    it->second = min(it->second, week);
                }
            }

            if (isActiveEvent(event.type)) {
                activeUsers[week].insert(event.userId);
            }
        }

        for (const auto& [user, week] : signupWeek) {
            cohortUsers[week].insert(user);
        }

        map<int, pair<int, double>> output;

        for (const auto& [cohort, members] : cohortUsers) {
            for (int period = 0; period < periods; ++period) {
                int week = cohort + period;
                int retained = 0;

                for (const auto& user : members) {
                    if (activeUsers[week].count(user)) {
                        ++retained;
                    }
                }

                output[cohort * 100 + period] = {
                    retained,
                    members.empty()
                        ? 0.0
                        : static_cast<double>(retained) / members.size()
                };
            }
        }

        return output;
    }

    struct ChurnResult {
        int eligible;
        int churned;
        double rate;
        vector<string> users;
    };

    ChurnResult churn(int asOfDay) const {
        if (asOfDay < 0) {
            throw invalid_argument("Invalid assessment day");
        }

        unordered_map<string, int> lastActivity;

        for (const auto& event : events) {
            if (isActiveEvent(event.type)) {
                auto it = lastActivity.find(event.userId);

                if (it == lastActivity.end()) {
                    lastActivity[event.userId] = event.day;
                } else {
                    it->second = max(it->second, event.day);
                }
            }
        }

        vector<string> churned;

        for (const auto& [user, day] : lastActivity) {
            if (asOfDay - day > inactivityDays) {
                churned.push_back(user);
            }
        }

        sort(churned.begin(), churned.end());

        int eligible = static_cast<int>(lastActivity.size());
        int count = static_cast<int>(churned.size());

        return {
            eligible,
            count,
            eligible ? static_cast<double>(count) / eligible : 0.0,
            churned
        };
    }

    void printReport(int asOfDay) const {
        cout << fixed << setprecision(4);

        cout << "\nPRODUCT ANALYTICS ENGINE\n";
        cout << "========================\n";
        cout << "Unique users: " << userCount() << '\n';
        cout << "Total events: " << eventCount() << '\n';
        cout << "Activation rate: " << activationRate() << '\n';

        auto funnelResult = funnel({
            EventType::Signup,
            EventType::Onboarding,
            EventType::Activation,
            EventType::Purchase
        });

        cout << "\nCONVERSION FUNNEL\n";

        for (size_t i = 0; i < funnelResult.counts.size(); ++i) {
            cout << eventName({
                EventType::Signup,
                EventType::Onboarding,
                EventType::Activation,
                EventType::Purchase
            }[i]) << ": " << funnelResult.counts[i] << '\n';
        }

        cout << "Overall conversion: "
             << funnelResult.conversion << '\n';

        cout << "\nFEATURE ADOPTION\n";

        for (const auto& [feature, rate] : featureAdoption()) {
            cout << feature << ": " << rate << '\n';
        }

        cout << "\nWEEKLY COHORT RETENTION\n";

        for (const auto& [key, result] : weeklyRetention(4)) {
            cout << "Cohort week " << key / 100
                 << ", period " << key % 100
                 << ", active " << result.first
                 << ", retention " << result.second << '\n';
        }

        auto churnResult = churn(asOfDay);

        cout << "\nINACTIVITY CHURN\n";
        cout << "Eligible users: " << churnResult.eligible << '\n';
        cout << "Churned users: " << churnResult.churned << '\n';
        cout << "Churn rate: " << churnResult.rate << '\n';

        for (const auto& user : churnResult.users) {
            cout << "Inactive user: " << user << '\n';
        }
    }
};

vector<Event> sampleEvents() {
    return {
        {"e01", "u001", EventType::Signup, 0, ""},
        {"e02", "u001", EventType::Onboarding, 0, ""},
        {"e03", "u001", EventType::Activation, 1, ""},
        {"e04", "u001", EventType::Login, 2, ""},
        {"e05", "u001", EventType::Feature, 3, "dashboard"},
        {"e06", "u001", EventType::Purchase, 4, ""},
        {"e07", "u001", EventType::Login, 10, ""},
        {"e08", "u002", EventType::Signup, 0, ""},
        {"e09", "u002", EventType::Onboarding, 2, ""},
        {"e10", "u002", EventType::Activation, 3, ""},
        {"e11", "u002", EventType::Login, 5, ""},
        {"e12", "u002", EventType::Feature, 6, "dashboard"},
        {"e13", "u002", EventType::Purchase, 7, ""},
        {"e14", "u003", EventType::Signup, 7, ""},
        {"e15", "u003", EventType::Login, 8, ""},
        {"e16", "u003", EventType::Feature, 8, "reports"},
        {"e17", "u004", EventType::Signup, 14, ""},
        {"e18", "u004", EventType::Activation, 16, ""},
        {"e19", "u004", EventType::Login, 17, ""},
        {"e20", "u004", EventType::Feature, 18, "dashboard"},
        {"e21", "u005", EventType::Signup, 21, ""},
        {"e22", "u005", EventType::Login, 21, ""},
        {"e23", "u005", EventType::Feature, 21, "export"},
        {"e24", "u006", EventType::Signup, 0, ""},
        {"e25", "u006", EventType::Activation, 2, ""},
        {"e26", "u006", EventType::Login, 3, ""},
        {"e27", "u006", EventType::Purchase, 4, ""}
    };
}

int main() {
    try {
        ProductAnalytics analytics(30);

        for (const auto& event : sampleEvents()) {
            analytics.ingest(event);
        }

        // Repeated event IDs are ignored.
        bool duplicateAccepted = analytics.ingest(sampleEvents().front());

        if (duplicateAccepted) {
            throw runtime_error("Idempotency validation failed");
        }

        analytics.printReport(41);

        // Edge-case validation.
        try {
            analytics.ingest({
                "invalid", "", EventType::Signup, 0, ""
            });
            throw runtime_error("Invalid event was accepted");
        } catch (const invalid_argument& error) {
            cout << "\nExpected validation error: "
                 << error.what() << '\n';
        }

        cout << "\nAnalytics processing completed.\n";
        return 0;

    } catch (const exception& error) {
        cerr << "Fatal analytics error: " << error.what() << '\n';
        return 1;
    }
}
