#include <algorithm>
#include <cmath>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <map>
#include <numeric>
#include <random>
#include <set>
#include <stdexcept>
#include <string>
#include <vector>

/*
 * Tableau Visualization Governance and Analytics Engine
 *
 * C++17 implementation of:
 * Bar, line, scatter, map, heatmap, treemap and box plots.
 *
 * Uses STL only and produces a standalone HTML/SVG report.
 */

using namespace std;

enum class ChartType {
    BAR,
    LINE,
    SCATTER,
    MAP,
    HEATMAP,
    TREEMAP,
    BOX_PLOT
};

struct Record {
    string region;
    string category;
    string month;
    double sales;
    double profit;
    int quantity;
    double latitude;
    double longitude;
};

struct Point {
    double x;
    double y;
};

struct BoxStatistics {
    double minimum;
    double q1;
    double median;
    double q3;
    double maximum;
    vector<double> outliers;
};

class DataValidator {
public:
    static void validate(const Record& r) {
        if (r.region.empty() || r.category.empty() || r.month.empty())
            throw invalid_argument("Missing dimension.");

        if (!isfinite(r.sales) || r.sales < 0)
            throw invalid_argument("Invalid sales.");

        if (!isfinite(r.profit))
            throw invalid_argument("Invalid profit.");

        if (r.quantity < 0)
            throw invalid_argument("Invalid quantity.");

        if (!isfinite(r.latitude) ||
            r.latitude < -90 || r.latitude > 90)
            throw invalid_argument("Invalid latitude.");

        if (!isfinite(r.longitude) ||
            r.longitude < -180 || r.longitude > 180)
            throw invalid_argument("Invalid longitude.");
    }
};

class Dataset {
private:
    vector<Record> records;

public:
    explicit Dataset(vector<Record> input) : records(move(input)) {
        if (records.empty())
            throw invalid_argument("Dataset cannot be empty.");

        for (const auto& record : records)
            DataValidator::validate(record);
    }

    const vector<Record>& getRecords() const {
        return records;
    }

    vector<Record> filter(
        const string& region,
        const string& category
    ) const {
        vector<Record> result;

        copy_if(records.begin(), records.end(),
                back_inserter(result),
                [&](const Record& r) {
                    return (region.empty() || r.region == region) &&
                           (category.empty() || r.category == category);
                });

        return result;
    }
};

// --------------------------------------------------
// 1. ANALYTICS ENGINE
// --------------------------------------------------

class AnalyticsEngine {
private:
    const vector<Record>& records;

    static double percentile(vector<double> values, double p) {
        if (values.empty() || p < 0 || p > 1)
            throw invalid_argument("Invalid percentile input.");

        sort(values.begin(), values.end());

        double position = (values.size() - 1) * p;
        size_t low = static_cast<size_t>(floor(position));
        size_t high = static_cast<size_t>(ceil(position));

        return values[low] * (high - position) +
               values[high] * (position - low);
    }

public:
    explicit AnalyticsEngine(const vector<Record>& data)
        : records(data) {}

    map<string, double> aggregate(
        const string& dimension,
        bool profitMeasure = false
    ) const {
        map<string, double> result;

        for (const auto& r : records) {
            string key;

            if (dimension == "category")
                key = r.category;
            else if (dimension == "region")
                key = r.region;
            else if (dimension == "month")
                key = r.month;
            else
                throw invalid_argument("Unsupported dimension.");

            result[key] += profitMeasure ? r.profit : r.sales;
        }

        return result;
    }

    vector<Point> scatterData() const {
        vector<Point> result;

        for (const auto& r : records)
            result.push_back({r.sales, r.profit});

        return result;
    }

    map<string, Point> geographicData() const {
        map<string, Point> result;
        map<string, int> counts;

        for (const auto& r : records) {
            result[r.region].x += r.longitude;
            result[r.region].y += r.latitude;
            counts[r.region]++;
        }

        for (auto& item : result) {
            item.second.x /= counts[item.first];
            item.second.y /= counts[item.first];
        }

        return result;
    }

    map<string, map<string, double>> heatmapData() const {
        map<string, map<string, double>> result;

        for (const auto& r : records)
            result[r.category][r.month] += r.sales;

        return result;
    }

    map<string, BoxStatistics> boxPlotData() const {
        map<string, vector<double>> groups;

        for (const auto& r : records)
            groups[r.category].push_back(r.profit);

        map<string, BoxStatistics> result;

        for (auto& [category, values] : groups) {
            sort(values.begin(), values.end());

            double q1 = percentile(values, 0.25);
            double median = percentile(values, 0.50);
            double q3 = percentile(values, 0.75);
            double iqr = q3 - q1;

            double lowerLimit = q1 - 1.5 * iqr;
            double upperLimit = q3 + 1.5 * iqr;

            vector<double> outliers;
            vector<double> regular;

            for (double value : values) {
                if (value < lowerLimit || value > upperLimit)
                    outliers.push_back(value);
                else
                    regular.push_back(value);
            }

            result[category] = {
                regular.front(),
                q1,
                median,
                q3,
                regular.back(),
                outliers
            };
        }

        return result;
    }

    double totalSales() const {
        return accumulate(
            records.begin(), records.end(), 0.0,
            [](double sum, const Record& r) {
                return sum + r.sales;
            }
        );
    }
};

// --------------------------------------------------
// 2. DATASET GENERATION
// --------------------------------------------------

vector<Record> createDataset() {
    const vector<string> regions = {
        "North", "South", "East", "West", "Central"
    };

    const vector<string> categories = {
        "Technology", "Furniture", "Office Supplies"
    };

    const vector<string> months = {
        "Jan", "Feb", "Mar", "Apr", "May", "Jun",
        "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"
    };

    map<string, Point> coordinates = {
        {"North", {77.2090, 28.6139}},
        {"South", {77.5946, 12.9716}},
        {"East", {88.3639, 22.5726}},
        {"West", {72.8777, 19.0760}},
        {"Central", {80.9462, 26.8467}}
    };

    mt19937 generator(42);
    uniform_real_distribution<double> salesDistribution(1200, 9500);
    uniform_real_distribution<double> profitDistribution(-0.12, 0.32);
    uniform_int_distribution<int> quantityDistribution(5, 100);

    vector<Record> records;

    for (const auto& region : regions) {
        for (const auto& month : months) {
            for (const auto& category : categories) {
                double sales = salesDistribution(generator);
                Point location = coordinates.at(region);

                records.push_back({
                    region,
                    category,
                    month,
                    sales,
                    sales * profitDistribution(generator),
                    quantityDistribution(generator),
                    location.y,
                    location.x
                });
            }
        }
    }

    return records;
}

// --------------------------------------------------
// 3. SVG REPORTING
// --------------------------------------------------

class SVGRenderer {
private:
    static string header(const string& title) {
        return "<svg xmlns=\"http://www.w3.org/2000/svg\" "
               "viewBox=\"0 0 720 400\">"
               "<rect width=\"720\" height=\"400\" fill=\"white\"/>"
               "<text x=\"25\" y=\"35\" font-size=\"20\" "
               "font-family=\"Arial\">" + title + "</text>";
    }

    static string footer() {
        return "</svg>";
    }

public:
    static string bar(
        const map<string, double>& data,
        const string& title
    ) {
        string output = header(title);

        double maximum = 1;

        for (const auto& item : data)
            maximum = max(maximum, item.second);

        int index = 0;

        for (const auto& item : data) {
            double width = 430 * item.second / maximum;
            int y = 75 + index++ * 85;

            output += "<text x=\"15\" y=\"" +
                to_string(y + 20) + "\">" + item.first + "</text>";

            output += "<rect x=\"180\" y=\"" + to_string(y) +
                "\" width=\"" + to_string(width) +
                "\" height=\"35\" fill=\"#3274a1\"/>";

            output += "<text x=\"" + to_string(185 + width) +
                "\" y=\"" + to_string(y + 22) + "\">" +
                to_string(static_cast<long long>(item.second)) +
                "</text>";
        }

        return output + footer();
    }

    static string line(
        const map<string, double>& data,
        const string& title
    ) {
        const vector<string> months = {
            "Jan", "Feb", "Mar", "Apr", "May", "Jun",
            "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"
        };

        vector<double> values;

        for (const auto& month : months) {
            auto it = data.find(month);
            values.push_back(it == data.end() ? 0 : it->second);
        }

        auto bounds = minmax_element(values.begin(), values.end());
        double span = max(1.0, *bounds.second - *bounds.first);

        string output = header(title);
        output += "<polyline fill=\"none\" stroke=\"#e45756\" "
                  "stroke-width=\"3\" points=\"";

        for (size_t i = 0; i < values.size(); i++) {
            double x = 55 + i * 55;
            double y = 325 - (values[i] - *bounds.first) / span * 240;

            output += to_string(x) + "," + to_string(y) + " ";
        }

        output += "\"/>";

        return output + footer();
    }

    static string scatter(
        const vector<Point>& data,
        const string& title
    ) {
        double minX = data.front().x;
        double maxX = data.front().x;
        double minY = data.front().y;
        double maxY = data.front().y;

        for (const auto& p : data) {
            minX = min(minX, p.x);
            maxX = max(maxX, p.x);
            minY = min(minY, p.y);
            maxY = max(maxY, p.y);
        }

        double spanX = max(1.0, maxX - minX);
        double spanY = max(1.0, maxY - minY);

        string output = header(title);

        for (const auto& p : data) {
            double x = 50 + (p.x - minX) / spanX * 620;
            double y = 330 - (p.y - minY) / spanY * 260;

            output += "<circle cx=\"" + to_string(x) +
                "\" cy=\"" + to_string(y) +
                "\" r=\"4\" fill=\"#4c956c\" opacity=\"0.65\"/>";
        }

        return output + footer();
    }

    static string map(
        const map<string, Point>& data,
        const string& title
    ) {
        string output = header(title);

        for (const auto& [region, location] : data) {
            double x = 80 + (location.x - 70) / 25 * 550;
            double y = 330 - (location.y - 5) / 35 * 260;

            output += "<circle cx=\"" + to_string(x) +
                "\" cy=\"" + to_string(y) +
                "\" r=\"12\" fill=\"#e45756\" opacity=\"0.65\"/>";

            output += "<text x=\"" + to_string(x) +
                "\" y=\"" + to_string(y - 18) +
                "\" text-anchor=\"middle\">" + region + "</text>";
        }

        return output + footer();
    }

    static string heatmap(
        const map<string, map<string, double>>& data,
        const string& title
    ) {
        double maximum = 1;

        for (const auto& row : data)
            for (const auto& cell : row.second)
                maximum = max(maximum, cell.second);

        string output = header(title);

        int rowIndex = 0;

        for (const auto& row : data) {
            int y = 80 + rowIndex++ * 85;

            output += "<text x=\"10\" y=\"" +
                to_string(y + 30) + "\">" + row.first + "</text>";

            int column = 0;

            for (const auto& cell : row.second) {
                double intensity = cell.second / maximum;
                int red = static_cast<int>(245 - intensity * 170);
                int green = static_cast<int>(245 - intensity * 100);
                int x = 180 + column++ * 55;

                output += "<rect x=\"" + to_string(x) +
                    "\" y=\"" + to_string(y) +
                    "\" width=\"50\" height=\"55\" fill=\"rgb(" +
                    to_string(red) + "," + to_string(green) +
                    ",245)\"/>";
            }
        }

        return output + footer();
    }

    static string treemap(
        const map<string, double>& data,
        const string& title
    ) {
        double total = 0;

        for (const auto& item : data)
            total += item.second;

        if (total <= 0)
            throw runtime_error("Treemap requires positive values.");

        const vector<string> colors = {
            "#3274a1", "#e45756", "#4c956c"
        };

        string output = header(title);
        double x = 20;
        int index = 0;

        for (const auto& item : data) {
            double width = 680 * item.second / total;

            output += "<rect x=\"" + to_string(x) +
                "\" y=\"75\" width=\"" + to_string(width) +
                "\" height=\"270\" fill=\"" +
                colors[index++ % colors.size()] +
                "\" stroke=\"white\"/>";

            output += "<text x=\"" + to_string(x + width / 2) +
                "\" y=\"200\" text-anchor=\"middle\" fill=\"white\">" +
                item.first + "</text>";

            x += width;
        }

        return output + footer();
    }

    static string boxPlot(
        const map<string, BoxStatistics>& data,
        const string& title
    ) {
        double minimum = numeric_limits<double>::max();
        double maximum = numeric_limits<double>::lowest();

        for (const auto& item : data) {
            minimum = min(minimum, item.second.minimum);
            maximum = max(maximum, item.second.maximum);
        }

        double span = max(1.0, maximum - minimum);

        auto scale = [&](double value) {
            return 330 - (value - minimum) / span * 250;
        };

        string output = header(title);
        int index = 0;

        for (const auto& [category, box] : data) {
            int x = 220 + index++ * 160;

            output += "<line x1=\"" + to_string(x) +
                "\" x2=\"" + to_string(x) +
                "\" y1=\"" + to_string(scale(box.maximum)) +
                "\" y2=\"" + to_string(scale(box.minimum)) +
                "\" stroke=\"#333\"/>";

            output += "<rect x=\"" + to_string(x - 35) +
                "\" y=\"" + to_string(scale(box.q3)) +
                "\" width=\"70\" height=\"" +
                to_string(scale(box.q1) - scale(box.q3)) +
                "\" fill=\"#75b9be\" stroke=\"#333\"/>";

            output += "<line x1=\"" + to_string(x - 35) +
                "\" x2=\"" + to_string(x + 35) +
                "\" y1=\"" + to_string(scale(box.median)) +
                "\" y2=\"" + to_string(scale(box.median)) +
                "\" stroke=\"#d62828\" stroke-width=\"3\"/>";

            output += "<text x=\"" + to_string(x) +
                "\" y=\"370\" text-anchor=\"middle\">" +
                category + "</text>";
        }

        return output + footer();
    }
};

// --------------------------------------------------
// 4. DASHBOARD APPLICATION
// --------------------------------------------------

class Dashboard {
private:
    Dataset dataset;

public:
    explicit Dashboard(Dataset input)
        : dataset(move(input)) {}

    void generate(const string& filename) const {
        const auto& records = dataset.getRecords();
        AnalyticsEngine analytics(records);

        const auto categories = analytics.aggregate("category");
        const auto months = analytics.aggregate("month");
        const auto regions = analytics.geographicData();
        const auto heat = analytics.heatmapData();
        const auto scatter = analytics.scatterData();
        const auto boxes = analytics.boxPlotData();

        ofstream file(filename);

        if (!file)
            throw runtime_error("Cannot create output file.");

        file << "<!DOCTYPE html><html><head><meta charset=\"UTF-8\">"
             << "<title>Visualization Analytics</title>"
             << "<style>body{font-family:Arial;background:#f3f5f7}"
             << "section{background:white;padding:15px;margin:15px}"
             << "svg{width:100%;max-width:900px;height:auto}"
             << "</style></head><body>"
             << "<h1>Tableau Visualization Analytics</h1>";

        auto section = [&](const string& title, const string& svg) {
            file << "<section><h2>" << title << "</h2>"
                 << svg << "</section>";
        };

        section("Bar Chart",
                SVGRenderer::bar(categories, "Sales by Category"));

        section("Line Chart",
                SVGRenderer::line(months, "Monthly Sales"));

        section("Scatter Plot",
                SVGRenderer::scatter(scatter, "Sales versus Profit"));

        section("Geographic Map",
                SVGRenderer::map(regions, "Regional Locations"));

        section("Heatmap",
                SVGRenderer::heatmap(heat, "Category and Month"));

        section("Treemap",
                SVGRenderer::treemap(categories, "Sales Composition"));

        section("Box Plot",
                SVGRenderer::boxPlot(boxes, "Profit Distribution"));

        file << "<h2>Total Sales: "
             << fixed << setprecision(2)
             << analytics.totalSales()
             << "</h2></body></html>";

        if (!file.good())
            throw runtime_error("Report writing failed.");
    }
};

// --------------------------------------------------
// 5. MAIN AND TESTS
// --------------------------------------------------

int main() {
    try {
        vector<Record> records = createDataset();

        Dataset dataset(records);

        if (dataset.getRecords().size() != 180)
            throw runtime_error("Unexpected dataset size.");

        auto filtered = dataset.filter("North", "Technology");

        if (filtered.size() != 12)
            throw runtime_error("Filtering validation failed.");

        AnalyticsEngine analytics(dataset.getRecords());

        if (analytics.aggregate("category").size() != 3)
            throw runtime_error("Aggregation validation failed.");

        if (analytics.geographicData().size() != 5)
            throw runtime_error("Geographic validation failed.");

        if (analytics.boxPlotData().size() != 3)
            throw runtime_error("Box plot validation failed.");

        Dashboard dashboard(move(dataset));
        dashboard.generate("tableau_visualization.html");

        cout << fixed << setprecision(2);
        cout << "Records: " << records.size() << '\n';
        cout << "Total sales: " << analytics.totalSales() << '\n';
        cout << "Filtered records: " << filtered.size() << '\n';
        cout << "Seven visualization types generated.\n";
        cout << "Report: tableau_visualization.html\n";
        cout << "All tests passed.\n";

    } catch (const exception& error) {
        cerr << "Application error: " << error.what() << '\n';
        return 1;
    }

    return 0;
}
