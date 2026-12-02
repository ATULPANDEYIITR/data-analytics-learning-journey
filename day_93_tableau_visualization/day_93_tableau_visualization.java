import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.EnumMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.UUID;
import java.util.stream.Collectors;

/*
 * Tableau Visualization Enterprise Analytics System
 *
 * Java 17 implementation.
 *
 * Visualization types:
 * BAR, LINE, SCATTER, MAP, HEATMAP, TREEMAP, BOX_PLOT.
 *
 * Includes:
 * - Immutable domain records
 * - Validation
 * - Analytics services
 * - Dashboard state management
 * - Visualization policy
 * - SVG report generation
 * - Failure handling
 */

public class TableauVisualization {

    // --------------------------------------------------
    // 1. DOMAIN MODEL
    // --------------------------------------------------

    enum ChartType {
        BAR, LINE, SCATTER, MAP, HEATMAP, TREEMAP, BOX_PLOT
    }

    enum DashboardStatus {
        INITIALIZED, FILTERED, GENERATED, FAILED
    }

    record Location(double latitude, double longitude) {
        Location {
            if (!Double.isFinite(latitude) ||
                latitude < -90 || latitude > 90) {
                throw new IllegalArgumentException("Invalid latitude.");
            }

            if (!Double.isFinite(longitude) ||
                longitude < -180 || longitude > 180) {
                throw new IllegalArgumentException("Invalid longitude.");
            }
        }
    }

    record SalesRecord(
        String id,
        String region,
        String category,
        String month,
        double sales,
        double profit,
        int quantity,
        Location location
    ) {
        SalesRecord {
            Objects.requireNonNull(id);
            Objects.requireNonNull(region);
            Objects.requireNonNull(category);
            Objects.requireNonNull(month);
            Objects.requireNonNull(location);

            if (region.isBlank() || category.isBlank()) {
                throw new IllegalArgumentException("Missing dimension.");
            }

            if (!Double.isFinite(sales) || sales < 0) {
                throw new IllegalArgumentException("Invalid sales.");
            }

            if (!Double.isFinite(profit)) {
                throw new IllegalArgumentException("Invalid profit.");
            }

            if (quantity < 0) {
                throw new IllegalArgumentException("Invalid quantity.");
            }
        }
    }

    record BoxStatistics(
        double minimum,
        double q1,
        double median,
        double q3,
        double maximum,
        List<Double> outliers
    ) {
        BoxStatistics {
            outliers = List.copyOf(outliers);
        }
    }

    record DashboardFilter(
        String region,
        String category,
        String month
    ) {}

    record DashboardState(
        long version,
        DashboardStatus status,
        DashboardFilter filter,
        int recordCount,
        double totalSales
    ) {}

    record ChartSpecification(
        ChartType type,
        String title,
        Object data
    ) {}

    static class ValidationException extends RuntimeException {
        ValidationException(String message) {
            super(message);
        }
    }

    static class ReportException extends RuntimeException {
        ReportException(String message, Throwable cause) {
            super(message, cause);
        }
    }

    // --------------------------------------------------
    // 2. CONSTANTS AND SAMPLE DATA
    // --------------------------------------------------

    private static final List<String> MONTHS = List.of(
        "Jan", "Feb", "Mar", "Apr", "May", "Jun",
        "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"
    );

    private static final List<String> CATEGORIES = List.of(
        "Technology", "Furniture", "Office Supplies"
    );

    private static final Map<String, Location> REGIONS = Map.of(
        "North", new Location(28.6139, 77.2090),
        "South", new Location(12.9716, 77.5946),
        "East", new Location(22.5726, 88.3639),
        "West", new Location(19.0760, 72.8777),
        "Central", new Location(26.8467, 80.9462)
    );

    private static List<SalesRecord> createDataset() {
        java.util.Random random = new java.util.Random(42);
        List<SalesRecord> records = new ArrayList<>();

        for (var region : REGIONS.entrySet()) {
            for (String month : MONTHS) {
                for (String category : CATEGORIES) {
                    double sales = 1200 + random.nextDouble() * 8300;
                    double profit = sales *
                        (-0.12 + random.nextDouble() * 0.44);

                    records.add(new SalesRecord(
                        UUID.randomUUID().toString(),
                        region.getKey(),
                        category,
                        month,
                        sales,
                        profit,
                        5 + random.nextInt(96),
                        region.getValue()
                    ));
                }
            }
        }

        return List.copyOf(records);
    }

    // --------------------------------------------------
    // 3. REPOSITORY
    // --------------------------------------------------

    static class SalesRepository {
        private final List<SalesRecord> records;

        SalesRepository(List<SalesRecord> records) {
            if (records == null || records.isEmpty()) {
                throw new ValidationException("Dataset is empty.");
            }

            this.records = List.copyOf(records);
        }

        List<SalesRecord> findAll() {
            return records;
        }

        List<SalesRecord> findByFilter(DashboardFilter filter) {
            return records.stream()
                .filter(r -> filter.region() == null ||
                    filter.region().isBlank() ||
                    r.region().equals(filter.region()))
                .filter(r -> filter.category() == null ||
                    filter.category().isBlank() ||
                    r.category().equals(filter.category()))
                .filter(r -> filter.month() == null ||
                    filter.month().isBlank() ||
                    r.month().equals(filter.month()))
                .toList();
        }
    }

    // --------------------------------------------------
    // 4. ANALYTICS SERVICE
    // --------------------------------------------------

    static class AnalyticsService {
        private final SalesRepository repository;

        AnalyticsService(SalesRepository repository) {
            this.repository = repository;
        }

        Map<String, Double> aggregate(
            List<SalesRecord> records,
            java.util.function.Function<SalesRecord, String> dimension,
            java.util.function.ToDoubleFunction<SalesRecord> measure
        ) {
            return records.stream().collect(
                Collectors.groupingBy(
                    dimension,
                    java.util.TreeMap::new,
                    Collectors.summingDouble(measure)
                )
            );
        }

        double totalSales(List<SalesRecord> records) {
            return records.stream()
                .mapToDouble(SalesRecord::sales)
                .sum();
        }

        double quantile(List<Double> values, double p) {
            if (values.isEmpty() || p < 0 || p > 1) {
                throw new ValidationException("Invalid quantile.");
            }

            List<Double> sorted = values.stream()
                .sorted()
                .toList();

            double position = (sorted.size() - 1) * p;
            int low = (int) Math.floor(position);
            int high = (int) Math.ceil(position);

            return sorted.get(low) * (high - position) +
                sorted.get(high) * (position - low);
        }

        Map<String, BoxStatistics> boxPlot(
            List<SalesRecord> records
        ) {
            Map<String, List<Double>> groups = records.stream()
                .collect(Collectors.groupingBy(
                    SalesRecord::category,
                    Collectors.mapping(
                        SalesRecord::profit,
                        Collectors.toList()
                    )
                ));

            Map<String, BoxStatistics> result = new LinkedHashMap<>();

            for (var entry : groups.entrySet()) {
                List<Double> values = entry.getValue();

                double q1 = quantile(values, 0.25);
                double median = quantile(values, 0.50);
                double q3 = quantile(values, 0.75);
                double iqr = q3 - q1;

                double lowerLimit = q1 - 1.5 * iqr;
                double upperLimit = q3 + 1.5 * iqr;

                List<Double> regular = values.stream()
                    .filter(v -> v >= lowerLimit && v <= upperLimit)
                    .toList();

                List<Double> outliers = values.stream()
                    .filter(v -> v < lowerLimit || v > upperLimit)
                    .toList();

                result.put(entry.getKey(), new BoxStatistics(
                    regular.stream().mapToDouble(Double::doubleValue)
                        .min().orElseThrow(),
                    q1,
                    median,
                    q3,
                    regular.stream().mapToDouble(Double::doubleValue)
                        .max().orElseThrow(),
                    outliers
                ));
            }

            return Map.copyOf(result);
        }

        Map<String, ChartSpecification> createSpecifications(
            List<SalesRecord> records
        ) {
            EnumMap<ChartType, ChartSpecification> unused =
                new EnumMap<>(ChartType.class);

            Map<String, ChartSpecification> charts =
                new LinkedHashMap<>();

            charts.put("bar", new ChartSpecification(
                ChartType.BAR,
                "Sales by Category",
                aggregate(records, SalesRecord::category,
                    SalesRecord::sales)
            ));

            charts.put("line", new ChartSpecification(
                ChartType.LINE,
                "Monthly Sales",
                monthlySales(records)
            ));

            charts.put("scatter", new ChartSpecification(
                ChartType.SCATTER,
                "Sales versus Profit",
                records.stream()
                    .map(r -> List.of(r.sales(), r.profit()))
                    .toList()
            ));

            charts.put("map", new ChartSpecification(
                ChartType.MAP,
                "Geographic Sales",
                geographicData(records)
            ));

            charts.put("heatmap", new ChartSpecification(
                ChartType.HEATMAP,
                "Category and Month",
                heatmapData(records)
            ));

            charts.put("treemap", new ChartSpecification(
                ChartType.TREEMAP,
                "Sales Composition",
                aggregate(records, SalesRecord::category,
                    SalesRecord::sales)
            ));

            charts.put("boxplot", new ChartSpecification(
                ChartType.BOX_PLOT,
                "Profit Distribution",
                boxPlot(records)
            ));

            if (charts.size() != ChartType.values().length) {
                throw new IllegalStateException(
                    "Incomplete visualization specification."
                );
            }

            return Map.copyOf(charts);
        }

        Map<String, Double> monthlySales(List<SalesRecord> records) {
            Map<String, Double> totals = aggregate(
                records,
                SalesRecord::month,
                SalesRecord::sales
            );

            Map<String, Double> ordered = new LinkedHashMap<>();

            for (String month : MONTHS) {
                ordered.put(month, totals.getOrDefault(month, 0.0));
            }

            return Map.copyOf(ordered);
        }

        Map<String, Double> geographicData(
            List<SalesRecord> records
        ) {
            return aggregate(
                records,
                SalesRecord::region,
                SalesRecord::sales
            );
        }

        Map<String, Double> heatmapData(
            List<SalesRecord> records
        ) {
            return aggregate(
                records,
                r -> r.category() + ":" + r.month(),
                SalesRecord::sales
            );
        }
    }

    // --------------------------------------------------
    // 5. DASHBOARD POLICY AND STATE MANAGEMENT
    // --------------------------------------------------

    static class DashboardPolicy {
        void validate(DashboardFilter filter) {
            if (filter.region() != null &&
                !filter.region().isBlank() &&
                !REGIONS.containsKey(filter.region())) {
                throw new ValidationException("Unknown region.");
            }

            if (filter.category() != null &&
                !filter.category().isBlank() &&
                !CATEGORIES.contains(filter.category())) {
                throw new ValidationException("Unknown category.");
            }

            if (filter.month() != null &&
                !filter.month().isBlank() &&
                !MONTHS.contains(filter.month())) {
                throw new ValidationException("Unknown month.");
            }
        }
    }

    static class DashboardService {
        private final SalesRepository repository;
        private final AnalyticsService analytics;
        private final DashboardPolicy policy;

        private DashboardState state;

        DashboardService(SalesRepository repository) {
            this.repository = repository;
            this.analytics = new AnalyticsService(repository);
            this.policy = new DashboardPolicy();

            this.state = new DashboardState(
                0,
                DashboardStatus.INITIALIZED,
                new DashboardFilter(null, null, null),
                repository.findAll().size(),
                analytics.totalSales(repository.findAll())
            );
        }

        DashboardState applyFilter(DashboardFilter filter) {
            policy.validate(filter);

            List<SalesRecord> filtered =
                repository.findByFilter(filter);

            state = new DashboardState(
                state.version() + 1,
                DashboardStatus.FILTERED,
                filter,
                filtered.size(),
                analytics.totalSales(filtered)
            );

            return state;
        }

        Map<String, ChartSpecification> getCharts() {
            List<SalesRecord> records =
                repository.findByFilter(state.filter());

            return analytics.createSpecifications(records);
        }

        DashboardState getState() {
            return state;
        }
    }

    // --------------------------------------------------
    // 6. HTML AND SVG REPORTING
    // --------------------------------------------------

    static class ReportService {

        private static String header(String title) {
            return "<svg xmlns=\"http://www.w3.org/2000/svg\" " +
                "viewBox=\"0 0 720 400\">" +
                "<rect width=\"720\" height=\"400\" fill=\"white\"/>" +
                "<text x=\"25\" y=\"35\" font-size=\"20\">" +
                escape(title) + "</text>";
        }

        private static String escape(String value) {
            return value.replace("&", "&amp;")
                .replace("<", "&lt;")
                .replace(">", "&gt;")
                .replace("\"", "&quot;")
                .replace("'", "&#39;");
        }

        private static String renderBar(
            Map<String, Double> data,
            String title
        ) {
            double maximum = data.values().stream()
                .mapToDouble(Double::doubleValue)
                .max().orElse(1);

            StringBuilder svg = new StringBuilder(header(title));
            int index = 0;

            for (var entry : data.entrySet()) {
                double width = entry.getValue() / maximum * 430;
                int y = 75 + index++ * 85;

                svg.append("<text x=\"15\" y=\"")
                    .append(y + 20).append("\">")
                    .append(escape(entry.getKey()))
                    .append("</text>");

                svg.append("<rect x=\"180\" y=\"")
                    .append(y).append("\" width=\"")
                    .append(width)
                    .append("\" height=\"35\" fill=\"#3274a1\"/>");
            }

            return svg.append("</svg>").toString();
        }

        private static String renderLine(
            Map<String, Double> data,
            String title
        ) {
            double min = data.values().stream()
                .mapToDouble(Double::doubleValue).min().orElse(0);

            double max = data.values().stream()
                .mapToDouble(Double::doubleValue).max().orElse(1);

            double span = Math.max(1, max - min);

            StringBuilder points = new StringBuilder();

            for (int i = 0; i < MONTHS.size(); i++) {
                double value = data.getOrDefault(MONTHS.get(i), 0.0);
                double x = 55 + i * 55;
                double y = 325 - (value - min) / span * 240;

                points.append(x).append(",").append(y).append(" ");
            }

            return header(title) +
                "<polyline points=\"" + points +
                "\" fill=\"none\" stroke=\"#e45756\" " +
                "stroke-width=\"3\"/></svg>";
        }

        private static String renderScatter(
            List<List<Double>> data,
            String title
        ) {
            double minX = data.stream().mapToDouble(p -> p.get(0))
                .min().orElse(0);
            double maxX = data.stream().mapToDouble(p -> p.get(0))
                .max().orElse(1);
            double minY = data.stream().mapToDouble(p -> p.get(1))
                .min().orElse(0);
            double maxY = data.stream().mapToDouble(p -> p.get(1))
                .max().orElse(1);

            StringBuilder svg = new StringBuilder(header(title));

            for (var point : data) {
                double x = 50 + (point.get(0) - minX) /
                    Math.max(1, maxX - minX) * 620;

                double y = 330 - (point.get(1) - minY) /
                    Math.max(1, maxY - minY) * 260;

                svg.append("<circle cx=\"").append(x)
                    .append("\" cy=\"").append(y)
                    .append("\" r=\"4\" fill=\"#4c956c\"/>");
            }

            return svg.append("</svg>").toString();
        }

        private static String renderTreemap(
            Map<String, Double> data,
            String title
        ) {
            double total = data.values().stream()
                .mapToDouble(Double::doubleValue).sum();

            if (total <= 0) {
                throw new ValidationException("Invalid treemap values.");
            }

            String[] colors = {"#3274a1", "#e45756", "#4c956c"};
            StringBuilder svg = new StringBuilder(header(title));

            double x = 20;
            int index = 0;

            for (var entry : data.entrySet()) {
                double width = entry.getValue() / total * 680;

                svg.append("<rect x=\"").append(x)
                    .append("\" y=\"75\" width=\"").append(width)
                    .append("\" height=\"270\" fill=\"")
                    .append(colors[index++ % colors.length])
                    .append("\" stroke=\"white\"/>");

                svg.append("<text x=\"").append(x + width / 2)
                    .append("\" y=\"200\" fill=\"white\" ")
                    .append("text-anchor=\"middle\">")
                    .append(escape(entry.getKey()))
                    .append("</text>");

                x += width;
            }

            return svg.append("</svg>").toString();
        }

        private static String renderHeatmap(
            Map<String, Double> data,
            String title
        ) {
            double maximum = data.values().stream()
                .mapToDouble(Double::doubleValue).max().orElse(1);

            StringBuilder svg = new StringBuilder(header(title));
            int index = 0;

            for (var entry : data.entrySet()) {
                int x = 20 + index % 12 * 57;
                int y = 75 + index / 12 * 85;
                int intensity = (int) (entry.getValue() / maximum * 170);

                svg.append("<rect x=\"").append(x)
                    .append("\" y=\"").append(y)
                    .append("\" width=\"54\" height=\"55\" ")
                    .append("fill=\"rgb(")
                    .append(245 - intensity).append(",")
                    .append(245 - intensity / 2).append(",245)\"/>");

                index++;
            }

            return svg.append("</svg>").toString();
        }

        private static String renderMap(
            Map<String, Double> data,
            String title
        ) {
            StringBuilder svg = new StringBuilder(header(title));

            for (var entry : data.entrySet()) {
                Location location = REGIONS.get(entry.getKey());

                double x = 80 + (location.longitude() - 70) / 25 * 550;
                double y = 330 - (location.latitude() - 5) / 35 * 260;

                svg.append("<circle cx=\"").append(x)
                    .append("\" cy=\"").append(y)
                    .append("\" r=\"12\" fill=\"#e45756\"/>");

                svg.append("<text x=\"").append(x)
                    .append("\" y=\"").append(y - 17)
                    .append("\" text-anchor=\"middle\">")
                    .append(escape(entry.getKey()))
                    .append("</text>");
            }

            return svg.append("</svg>").toString();
        }

        private static String renderBoxPlot(
            Map<String, BoxStatistics> data,
            String title
        ) {
            double min = data.values().stream()
                .mapToDouble(BoxStatistics::minimum).min().orElse(0);

            double max = data.values().stream()
                .mapToDouble(BoxStatistics::maximum).max().orElse(1);

            double span = Math.max(1, max - min);

            java.util.function.DoubleUnaryOperator scale =
                value -> 330 - (value - min) / span * 250;

            StringBuilder svg = new StringBuilder(header(title));
            int index = 0;

            for (var entry : data.entrySet()) {
                BoxStatistics box = entry.getValue();
                int x = 220 + index++ * 160;

                svg.append("<line x1=\"").append(x)
                    .append("\" x2=\"").append(x)
                    .append("\" y1=\"").append(scale.applyAsDouble(box.maximum()))
                    .append("\" y2=\"").append(scale.applyAsDouble(box.minimum()))
                    .append("\" stroke=\"#333\"/>");

                svg.append("<rect x=\"").append(x - 35)
                    .append("\" y=\"").append(scale.applyAsDouble(box.q3()))
                    .append("\" width=\"70\" height=\"")
                    .append(scale.applyAsDouble(box.q1()) -
                        scale.applyAsDouble(box.q3()))
                    .append("\" fill=\"#75b9be\" stroke=\"#333\"/>");

                svg.append("<line x1=\"").append(x - 35)
                    .append("\" x2=\"").append(x + 35)
                    .append("\" y1=\"").append(scale.applyAsDouble(box.median()))
                    .append("\" y2=\"").append(scale.applyAsDouble(box.median()))
                    .append("\" stroke=\"#d62828\" stroke-width=\"3\"/>");

                svg.append("<text x=\"").append(x)
                    .append("\" y=\"370\" text-anchor=\"middle\">")
                    .append(escape(entry.getKey()))
                    .append("</text>");
            }

            return svg.append("</svg>").toString();
        }

        void generate(
            DashboardService dashboard,
            Path destination
        ) {
            Map<String, ChartSpecification> charts = dashboard.getCharts();

            try {
                StringBuilder document = new StringBuilder("""
                    <!DOCTYPE html>
                    <html lang="en">
                    <head>
                    <meta charset="UTF-8">
                    <title>Tableau Visualization Dashboard</title>
                    <style>
                    body{font-family:Arial;background:#f3f5f7;margin:25px}
                    section{background:white;padding:15px;margin:15px 0}
                    svg{width:100%;max-width:900px;height:auto}
                    </style>
                    </head>
                    <body>
                    <h1>Enterprise Visualization Dashboard</h1>
                    """);

                for (var entry : charts.entrySet()) {
                    ChartSpecification chart = entry.getValue();

                    String svg = switch (chart.type()) {
                        case BAR, TREEMAP ->
                            chart.type() == ChartType.BAR
                                ? renderBar(
                                    castMap(chart.data()), chart.title())
                                : renderTreemap(
                                    castMap(chart.data()), chart.title());

                        case LINE ->
                            renderLine(castMap(chart.data()), chart.title());

                        case SCATTER ->
                            renderScatter(
                                castList(chart.data()), chart.title());

                        case MAP ->
                            renderMap(castMap(chart.data()), chart.title());

                        case HEATMAP ->
                            renderHeatmap(
                                castMap(chart.data()), chart.title());

                        case BOX_PLOT ->
                            renderBoxPlot(
                                castMap(chart.data()), chart.title());
                    };

                    document.append("<section><h2>")
                        .append(escape(chart.title()))
                        .append("</h2>")
                        .append(svg)
                        .append("</section>");
                }

                document.append("</body></html>");

                Path parent = destination.toAbsolutePath().getParent();

                if (parent != null) {
                    Files.createDirectories(parent);
                }

                Path temporary = Files.createTempFile(
                    parent,
                    "tableau-report-",
                    ".tmp"
                );

                try {
                    Files.writeString(
                        temporary,
                        document,
                        StandardCharsets.UTF_8
                    );

                    try {
                        Files.move(
                            temporary,
                            destination,
                            java.nio.file.StandardCopyOption.REPLACE_EXISTING,
                            java.nio.file.StandardCopyOption.ATOMIC_MOVE
                        );
                    } catch (java.nio.file.AtomicMoveNotSupportedException ex) {
                        Files.move(
                            temporary,
                            destination,
                            java.nio.file.StandardCopyOption.REPLACE_EXISTING
                        );
                    }
                } finally {
                    Files.deleteIfExists(temporary);
                }

            } catch (IOException ex) {
                throw new ReportException("Report generation failed.", ex);
            }
        }

        @SuppressWarnings("unchecked")
        private static Map<String, Double> castMap(Object data) {
            return (Map<String, Double>) data;
        }

        @SuppressWarnings("unchecked")
        private static List<List<Double>> castList(Object data) {
            return (List<List<Double>>) data;
        }
    }

    // --------------------------------------------------
    // 7. EXECUTION AND TESTING
    // --------------------------------------------------

    public static void main(String[] args) {
        try {
            List<SalesRecord> records = createDataset();

            if (records.size() != 180) {
                throw new IllegalStateException("Invalid record count.");
            }

            SalesRepository repository = new SalesRepository(records);
            DashboardService dashboard = new DashboardService(repository);

            DashboardState filtered = dashboard.applyFilter(
                new DashboardFilter("North", "Technology", null)
            );

            if (filtered.recordCount() != 12) {
                throw new IllegalStateException("Filtering failed.");
            }

            DashboardState complete = dashboard.applyFilter(
                new DashboardFilter(null, null, null)
            );

            if (complete.recordCount() != 180) {
                throw new IllegalStateException("Reset failed.");
            }

            Map<String, ChartSpecification> charts =
                dashboard.getCharts();

            if (charts.size() != 7) {
                throw new IllegalStateException(
                    "Visualization count mismatch."
                );
            }

            Path output = Path.of("tableau_visualization.html");

            new ReportService().generate(dashboard, output);

            System.out.println("Records: " + records.size());
            System.out.println("Sales: " + complete.totalSales());
            System.out.println("Charts: " + charts.keySet());
            System.out.println("Report: " + output.toAbsolutePath());
            System.out.println("All validation tests passed.");

        } catch (Exception ex) {
            System.err.println("Application failed: " + ex.getMessage());
            System.exit(1);
        }
    }
}
