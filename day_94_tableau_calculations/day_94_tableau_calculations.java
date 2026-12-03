import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Collection;
import java.util.Comparator;
import java.util.EnumMap;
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
 * Enterprise Tableau Calculations and Governance Model.
 *
 * Java 17 implementation:
 * - Immutable domain records
 * - Table calculations
 * - FIXED, INCLUDE, EXCLUDE LOD calculations
 * - Validated parameter service
 * - Static and dynamic set evaluation
 * - Analytical report generation
 * - Explicit calculation errors and validation
 */

// ============================================================
// DOMAIN MODEL
// ============================================================

public class TableauCalculationsEnterprise {

    enum Region {
        EAST, WEST, NORTH, SOUTH
    }

    enum Segment {
        CONSUMER, CORPORATE, HOME_OFFICE
    }

    record Sale(
        String orderId,
        LocalDate orderDate,
        Region region,
        String category,
        String customerId,
        Segment segment,
        BigDecimal sales,
        BigDecimal profit,
        int quantity
    ) {
        Sale {
            Objects.requireNonNull(orderId);
            Objects.requireNonNull(orderDate);
            Objects.requireNonNull(region);
            Objects.requireNonNull(category);
            Objects.requireNonNull(customerId);
            Objects.requireNonNull(segment);
            Objects.requireNonNull(sales);
            Objects.requireNonNull(profit);

            if (orderId.isBlank() || customerId.isBlank()) {
                throw new IllegalArgumentException(
                    "Identifiers cannot be blank."
                );
            }

            if (sales.signum() < 0 || quantity <= 0) {
                throw new IllegalArgumentException(
                    "Invalid sales or quantity."
                );
            }
        }
    }

    record RankedValue<K>(
        K key,
        BigDecimal value,
        int rank
    ) {}

    record Report(
        Map<String, BigDecimal> regionSales,
        Map<String, Integer> regionRanks,
        Map<String, BigDecimal> runningTotals,
        Map<String, BigDecimal> percentages,
        Map<String, BigDecimal> fixedCustomerSales,
        Map<String, BigDecimal> excludedRegionSales,
        List<String> topRegions,
        Set<String> highValueCorporateCustomers
    ) {}

    // ========================================================
    // EXCEPTION TYPES
    // ========================================================

    static class AnalyticsException extends RuntimeException {
        AnalyticsException(String message) {
            super(message);
        }
    }

    static class ParameterException extends AnalyticsException {
        ParameterException(String message) {
            super(message);
        }
    }

    // ========================================================
    // SAMPLE DATA
    // ========================================================

    static List<Sale> sampleData() {
        return List.of(
            sale("O001", "2026-01-05", Region.EAST, "Technology", "C01", Segment.CONSUMER, "1200", "240", 2),
            sale("O002", "2026-01-08", Region.EAST, "Furniture", "C02", Segment.CORPORATE, "800", "120", 4),
            sale("O003", "2026-01-12", Region.WEST, "Technology", "C01", Segment.CONSUMER, "2500", "500", 1),
            sale("O004", "2026-01-15", Region.WEST, "Office Supplies", "C03", Segment.HOME_OFFICE, "300", "60", 10),
            sale("O005", "2026-02-03", Region.NORTH, "Technology", "C04", Segment.CORPORATE, "1800", "360", 3),
            sale("O006", "2026-02-10", Region.NORTH, "Furniture", "C02", Segment.CONSUMER, "1400", "140", 2),
            sale("O007", "2026-02-14", Region.SOUTH, "Technology", "C05", Segment.CONSUMER, "3200", "640", 2),
            sale("O008", "2026-02-18", Region.SOUTH, "Office Supplies", "C06", Segment.CORPORATE, "450", "90", 15),
            sale("O009", "2026-03-02", Region.EAST, "Technology", "C03", Segment.CONSUMER, "1600", "320", 2),
            sale("O010", "2026-03-08", Region.WEST, "Furniture", "C07", Segment.HOME_OFFICE, "900", "135", 3),
            sale("O011", "2026-03-11", Region.NORTH, "Office Supplies", "C01", Segment.CONSUMER, "250", "50", 8),
            sale("O012", "2026-03-20", Region.SOUTH, "Technology", "C08", Segment.CORPORATE, "4000", "800", 2)
        );
    }

    private static Sale sale(
        String id,
        String date,
        Region region,
        String category,
        String customer,
        Segment segment,
        String sales,
        String profit,
        int quantity
    ) {
        return new Sale(
            id,
            LocalDate.parse(date),
            region,
            category,
            customer,
            segment,
            new BigDecimal(sales),
            new BigDecimal(profit),
            quantity
        );
    }

    // ========================================================
    // DATA VALIDATION SERVICE
    // ========================================================

    static class DatasetValidator {

        static void validate(List<Sale> records) {
            if (records == null || records.isEmpty()) {
                throw new AnalyticsException(
                    "Dataset cannot be empty."
                );
            }

            Set<String> identifiers = new HashSet<>();

            for (Sale record : records) {
                if (!identifiers.add(record.orderId())) {
                    throw new AnalyticsException(
                        "Duplicate order: " + record.orderId()
                    );
                }
            }
        }
    }

    // ========================================================
    // PARAMETER POLICY
    // ========================================================

    static class ParameterService {

        private BigDecimal minimumSales =
            new BigDecimal("500");

        private BigDecimal profitTarget =
            new BigDecimal("200");

        private int topN = 3;

        private Region selectedRegion = null;

        public void setMinimumSales(BigDecimal value) {
            validateNonNegative(value, "Minimum sales");
            minimumSales = value;
        }

        public void setProfitTarget(BigDecimal value) {
            validateNonNegative(value, "Profit target");
            profitTarget = value;
        }

        public void setTopN(int value) {
            if (value < 1 || value > 100) {
                throw new ParameterException(
                    "Top N must be between 1 and 100."
                );
            }

            topN = value;
        }

        public void setRegion(Region region) {
            selectedRegion = region;
        }

        private static void validateNonNegative(
            BigDecimal value,
            String name
        ) {
            if (value == null || value.signum() < 0) {
                throw new ParameterException(
                    name + " must be non-negative."
                );
            }
        }

        public BigDecimal minimumSales() {
            return minimumSales;
        }

        public BigDecimal profitTarget() {
            return profitTarget;
        }

        public int topN() {
            return topN;
        }

        public Region selectedRegion() {
            return selectedRegion;
        }
    }

    // ========================================================
    // AGGREGATION SERVICE
    // ========================================================

    static class AggregationService {

        private final List<Sale> records;

        AggregationService(List<Sale> records) {
            this.records = List.copyOf(records);
        }

        Map<String, BigDecimal> salesByRegion() {
            Map<String, BigDecimal> result = new TreeMap<>();

            for (Sale record : records) {
                result.merge(
                    record.region().name(),
                    record.sales(),
                    BigDecimal::add
                );
            }

            return result;
        }

        Map<String, BigDecimal> salesByCustomer() {
            return aggregate(
                records,
                Sale::customerId,
                Sale::sales
            );
        }

        private static Map<String, BigDecimal> aggregate(
            List<Sale> records,
            java.util.function.Function<Sale, String> key,
            java.util.function.Function<Sale, BigDecimal> measure
        ) {
            Map<String, BigDecimal> result = new TreeMap<>();

            records.forEach(record ->
                result.merge(
                    key.apply(record),
                    measure.apply(record),
                    BigDecimal::add
                )
            );

            return result;
        }
    }

    // ========================================================
    // TABLE CALCULATION SERVICE
    // ========================================================

    static class TableCalculationService {

        static List<BigDecimal> runningSum(
            List<BigDecimal> values
        ) {
            BigDecimal running = BigDecimal.ZERO;
            List<BigDecimal> result = new ArrayList<>();

            for (BigDecimal value : values) {
                running = running.add(value);
                result.add(running);
            }

            return List.copyOf(result);
        }

        static List<BigDecimal> percentOfTotal(
            List<BigDecimal> values
        ) {
            BigDecimal total = values.stream()
                .reduce(BigDecimal.ZERO, BigDecimal::add);

            if (total.signum() == 0) {
                return values.stream()
                    .map(value -> BigDecimal.ZERO)
                    .toList();
            }

            return values.stream()
                .map(value ->
                    value.multiply(new BigDecimal("100"))
                        .divide(total, 2, RoundingMode.HALF_UP)
                )
                .toList();
        }

        static Map<String, Integer> competitionRank(
            Map<String, BigDecimal> values
        ) {
            List<Map.Entry<String, BigDecimal>> ordered =
                new ArrayList<>(values.entrySet());

            ordered.sort(
                Map.Entry.<String, BigDecimal>comparingByValue()
                    .reversed()
            );

            Map<String, Integer> result = new LinkedHashMap<>();

            BigDecimal previous = null;
            int rank = 0;

            for (int index = 0; index < ordered.size(); index++) {
                var item = ordered.get(index);

                if (previous == null ||
                    item.getValue().compareTo(previous) != 0) {
                    rank = index + 1;
                    previous = item.getValue();
                }

                result.put(item.getKey(), rank);
            }

            return result;
        }

        static List<BigDecimal> movingAverage(
            List<BigDecimal> values,
            int window
        ) {
            if (window <= 0) {
                throw new AnalyticsException(
                    "Window must be positive."
                );
            }

            List<BigDecimal> result = new ArrayList<>();

            for (int i = 0; i < values.size(); i++) {
                BigDecimal sum = BigDecimal.ZERO;

                int start = Math.max(0, i - window + 1);

                for (int j = start; j <= i; j++) {
                    sum = sum.add(values.get(j));
                }

                result.add(
                    sum.divide(
                        BigDecimal.valueOf(i - start + 1),
                        2,
                        RoundingMode.HALF_UP
                    )
                );
            }

            return List.copyOf(result);
        }

        static List<BigDecimal> lookupPrevious(
            List<BigDecimal> values
        ) {
            List<BigDecimal> result = new ArrayList<>();

            for (int i = 0; i < values.size(); i++) {
                result.add(
                    i == 0 ? null : values.get(i - 1)
                );
            }

            return java.util.Collections.unmodifiableList(result);
        }
    }

    // ========================================================
    // LEVEL OF DETAIL SERVICE
    // ========================================================

    static class LODService {

        private final List<Sale> records;

        LODService(List<Sale> records) {
            this.records = List.copyOf(records);
        }

        private Map<String, BigDecimal> group(
            List<String> dimensions
        ) {
            if (dimensions.isEmpty()) {
                throw new AnalyticsException(
                    "At least one dimension is required."
                );
            }

            Map<String, BigDecimal> result = new TreeMap<>();

            for (Sale record : records) {
                List<String> values = dimensions.stream()
                    .map(dimension -> switch (dimension) {
                        case "region" -> record.region().name();
                        case "category" -> record.category();
                        case "customer" -> record.customerId();
                        case "segment" -> record.segment().name();
                        default -> throw new AnalyticsException(
                            "Unknown dimension: " + dimension
                        );
                    })
                    .toList();

                String key = String.join("|", values);

                result.merge(key, record.sales(), BigDecimal::add);
            }

            return result;
        }

        // FIXED [Region] : SUM([Sales])
        Map<String, BigDecimal> fixedRegion() {
            return group(List.of("region"));
        }

        // FIXED [Customer ID] : SUM([Sales])
        Map<String, BigDecimal> fixedCustomer() {
            return group(List.of("customer"));
        }

        // INCLUDE [Region] in a Category-level view.
        Map<String, BigDecimal> includeRegionCategory() {
            return group(List.of("region", "category"));
        }

        // EXCLUDE [Region] from a Region + Category view.
        Map<String, BigDecimal> excludeRegion() {
            return group(List.of("category"));
        }

        // FIXED [Customer ID] : AVG([Sales])
        Map<String, BigDecimal> fixedCustomerAverage() {
            Map<String, BigDecimal> totals = new TreeMap<>();
            Map<String, Integer> counts = new HashMap<>();

            for (Sale record : records) {
                totals.merge(
                    record.customerId(),
                    record.sales(),
                    BigDecimal::add
                );

                counts.merge(record.customerId(), 1, Integer::sum);
            }

            totals.replaceAll((customer, total) ->
                total.divide(
                    BigDecimal.valueOf(counts.get(customer)),
                    2,
                    RoundingMode.HALF_UP
                )
            );

            return Map.copyOf(totals);
        }
    }

    // ========================================================
    // SET EVALUATION SERVICE
    // ========================================================

    static class SetService {

        record CustomerSet(
            String name,
            Set<String> members
        ) {
            CustomerSet {
                members = Set.copyOf(members);
            }

            CustomerSet union(CustomerSet other) {
                Set<String> result = new HashSet<>(members);
                result.addAll(other.members);

                return new CustomerSet("Union", result);
            }

            CustomerSet intersection(CustomerSet other) {
                Set<String> result = new HashSet<>(members);
                result.retainAll(other.members);

                return new CustomerSet("Intersection", result);
            }

            CustomerSet difference(CustomerSet other) {
                Set<String> result = new HashSet<>(members);
                result.removeAll(other.members);

                return new CustomerSet("Difference", result);
            }
        }

        static CustomerSet dynamicSet(
            String name,
            List<Sale> records,
            Predicate<Sale> predicate
        ) {
            Set<String> members = records.stream()
                .filter(predicate)
                .map(Sale::customerId)
                .collect(Collectors.toSet());

            return new CustomerSet(name, members);
        }
    }

    // ========================================================
    // ENTERPRISE ANALYTICS APPLICATION
    // ========================================================

    static class AnalyticsService {

        private final List<Sale> records;
        private final ParameterService parameters;

        AnalyticsService(
            List<Sale> records,
            ParameterService parameters
        ) {
            DatasetValidator.validate(records);
            this.records = List.copyOf(records);
            this.parameters = parameters;
        }

        List<Sale> filteredRecords() {
            return records.stream()
                .filter(record ->
                    record.sales().compareTo(
                        parameters.minimumSales()
                    ) >= 0
                )
                .filter(record ->
                    parameters.selectedRegion() == null ||
                    record.region() == parameters.selectedRegion()
                )
                .toList();
        }

        Report generateReport() {
            AggregationService aggregation =
                new AggregationService(records);

            LODService lod = new LODService(records);

            Map<String, BigDecimal> regionalSales =
                aggregation.salesByRegion();

            List<String> regions =
                new ArrayList<>(regionalSales.keySet());

            List<BigDecimal> values = regions.stream()
                .map(regionalSales::get)
                .toList();

            List<BigDecimal> running =
                TableCalculationService.runningSum(values);

            List<BigDecimal> percentages =
                TableCalculationService.percentOfTotal(values);

            Map<String, BigDecimal> runningMap = new LinkedHashMap<>();
            Map<String, BigDecimal> percentageMap = new LinkedHashMap<>();

            for (int i = 0; i < regions.size(); i++) {
                runningMap.put(regions.get(i), running.get(i));
                percentageMap.put(regions.get(i), percentages.get(i));
            }

            List<String> topRegions = regionalSales.entrySet()
                .stream()
                .sorted(Map.Entry.<String, BigDecimal>comparingByValue()
                    .reversed())
                .limit(parameters.topN())
                .map(Map.Entry::getKey)
                .toList();

            SetService.CustomerSet highValue =
                new SetService.CustomerSet(
                    "HighValue",
                    Set.of("C01", "C05", "C08")
                );

            SetService.CustomerSet corporate =
                new SetService.CustomerSet(
                    "Corporate",
                    records.stream()
                        .filter(record ->
                            record.segment() == Segment.CORPORATE
                        )
                        .map(Sale::customerId)
                        .collect(Collectors.toSet())
                );

            return new Report(
                Map.copyOf(regionalSales),
                Map.copyOf(
                    TableCalculationService.competitionRank(
                        regionalSales
                    )
                ),
                Map.copyOf(runningMap),
                Map.copyOf(percentageMap),
                lod.fixedCustomer(),
                lod.excludeRegion(),
                topRegions,
                highValue.intersection(corporate).members()
            );
        }
    }

    // ========================================================
    // TESTING
    // ========================================================

    static void runTests() {
        List<BigDecimal> values = List.of(
            new BigDecimal("10"),
            new BigDecimal("20"),
            new BigDecimal("30")
        );

        if (!TableCalculationService.runningSum(values).equals(
            List.of(
                new BigDecimal("10"),
                new BigDecimal("30"),
                new BigDecimal("60")
            )
        )) {
            throw new AssertionError("Running sum failed.");
        }

        if (!TableCalculationService.movingAverage(values, 2).equals(
            List.of(
                new BigDecimal("10.00"),
                new BigDecimal("15.00"),
                new BigDecimal("25.00")
            )
        )) {
            throw new AssertionError("Moving average failed.");
        }

        var ranks = TableCalculationService.competitionRank(
            Map.of(
                "A", new BigDecimal("100"),
                "B", new BigDecimal("100"),
                "C", new BigDecimal("50")
            )
        );

        if (ranks.get("A") != 1 ||
            ranks.get("B") != 1 ||
            ranks.get("C") != 3) {
            throw new AssertionError("Ranking failed.");
        }

        try {
            TableCalculationService.movingAverage(values, 0);
            throw new AssertionError("Invalid window accepted.");
        } catch (AnalyticsException expected) {
            // Expected failure.
        }

        System.out.println("All Java 17 tests passed.");
    }

    // ========================================================
    // MAIN
    // ========================================================

    public static void main(String[] args) {
        try {
            runTests();

            List<Sale> records = sampleData();

            ParameterService parameters = new ParameterService();

            AnalyticsService service =
                new AnalyticsService(records, parameters);

            Report report = service.generateReport();

            System.out.println("\nENTERPRISE TABLEAU CALCULATIONS");
            System.out.println("================================");

            System.out.println("\nRegional Sales:");
            report.regionSales().forEach(
                (key, value) ->
                    System.out.println(key + ": " + value)
            );

            System.out.println("\nRegional Rankings:");
            System.out.println(report.regionRanks());

            System.out.println("\nRunning Totals:");
            System.out.println(report.runningTotals());

            System.out.println("\nPercent of Total:");
            System.out.println(report.percentages());

            System.out.println("\nFIXED Customer Sales:");
            System.out.println(report.fixedCustomerSales());

            System.out.println("\nEXCLUDE Region:");
            System.out.println(report.excludedRegionSales());

            System.out.println("\nTop Regions:");
            System.out.println(report.topRegions());

            System.out.println("\nHigh-Value Corporate Customers:");
            System.out.println(report.highValueCorporateCustomers());

            parameters.setTopN(2);
            parameters.setMinimumSales(new BigDecimal("1000"));
            parameters.setRegion(Region.EAST);

            System.out.println("\nFiltered record count:");
            System.out.println(service.filteredRecords().size());

        } catch (AnalyticsException | IllegalArgumentException error) {
            System.err.println(
                "Analytics execution failed: " + error.getMessage()
            );

            System.exit(1);
        }
    }
}
