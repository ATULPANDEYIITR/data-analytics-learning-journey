#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <map>
#include <numeric>
#include <set>
#include <stdexcept>
#include <string>
#include <vector>

using namespace std;

enum class Channel {
    Search,
    Social,
    Email,
    Display,
    Affiliate
};

enum class Segment {
    HighValue,
    Regular,
    New,
    Inactive
};

enum class AttributionModel {
    FirstTouch,
    LastTouch,
    Linear
};

struct Campaign {
    string id;
    string name;
    Channel channel;
    double spend;
    long long impressions;
    long long clicks;
    long long conversions;
    double revenue;
};

struct Customer {
    string id;
    int age;
    string location;
    int purchases;
    double lifetimeValue;
    int daysSincePurchase;
    double acquisitionCost;
};

struct Touchpoint {
    string customerId;
    string campaignId;
    int day;
    bool converted;
};

struct Metrics {
    string campaignId;
    double ctr;
    double conversionRate;
    double cpc;
    double cpa;
    double roas;
    double profit;
};

class MarketingAnalytics {
private:
    vector<Campaign> campaigns;
    vector<Customer> customers;
    vector<Touchpoint> touchpoints;

    static double divide(double numerator, double denominator) {
        return denominator == 0.0 ? 0.0 : numerator / denominator;
    }

    void validateCampaign(const Campaign& campaign) const {
        if (campaign.id.empty() || campaign.name.empty()) {
            throw invalid_argument("Campaign identifiers are required");
        }

        if (
            !isfinite(campaign.spend) ||
            !isfinite(campaign.revenue) ||
            campaign.spend < 0 ||
            campaign.revenue < 0
        ) {
            throw invalid_argument("Invalid financial values");
        }

        if (
            campaign.impressions < 0 ||
            campaign.clicks < 0 ||
            campaign.conversions < 0
        ) {
            throw invalid_argument("Negative campaign counts");
        }

        if (campaign.clicks > campaign.impressions) {
            throw invalid_argument("Clicks exceed impressions");
        }

        if (campaign.conversions > campaign.clicks) {
            throw invalid_argument("Conversions exceed clicks");
        }
    }

public:
    void addCampaign(const Campaign& campaign) {
        validateCampaign(campaign);

        auto duplicate = find_if(
            campaigns.begin(),
            campaigns.end(),
            [&](const Campaign& existing) {
                return existing.id == campaign.id;
            }
        );

        if (duplicate != campaigns.end()) {
            throw invalid_argument("Duplicate campaign identifier");
        }

        campaigns.push_back(campaign);
    }

    void addCustomer(const Customer& customer) {
        if (customer.id.empty()) {
            throw invalid_argument("Customer ID is required");
        }

        if (customer.age < 18 || customer.age > 120) {
            throw invalid_argument("Invalid customer age");
        }

        if (
            customer.purchases < 0 ||
            customer.lifetimeValue < 0 ||
            customer.daysSincePurchase < 0 ||
            customer.acquisitionCost < 0
        ) {
            throw invalid_argument("Invalid customer metrics");
        }

        auto duplicate = find_if(
            customers.begin(),
            customers.end(),
            [&](const Customer& existing) {
                return existing.id == customer.id;
            }
        );

        if (duplicate != customers.end()) {
            throw invalid_argument("Duplicate customer identifier");
        }

        customers.push_back(customer);
    }

    void addTouchpoint(const Touchpoint& touchpoint) {
        if (touchpoint.day < 0) {
            throw invalid_argument("Invalid touchpoint date");
        }

        bool customerExists = any_of(
            customers.begin(), customers.end(),
            [&](const Customer& customer) {
                return customer.id == touchpoint.customerId;
            }
        );

        bool campaignExists = any_of(
            campaigns.begin(), campaigns.end(),
            [&](const Campaign& campaign) {
                return campaign.id == touchpoint.campaignId;
            }
        );

        if (!customerExists || !campaignExists) {
            throw invalid_argument("Unknown customer or campaign");
        }

        if (touchpoint.converted) {
            bool alreadyConverted = any_of(
                touchpoints.begin(), touchpoints.end(),
                [&](const Touchpoint& existing) {
                    return existing.customerId == touchpoint.customerId
                        && existing.converted;
                }
            );

            if (alreadyConverted) {
                throw invalid_argument("Duplicate conversion event");
            }
        }

        touchpoints.push_back(touchpoint);
    }

    Metrics calculate(const Campaign& campaign) const {
        return {
            campaign.id,
            divide(campaign.clicks, campaign.impressions) * 100.0,
            divide(campaign.conversions, campaign.clicks) * 100.0,
            divide(campaign.spend, campaign.clicks),
            divide(campaign.spend, campaign.conversions),
            divide(campaign.revenue, campaign.spend),
            campaign.revenue - campaign.spend
        };
    }

    vector<Metrics> evaluateCampaigns() const {
        vector<Metrics> results;

        results.reserve(campaigns.size());

        for (const auto& campaign : campaigns) {
            results.push_back(calculate(campaign));
        }

        sort(
            results.begin(),
            results.end(),
            [](const Metrics& a, const Metrics& b) {
                if (a.roas != b.roas) {
                    return a.roas > b.roas;
                }
                return a.profit > b.profit;
            }
        );

        return results;
    }

    map<string, double> portfolioMetrics() const {
        double spend = 0;
        double revenue = 0;
        long long impressions = 0;
        long long clicks = 0;
        long long conversions = 0;

        for (const auto& campaign : campaigns) {
            spend += campaign.spend;
            revenue += campaign.revenue;
            impressions += campaign.impressions;
            clicks += campaign.clicks;
            conversions += campaign.conversions;
        }

        return {
            {"spend", spend},
            {"revenue", revenue},
            {"profit", revenue - spend},
            {"roas", divide(revenue, spend)},
            {"ctr", divide(clicks, impressions) * 100.0},
            {"conversion_rate", divide(conversions, clicks) * 100.0},
            {"blended_cac", divide(spend, conversions)}
        };
    }

    Segment classify(const Customer& customer) const {
        if (customer.daysSincePurchase > 180) {
            return Segment::Inactive;
        }

        if (customer.purchases == 0) {
            return Segment::New;
        }

        if (customer.lifetimeValue >= 50000) {
            return Segment::HighValue;
        }

        return Segment::Regular;
    }

    map<Segment, vector<string>> segmentCustomers() const {
        map<Segment, vector<string>> result;

        for (const auto& customer : customers) {
            result[classify(customer)].push_back(customer.id);
        }

        return result;
    }

    map<string, double> attribute(
        AttributionModel model
    ) const {
        map<string, double> result;
        map<string, vector<Touchpoint>> journeys;

        for (const auto& touchpoint : touchpoints) {
            journeys[touchpoint.customerId].push_back(touchpoint);
        }

        for (auto& [customerId, events] : journeys) {
            sort(
                events.begin(),
                events.end(),
                [](const Touchpoint& a, const Touchpoint& b) {
                    return a.day < b.day;
                }
            );

            auto conversion = find_if(
                events.begin(),
                events.end(),
                [](const Touchpoint& event) {
                    return event.converted;
                }
            );

            if (conversion == events.end()) {
                continue;
            }

            vector<Touchpoint> eligible;

            copy_if(
                events.begin(),
                conversion,
                back_inserter(eligible),
                [&](const Touchpoint& event) {
                    return !event.converted
                        && event.day <= conversion->day;
                }
            );

            if (eligible.empty()) {
                continue;
            }

            if (model == AttributionModel::FirstTouch) {
                result[eligible.front().campaignId] += 1.0;
            } else if (model == AttributionModel::LastTouch) {
                result[eligible.back().campaignId] += 1.0;
            } else {
                double credit = 1.0 / eligible.size();

                for (const auto& event : eligible) {
                    result[event.campaignId] += credit;
                }
            }
        }

        return result;
    }

    string recommendation(const Metrics& metric) const {
        if (metric.roas >= 4.0 && metric.conversionRate >= 3.0) {
            return "Scale";
        }

        if (metric.roas >= 2.0) {
            return "Maintain";
        }

        if (metric.roas >= 1.0) {
            return "Optimize";
        }

        return "Investigate";
    }

    static string segmentName(Segment segment) {
        switch (segment) {
            case Segment::HighValue: return "High Value";
            case Segment::Regular: return "Regular";
            case Segment::New: return "New";
            case Segment::Inactive: return "Inactive";
        }

        throw logic_error("Unknown segment");
    }

    void printReport() const {
        cout << fixed << setprecision(2);

        cout << "\nCAMPAIGN PERFORMANCE\n";
        cout << string(95, '-') << "\n";

        for (const auto& metric : evaluateCampaigns()) {
            cout
                << metric.campaignId
                << " | CTR: " << metric.ctr << "%"
                << " | CVR: " << metric.conversionRate << "%"
                << " | CPC: " << metric.cpc
                << " | CPA: " << metric.cpa
                << " | ROAS: " << metric.roas
                << " | Profit: " << metric.profit
                << " | " << recommendation(metric)
                << "\n";
        }

        cout << "\nPORTFOLIO METRICS\n";

        for (const auto& [name, value] : portfolioMetrics()) {
            cout << name << ": " << value << "\n";
        }

        cout << "\nCUSTOMER SEGMENTS\n";

        for (const auto& [segment, identifiers] : segmentCustomers()) {
            cout << segmentName(segment) << ": ";

            for (const auto& id : identifiers) {
                cout << id << " ";
            }

            cout << "\n";
        }

        cout << "\nLAST-TOUCH ATTRIBUTION\n";

        for (const auto& [campaign, credit] :
             attribute(AttributionModel::LastTouch)) {
            cout << campaign << ": " << credit << "\n";
        }

        cout << "\nLINEAR ATTRIBUTION\n";

        for (const auto& [campaign, credit] :
             attribute(AttributionModel::Linear)) {
            cout << campaign << ": " << credit << "\n";
        }
    }
};

int main() {
    try {
        MarketingAnalytics analytics;

        analytics.addCampaign({
            "C001", "Search Brand", Channel::Search,
            20000, 100000, 8000, 480, 120000
        });

        analytics.addCampaign({
            "C002", "Social Awareness", Channel::Social,
            30000, 300000, 6000, 180, 75000
        });

        analytics.addCampaign({
            "C003", "Email Retention", Channel::Email,
            5000, 50000, 7500, 900, 90000
        });

        analytics.addCampaign({
            "C004", "Display Retargeting", Channel::Display,
            15000, 200000, 5000, 250, 60000
        });

        analytics.addCampaign({
            "C005", "Affiliate Growth", Channel::Affiliate,
            12000, 80000, 4000, 320, 72000
        });

        analytics.addCustomer({
            "U001", 28, "Delhi", 8, 75000, 10, 1500
        });

        analytics.addCustomer({
            "U002", 35, "Mumbai", 3, 18000, 30, 2200
        });

        analytics.addCustomer({
            "U003", 22, "Lucknow", 0, 0, 0, 0
        });

        analytics.addCustomer({
            "U004", 45, "Pune", 12, 95000, 210, 1200
        });

        analytics.addCustomer({
            "U005", 31, "Delhi", 2, 12000, 45, 1800
        });

        analytics.addTouchpoint({"U001", "C001", 1, false});
        analytics.addTouchpoint({"U001", "C002", 3, false});
        analytics.addTouchpoint({"U001", "C003", 5, true});

        analytics.addTouchpoint({"U002", "C002", 2, false});
        analytics.addTouchpoint({"U002", "C004", 4, true});

        analytics.addTouchpoint({"U003", "C001", 6, false});
        analytics.addTouchpoint({"U003", "C005", 7, true});

        analytics.printReport();

        const auto portfolio = analytics.portfolioMetrics();

        if (abs(portfolio.at("spend") - 82000.0) > 0.001) {
            throw runtime_error("Portfolio spend assertion failed");
        }

        cout << "\nValidation assertions passed.\n";

        try {
            analytics.addCampaign({
                "C001", "Duplicate", Channel::Search,
                100, 1000, 100, 10, 500
            });
        } catch (const invalid_argument& error) {
            cout << "Expected validation: " << error.what() << "\n";
        }

    } catch (const exception& error) {
        cerr << "Marketing analytics failure: "
             << error.what() << "\n";

        return 1;
    }

    return 0;
}
