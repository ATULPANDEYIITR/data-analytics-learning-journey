#include <algorithm>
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

enum class Segment {
    Champions,
    Loyal,
    PotentialLoyalists,
    NewCustomers,
    AtRisk,
    CannotLose,
    Hibernating,
    Promising,
    NeedsAttention
};

enum class ChurnLevel {
    Low,
    Medium,
    High
};

string segmentName(Segment segment) {
    switch (segment) {
        case Segment::Champions: return "Champions";
        case Segment::Loyal: return "Loyal Customers";
        case Segment::PotentialLoyalists: return "Potential Loyalists";
        case Segment::NewCustomers: return "New Customers";
        case Segment::AtRisk: return "At Risk";
        case Segment::CannotLose: return "Cannot Lose Them";
        case Segment::Hibernating: return "Hibernating";
        case Segment::Promising: return "Promising";
        case Segment::NeedsAttention: return "Needs Attention";
    }

    throw logic_error("Unknown segment.");
}

string churnName(ChurnLevel level) {
    switch (level) {
        case ChurnLevel::Low: return "Low";
        case ChurnLevel::Medium: return "Medium";
        case ChurnLevel::High: return "High";
    }

    throw logic_error("Unknown churn level.");
}

struct Customer {
    string id;
    string name;
    int acquisitionDay;
    double acquisitionCost;
};

struct Transaction {
    string id;
    string customerId;
    int day;
    double revenue;
    double productCost;
    double serviceCost;

    double totalCost() const {
        return productCost + serviceCost;
    }
};

struct RFM {
    string customerId;
    int recency;
    int frequency;
    double monetary;
    int rScore;
    int fScore;
    int mScore;
    int combinedScore;
    Segment segment;
};

struct CustomerProfitability {
    string customerId;
    double revenue;
    double costs;
    double grossProfit;
    double acquisitionCost;
    double netProfit;
    double profitMargin;
    double clv;
    double churnProbability;
    ChurnLevel churnLevel;
};

struct GovernancePolicy {
    int inactivityDays = 90;
    int forecastYears = 5;
    double annualDiscountRate = 0.10;
};

class CustomerRepository {
private:
    unordered_map<string, Customer> customers;
    unordered_map<string, vector<Transaction>> transactions;
    set<string> transactionIds;

public:
    void addCustomer(const Customer& customer) {
        if (customer.id.empty() || customer.name.empty()) {
            throw invalid_argument("Customer identity is required.");
        }

        if (
            !isfinite(customer.acquisitionCost) ||
            customer.acquisitionCost < 0
        ) {
            throw invalid_argument("Invalid acquisition cost.");
        }

        if (customer.acquisitionDay < 0) {
            throw invalid_argument("Invalid acquisition date.");
        }

        if (customers.count(customer.id)) {
            throw invalid_argument("Duplicate customer ID.");
        }

        customers.emplace(customer.id, customer);
        transactions.emplace(customer.id, vector<Transaction>{});
    }

    void addTransaction(
        const Transaction& transaction,
        int analysisDay
    ) {
        auto customer = customers.find(transaction.customerId);

        if (customer == customers.end()) {
            throw invalid_argument("Unknown customer.");
        }

        if (transaction.id.empty()) {
            throw invalid_argument("Transaction ID is required.");
        }

        if (transactionIds.count(transaction.id)) {
            throw invalid_argument("Duplicate transaction ID.");
        }

        if (
            transaction.day < customer->second.acquisitionDay ||
            transaction.day > analysisDay
        ) {
            throw invalid_argument("Transaction date is invalid.");
        }

        if (
            !isfinite(transaction.revenue) ||
            !isfinite(transaction.productCost) ||
            !isfinite(transaction.serviceCost) ||
            transaction.revenue < 0 ||
            transaction.productCost < 0 ||
            transaction.serviceCost < 0
        ) {
            throw invalid_argument("Invalid financial transaction.");
        }

        transactionIds.insert(transaction.id);

        transactions[transaction.customerId].push_back(transaction);
    }

    const unordered_map<string, Customer>& getCustomers() const {
        return customers;
    }

    const vector<Transaction>& getTransactions(
        const string& customerId
    ) const {
        auto it = transactions.find(customerId);

        if (it == transactions.end()) {
            throw invalid_argument("Unknown customer.");
        }

        return it->second;
    }

    size_t transactionCount() const {
        return transactionIds.size();
    }
};

class CustomerGovernanceEngine {
private:
    const CustomerRepository& repository;
    GovernancePolicy policy;
    int analysisDay;

    static int score(
        vector<double> values,
        double target,
        bool reverse = false
    ) {
        sort(values.begin(), values.end());

        values.erase(
            unique(values.begin(), values.end()),
            values.end()
        );

        if (values.size() <= 1) {
            return 3;
        }

        auto position = lower_bound(
            values.begin(),
            values.end(),
            target
        );

        if (position == values.end() || *position != target) {
            throw logic_error("Scoring value not found.");
        }

        int index = static_cast<int>(
            distance(values.begin(), position)
        );

        if (reverse) {
            index = static_cast<int>(values.size()) - 1 - index;
        }

        return max(
            1,
            min(
                5,
                1 + index * 5 / static_cast<int>(values.size())
            )
        );
    }

    Segment classify(
        int recency,
        int frequency,
        int rScore,
        int fScore,
        int mScore
    ) const {
        if (recency > policy.inactivityDays) {
            return Segment::Hibernating;
        }

        if (rScore >= 4 && fScore >= 4 && mScore >= 4) {
            return Segment::Champions;
        }

        if (rScore <= 2 && fScore >= 4 && mScore >= 4) {
            return Segment::CannotLose;
        }

        if (rScore <= 2 && fScore >= 3) {
            return Segment::AtRisk;
        }

        if (rScore >= 3 && fScore >= 4) {
            return Segment::Loyal;
        }

        if (recency <= 30 && frequency == 1) {
            return Segment::NewCustomers;
        }

        if (rScore >= 3 && fScore >= 2) {
            return Segment::PotentialLoyalists;
        }

        if (rScore >= 3) {
            return Segment::Promising;
        }

        return Segment::NeedsAttention;
    }

public:
    CustomerGovernanceEngine(
        const CustomerRepository& repo,
        GovernancePolicy governancePolicy,
        int currentDay
    )
        : repository(repo),
          policy(governancePolicy),
          analysisDay(currentDay) {

        if (policy.inactivityDays <= 0) {
            throw invalid_argument("Invalid inactivity threshold.");
        }

        if (policy.forecastYears <= 0 ||
            policy.forecastYears > 50) {
            throw invalid_argument("Invalid CLV horizon.");
        }

        if (
            !isfinite(policy.annualDiscountRate) ||
            policy.annualDiscountRate < 0
        ) {
            throw invalid_argument("Invalid discount rate.");
        }
    }

    map<string, RFM> calculateRFM() const {
        struct RawMetrics {
            string id;
            int recency;
            int frequency;
            double monetary;
        };

        vector<RawMetrics> raw;

        vector<double> recencies;
        vector<double> frequencies;
        vector<double> monetaryValues;

        for (const auto& [id, customer] :
             repository.getCustomers()) {

            const auto& records = repository.getTransactions(id);

            int recency = policy.inactivityDays + 1;
            double monetary = 0;

            if (!records.empty()) {
                int lastPurchase = max_element(
                    records.begin(),
                    records.end(),
                    [](const Transaction& a, const Transaction& b) {
                        return a.day < b.day;
                    }
                )->day;

                recency = analysisDay - lastPurchase;
            }

            for (const auto& transaction : records) {
                monetary += transaction.revenue;
            }

            raw.push_back({
                id,
                recency,
                static_cast<int>(records.size()),
                monetary
            });

            recencies.push_back(recency);
            frequencies.push_back(records.size());
            monetaryValues.push_back(monetary);
        }

        map<string, RFM> results;

        for (const auto& item : raw) {
            int rs = score(recencies, item.recency, true);
            int fs = score(frequencies, item.frequency);
            int ms = score(monetaryValues, item.monetary);

            results.emplace(
                item.id,
                RFM{
                    item.id,
                    item.recency,
                    item.frequency,
                    item.monetary,
                    rs,
                    fs,
                    ms,
                    rs * 100 + fs * 10 + ms,
                    classify(
                        item.recency,
                        item.frequency,
                        rs,
                        fs,
                        ms
                    )
                }
            );
        }

        return results;
    }

    double calculateChurn(const string& customerId) const {
        const auto& records =
            repository.getTransactions(customerId);

        if (records.empty()) {
            return 0.95;
        }

        int lastPurchase = max_element(
            records.begin(),
            records.end(),
            [](const Transaction& a, const Transaction& b) {
                return a.day < b.day;
            }
        )->day;

        int recency = analysisDay - lastPurchase;

        double inactivity = min(
            0.70,
            static_cast<double>(recency) /
                (policy.inactivityDays * 2.0)
        );

        double frequency = records.size() == 1 ? 0.20 :
                           records.size() == 2 ? 0.10 : 0.0;

        return min(0.99, 0.10 + inactivity + frequency);
    }

    ChurnLevel determineChurnLevel(double probability) const {
        if (probability >= 0.70) {
            return ChurnLevel::High;
        }

        if (probability >= 0.40) {
            return ChurnLevel::Medium;
        }

        return ChurnLevel::Low;
    }

    double calculateCLV(
        const string& customerId,
        double annualMargin,
        double retentionRate
    ) const {
        repository.getCustomers().at(customerId);

        if (!isfinite(annualMargin) || annualMargin < 0) {
            throw invalid_argument("Invalid annual margin.");
        }

        if (
            !isfinite(retentionRate) ||
            retentionRate < 0 ||
            retentionRate > 1
        ) {
            throw invalid_argument("Invalid retention rate.");
        }

        double survival = 1.0;
        double value = 0.0;

        for (int year = 1; year <= policy.forecastYears; ++year) {
            survival *= retentionRate;

            double discount = pow(
                1.0 + policy.annualDiscountRate,
                year
            );

            value += annualMargin * survival / discount;
        }

        return value;
    }

    CustomerProfitability calculateProfitability(
        const string& customerId
    ) const {
        const auto& customer =
            repository.getCustomers().at(customerId);

        const auto& records =
            repository.getTransactions(customerId);

        double revenue = 0;
        double costs = 0;

        for (const auto& transaction : records) {
            revenue += transaction.revenue;
            costs += transaction.totalCost();
        }

        double grossProfit = revenue - costs;
        double netProfit = grossProfit - customer.acquisitionCost;

        double margin = revenue > 0
            ? grossProfit / revenue * 100
            : 0;

        int elapsedDays = max(
            1,
            analysisDay - customer.acquisitionDay
        );

        double annualMargin = max(
            0.0,
            grossProfit / (elapsedDays / 365.0)
        );

        double churn = calculateChurn(customerId);

        double retention = max(
            0.05,
            min(0.95, 1.0 - churn / 2.0)
        );

        return {
            customerId,
            revenue,
            costs,
            grossProfit,
            customer.acquisitionCost,
            netProfit,
            margin,
            calculateCLV(
                customerId,
                annualMargin,
                retention
            ),
            churn,
            determineChurnLevel(churn)
        };
    }

    vector<CustomerProfitability> generateProfitabilityReport() const {
        vector<CustomerProfitability> results;

        results.reserve(repository.getCustomers().size());

        for (const auto& [id, customer] :
             repository.getCustomers()) {
            results.push_back(calculateProfitability(id));
        }

        sort(
            results.begin(),
            results.end(),
            [](const CustomerProfitability& a,
               const CustomerProfitability& b) {
                return a.netProfit > b.netProfit;
            }
        );

        return results;
    }

    void printReport() const {
        auto rfm = calculateRFM();
        auto profitability = generateProfitabilityReport();

        map<string, int> segmentCounts;

        double totalRevenue = 0;
        double totalProfit = 0;
        double totalCLV = 0;

        cout << "\nCUSTOMER ANALYTICS GOVERNANCE REPORT\n";
        cout << string(85, '=') << '\n';

        cout << left
             << setw(10) << "Customer"
             << setw(14) << "Segment"
             << setw(10) << "Recency"
             << setw(10) << "Frequency"
             << setw(12) << "Revenue"
             << setw(12) << "Profit"
             << setw(12) << "CLV"
             << '\n';

        for (const auto& customer : profitability) {
            const auto& metrics = rfm.at(customer.customerId);

            segmentCounts[segmentName(metrics.segment)]++;

            totalRevenue += customer.revenue;
            totalProfit += customer.netProfit;
            totalCLV += customer.clv;

            cout << left
                 << setw(10) << customer.customerId
                 << setw(14) << segmentName(metrics.segment)
                 << setw(10) << metrics.recency
                 << setw(10) << metrics.frequency
                 << setw(12) << fixed << setprecision(2)
                 << customer.revenue
                 << setw(12) << customer.netProfit
                 << setw(12) << customer.clv
                 << '\n';
        }

        cout << "\nSEGMENT DISTRIBUTION\n";

        for (const auto& [segment, count] : segmentCounts) {
            cout << segment << ": " << count << '\n';
        }

        cout << "\nFINANCIAL INDICATORS\n";
        cout << "Revenue: " << totalRevenue << '\n';
        cout << "Net profit: " << totalProfit << '\n';
        cout << "Projected CLV: " << totalCLV << '\n';

        cout << "\nHIGH CHURN CUSTOMERS\n";

        for (const auto& customer : profitability) {
            if (customer.churnLevel == ChurnLevel::High) {
                cout << customer.customerId
                     << " | Probability: "
                     << customer.churnProbability
                     << '\n';
            }
        }
    }
};

CustomerRepository createSampleRepository() {
    CustomerRepository repository;

    vector<Customer> customers = {
        {"C001", "Alpha", 10, 100},
        {"C002", "Beta", 74, 150},
        {"C003", "Gamma", 171, 80},
        {"C004", "Delta", 370, 120},
        {"C005", "Epsilon", 547, 90},
        {"C006", "Zeta", 609, 75},
        {"C007", "Eta", 639, 60}
    };

    for (const auto& customer : customers) {
        repository.addCustomer(customer);
    }

    vector<Transaction> transactions = {
        {"T001", "C001", 645, 1200, 600, 80},
        {"T002", "C001", 676, 1500, 700, 100},
        {"T003", "C001", 697, 1800, 850, 120},
        {"T004", "C002", 681, 900, 400, 50},
        {"T005", "C002", 698, 1100, 500, 60},
        {"T006", "C003", 523, 700, 350, 40},
        {"T007", "C003", 558, 800, 400, 50},
        {"T008", "C004", 686, 500, 200, 30},
        {"T009", "C005", 701, 600, 250, 40},
        {"T010", "C006", 650, 450, 180, 25}
    };

    for (const auto& transaction : transactions) {
        repository.addTransaction(transaction, 704);
    }

    return repository;
}

int main() {
    try {
        const int analysisDay = 704;

        GovernancePolicy policy;
        policy.inactivityDays = 90;
        policy.forecastYears = 5;
        policy.annualDiscountRate = 0.10;

        CustomerRepository repository = createSampleRepository();

        CustomerGovernanceEngine engine(
            repository,
            policy,
            analysisDay
        );

        if (repository.getCustomers().size() != 7) {
            throw runtime_error("Customer count validation failed.");
        }

        if (repository.transactionCount() != 10) {
            throw runtime_error("Transaction count validation failed.");
        }

        auto report = engine.generateProfitabilityReport();

        double revenue = accumulate(
            report.begin(),
            report.end(),
            0.0,
            [](double total, const CustomerProfitability& item) {
                return total + item.revenue;
            }
        );

        if (abs(revenue - 9550.0) > 0.001) {
            throw runtime_error("Revenue reconciliation failed.");
        }

        engine.printReport();

        cout << "\nValidation completed successfully.\n";

    } catch (const exception& error) {
        cerr << "Analytics failure: "
             << error.what() << '\n';

        return 1;
    }

    return 0;
}
