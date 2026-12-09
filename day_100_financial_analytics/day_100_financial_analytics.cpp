#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <map>
#include <set>
#include <stdexcept>
#include <string>
#include <vector>
#include <numeric>
#include <sstream>

using namespace std;

/*
 * Financial Analytics and Governance Engine
 *
 * Standard: C++17
 *
 * Monetary values are stored as integer cents to avoid
 * floating-point rounding errors in financial calculations.
 */

using Money = long long;

enum class TransactionType {
    Revenue,
    COGS,
    OperatingExpense,
    CashInflow,
    CashOutflow
};

enum class KpiType {
    Revenue,
    COGS,
    GrossProfit,
    OperatingExpense,
    OperatingProfit
};

struct Transaction {
    string id;
    string period;
    TransactionType type;
    Money amount;
    string department;
};

struct Budget {
    string period;
    Money revenue;
    Money cogs;
    Money operatingExpense;
};

struct VarianceResult {
    Money actual;
    Money budget;
    Money difference;
    double percentage;
    bool favorable;
};

struct FinancialReport {
    string period;
    Money revenue = 0;
    Money cogs = 0;
    Money grossProfit = 0;
    Money operatingExpense = 0;
    Money operatingProfit = 0;
    Money cashInflow = 0;
    Money cashOutflow = 0;
    Money netCashFlow = 0;
    double grossMargin = 0;
    double operatingMargin = 0;
    double netMargin = 0;
    size_t transactionCount = 0;
};

class FinancialException : public runtime_error {
public:
    explicit FinancialException(const string& message)
        : runtime_error(message) {}
};

class FinancialAnalytics {
private:
    map<string, Transaction> transactions;
    map<string, Budget> budgets;
    set<string> closedPeriods;

    static constexpr Money MAX_AMOUNT = 100000000000000LL;

    static void validatePeriod(const string& period) {
        if (period.size() != 7 ||
            period[4] != '-' ||
            !all_of(period.begin(), period.begin() + 4, ::isdigit) ||
            !all_of(period.begin() + 5, period.end(), ::isdigit)) {
            throw FinancialException("Invalid period. Use YYYY-MM.");
        }

        int month = stoi(period.substr(5, 2));

        if (month < 1 || month > 12) {
            throw FinancialException("Invalid month.");
        }
    }

    static void validateMoney(Money amount) {
        if (amount <= 0 || amount > MAX_AMOUNT) {
            throw FinancialException("Invalid monetary amount.");
        }
    }

    static double calculatePercentage(Money numerator, Money denominator) {
        if (denominator == 0) return 0.0;

        return round(
            (static_cast<double>(numerator) /
             static_cast<double>(denominator)) * 10000.0
        ) / 100.0;
    }

    static Money safeAdd(Money a, Money b) {
        if (b > 0 && a > MAX_AMOUNT - b) {
            throw FinancialException("Financial total overflow.");
        }

        return a + b;
    }

    static string typeName(TransactionType type) {
        switch (type) {
            case TransactionType::Revenue: return "Revenue";
            case TransactionType::COGS: return "COGS";
            case TransactionType::OperatingExpense: return "Operating Expense";
            case TransactionType::CashInflow: return "Cash Inflow";
            case TransactionType::CashOutflow: return "Cash Outflow";
        }

        throw FinancialException("Unknown transaction category.");
    }

    static string formatMoney(Money value) {
        ostringstream out;
        out << fixed << setprecision(2)
            << static_cast<double>(value) / 100.0;
        return out.str();
    }

public:
    void addTransaction(const Transaction& transaction) {
        validatePeriod(transaction.period);
        validateMoney(transaction.amount);

        if (transaction.id.empty() || transaction.department.empty()) {
            throw FinancialException("Transaction ID and department required.");
        }

        if (closedPeriods.count(transaction.period)) {
            throw FinancialException("Cannot modify a closed period.");
        }

        if (transactions.count(transaction.id)) {
            throw FinancialException("Duplicate transaction ID.");
        }

        transactions.emplace(transaction.id, transaction);
    }

    void addBatch(const vector<Transaction>& batch) {
        set<string> identifiers;

        // Validate the entire batch before modifying persistent state.
        for (const auto& transaction : batch) {
            validatePeriod(transaction.period);
            validateMoney(transaction.amount);

            if (transaction.id.empty() || transaction.department.empty()) {
                throw FinancialException("Invalid batch transaction.");
            }

            if (identifiers.count(transaction.id) ||
                transactions.count(transaction.id)) {
                throw FinancialException("Duplicate transaction in batch.");
            }

            if (closedPeriods.count(transaction.period)) {
                throw FinancialException("Batch includes closed period.");
            }

            identifiers.insert(transaction.id);
        }

        for (const auto& transaction : batch) {
            transactions.emplace(transaction.id, transaction);
        }
    }

    void addBudget(const Budget& budget) {
        validatePeriod(budget.period);

        if (budget.revenue < 0 ||
            budget.cogs < 0 ||
            budget.operatingExpense < 0) {
            throw FinancialException("Budget values cannot be negative.");
        }

        if (closedPeriods.count(budget.period)) {
            throw FinancialException("Period is already closed.");
        }

        if (budgets.count(budget.period)) {
            throw FinancialException("Duplicate budget.");
        }

        budgets.emplace(budget.period, budget);
    }

    FinancialReport calculate(const string& period) const {
        validatePeriod(period);

        FinancialReport report;
        report.period = period;

        map<string, pair<Money, Money>> departments;

        for (const auto& entry : transactions) {
            const Transaction& transaction = entry.second;

            if (transaction.period != period) continue;

            ++report.transactionCount;

            switch (transaction.type) {
                case TransactionType::Revenue:
                    report.revenue = safeAdd(
                        report.revenue, transaction.amount
                    );
                    departments[transaction.department].first = safeAdd(
                        departments[transaction.department].first,
                        transaction.amount
                    );
                    break;

                case TransactionType::COGS:
                    report.cogs = safeAdd(
                        report.cogs, transaction.amount
                    );
                    departments[transaction.department].second = safeAdd(
                        departments[transaction.department].second,
                        transaction.amount
                    );
                    break;

                case TransactionType::OperatingExpense:
                    report.operatingExpense = safeAdd(
                        report.operatingExpense, transaction.amount
                    );
                    break;

                case TransactionType::CashInflow:
                    report.cashInflow = safeAdd(
                        report.cashInflow, transaction.amount
                    );
                    break;

                case TransactionType::CashOutflow:
                    report.cashOutflow = safeAdd(
                        report.cashOutflow, transaction.amount
                    );
                    break;
            }
        }

        report.grossProfit = report.revenue - report.cogs;

        report.operatingProfit =
            report.grossProfit - report.operatingExpense;

        report.netCashFlow =
            report.cashInflow - report.cashOutflow;

        report.grossMargin = calculatePercentage(
            report.grossProfit, report.revenue
        );

        report.operatingMargin = calculatePercentage(
            report.operatingProfit, report.revenue
        );

        // This is an operating-profit proxy, not statutory net margin.
        report.netMargin = report.operatingMargin;

        return report;
    }

    VarianceResult evaluateVariance(
        Money actual,
        Money planned,
        bool higherIsBetter
    ) const {
        Money difference = actual - planned;

        double variancePercentage = planned == 0
            ? 0.0
            : calculatePercentage(difference, llabs(planned));

        return {
            actual,
            planned,
            difference,
            variancePercentage,
            higherIsBetter ? difference >= 0 : difference <= 0
        };
    }

    map<string, VarianceResult> analyzeBudget(
        const string& period
    ) const {
        auto it = budgets.find(period);

        if (it == budgets.end()) {
            throw FinancialException("Budget not found.");
        }

        const Budget& budget = it->second;
        const FinancialReport actual = calculate(period);

        map<string, VarianceResult> results;

        results["Revenue"] = evaluateVariance(
            actual.revenue, budget.revenue, true
        );

        results["COGS"] = evaluateVariance(
            actual.cogs, budget.cogs, false
        );

        results["Gross Profit"] = evaluateVariance(
            actual.grossProfit,
            budget.revenue - budget.cogs,
            true
        );

        results["Operating Expenses"] = evaluateVariance(
            actual.operatingExpense,
            budget.operatingExpense,
            false
        );

        results["Operating Profit"] = evaluateVariance(
            actual.operatingProfit,
            budget.revenue - budget.cogs - budget.operatingExpense,
            true
        );

        return results;
    }

    map<string, FinancialReport> departmentReports(
        const string& period
    ) const {
        validatePeriod(period);

        map<string, FinancialReport> results;

        for (const auto& entry : transactions) {
            const Transaction& transaction = entry.second;

            if (transaction.period != period) continue;

            auto& report = results[transaction.department];
            report.period = period;

            switch (transaction.type) {
                case TransactionType::Revenue:
                    report.revenue = safeAdd(
                        report.revenue, transaction.amount
                    );
                    break;

                case TransactionType::COGS:
                    report.cogs = safeAdd(
                        report.cogs, transaction.amount
                    );
                    break;

                case TransactionType::OperatingExpense:
                    report.operatingExpense = safeAdd(
                        report.operatingExpense, transaction.amount
                    );
                    break;

                case TransactionType::CashInflow:
                    report.cashInflow = safeAdd(
                        report.cashInflow, transaction.amount
                    );
                    break;

                case TransactionType::CashOutflow:
                    report.cashOutflow = safeAdd(
                        report.cashOutflow, transaction.amount
                    );
                    break;
            }
        }

        for (auto& entry : results) {
            auto& report = entry.second;

            report.grossProfit = report.revenue - report.cogs;
            report.operatingProfit =
                report.grossProfit - report.operatingExpense;

            report.netCashFlow =
                report.cashInflow - report.cashOutflow;

            report.grossMargin = calculatePercentage(
                report.grossProfit, report.revenue
            );

            report.operatingMargin = calculatePercentage(
                report.operatingProfit, report.revenue
            );
        }

        return results;
    }

    void closePeriod(const string& period) {
        validatePeriod(period);

        if (!budgets.count(period)) {
            throw FinancialException("Budget required before closing.");
        }

        if (closedPeriods.count(period)) {
            throw FinancialException("Period already closed.");
        }

        // Verify that calculations can complete before locking the period.
        calculate(period);
        analyzeBudget(period);

        closedPeriods.insert(period);
    }

    bool isClosed(const string& period) const {
        return closedPeriods.count(period) > 0;
    }

    void printReport(const string& period) const {
        const FinancialReport report = calculate(period);

        cout << "\nFINANCIAL PERFORMANCE: " << period << "\n";
        cout << string(55, '=') << "\n";

        cout << fixed << setprecision(2);

        cout << "Revenue:             "
             << formatMoney(report.revenue) << "\n";

        cout << "COGS:                "
             << formatMoney(report.cogs) << "\n";

        cout << "Gross Profit:        "
             << formatMoney(report.grossProfit) << "\n";

        cout << "Gross Margin:        "
             << report.grossMargin << "%\n";

        cout << "Operating Expenses:  "
             << formatMoney(report.operatingExpense) << "\n";

        cout << "Operating Profit:    "
             << formatMoney(report.operatingProfit) << "\n";

        cout << "Operating Margin:    "
             << report.operatingMargin << "%\n";

        cout << "Cash Inflow:         "
             << formatMoney(report.cashInflow) << "\n";

        cout << "Cash Outflow:        "
             << formatMoney(report.cashOutflow) << "\n";

        cout << "Net Cash Flow:       "
             << formatMoney(report.netCashFlow) << "\n";

        cout << "\nBUDGET VARIANCE\n";

        for (const auto& entry : analyzeBudget(period)) {
            const auto& variance = entry.second;

            cout << left << setw(23) << entry.first
                 << " Difference: "
                 << formatMoney(variance.difference)
                 << " | "
                 << (variance.favorable
                     ? "FAVORABLE"
                     : "UNFAVORABLE")
                 << "\n";
        }

        cout << "\nDEPARTMENT PERFORMANCE\n";

        for (const auto& entry : departmentReports(period)) {
            cout << entry.first
                 << " | Revenue: "
                 << formatMoney(entry.second.revenue)
                 << " | Operating Profit: "
                 << formatMoney(entry.second.operatingProfit)
                 << "\n";
        }
    }
};

int main() {
    try {
        FinancialAnalytics engine;

        const string period = "2026-12";

        vector<Transaction> transactions = {
            {"TX001", period, TransactionType::Revenue,
             50000000, "Sales"},

            {"TX002", period, TransactionType::Revenue,
             30000000, "Sales"},

            {"TX003", period, TransactionType::COGS,
             32000000, "Operations"},

            {"TX004", period, TransactionType::OperatingExpense,
             11000000, "Administration"},

            {"TX005", period, TransactionType::CashInflow,
             65000000, "Treasury"},

            {"TX006", period, TransactionType::CashOutflow,
             39000000, "Treasury"}
        };

        engine.addBudget({
            period,
            85000000,
            34000000,
            12000000
        });

        engine.addBatch(transactions);

        engine.printReport(period);

        cout << "\nPERIOD CLOSING\n";

        engine.closePeriod(period);

        cout << "Period closed: "
             << (engine.isClosed(period) ? "YES" : "NO")
             << "\n";

        try {
            engine.addTransaction({
                "TX007",
                period,
                TransactionType::Revenue,
                1000000,
                "Sales"
            });
        } catch (const FinancialException& error) {
            cout << "Expected rejection: "
                 << error.what() << "\n";
        }

        // Financial calculation assertions.
        const FinancialReport report = engine.calculate(period);

        if (report.revenue != 80000000 ||
            report.grossProfit != 48000000 ||
            report.operatingProfit != 37000000 ||
            report.netCashFlow != 26000000) {
            throw FinancialException("Financial validation failed.");
        }

        cout << "\nAll financial calculations validated.\n";

        return 0;

    } catch (const exception& error) {
        cerr << "ERROR: " << error.what() << "\n";
        return 1;
    }
}
