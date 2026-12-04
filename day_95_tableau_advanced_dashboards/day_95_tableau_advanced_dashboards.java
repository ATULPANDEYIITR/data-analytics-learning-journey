import java.util.*;
import java.util.concurrent.*;
import java.util.concurrent.atomic.AtomicLong;
import java.util.stream.Collectors;

/**
 * Tableau Advanced Dashboards
 *
 * Enterprise dashboard governance, filter execution,
 * action processing, navigation, storytelling and
 * performance monitoring.
 *
 * Java version: 17
 * Dependencies: Java standard library.
 */
public class TableauAdvancedDashboards {

    enum ActionType {
        FILTER,
        HIGHLIGHT,
        NAVIGATION,
        PARAMETER
    }

    enum SheetStatus {
        ACTIVE,
        INACTIVE,
        LOADING,
        FAILED
    }

    enum FilterOperator {
        EQUAL,
        IN,
        BETWEEN,
        GREATER_THAN,
        LESS_THAN
    }

    enum Metric {
        SALES,
        PROFIT,
        QUANTITY
    }

    enum AggregationType {
        SUM,
        AVERAGE,
        COUNT,
        MINIMUM,
        MAXIMUM
    }

    enum ReviewStatus {
        VALID,
        INVALID,
        PENDING
    }

    static class DashboardException extends RuntimeException {
        DashboardException(String message) {
            super(message);
        }
    }

    static class ValidationException extends DashboardException {
        ValidationException(String message) {
            super(message);
        }
    }

    record SalesRecord(
        String orderId,
        String region,
        String category,
        String product,
        double sales,
        double profit,
        int quantity
    ) {
        SalesRecord {
            if (orderId == null || orderId.isBlank()) {
                throw new ValidationException("Order ID is required.");
            }

            if (region == null || region.isBlank()) {
                throw new ValidationException("Region is required.");
            }

            if (category == null || category.isBlank()) {
                throw new ValidationException("Category is required.");
            }

            if (!Double.isFinite(sales) || sales < 0) {
                throw new ValidationException("Invalid sales.");
            }

            if (!Double.isFinite(profit)) {
                throw new ValidationException("Invalid profit.");
            }

            if (quantity < 0) {
                throw new ValidationException("Invalid quantity.");
            }
        }

        double measure(Metric metric) {
            return switch (metric) {
                case SALES -> sales;
                case PROFIT -> profit;
                case QUANTITY -> quantity;
            };
        }

        String dimension(String name) {
            return switch (name) {
                case "region" -> region;
                case "category" -> category;
                case "product" -> product;
                default -> throw new ValidationException(
                    "Unsupported dimension: " + name
                );
            };
        }
    }

    record DashboardFilter(
        String name,
        String field,
        FilterOperator operator,
        Object value
    ) {
        DashboardFilter {
            if (name == null || name.isBlank()) {
                throw new ValidationException("Filter name required.");
            }

            Set<String> fields = Set.of(
                "sales", "profit", "quantity",
                "region", "category", "product"
            );

            if (!fields.contains(field)) {
                throw new ValidationException("Unsupported filter field.");
            }

            Objects.requireNonNull(operator);
            Objects.requireNonNull(value);

            if (operator == FilterOperator.BETWEEN) {
                if (!(value instanceof List<?> list) ||
                    list.size() != 2 ||
                    !(list.get(0) instanceof Number lower) ||
                    !(list.get(1) instanceof Number upper) ||
                    lower.doubleValue() > upper.doubleValue()) {
                    throw new ValidationException("Invalid filter range.");
                }
            }

            if (
                operator == FilterOperator.IN &&
                !(value instanceof Collection<?>)
            ) {
                throw new ValidationException("IN requires a collection.");
            }
        }

        boolean matches(SalesRecord record) {
            Object actual = switch (field) {
                case "sales" -> record.sales();
                case "profit" -> record.profit();
                case "quantity" -> record.quantity();
                case "region" -> record.region();
                case "category" -> record.category();
                case "product" -> record.product();
                default -> throw new ValidationException("Invalid field.");
            };

            return switch (operator) {
                case EQUAL -> actual.equals(value);

                case IN -> ((Collection<?>) value).contains(actual);

                case BETWEEN -> {
                    List<?> range = (List<?>) value;
                    double number = ((Number) actual).doubleValue();
                    double lower = ((Number) range.get(0)).doubleValue();
                    double upper = ((Number) range.get(1)).doubleValue();

                    yield number >= lower && number <= upper;
                }

                case GREATER_THAN ->
                    ((Number) actual).doubleValue() >
                    ((Number) value).doubleValue();

                case LESS_THAN ->
                    ((Number) actual).doubleValue() <
                    ((Number) value).doubleValue();
            };
        }
    }

    record DashboardAction(
        String id,
        ActionType type,
        String sourceSheet,
        String targetSheet,
        String parameter,
        String field,
        boolean enabled
    ) {
        DashboardAction {
            if (id == null || id.isBlank()) {
                throw new ValidationException("Action ID required.");
            }

            Objects.requireNonNull(type);

            if (sourceSheet == null || sourceSheet.isBlank()) {
                throw new ValidationException("Source sheet required.");
            }
        }
    }

    record StatusCheck(
        String name,
        ReviewStatus status,
        String description
    ) {
        StatusCheck {
            Objects.requireNonNull(status);

            if (name == null || name.isBlank()) {
                throw new ValidationException("Check name required.");
            }
        }
    }

    record DashboardPolicy(
        int minimumRequiredChecks,
        boolean requireResolvedFilters,
        boolean permitNavigationOutsideWorkspace,
        double maximumQueryLatencyMs
    ) {
        DashboardPolicy {
            if (minimumRequiredChecks < 0) {
                throw new ValidationException("Invalid check threshold.");
            }

            if (
                !Double.isFinite(maximumQueryLatencyMs) ||
                maximumQueryLatencyMs <= 0
            ) {
                throw new ValidationException("Invalid latency limit.");
            }
        }
    }

    record StoryPoint(
        String title,
        String observation,
        double value,
        String implication
    ) {}

    record QueryResult(
        Map<String, Double> values,
        long recordsScanned,
        long recordsReturned,
        double executionTimeMs
    ) {
        QueryResult {
            values = Map.copyOf(values);
        }
    }

    static final class DashboardSheet {
        private final String name;
        private final String title;
        private final Map<String, DashboardFilter> filters =
            new LinkedHashMap<>();
        private final Set<String> highlights = new HashSet<>();

        private SheetStatus status = SheetStatus.ACTIVE;

        DashboardSheet(String name, String title) {
            if (name == null || name.isBlank()) {
                throw new ValidationException("Sheet name required.");
            }

            this.name = name;
            this.title = Objects.requireNonNull(title);
        }

        void addFilter(DashboardFilter filter) {
            filters.put(filter.name(), filter);
        }

        void removeFilter(String filterName) {
            filters.remove(filterName);
        }

        List<DashboardFilter> filters() {
            return List.copyOf(filters.values());
        }

        void highlight(String value) {
            highlights.add(value);
        }

        boolean isActive() {
            return status == SheetStatus.ACTIVE;
        }

        void setStatus(SheetStatus status) {
            this.status = Objects.requireNonNull(status);
        }

        String name() {
            return name;
        }
    }

    static final class PerformanceMonitor {
        private final Map<String, List<Double>> measurements =
            new ConcurrentHashMap<>();

        private final AtomicLong queryCount = new AtomicLong();

        <T> T measure(String operation, Callable<T> task) {
            long start = System.nanoTime();

            try {
                return task.call();
            } catch (Exception exception) {
                throw new DashboardException(
                    "Operation failed: " + exception.getMessage()
                );
            } finally {
                double elapsed =
                    (System.nanoTime() - start) / 1_000_000.0;

                measurements.computeIfAbsent(
                    operation,
                    ignored -> new CopyOnWriteArrayList<>()
                ).add(elapsed);

                queryCount.incrementAndGet();
            }
        }

        Map<String, Map<String, Double>> report() {
            Map<String, Map<String, Double>> report =
                new TreeMap<>();

            measurements.forEach((name, values) -> {
                double average = values.stream()
                    .mapToDouble(Double::doubleValue)
                    .average()
                    .orElse(0);

                double maximum = values.stream()
                    .mapToDouble(Double::doubleValue)
                    .max()
                    .orElse(0);

                report.put(
                    name,
                    Map.of(
                        "averageMs", average,
                        "maximumMs", maximum
                    )
                );
            });

            return Map.copyOf(report);
        }

        long queryCount() {
            return queryCount.get();
        }
    }

    static final class DashboardService {
        private final List<SalesRecord> records;
        private final Map<String, DashboardSheet> sheets =
            new LinkedHashMap<>();
        private final Map<String, DashboardAction> actions =
            new LinkedHashMap<>();

        private final Map<String, Object> parameters =
            new HashMap<>();

        private final Deque<String> navigationHistory =
            new ArrayDeque<>();

        private final List<StatusCheck> statusChecks =
            new ArrayList<>();

        private final DashboardPolicy policy;
        private final PerformanceMonitor monitor =
            new PerformanceMonitor();

        private String currentDashboard;

        DashboardService(
            List<SalesRecord> input,
            DashboardPolicy policy
        ) {
            if (input == null || input.isEmpty()) {
                throw new ValidationException("Dataset cannot be empty.");
            }

            Set<String> identifiers = new HashSet<>();

            for (SalesRecord record : input) {
                if (!identifiers.add(record.orderId())) {
                    throw new ValidationException("Duplicate order ID.");
                }
            }

            this.records = List.copyOf(input);
            this.policy = Objects.requireNonNull(policy);
        }

        void registerSheet(DashboardSheet sheet) {
            if (sheets.putIfAbsent(sheet.name(), sheet) != null) {
                throw new ValidationException("Duplicate dashboard sheet.");
            }

            if (currentDashboard == null) {
                currentDashboard = sheet.name();
                navigationHistory.push(sheet.name());
            }
        }

        void registerAction(DashboardAction action) {
            if (!sheets.containsKey(action.sourceSheet())) {
                throw new ValidationException("Unknown action source.");
            }

            if (actions.containsKey(action.id())) {
                throw new ValidationException("Duplicate action.");
            }

            if (
                action.type() == ActionType.FILTER &&
                !sheets.containsKey(action.targetSheet())
            ) {
                throw new ValidationException("Unknown filter target.");
            }

            if (
                action.type() == ActionType.NAVIGATION &&
                !policy.permitNavigationOutsideWorkspace() &&
                !sheets.containsKey(action.targetSheet())
            ) {
                throw new ValidationException(
                    "Navigation target is outside the workspace."
                );
            }

            actions.put(action.id(), action);
        }

        void addFilter(String sheetName, DashboardFilter filter) {
            DashboardSheet sheet = sheets.get(sheetName);

            if (sheet == null) {
                throw new ValidationException("Unknown sheet.");
            }

            sheet.addFilter(filter);
        }

        List<SalesRecord> filteredRecords(String sheetName) {
            DashboardSheet sheet = sheets.get(sheetName);

            if (sheet == null || !sheet.isActive()) {
                throw new DashboardException("Sheet is unavailable.");
            }

            return monitor.measure(
                "filter:" + sheetName,
                () -> records.stream()
                    .filter(record ->
                        sheet.filters().stream()
                            .allMatch(filter -> filter.matches(record))
                    )
                    .collect(Collectors.toUnmodifiableList())
            );
        }

        QueryResult aggregate(
            String sheetName,
            String dimension,
            Metric metric,
            AggregationType aggregation
        ) {
            return monitor.measure(
                "aggregate:" + sheetName,
                () -> {
                    long start = System.nanoTime();

                    List<SalesRecord> filtered =
                        filteredRecords(sheetName);

                    Map<String, List<Double>> groups =
                        filtered.stream().collect(
                            Collectors.groupingBy(
                                record -> record.dimension(dimension),
                                TreeMap::new,
                                Collectors.mapping(
                                    record -> record.measure(metric),
                                    Collectors.toList()
                                )
                            )
                        );

                    Map<String, Double> values = new TreeMap<>();

                    groups.forEach((key, numbers) -> {
                        double sum = numbers.stream()
                            .mapToDouble(Double::doubleValue)
                            .sum();

                        double value = switch (aggregation) {
                            case SUM -> sum;
                            case AVERAGE -> sum / numbers.size();
                            case COUNT -> numbers.size();
                            case MINIMUM -> numbers.stream()
                                .mapToDouble(Double::doubleValue)
                                .min().orElse(0);
                            case MAXIMUM -> numbers.stream()
                                .mapToDouble(Double::doubleValue)
                                .max().orElse(0);
                        };

                        values.put(key, value);
                    });

                    double elapsed =
                        (System.nanoTime() - start) / 1_000_000.0;

                    return new QueryResult(
                        values,
                        records.size(),
                        filtered.size(),
                        elapsed
                    );
                }
            );
        }

        void executeAction(String actionId, Object selectedValue) {
            DashboardAction action = actions.get(actionId);

            if (action == null || !action.enabled()) {
                throw new DashboardException("Action unavailable.");
            }

            switch (action.type()) {
                case FILTER -> {
                    DashboardFilter filter = new DashboardFilter(
                        "action:" + action.id(),
                        action.field(),
                        FilterOperator.EQUAL,
                        selectedValue
                    );

                    addFilter(action.targetSheet(), filter);
                }

                case HIGHLIGHT -> {
                    if (selectedValue == null) {
                        throw new ValidationException(
                            "Highlight value is required."
                        );
                    }

                    sheets.get(action.sourceSheet())
                        .highlight(selectedValue.toString());
                }

                case NAVIGATION -> navigate(action.targetSheet());

                case PARAMETER -> {
                    if (
                        action.parameter() == null ||
                        action.parameter().isBlank()
                    ) {
                        throw new ValidationException(
                            "Parameter name is required."
                        );
                    }

                    parameters.put(action.parameter(), selectedValue);
                }
            }
        }

        void synchronizeFilters(String source, String target) {
            DashboardSheet sourceSheet = sheets.get(source);
            DashboardSheet targetSheet = sheets.get(target);

            if (sourceSheet == null || targetSheet == null) {
                throw new ValidationException("Unknown sheet.");
            }

            for (DashboardFilter filter : sourceSheet.filters()) {
                targetSheet.addFilter(
                    new DashboardFilter(
                        "sync:" + filter.name(),
                        filter.field(),
                        filter.operator(),
                        filter.value()
                    )
                );
            }
        }

        void navigate(String destination) {
            if (destination == null || destination.isBlank()) {
                throw new ValidationException("Invalid destination.");
            }

            if (
                !policy.permitNavigationOutsideWorkspace() &&
                !sheets.containsKey(destination)
            ) {
                throw new DashboardException("Unauthorized destination.");
            }

            navigationHistory.push(destination);
            currentDashboard = destination;
        }

        String goBack() {
            if (navigationHistory.size() <= 1) {
                throw new DashboardException("No previous destination.");
            }

            navigationHistory.pop();
            currentDashboard = navigationHistory.peek();

            return currentDashboard;
        }

        void addStatusCheck(StatusCheck check) {
            statusChecks.add(check);
        }

        boolean isOperationallyHealthy() {
            long valid = statusChecks.stream()
                .filter(check -> check.status() == ReviewStatus.VALID)
                .count();

            return valid >= policy.minimumRequiredChecks() &&
                statusChecks.stream().noneMatch(
                    check -> check.status() == ReviewStatus.INVALID
                );
        }

        boolean meetsPerformancePolicy(QueryResult result) {
            return result.executionTimeMs() <=
                policy.maximumQueryLatencyMs();
        }

        List<StoryPoint> createStory(String sheetName) {
            Map<String, Double> values = aggregate(
                sheetName,
                "region",
                Metric.SALES,
                AggregationType.SUM
            ).values();

            if (values.isEmpty()) {
                return List.of();
            }

            double total = values.values().stream()
                .mapToDouble(Double::doubleValue)
                .sum();

            Map.Entry<String, Double> highest =
                values.entrySet().stream()
                    .max(Map.Entry.comparingByValue())
                    .orElseThrow();

            Map.Entry<String, Double> lowest =
                values.entrySet().stream()
                    .min(Map.Entry.comparingByValue())
                    .orElseThrow();

            return List.of(
                new StoryPoint(
                    "Sales overview",
                    "Total sales across all regions.",
                    total,
                    "Evaluate overall sales distribution."
                ),
                new StoryPoint(
                    "Leading region",
                    highest.getKey() + " has the highest sales.",
                    highest.getValue(),
                    "Investigate its successful product mix."
                ),
                new StoryPoint(
                    "Lowest-performing region",
                    lowest.getKey() + " has the lowest sales.",
                    lowest.getValue(),
                    "Investigate regional demand and profitability."
                )
            );
        }

        void printPerformance() {
            System.out.println(monitor.report());
            System.out.println(
                "Recorded operations: " + monitor.queryCount()
            );
        }

        String currentDashboard() {
            return currentDashboard;
        }
    }

    static List<SalesRecord> sampleData() {
        return List.of(
            new SalesRecord(
                "O1001", "North", "Technology", "Laptop",
                12500, 2100, 2
            ),
            new SalesRecord(
                "O1002", "South", "Furniture", "Chair",
                4500, 900, 5
            ),
            new SalesRecord(
                "O1003", "East", "Technology", "Monitor",
                7200, 1400, 3
            ),
            new SalesRecord(
                "O1004", "West", "Office Supplies", "Paper",
                1800, 250, 12
            ),
            new SalesRecord(
                "O1005", "North", "Furniture", "Desk",
                9800, 1600, 2
            ),
            new SalesRecord(
                "O1006", "South", "Technology", "Laptop",
                15000, 2800, 3
            ),
            new SalesRecord(
                "O1007", "East", "Office Supplies", "Pen",
                900, 180, 20
            ),
            new SalesRecord(
                "O1008", "West", "Furniture", "Chair",
                5200, 1000, 6
            )
        );
    }

    public static void main(String[] args) {
        DashboardPolicy policy = new DashboardPolicy(
            2,
            true,
            false,
            1000.0
        );

        DashboardService service = new DashboardService(
            sampleData(),
            policy
        );

        service.registerSheet(
            new DashboardSheet("executive", "Executive Overview")
        );

        service.registerSheet(
            new DashboardSheet("regional", "Regional Analysis")
        );

        service.registerSheet(
            new DashboardSheet("product", "Product Analysis")
        );

        service.registerAction(
            new DashboardAction(
                "north-filter",
                ActionType.FILTER,
                "executive",
                "regional",
                null,
                "region",
                true
            )
        );

        service.registerAction(
            new DashboardAction(
                "regional-navigation",
                ActionType.NAVIGATION,
                "executive",
                "regional",
                null,
                null,
                true
            )
        );

        service.registerAction(
            new DashboardAction(
                "regional-highlight",
                ActionType.HIGHLIGHT,
                "executive",
                null,
                null,
                null,
                true
            )
        );

        service.registerAction(
            new DashboardAction(
                "period-parameter",
                ActionType.PARAMETER,
                "executive",
                null,
                "reportingPeriod",
                null,
                true
            )
        );

        System.out.println("TABLEAU ADVANCED DASHBOARDS");
        System.out.println("===========================");

        System.out.println("\n1. Initial aggregation");

        QueryResult initial = service.aggregate(
            "executive",
            "region",
            Metric.SALES,
            AggregationType.SUM
        );

        System.out.println(initial.values());

        System.out.println("\n2. Interactive filter");

        service.executeAction("north-filter", "North");

        System.out.println(
            service.aggregate(
                "regional",
                "product",
                Metric.SALES,
                AggregationType.SUM
            ).values()
        );

        System.out.println("\n3. Dashboard navigation");

        service.executeAction("regional-navigation", null);
        System.out.println(service.currentDashboard());
        System.out.println("Back: " + service.goBack());

        System.out.println("\n4. Highlight interaction");

        service.executeAction("regional-highlight", "North");

        System.out.println("\n5. Parameter action");

        service.executeAction("period-parameter", "Q1-2026");

        System.out.println("\n6. Filter synchronization");

        service.synchronizeFilters("regional", "product");

        System.out.println(
            service.aggregate(
                "product",
                "category",
                Metric.SALES,
                AggregationType.SUM
            ).values()
        );

        System.out.println("\n7. Governance checks");

        service.addStatusCheck(
            new StatusCheck(
                "data-validation",
                ReviewStatus.VALID,
                "Dataset validation passed."
            )
        );

        service.addStatusCheck(
            new StatusCheck(
                "refresh-validation",
                ReviewStatus.VALID,
                "Refresh completed."
            )
        );

        System.out.println(
            "Operational health: " + service.isOperationallyHealthy()
        );

        System.out.println("\n8. Storytelling");

        for (StoryPoint point : service.createStory("executive")) {
            System.out.printf(
                "%s | %s | %.2f | %s%n",
                point.title(),
                point.observation(),
                point.value(),
                point.implication()
            );
        }

        System.out.println("\n9. Performance policy");

        System.out.println(
            "Query within policy: " +
            service.meetsPerformancePolicy(initial)
        );

        service.printPerformance();

        System.out.println("\n10. Invalid navigation");

        try {
            service.navigate("unauthorized-dashboard");
        } catch (DashboardException exception) {
            System.out.println(
                "Expected policy rejection: " + exception.getMessage()
            );
        }
    }
}
