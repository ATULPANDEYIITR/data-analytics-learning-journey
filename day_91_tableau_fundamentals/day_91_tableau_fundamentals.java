import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.TreeMap;
import java.util.function.Predicate;
import java.util.stream.Collectors;

/*
 * Tableau Fundamentals
 *
 * Enterprise-oriented analytical workbook simulation.
 *
 * Java 17
 * No third-party dependencies.
 *
 * Features:
 * - Typed analytical fields
 * - Dimension and measure classification
 * - Data source validation
 * - Aggregation services
 * - Calculated measures
 * - Worksheet lifecycle
 * - Dashboard filtering
 * - Story management
 * - Immutable result objects
 * - Explicit application errors
 */

public class TableauFundamentals {

    enum FieldRole {
        DIMENSION,
        MEASURE
    }

    enum DataType {
        STRING,
        NUMBER
    }

    enum Aggregation {
        SUM,
        AVG,
        MIN,
        MAX,
        COUNT,
        COUNTD
    }

    enum VisualizationType {
        BAR,
        LINE,
        PIE,
        SCATTER,
        TABLE
    }

    enum WorksheetState {
        CREATED,
        RENDERED,
        FAILED
    }

    static class AnalyticsException extends RuntimeException {
        AnalyticsException(String message) {
            super(message);
        }
    }

    record FieldDefinition(
        String name,
        FieldRole role,
        DataType type,
        boolean continuous
    ) {
        FieldDefinition {
            if (name == null || name.isBlank()) {
                throw new AnalyticsException(
                    "Field name is required"
                );
            }

            Objects.requireNonNull(role);
            Objects.requireNonNull(type);
        }
    }

    record SalesRecord(
        String orderId,
        String region,
        String category,
        String segment,
        double sales,
        double profit,
        int quantity,
        double discount
    ) {
        SalesRecord {
            if (orderId == null || orderId.isBlank()
                || region == null || region.isBlank()
                || category == null || category.isBlank()
                || segment == null || segment.isBlank()) {
                throw new AnalyticsException(
                    "Categorical values cannot be empty"
                );
            }

            if (!Double.isFinite(sales)
                || !Double.isFinite(profit)
                || !Double.isFinite(discount)
                || sales < 0
                || quantity < 0
                || discount < 0
                || discount > 1) {
                throw new AnalyticsException(
                    "Invalid numerical values"
                );
            }
        }

        double measure(String name) {
            return switch (name) {
                case "Sales" -> sales;
                case "Profit" -> profit;
                case "Quantity" -> quantity;
                case "Discount" -> discount;
                case "ProfitMargin" ->
                    sales == 0 ? 0 : profit / sales;
                default -> throw new AnalyticsException(
                    "Unknown measure: " + name
                );
            };
        }

        String dimension(String name) {
            return switch (name) {
                case "OrderID" -> orderId;
                case "Region" -> region;
                case "Category" -> category;
                case "Segment" -> segment;
                default -> throw new AnalyticsException(
                    "Unknown dimension: " + name
                );
            };
        }
    }

    record AggregateValue(
        String dimension,
        double value
    ) {}

    record WorksheetConfiguration(
        String name,
        VisualizationType visualization,
        String dimension,
        String measure,
        Aggregation aggregation
    ) {
        WorksheetConfiguration {
            if (name == null || name.isBlank()) {
                throw new AnalyticsException(
                    "Worksheet name is required"
                );
            }

            Objects.requireNonNull(visualization);
            Objects.requireNonNull(aggregation);
        }
    }

    static class DataSource {

        private final String name;

        private final Map<String, FieldDefinition> definitions;

        private final List<SalesRecord> records;

        DataSource(String name, List<SalesRecord> records) {
            this.name = Objects.requireNonNull(name);

            this.records = new ArrayList<>();
            this.definitions = new LinkedHashMap<>();

            registerFields();

            for (SalesRecord record : records) {
                addRecord(record);
            }
        }

        private void registerFields() {
            List<FieldDefinition> fields = List.of(
                new FieldDefinition(
                    "OrderID", FieldRole.DIMENSION,
                    DataType.STRING, false
                ),
                new FieldDefinition(
                    "Region", FieldRole.DIMENSION,
                    DataType.STRING, false
                ),
                new FieldDefinition(
                    "Category", FieldRole.DIMENSION,
                    DataType.STRING, false
                ),
                new FieldDefinition(
                    "Segment", FieldRole.DIMENSION,
                    DataType.STRING, false
                ),
                new FieldDefinition(
                    "Sales", FieldRole.MEASURE,
                    DataType.NUMBER, true
                ),
                new FieldDefinition(
                    "Profit", FieldRole.MEASURE,
                    DataType.NUMBER, true
                ),
                new FieldDefinition(
                    "Quantity", FieldRole.MEASURE,
                    DataType.NUMBER, false
                ),
                new FieldDefinition(
                    "Discount", FieldRole.MEASURE,
                    DataType.NUMBER, true
                ),
                new FieldDefinition(
                    "ProfitMargin", FieldRole.MEASURE,
                    DataType.NUMBER, true
                )
            );

            for (FieldDefinition definition : fields) {
                definitions.put(definition.name(), definition);
            }
        }

        private void addRecord(SalesRecord record) {
            Objects.requireNonNull(record);

            boolean duplicate = records.stream()
                .anyMatch(existing ->
                    existing.orderId().equals(record.orderId())
                );

            if (duplicate) {
                throw new AnalyticsException(
                    "Duplicate order ID: " + record.orderId()
                );
            }

            records.add(record);
        }

        String getName() {
            return name;
        }

        int size() {
            return records.size();
        }

        List<FieldDefinition> getDefinitions() {
            return List.copyOf(definitions.values());
        }

        void validateFields(
            String dimension,
            String measure
        ) {
            FieldDefinition dimensionField =
                definitions.get(dimension);

            FieldDefinition measureField =
                definitions.get(measure);

            if (dimensionField == null || measureField == null) {
                throw new AnalyticsException(
                    "Unknown worksheet field"
                );
            }

            if (dimensionField.role() != FieldRole.DIMENSION) {
                throw new AnalyticsException(
                    "Grouping field must be a dimension"
                );
            }

            if (measureField.role() != FieldRole.MEASURE) {
                throw new AnalyticsException(
                    "Aggregation field must be a measure"
                );
            }
        }

        List<SalesRecord> select(
            Predicate<SalesRecord> predicate
        ) {
            return records.stream()
                .filter(predicate)
                .toList();
        }

        Map<String, List<Double>> group(
            List<SalesRecord> selected,
            String dimension,
            String measure
        ) {
            validateFields(dimension, measure);

            return selected.stream().collect(
                Collectors.groupingBy(
                    record -> record.dimension(dimension),
                    TreeMap::new,
                    Collectors.mapping(
                        record -> record.measure(measure),
                        Collectors.toList()
                    )
                )
            );
        }

        List<AggregateValue> aggregate(
            String dimension,
            String measure,
            Aggregation aggregation,
            Predicate<SalesRecord> predicate
        ) {
            List<SalesRecord> selected = select(predicate);

            Map<String, List<Double>> groups =
                group(selected, dimension, measure);

            List<AggregateValue> result = new ArrayList<>();

            for (var entry : groups.entrySet()) {
                List<Double> values = entry.getValue();

                double total = values.stream()
                    .mapToDouble(Double::doubleValue)
                    .sum();

                double value = switch (aggregation) {
                    case SUM -> total;
                    case AVG -> total / values.size();
                    case MIN -> values.stream()
                        .mapToDouble(Double::doubleValue)
                        .min()
                        .orElse(0);
                    case MAX -> values.stream()
                        .mapToDouble(Double::doubleValue)
                        .max()
                        .orElse(0);
                    case COUNT -> values.size();
                    case COUNTD -> values.stream()
                        .distinct()
                        .count();
                };

                result.add(
                    new AggregateValue(entry.getKey(), value)
                );
            }

            return List.copyOf(result);
        }

        void displayMetadata() {
            System.out.println("\nDATA SOURCE: " + name);
            System.out.println("Rows: " + records.size());

            definitions.values().forEach(definition ->
                System.out.printf(
                    "%-15s | %-10s | %-10s | %s%n",
                    definition.name(),
                    definition.role(),
                    definition.type(),
                    definition.continuous()
                        ? "Continuous"
                        : "Discrete"
                )
            );
        }
    }

    static class Worksheet {

        private final WorksheetConfiguration configuration;

        private WorksheetState state = WorksheetState.CREATED;

        private List<AggregateValue> results = List.of();

        Worksheet(WorksheetConfiguration configuration) {
            this.configuration = configuration;
        }

        void render(
            DataSource source,
            Predicate<SalesRecord> filter
        ) {
            try {
                source.validateFields(
                    configuration.dimension(),
                    configuration.measure()
                );

                results = source.aggregate(
                    configuration.dimension(),
                    configuration.measure(),
                    configuration.aggregation(),
                    filter
                );

                state = WorksheetState.RENDERED;

            } catch (RuntimeException exception) {
                state = WorksheetState.FAILED;
                throw exception;
            }
        }

        String name() {
            return configuration.name();
        }

        WorksheetState state() {
            return state;
        }

        List<AggregateValue> results() {
            return List.copyOf(results);
        }

        void display() {
            System.out.println(
                "\nWORKSHEET: " + configuration.name()
                + " [" + state + "]"
            );

            for (AggregateValue result : results) {
                System.out.printf(
                    "%-22s %12.2f%n",
                    result.dimension(),
                    result.value()
                );
            }
        }
    }

    static class FilterPolicy {

        private final Map<String, String> filters =
            new HashMap<>();

        void set(String field, String value) {
            if (field == null || field.isBlank()
                || value == null || value.isBlank()) {
                throw new AnalyticsException(
                    "Filter field and value are required"
                );
            }

            filters.put(field, value);
        }

        void clear() {
            filters.clear();
        }

        Predicate<SalesRecord> predicate() {
            Map<String, String> snapshot =
                Map.copyOf(filters);

            return record -> snapshot.entrySet().stream()
                .allMatch(entry ->
                    record.dimension(entry.getKey())
                        .equals(entry.getValue())
                );
        }
    }

    static class Dashboard {

        private final String name;

        private final DataSource source;

        private final Map<String, Worksheet> worksheets =
            new LinkedHashMap<>();

        private final FilterPolicy filterPolicy =
            new FilterPolicy();

        Dashboard(String name, DataSource source) {
            this.name = name;
            this.source = source;
        }

        void addWorksheet(Worksheet worksheet) {
            if (worksheets.containsKey(worksheet.name())) {
                throw new AnalyticsException(
                    "Duplicate worksheet: " + worksheet.name()
                );
            }

            worksheets.put(worksheet.name(), worksheet);
        }

        void setFilter(String field, String value) {
            // Validate the filter as a dimension before applying it.
            FieldDefinition definition = source.getDefinitions()
                .stream()
                .filter(item -> item.name().equals(field))
                .findFirst()
                .orElseThrow(() ->
                    new AnalyticsException("Unknown filter field")
                );

            if (definition.role() != FieldRole.DIMENSION) {
                throw new AnalyticsException(
                    "Dashboard categorical filter requires a dimension"
                );
            }

            filterPolicy.set(field, value);
        }

        void clearFilters() {
            filterPolicy.clear();
        }

        void render() {
            System.out.println("\nDASHBOARD: " + name);

            Predicate<SalesRecord> predicate =
                filterPolicy.predicate();

            worksheets.values().forEach(worksheet -> {
                worksheet.render(source, predicate);
                worksheet.display();
            });
        }
    }

    record StoryPoint(
        String title,
        String worksheet,
        String observation
    ) {
        StoryPoint {
            if (title == null || title.isBlank()
                || worksheet == null || worksheet.isBlank()
                || observation == null || observation.isBlank()) {
                throw new AnalyticsException(
                    "Invalid story point"
                );
            }
        }
    }

    static class Story {

        private final String name;

        private final List<StoryPoint> points =
            new ArrayList<>();

        Story(String name) {
            this.name = name;
        }

        void addPoint(StoryPoint point) {
            points.add(Objects.requireNonNull(point));
        }

        void present() {
            System.out.println("\nSTORY: " + name);

            for (int i = 0; i < points.size(); i++) {
                StoryPoint point = points.get(i);

                System.out.println(
                    "\n" + (i + 1) + ". " + point.title()
                );

                System.out.println(
                    "Worksheet: " + point.worksheet()
                );

                System.out.println(
                    "Observation: " + point.observation()
                );
            }
        }
    }

    static List<SalesRecord> createSampleRecords() {
        return List.of(
            new SalesRecord("O001", "East", "Technology", "Consumer", 1200, 240, 4, 0.10),
            new SalesRecord("O002", "West", "Furniture", "Corporate", 850, 80, 2, 0.20),
            new SalesRecord("O003", "North", "Office Supplies", "Home Office", 430, 95, 8, 0.05),
            new SalesRecord("O004", "South", "Technology", "Corporate", 2100, 500, 5, 0.15),
            new SalesRecord("O005", "East", "Furniture", "Consumer", 760, -60, 3, 0.25),
            new SalesRecord("O006", "West", "Technology", "Home Office", 1650, 330, 3, 0.10),
            new SalesRecord("O007", "North", "Furniture", "Corporate", 920, 140, 4, 0.05),
            new SalesRecord("O008", "South", "Office Supplies", "Consumer", 380, 65, 10, 0.00),
            new SalesRecord("O009", "East", "Technology", "Corporate", 2450, 610, 6, 0.10),
            new SalesRecord("O010", "West", "Office Supplies", "Consumer", 510, 110, 12, 0.05)
        );
    }

    public static void main(String[] args) {

        try {
            System.out.println("TABLEAU FUNDAMENTALS");
            System.out.println("====================");

            DataSource source = new DataSource(
                "Retail Sales",
                createSampleRecords()
            );

            source.displayMetadata();

            Worksheet regionalSales = new Worksheet(
                new WorksheetConfiguration(
                    "Regional Sales",
                    VisualizationType.BAR,
                    "Region",
                    "Sales",
                    Aggregation.SUM
                )
            );

            Worksheet categoryProfit = new Worksheet(
                new WorksheetConfiguration(
                    "Category Profit",
                    VisualizationType.BAR,
                    "Category",
                    "Profit",
                    Aggregation.SUM
                )
            );

            Worksheet regionalMargin = new Worksheet(
                new WorksheetConfiguration(
                    "Regional Profit Margin",
                    VisualizationType.TABLE,
                    "Region",
                    "ProfitMargin",
                    Aggregation.AVG
                )
            );

            Dashboard dashboard = new Dashboard(
                "Executive Sales Dashboard",
                source
            );

            dashboard.addWorksheet(regionalSales);
            dashboard.addWorksheet(categoryProfit);
            dashboard.addWorksheet(regionalMargin);

            System.out.println("\nINITIAL DASHBOARD");

            dashboard.render();

            dashboard.setFilter(
                "Segment",
                "Corporate"
            );

            System.out.println("\nCORPORATE DASHBOARD");

            dashboard.render();

            dashboard.clearFilters();

            Story story = new Story(
                "Retail Business Performance"
            );

            story.addPoint(new StoryPoint(
                "Regional sales comparison",
                "Regional Sales",
                "Compare aggregated sales by geographic region."
            ));

            story.addPoint(new StoryPoint(
                "Category profitability",
                "Category Profit",
                "Identify profitable and loss-making categories."
            ));

            story.addPoint(new StoryPoint(
                "Regional margins",
                "Regional Profit Margin",
                "Evaluate average row-level profit margins."
            ));

            story.present();

            System.out.println("\nVALIDATION");

            if (source.size() != 10) {
                throw new AnalyticsException(
                    "Unexpected source record count"
                );
            }

            List<AggregateValue> totals = source.aggregate(
                "Region",
                "Sales",
                Aggregation.SUM,
                record -> true
            );

            double totalSales = totals.stream()
                .mapToDouble(AggregateValue::value)
                .sum();

            if (Math.abs(totalSales - 11250.0) > 0.001) {
                throw new AnalyticsException(
                    "Total sales validation failed"
                );
            }

            try {
                source.aggregate(
                    "Sales",
                    "Region",
                    Aggregation.SUM,
                    record -> true
                );
            } catch (AnalyticsException exception) {
                System.out.println(
                    "Expected field-role error: "
                    + exception.getMessage()
                );
            }

            System.out.printf(
                "Total sales: %.2f%n",
                totalSales
            );

            System.out.println(
                "All validation checks passed."
            );

        } catch (RuntimeException exception) {
            System.err.println(
                "Application failure: " + exception.getMessage()
            );

            System.exit(1);
        }
    }
}
