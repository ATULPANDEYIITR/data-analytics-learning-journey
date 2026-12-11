#include <algorithm>
#include <chrono>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <map>
#include <numeric>
#include <optional>
#include <set>
#include <stdexcept>
#include <string>
#include <unordered_map>
#include <vector>

using namespace std;

class ValidationError : public runtime_error {
public:
    explicit ValidationError(const string& message)
        : runtime_error(message) {}
};

enum class Stage {
    Visit,
    Signup,
    Activation,
    AddToCart,
    Checkout,
    Purchase
};

const vector<Stage> STAGES = {
    Stage::Visit,
    Stage::Signup,
    Stage::Activation,
    Stage::AddToCart,
    Stage::Checkout,
    Stage::Purchase
};

string stageName(Stage stage) {
    switch (stage) {
        case Stage::Visit: return "visit";
        case Stage::Signup: return "signup";
        case Stage::Activation: return "activation";
        case Stage::AddToCart: return "add_to_cart";
        case Stage::Checkout: return "checkout";
        case Stage::Purchase: return "purchase";
    }
    throw ValidationError("Unknown stage.");
}

struct Event {
    string eventId;
    string userId;
    Stage stage;
    long long timestampMinutes;
    string source;
    string campaign;
};

struct StageMetric {
    string name;
    size_t users = 0;
    size_t previousUsers = 0;
    size_t droppedUsers = 0;
    double conversionRate = 0.0;
    double dropOffRate = 0.0;
};

struct FunnelReport {
    size_t totalUsers = 0;
    size_t completedConversions = 0;
    double overallConversion = 0.0;
    optional<string> bottleneck;
    optional<double> averageConversionMinutes;
    vector<StageMetric> metrics;
};

class FunnelAnalytics {
private:
    vector<Stage> stages;
    long long conversionWindowMinutes;
    unordered_map<string, Event> events;

    using UserEvents = unordered_map<string, vector<Event>>;

    UserEvents groupEvents() const {
        UserEvents groups;

        for (const auto& [id, event] : events) {
            groups[event.userId].push_back(event);
        }

        for (auto& [user, items] : groups) {
            sort(items.begin(), items.end(),
                 [](const Event& a, const Event& b) {
                     if (a.timestampMinutes != b.timestampMinutes) {
                         return a.timestampMinutes < b.timestampMinutes;
                     }
                     return a.eventId < b.eventId;
                 });
        }

        return groups;
    }

    vector<long long> qualify(const vector<Event>& userEvents) const {
        vector<long long> timestamps;
        size_t cursor = 0;

        if (userEvents.empty()) {
            return timestamps;
        }

        const long long firstTime = userEvents.front().timestampMinutes;

        for (Stage required : stages) {
            bool found = false;

            while (cursor < userEvents.size()) {
                const Event& event = userEvents[cursor++];

                if (event.stage != required) {
                    continue;
                }

                if (!timestamps.empty() &&
                    event.timestampMinutes <= timestamps.back()) {
                    continue;
                }

                if (event.timestampMinutes - firstTime >
                    conversionWindowMinutes) {
                    return timestamps;
                }

                timestamps.push_back(event.timestampMinutes);
                found = true;
                break;
            }

            if (!found) {
                break;
            }
        }

        return timestamps;
    }

public:
    explicit FunnelAnalytics(
        vector<Stage> configuredStages = STAGES,
        long long conversionWindowDays = 30
    ) : stages(move(configuredStages)),
        conversionWindowMinutes(conversionWindowDays * 24 * 60) {

        if (stages.size() < 2) {
            throw ValidationError("At least two stages are required.");
        }

        if (conversionWindowDays <= 0) {
            throw ValidationError("Conversion window must be positive.");
        }

        set<Stage> uniqueStages(stages.begin(), stages.end());

        if (uniqueStages.size() != stages.size()) {
            throw ValidationError("Duplicate funnel stages.");
        }
    }

    bool addEvent(const Event& event) {
        if (event.eventId.empty() || event.userId.empty()) {
            throw ValidationError("Event and user IDs are required.");
        }

        if (event.source.empty() || event.campaign.empty()) {
            throw ValidationError("Source and campaign are required.");
        }

        if (event.timestampMinutes < 0) {
            throw ValidationError("Timestamp cannot be negative.");
        }

        if (find(stages.begin(), stages.end(), event.stage) == stages.end()) {
            throw ValidationError("Event stage is not configured.");
        }

        auto existing = events.find(event.eventId);

        if (existing != events.end()) {
            const Event& old = existing->second;

            if (old.userId != event.userId ||
                old.timestampMinutes != event.timestampMinutes ||
                old.stage != event.stage ||
                old.source != event.source ||
                old.campaign != event.campaign) {
                throw ValidationError("Conflicting duplicate event ID.");
            }

            return false;
        }

        events.emplace(event.eventId, event);
        return true;
    }

    size_t eventCount() const {
        return events.size();
    }

    FunnelReport analyze() const {
        UserEvents grouped = groupEvents();

        FunnelReport report;
        report.totalUsers = grouped.size();

        vector<size_t> counts(stages.size(), 0);
        vector<long long> conversionTimes;

        for (const auto& [user, userEvents] : grouped) {
            vector<long long> timestamps = qualify(userEvents);

            for (size_t i = 0; i < timestamps.size(); ++i) {
                ++counts[i];
            }

            if (timestamps.size() == stages.size()) {
                ++report.completedConversions;
                conversionTimes.push_back(
                    timestamps.back() - timestamps.front()
                );
            }
        }

        for (size_t i = 0; i < stages.size(); ++i) {
            StageMetric metric;

            metric.name = stageName(stages[i]);
            metric.users = counts[i];
            metric.previousUsers =
                i == 0 ? report.totalUsers : counts[i - 1];

            if (metric.previousUsers > 0) {
                metric.droppedUsers =
                    metric.previousUsers - metric.users;

                metric.conversionRate =
                    100.0 * metric.users / metric.previousUsers;

                metric.dropOffRate =
                    100.0 * metric.droppedUsers / metric.previousUsers;
            }

            report.metrics.push_back(metric);
        }

        if (report.totalUsers > 0) {
            report.overallConversion =
                100.0 * counts.back() / report.totalUsers;
        }

        if (!report.metrics.empty()) {
            auto worst = max_element(
                report.metrics.begin(),
                report.metrics.end(),
                [](const StageMetric& a, const StageMetric& b) {
                    return a.dropOffRate < b.dropOffRate;
                }
            );

            report.bottleneck = worst->name;
        }

        if (!conversionTimes.empty()) {
            const long long total = accumulate(
                conversionTimes.begin(),
                conversionTimes.end(),
                0LL
            );

            report.averageConversionMinutes =
                static_cast<double>(total) / conversionTimes.size();
        }

        return report;
    }

    map<string, double> conversionBySource() const {
        UserEvents grouped = groupEvents();

        map<string, set<string>> partitions;

        for (const auto& [user, items] : grouped) {
            if (!items.empty()) {
                partitions[items.front().source].insert(user);
            }
        }

        map<string, double> result;

        for (const auto& [source, users] : partitions) {
            FunnelAnalytics subset(stages, conversionWindowMinutes / (24 * 60));

            for (const auto& [id, event] : events) {
                if (users.count(event.userId)) {
                    subset.addEvent(event);
                }
            }

            result[source] = subset.analyze().overallConversion;
        }

        return result;
    }
};

vector<Event> createDemoEvents() {
    map<string, vector<int>> scenarios = {
        {"U001", {0, 1, 2, 3, 4, 5}},
        {"U002", {0, 1, 2, 3, 4, 5}},
        {"U003", {0, 1, 2, 4}},
        {"U004", {0, 1, 2}},
        {"U005", {0, 1}},
        {"U006", {0, 1, 2, 3, 4}},
        {"U007", {0, 1, 2, 3, 4, 5}},
        {"U008", {0}},
        {"U009", {0, 1, 2, 3}},
        {"U010", {0, 1, 2, 3, 4, 5}}
    };

    vector<Event> result;

    long long base = 1000000;
    int userIndex = 0;

    for (const auto& [user, completed] : scenarios) {
        for (int position : completed) {
            result.push_back({
                "E-" + user + "-" + to_string(position),
                user,
                STAGES[position],
                base + userIndex * 1440 + position * 15,
                userIndex % 2 == 0 ? "organic" : "advertising",
                userIndex % 3 == 0 ? "winter_campaign" : "general"
            });
        }

        ++userIndex;
    }

    return result;
}

void printReport(const FunnelReport& report) {
    cout << "\nFUNNEL ANALYTICS REPORT\n";
    cout << string(75, '=') << "\n";

    cout << "Unique users: " << report.totalUsers << "\n";
    cout << "Completed conversions: "
         << report.completedConversions << "\n";

    cout << fixed << setprecision(2);
    cout << "Overall conversion: "
         << report.overallConversion << "%\n";

    cout << "Bottleneck: "
         << report.bottleneck.value_or("Not available") << "\n";

    cout << "\n";
    cout << left << setw(18) << "Stage"
         << right << setw(10) << "Users"
         << setw(15) << "Conversion"
         << setw(13) << "Drop-off"
         << setw(12) << "Dropped" << "\n";

    for (const auto& metric : report.metrics) {
        cout << left << setw(18) << metric.name
             << right << setw(10) << metric.users
             << setw(14) << metric.conversionRate << "%"
             << setw(12) << metric.dropOffRate << "%"
             << setw(12) << metric.droppedUsers << "\n";
    }

    if (report.averageConversionMinutes) {
        cout << "\nAverage conversion time: "
             << *report.averageConversionMinutes
             << " minutes\n";
    }
}

void runTests() {
    FunnelAnalytics engine;

    for (const Event& event : createDemoEvents()) {
        engine.addEvent(event);
    }

    FunnelReport report = engine.analyze();

    if (report.totalUsers != 10 ||
        report.completedConversions != 4 ||
        abs(report.overallConversion - 40.0) > 0.001 ||
        report.metrics[1].users != 9) {
        throw runtime_error("Funnel analytics test failed.");
    }

    Event duplicate = createDemoEvents().front();

    if (engine.addEvent(duplicate)) {
        throw runtime_error("Duplicate event was inserted.");
    }

    FunnelAnalytics empty;

    if (empty.analyze().overallConversion != 0.0) {
        throw runtime_error("Empty funnel test failed.");
    }

    try {
        Event invalid{
            "", "U001", Stage::Visit, 100, "organic", "general"
        };

        engine.addEvent(invalid);
        throw runtime_error("Invalid event was accepted.");
    } catch (const ValidationError&) {
    }

    cout << "All C++17 assertions passed.\n";
}

int main() {
    try {
        runTests();

        FunnelAnalytics engine(STAGES, 30);

        for (const Event& event : createDemoEvents()) {
            engine.addEvent(event);
        }

        printReport(engine.analyze());

        cout << "\nSOURCE PERFORMANCE\n";

        for (const auto& [source, rate] :
             engine.conversionBySource()) {
            cout << source << ": "
                 << fixed << setprecision(2)
                 << rate << "%\n";
        }

        cout << "\nUnique event records: "
             << engine.eventCount() << "\n";

    } catch (const exception& error) {
        cerr << "Execution failed: " << error.what() << "\n";
        return 1;
    }

    return 0;
}
