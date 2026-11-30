#include <algorithm>
#include <cmath>
#include <iomanip>
#include <iostream>
#include <map>
#include <set>
#include <stdexcept>
#include <string>
#include <vector>

/*
 * Tableau Fundamentals
 *
 * C++17 analytical workbook simulation.
 *
 * Demonstrates:
 * - Domain modeling of dimensions and measures
 * - Field validation
 * - Grouped aggregations
 * - Calculated fields
 * - Worksheet specifications
 * - Dashboard filtering
 * - Story construction
 * - Merge-free analytical state management
 *
 * Compile:
 * g++ -std=c++17 -O2 tableau_fundamentals.cpp -o tableau
 */

enum class FieldRole {
    Dimension,
    Measure
};

enum class DataType {
    String,
    Number
};

enum class Aggregation {
    Sum,
    Average,
    Minimum,
    Maximum,
    Count,
    CountDistinct
};

enum class ChartType {
    Bar,
    Line,
    Pie,
    Scatter,
    Table
};

struct FieldDefinition {
    std::string name;
    FieldRole role;
    DataType type;
    bool continuous;
};

struct SalesRecord {
    std::string orderId;
    std::string region;
    std::string category;
    std::string segment;
    double sales;
    double profit;
    int quantity;
    double discount;
};

struct AggregateResult {
    std::string dimension;
    double value;
};

class DataSource {
private:
    std::string name;
    std::vector<FieldDefinition> fields;
    std::vector<SalesRecord> records;

    const FieldDefinition& findField(
        const std::string& fieldName
    ) const {
        auto iterator = std::find_if(
            fields.begin(),
            fields.end(),
            [&](const FieldDefinition& field) {
                return field.name == fieldName;
            }
        );

        if (iterator == fields.end()) {
            throw std::invalid_argument(
                "Unknown field: " + fieldName
            );
        }

        return *iterator;
    }

    double getMeasure(
        const SalesRecord& record,
        const std::string& measure
    ) const {
        if (measure == "Sales") return record.sales;
        if (measure == "Profit") return record.profit;
        if (measure == "Quantity") return record.quantity;
        if (measure == "Discount") return record.discount;

        if (measure == "ProfitMargin") {
            return record.sales == 0
                ? 0
                : record.profit / record.sales;
        }

        throw std::invalid_argument(
            "Unsupported measure: " + measure
        );
    }

    std::string getDimension(
        const SalesRecord& record,
        const std::string& dimension
    ) const {
        if (dimension == "Region") return record.region;
        if (dimension == "Category") return record.category;
        if (dimension == "Segment") return record.segment;
        if (dimension == "OrderID") return record.orderId;

        throw std::invalid_argument(
            "Unsupported dimension: " + dimension
        );
    }

public:
    explicit DataSource(std::string sourceName)
        : name(std::move(sourceName)) {

        fields = {
            {"OrderID", FieldRole::Dimension, DataType::String, false},
            {"Region", FieldRole::Dimension, DataType::String, false},
            {"Category", FieldRole::Dimension, DataType::String, false},
            {"Segment", FieldRole::Dimension, DataType::String, false},
            {"Sales", FieldRole::Measure, DataType::Number, true},
            {"Profit", FieldRole::Measure, DataType::Number, true},
            {"Quantity", FieldRole::Measure, DataType::Number, false},
            {"Discount", FieldRole::Measure, DataType::Number, true},
            {"ProfitMargin", FieldRole::Measure, DataType::Number, true}
        };
    }

    void addRecord(const SalesRecord& record) {
        if (record.orderId.empty() ||
            record.region.empty() ||
            record.category.empty() ||
            record.segment.empty()) {
            throw std::invalid_argument(
                "Categorical fields cannot be empty"
            );
        }

        if (!std::isfinite(record.sales) ||
            !std::isfinite(record.profit) ||
            !std::isfinite(record.discount) ||
            record.quantity < 0 ||
            record.sales < 0 ||
            record.discount < 0 ||
            record.discount > 1) {
            throw std::invalid_argument(
                "Invalid numerical record"
            );
        }

        auto duplicate = std::find_if(
            records.begin(),
            records.end(),
            [&](const SalesRecord& existing) {
                return existing.orderId == record.orderId;
            }
        );

        if (duplicate != records.end()) {
            throw std::invalid_argument(
                "Duplicate order identifier"
            );
        }

        records.push_back(record);
    }

    std::size_t rowCount() const {
        return records.size();
    }

    const std::vector<SalesRecord>& getRecords() const {
        return records;
    }

    void printMetadata() const {
        std::cout << "\nDATA SOURCE: " << name << "\n";

        std::cout << "Rows: " << records.size() << "\n";
        std::cout << "Fields:\n";

        for (const auto& field : fields) {
            std::cout
                << "  " << field.name
                << " | "
                << (field.role == FieldRole::Dimension
                    ? "Dimension"
                    : "Measure")
                << " | "
                << (field.continuous
                    ? "Continuous"
                    : "Discrete")
                << "\n";
        }
    }

    std::vector<AggregateResult> aggregate(
        const std::string& dimension,
        const std::string& measure,
        Aggregation operation,
        const std::string& filterField = "",
        const std::string& filterValue = ""
    ) const {
        const auto& dimensionDefinition = findField(dimension);
        const auto& measureDefinition = findField(measure);

        if (dimensionDefinition.role != FieldRole::Dimension) {
            throw std::invalid_argument(
                "Grouping field must be a dimension"
            );
        }

        if (measureDefinition.role != FieldRole::Measure) {
            throw std::invalid_argument(
                "Aggregation field must be a measure"
            );
        }

        if (!filterField.empty()) {
            const auto& filterDefinition = findField(filterField);

            if (filterDefinition.role != FieldRole::Dimension) {
                throw std::invalid_argument(
                    "Filter field must be a dimension"
                );
            }
        }

        std::map<std::string, std::vector<double>> groups;

        for (const auto& record : records) {
            if (!filterField.empty() &&
                getDimension(record, filterField) != filterValue) {
                continue;
            }

            groups[getDimension(record, dimension)].push_back(
                getMeasure(record, measure)
            );
        }

        std::vector<AggregateResult> results;

        for (const auto& [key, values] : groups) {
            if (values.empty()) continue;

            double result = 0;

            switch (operation) {
                case Aggregation::Sum:
                    result = 0;
                    for (double value : values) result += value;
                    break;

                case Aggregation::Average:
                    result = 0;
                    for (double value : values) result += value;
                    result /= values.size();
                    break;

                case Aggregation::Minimum:
                    result = *std::min_element(
                        values.begin(), values.end()
                    );
                    break;

                case Aggregation::Maximum:
                    result = *std::max_element(
                        values.begin(), values.end()
                    );
                    break;

                case Aggregation::Count:
                    result = static_cast<double>(values.size());
                    break;

                case Aggregation::CountDistinct: {
                    std::set<double> unique(
                        values.begin(), values.end()
                    );
                    result = static_cast<double>(unique.size());
                    break;
                }
            }

            results.push_back({key, result});
        }

        return results;
    }
};

struct Worksheet {
    std::string name;
    ChartType chartType;
    std::string dimension;
    std::string measure;
    Aggregation aggregation;
    std::vector<AggregateResult> results;

    void render(
        const DataSource& source,
        const std::string& filterField = "",
        const std::string& filterValue = ""
    ) {
        results = source.aggregate(
            dimension,
            measure,
            aggregation,
            filterField,
            filterValue
        );
    }

    void display() const {
        std::cout << "\nWORKSHEET: " << name << "\n";

        for (const auto& result : results) {
            std::cout
                << std::left
                << std::setw(22)
                << result.dimension
                << std::right
                << std::fixed
                << std::setprecision(2)
                << result.value
                << "\n";
        }
    }
};

class Dashboard {
private:
    std::string name;
    std::vector<Worksheet> worksheets;
    std::map<std::string, std::string> filters;

public:
    explicit Dashboard(std::string dashboardName)
        : name(std::move(dashboardName)) {}

    void addWorksheet(const Worksheet& worksheet) {
        auto duplicate = std::find_if(
            worksheets.begin(),
            worksheets.end(),
            [&](const Worksheet& existing) {
                return existing.name == worksheet.name;
            }
        );

        if (duplicate != worksheets.end()) {
            throw std::invalid_argument(
                "Duplicate dashboard worksheet"
            );
        }

        worksheets.push_back(worksheet);
    }

    void setFilter(
        const std::string& field,
        const std::string& value
    ) {
        if (field.empty() || value.empty()) {
            throw std::invalid_argument(
                "Filter field and value are required"
            );
        }

        filters[field] = value;
    }

    void clearFilters() {
        filters.clear();
    }

    void render(const DataSource& source) {
        std::cout << "\nDASHBOARD: " << name << "\n";

        for (auto& worksheet : worksheets) {
            if (filters.size() > 1) {
                throw std::invalid_argument(
                    "This demonstration supports one global filter"
                );
            }

            if (filters.empty()) {
                worksheet.render(source);
            } else {
                worksheet.render(
                    source,
                    filters.begin()->first,
                    filters.begin()->second
                );
            }

            worksheet.display();
        }
    }
};

struct StoryPoint {
    std::string title;
    std::string worksheet;
    std::string observation;
};

class Story {
private:
    std::string name;
    std::vector<StoryPoint> points;

public:
    explicit Story(std::string storyName)
        : name(std::move(storyName)) {}

    void addPoint(const StoryPoint& point) {
        if (point.title.empty() ||
            point.worksheet.empty() ||
            point.observation.empty()) {
            throw std::invalid_argument(
                "Story point fields cannot be empty"
            );
        }

        points.push_back(point);
    }

    void present() const {
        std::cout << "\nSTORY: " << name << "\n";

        for (std::size_t i = 0; i < points.size(); ++i) {
            std::cout
                << "\n"
                << i + 1
                << ". "
                << points[i].title
                << "\nWorksheet: "
                << points[i].worksheet
                << "\nObservation: "
                << points[i].observation
                << "\n";
        }
    }
};

DataSource createDataSource() {
    DataSource source("Retail Sales");

    source.addRecord({
        "O001", "East", "Technology", "Consumer",
        1200, 240, 4, 0.10
    });

    source.addRecord({
        "O002", "West", "Furniture", "Corporate",
        850, 80, 2, 0.20
    });

    source.addRecord({
        "O003", "North", "Office Supplies", "Home Office",
        430, 95, 8, 0.05
    });

    source.addRecord({
        "O004", "South", "Technology", "Corporate",
        2100, 500, 5, 0.15
    });

    source.addRecord({
        "O005", "East", "Furniture", "Consumer",
        760, -60, 3, 0.25
    });

    source.addRecord({
        "O006", "West", "Technology", "Home Office",
        1650, 330, 3, 0.10
    });

    source.addRecord({
        "O007", "North", "Furniture", "Corporate",
        920, 140, 4, 0.05
    });

    source.addRecord({
        "O008", "South", "Office Supplies", "Consumer",
        380, 65, 10, 0.00
    });

    source.addRecord({
        "O009", "East", "Technology", "Corporate",
        2450, 610, 6, 0.10
    });

    source.addRecord({
        "O010", "West", "Office Supplies", "Consumer",
        510, 110, 12, 0.05
    });

    return source;
}

int main() {
    try {
        DataSource source = createDataSource();

        std::cout << "TABLEAU FUNDAMENTALS\n";
        std::cout << "====================\n";

        source.printMetadata();

        if (source.rowCount() != 10) {
            throw std::runtime_error(
                "Unexpected number of records"
            );
        }

        Worksheet regionalSales{
            "Regional Sales",
            ChartType::Bar,
            "Region",
            "Sales",
            Aggregation::Sum,
            {}
        };

        Worksheet categoryProfit{
            "Category Profit",
            ChartType::Bar,
            "Category",
            "Profit",
            Aggregation::Sum,
            {}
        };

        Worksheet regionalMargin{
            "Regional Profit Margin",
            ChartType::Table,
            "Region",
            "ProfitMargin",
            Aggregation::Average,
            {}
        };

        regionalSales.render(source);
        categoryProfit.render(source);
        regionalMargin.render(source);

        regionalSales.display();
        categoryProfit.display();
        regionalMargin.display();

        Dashboard dashboard("Executive Sales Dashboard");

        dashboard.addWorksheet(regionalSales);
        dashboard.addWorksheet(categoryProfit);
        dashboard.addWorksheet(regionalMargin);

        dashboard.setFilter("Segment", "Corporate");

        std::cout << "\nFILTERED DASHBOARD\n";

        dashboard.render(source);

        dashboard.clearFilters();

        Story story("Retail Performance Story");

        story.addPoint({
            "Regional comparison",
            "Regional Sales",
            "Compare total sales between geographic regions."
        });

        story.addPoint({
            "Product category profitability",
            "Category Profit",
            "Identify categories generating positive and negative profit."
        });

        story.addPoint({
            "Profit margin",
            "Regional Profit Margin",
            "Compare the average row-level profit margin across regions."
        });

        story.present();

        std::cout << "\nVALIDATION\n";

        try {
            source.addRecord({
                "O001", "East", "Technology", "Consumer",
                100, 10, 1, 0.05
            });
        } catch (const std::invalid_argument& error) {
            std::cout
                << "Expected duplicate validation: "
                << error.what()
                << "\n";
        }

        try {
            source.addRecord({
                "O011", "East", "Technology", "Consumer",
                -100, 10, 1, 0.05
            });
        } catch (const std::invalid_argument& error) {
            std::cout
                << "Expected numerical validation: "
                << error.what()
                << "\n";
        }

        auto regionalTotals = source.aggregate(
            "Region",
            "Sales",
            Aggregation::Sum
        );

        double totalSales = 0;

        for (const auto& item : regionalTotals) {
            totalSales += item.value;
        }

        if (std::abs(totalSales - 11250.0) > 0.001) {
            throw std::runtime_error(
                "Sales aggregation assertion failed"
            );
        }

        std::cout
            << "\nTotal sales: "
            << totalSales
            << "\n";

        std::cout << "All validation checks passed.\n";

    } catch (const std::exception& error) {
        std::cerr
            << "Application error: "
            << error.what()
            << "\n";

        return 1;
    }

    return 0;
}
