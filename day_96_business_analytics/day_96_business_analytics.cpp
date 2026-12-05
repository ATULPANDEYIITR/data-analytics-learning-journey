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

/*
 * Business Analytics and KPI Governance Engine.
 *
 * C++17 implementation of:
 * - Business problem measurement.
 * - KPI calculation.
 * - Targets and benchmarks.
 * - Dimension-based aggregation.
 * - Business driver identification.
 * - Period comparisons.
 * - Merge-free, deterministic performance evaluation.
 */

namespace business {

// -------------------------------------------------------
// 1. DOMAIN TYPES
// -------------------------------------------------------

enum class MetricCategory {
    Financial,
    Customer,
    Marketing,
    Operational
};

enum class Direction {
    Higher,
    Lower
};

enum class Status {
    AboveTarget,
    OnTarget,
    BelowTarget,
    NoData
};

struct Dimensions {
    std::string region;
    std::string product;
    std::string channel;
    std::string period;
};

struct BusinessRecord {
    int id;
    Dimensions dimensions;

    double revenue;
    double cost;

    int orders;
    int visitors;

    int customers;
    int returningCustomers;

    double marketingSpend;

    int unitsSold;
    int unitsReturned;
};

struct KPI {
    std::string name;
    MetricCategory category;
    double target;
    Direction direction;
    double tolerance;
};

struct KPIResult {
    std::string name;
    double actual;
    double target;
    double variance;
    Status status;
};

struct Metrics {
    double revenue = 0;
    double cost = 0;
    double grossProfit = 0;

    double profitMargin = 0;
    double conversionRate = 0;
    double averageOrderValue = 0;
    double customerRetention = 0;
    double returnRate = 0;
    double marketingROI = 0;

    bool hasRevenue = false;
    bool hasVisitors = false;
    bool hasOrders = false;
    bool hasCustomers = false;
    bool hasUnits = false;
    bool hasMarketingSpend = false;
};

// -------------------------------------------------------
// 2. VALIDATION
// -------------------------------------------------------

void validateRecord(const BusinessRecord& record) {

    if (record.id <= 0) {
        throw std::invalid_argument(
            "Record ID must be positive."
        );
    }

    const auto& d = record.dimensions;

    if (
        d.region.empty() ||
        d.product.empty() ||
        d.channel.empty() ||
        d.period.empty()
    ) {
        throw std::invalid_argument(
            "Business dimensions cannot be empty."
        );
    }

    if (
        !std::isfinite(record.revenue) ||
        !std::isfinite(record.cost) ||
        !std::isfinite(record.marketingSpend) ||
        record.revenue < 0 ||
        record.cost < 0 ||
        record.marketingSpend < 0
    ) {
        throw std::invalid_argument(
            "Invalid monetary value."
        );
    }

    if (
        record.orders < 0 ||
        record.visitors < 0 ||
        record.customers < 0 ||
        record.returningCustomers < 0 ||
        record.unitsSold < 0 ||
        record.unitsReturned < 0
    ) {
        throw std::invalid_argument(
            "Count values cannot be negative."
        );
    }

    if (record.orders > record.visitors) {
        throw std::invalid_argument(
            "Orders exceed visitors."
        );
    }

    if (record.returningCustomers > record.customers) {
        throw std::invalid_argument(
            "Returning customers exceed customers."
        );
    }

    if (record.unitsReturned > record.unitsSold) {
        throw std::invalid_argument(
            "Returned units exceed sold units."
        );
    }

    if (record.revenue > 0 && record.orders == 0) {
        throw std::invalid_argument(
            "Revenue requires an order."
        );
    }
}

// -------------------------------------------------------
// 3. METRIC ENGINE
// -------------------------------------------------------

class MetricEngine {

public:

    static Metrics calculate(
        const std::vector<BusinessRecord>& records
    ) {

        if (records.empty()) {
            throw std::invalid_argument(
                "Cannot analyze an empty dataset."
            );
        }

        Metrics result;

        long long orders = 0;
        long long visitors = 0;
        long long customers = 0;
        long long returning = 0;
        long long sold = 0;
        long long returned = 0;

        double marketingSpend = 0;

        for (const auto& record : records) {
            validateRecord(record);

            result.revenue += record.revenue;
            result.cost += record.cost;

            orders += record.orders;
            visitors += record.visitors;

            customers += record.customers;
            returning += record.returningCustomers;

            sold += record.unitsSold;
            returned += record.unitsReturned;

            marketingSpend += record.marketingSpend;
        }

        result.grossProfit =
            result.revenue - result.cost;

        result.hasRevenue = result.revenue > 0;
        result.hasVisitors = visitors > 0;
        result.hasOrders = orders > 0;
        result.hasCustomers = customers > 0;
        result.hasUnits = sold > 0;
        result.hasMarketingSpend = marketingSpend > 0;

        if (result.hasRevenue) {
            result.profitMargin =
                result.grossProfit / result.revenue * 100;
        }

        if (result.hasVisitors) {
            result.conversionRate =
                static_cast<double>(orders)
                / visitors * 100;
        }

        if (result.hasOrders) {
            result.averageOrderValue =
                result.revenue / orders;
        }

        if (result.hasCustomers) {
            result.customerRetention =
                static_cast<double>(returning)
                / customers * 100;
        }

        if (result.hasUnits) {
            result.returnRate =
                static_cast<double>(returned)
                / sold * 100;
        }

        if (result.hasMarketingSpend) {
            result.marketingROI =
                (
                    result.grossProfit - marketingSpend
                ) / marketingSpend * 100;
        }

        return result;
    }
};

// -------------------------------------------------------
// 4. KPI POLICY ENGINE
// -------------------------------------------------------

class KPIEngine {

private:

    static Status evaluateHigher(
        double actual,
        double target,
        double tolerance
    ) {
        if (actual > target + tolerance) {
            return Status::AboveTarget;
        }

        if (actual >= target - tolerance) {
            return Status::OnTarget;
        }

        return Status::BelowTarget;
    }

    static Status evaluateLower(
        double actual,
        double target,
        double tolerance
    ) {
        if (actual < target - tolerance) {
            return Status::AboveTarget;
        }

        if (actual <= target + tolerance) {
            return Status::OnTarget;
        }

        return Status::BelowTarget;
    }

public:

    static KPIResult evaluate(
        const KPI& kpi,
        double actual,
        bool available
    ) {

        if (
            kpi.name.empty() ||
            !std::isfinite(kpi.target) ||
            !std::isfinite(kpi.tolerance) ||
            kpi.target < 0 ||
            kpi.tolerance < 0
        ) {
            throw std::invalid_argument(
                "Invalid KPI policy."
            );
        }

        if (!available) {
            return {
                kpi.name,
                0,
                kpi.target,
                0,
                Status::NoData
            };
        }

        if (!std::isfinite(actual)) {
            throw std::invalid_argument(
                "KPI actual must be finite."
            );
        }

        Status status;

        if (kpi.direction == Direction::Higher) {
            status = evaluateHigher(
                actual,
                kpi.target,
                kpi.tolerance
            );
        } else {
            status = evaluateLower(
                actual,
                kpi.target,
                kpi.tolerance
            );
        }

        return {
            kpi.name,
            actual,
            kpi.target,
            actual - kpi.target,
            status
        };
    }
};

// -------------------------------------------------------
// 5. DIMENSIONAL ANALYSIS
// -------------------------------------------------------

class DimensionEngine {

public:

    static std::map<std::string, double> revenueByRegion(
        const std::vector<BusinessRecord>& records
    ) {

        std::map<std::string, double> aggregation;

        for (const auto& record : records) {
            validateRecord(record);

            aggregation[
                record.dimensions.region
            ] += record.revenue;
        }

        return aggregation;
    }

    static std::map<std::string, double> revenueByProduct(
        const std::vector<BusinessRecord>& records
    ) {

        std::map<std::string, double> aggregation;

        for (const auto& record : records) {
            aggregation[
                record.dimensions.product
            ] += record.revenue;
        }

        return aggregation;
    }

    static std::map<std::string, double> revenueByChannel(
        const std::vector<BusinessRecord>& records
    ) {

        std::map<std::string, double> aggregation;

        for (const auto& record : records) {
            aggregation[
                record.dimensions.channel
            ] += record.revenue;
        }

        return aggregation;
    }
};

// -------------------------------------------------------
// 6. BUSINESS DRIVER ANALYSIS
// -------------------------------------------------------

struct Driver {
    std::string name;
    std::string observation;
    std::string investigation;
};

class DriverEngine {

public:

    static std::vector<Driver> analyze(
        const Metrics& metrics
    ) {

        std::vector<Driver> drivers;

        if (
            metrics.hasRevenue &&
            metrics.profitMargin < 25
        ) {
            drivers.push_back({
                "Cost structure",
                "Gross margin is below the configured target.",
                "Review purchasing and operating costs."
            });
        }

        if (
            metrics.hasVisitors &&
            metrics.conversionRate < 5
        ) {
            drivers.push_back({
                "Conversion",
                "Visitor-to-order conversion is low.",
                "Analyze customer journeys and checkout behavior."
            });
        }

        if (
            metrics.hasUnits &&
            metrics.returnRate > 5
        ) {
            drivers.push_back({
                "Product returns",
                "Returned units exceed the threshold.",
                "Investigate quality and product expectations."
            });
        }

        if (
            metrics.hasMarketingSpend &&
            metrics.marketingROI < 100
        ) {
            drivers.push_back({
                "Marketing efficiency",
                "Marketing ROI is below 100%.",
                "Evaluate acquisition costs by channel."
            });
        }

        return drivers;
    }
};

// -------------------------------------------------------
// 7. PERIOD COMPARISON
// -------------------------------------------------------

struct PeriodComparison {
    double firstRevenue;
    double secondRevenue;
    double absoluteChange;
    double growthPercentage;
};

PeriodComparison comparePeriods(
    const std::vector<BusinessRecord>& records,
    const std::string& firstPeriod,
    const std::string& secondPeriod
) {

    double first = 0;
    double second = 0;

    bool firstFound = false;
    bool secondFound = false;

    for (const auto& record : records) {
        if (record.dimensions.period == firstPeriod) {
            first += record.revenue;
            firstFound = true;
        }

        if (record.dimensions.period == secondPeriod) {
            second += record.revenue;
            secondFound = true;
        }
    }

    if (!firstFound || !secondFound) {
        throw std::invalid_argument(
            "Comparison periods require observations."
        );
    }

    double change = second - first;

    double growth = first == 0
        ? 0
        : change / first * 100;

    return {
        first,
        second,
        change,
        growth
    };
}

// -------------------------------------------------------
// 8. BUSINESS ANALYTICS APPLICATION
// -------------------------------------------------------

class AnalyticsEngine {

private:

    std::vector<BusinessRecord> records;

    std::vector<KPI> policies;

public:

    explicit AnalyticsEngine(
        std::vector<BusinessRecord> input
    ) : records(std::move(input)) {

        if (records.empty()) {
            throw std::invalid_argument(
                "Business dataset cannot be empty."
            );
        }

        std::set<int> identifiers;

        for (const auto& record : records) {
            validateRecord(record);

            if (!identifiers.insert(record.id).second) {
                throw std::invalid_argument(
                    "Duplicate business record ID."
                );
            }
        }

        policies = {
            {
                "Revenue",
                MetricCategory::Financial,
                1000000,
                Direction::Higher,
                0
            },
            {
                "Profit Margin",
                MetricCategory::Financial,
                25,
                Direction::Higher,
                2
            },
            {
                "Conversion Rate",
                MetricCategory::Marketing,
                5,
                Direction::Higher,
                0.5
            },
            {
                "Average Order Value",
                MetricCategory::Customer,
                3000,
                Direction::Higher,
                100
            },
            {
                "Customer Retention",
                MetricCategory::Customer,
                40,
                Direction::Higher,
                2
            },
            {
                "Return Rate",
                MetricCategory::Operational,
                5,
                Direction::Lower,
                0.5
            }
        };
    }

    Metrics calculate() const {
        return MetricEngine::calculate(records);
    }

    std::vector<KPIResult> evaluate() const {

        const Metrics metrics = calculate();

        std::vector<KPIResult> results;

        results.push_back(KPIEngine::evaluate(
            policies[0],
            metrics.revenue,
            true
        ));

        results.push_back(KPIEngine::evaluate(
            policies[1],
            metrics.profitMargin,
            metrics.hasRevenue
        ));

        results.push_back(KPIEngine::evaluate(
            policies[2],
            metrics.conversionRate,
            metrics.hasVisitors
        ));

        results.push_back(KPIEngine::evaluate(
            policies[3],
            metrics.averageOrderValue,
            metrics.hasOrders
        ));

        results.push_back(KPIEngine::evaluate(
            policies[4],
            metrics.customerRetention,
            metrics.hasCustomers
        ));

        results.push_back(KPIEngine::evaluate(
            policies[5],
            metrics.returnRate,
            metrics.hasUnits
        ));

        return results;
    }

    const std::vector<BusinessRecord>& getRecords() const {
        return records;
    }
};

// -------------------------------------------------------
// 9. REPORTING
// -------------------------------------------------------

std::string statusName(Status status) {

    switch (status) {
        case Status::AboveTarget:
            return "ABOVE_TARGET";

        case Status::OnTarget:
            return "ON_TARGET";

        case Status::BelowTarget:
            return "BELOW_TARGET";

        case Status::NoData:
            return "NO_DATA";
    }

    return "UNKNOWN";
}

void printDimensionReport(
    const std::string& title,
    const std::map<std::string, double>& values
) {

    std::cout << "\n" << title << "\n";

    for (const auto& [name, revenue] : values) {
        std::cout
            << std::left << std::setw(15)
            << name
            << std::right
            << std::fixed << std::setprecision(2)
            << revenue
            << "\n";
    }
}

void printReport(const AnalyticsEngine& engine) {

    const Metrics metrics = engine.calculate();

    std::cout << std::fixed << std::setprecision(2);

    std::cout << "\nBUSINESS ANALYTICS REPORT\n";
    std::cout << "====================================\n";

    std::cout << "Revenue: " << metrics.revenue << "\n";
    std::cout << "Cost: " << metrics.cost << "\n";
    std::cout << "Gross Profit: " << metrics.grossProfit << "\n";
    std::cout << "Profit Margin: " << metrics.profitMargin << "%\n";
    std::cout << "Conversion Rate: " << metrics.conversionRate << "%\n";
    std::cout << "Average Order Value: "
              << metrics.averageOrderValue << "\n";

    std::cout << "Customer Retention: "
              << metrics.customerRetention << "%\n";

    std::cout << "Return Rate: "
              << metrics.returnRate << "%\n";

    std::cout << "Marketing ROI: "
              << metrics.marketingROI << "%\n";

    std::cout << "\nKPI EVALUATION\n";

    for (const auto& result : engine.evaluate()) {
        std::cout
            << result.name
            << " | Actual: " << result.actual
            << " | Target: " << result.target
            << " | Variance: " << result.variance
            << " | " << statusName(result.status)
            << "\n";
    }

    printDimensionReport(
        "REVENUE BY REGION",
        DimensionEngine::revenueByRegion(
            engine.getRecords()
        )
    );

    printDimensionReport(
        "REVENUE BY PRODUCT",
        DimensionEngine::revenueByProduct(
            engine.getRecords()
        )
    );

    printDimensionReport(
        "REVENUE BY CHANNEL",
        DimensionEngine::revenueByChannel(
            engine.getRecords()
        )
    );

    std::cout << "\nBUSINESS DRIVERS\n";

    for (const auto& driver : DriverEngine::analyze(metrics)) {
        std::cout
            << driver.name << ": "
            << driver.observation << "\n"
            << "Investigation: "
            << driver.investigation << "\n";
    }

    const auto comparison = comparePeriods(
        engine.getRecords(),
        "2026-Q1",
        "2026-Q2"
    );

    std::cout << "\nPERIOD COMPARISON\n";

    std::cout
        << "First period revenue: "
        << comparison.firstRevenue << "\n";

    std::cout
        << "Second period revenue: "
        << comparison.secondRevenue << "\n";

    std::cout
        << "Absolute change: "
        << comparison.absoluteChange << "\n";

    std::cout
        << "Growth: "
        << comparison.growthPercentage << "%\n";
}

// -------------------------------------------------------
// 10. APPLICATION ENTRY POINT
// -------------------------------------------------------

int main() {

    try {

        std::vector<BusinessRecord> records = {
            {
                1,
                {"North", "Laptop", "Online", "2026-Q1"},
                250000, 175000, 50, 1000,
                45, 20, 25000, 50, 2
            },
            {
                2,
                {"South", "Laptop", "Retail", "2026-Q1"},
                180000, 135000, 36, 900,
                32, 15, 18000, 36, 3
            },
            {
                3,
                {"East", "Mobile", "Online", "2026-Q1"},
                300000, 210000, 100, 2000,
                90, 40, 30000, 100, 5
            },
            {
                4,
                {"West", "Mobile", "Retail", "2026-Q1"},
                160000, 128000, 80, 1000,
                70, 30, 20000, 80, 4
            },
            {
                5,
                {"North", "Tablet", "Online", "2026-Q2"},
                220000, 154000, 55, 1100,
                50, 25, 22000, 55, 2
            },
            {
                6,
                {"South", "Tablet", "Retail", "2026-Q2"},
                140000, 112000, 35, 700,
                33, 12, 16000, 35, 3
            }
        };

        AnalyticsEngine engine(std::move(records));

        printReport(engine);

        // Independent verification of the aggregate calculations.
        const Metrics metrics = engine.calculate();

        if (std::abs(metrics.revenue - 1250000) > 0.001) {
            throw std::runtime_error(
                "Revenue assertion failed."
            );
        }

        if (std::abs(metrics.grossProfit - 366000) > 0.001) {
            throw std::runtime_error(
                "Gross profit assertion failed."
            );
        }

        std::cout
            << "\nAll validation checks passed.\n";

    } catch (const std::exception& error) {

        std::cerr
            << "Business analytics failure: "
            << error.what()
            << "\n";

        return 1;
    }

    return 0;
}
