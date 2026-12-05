import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.EnumMap;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.stream.Collectors;

/**
 * Enterprise Business Analytics and Performance Governance.
 *
 * Java 17 implementation covering:
 * - Business problem representation.
 * - KPI policies and targets.
 * - Benchmark evaluation.
 * - Dimensional aggregation.
 * - Business driver analysis.
 * - Period comparisons.
 * - Enterprise reporting.
 *
 * Dependencies: Java 17 standard library.
 *
 * Compile: javac BusinessAnalytics.java
 * Run: java BusinessAnalytics
 */

public class BusinessAnalytics {

    // ---------------------------------------------------
    // 1. DOMAIN ENUMERATIONS
    // ---------------------------------------------------

    enum MetricCategory {
        FINANCIAL,
        CUSTOMER,
        MARKETING,
        OPERATIONAL
    }

    enum Direction {
        HIGHER,
        LOWER
    }

    enum PerformanceStatus {
        ABOVE_TARGET,
        ON_TARGET,
        BELOW_TARGET,
        NO_DATA
    }

    enum DataQuality {
        VALID,
        INVALID
    }

    // ---------------------------------------------------
    // 2. CUSTOM EXCEPTIONS
    // ---------------------------------------------------

    static class AnalyticsException extends RuntimeException {
        AnalyticsException(String message) {
            super(message);
        }
    }

    static class DataValidationException extends AnalyticsException {
        DataValidationException(String message) {
            super(message);
        }
    }

    static class PolicyException extends AnalyticsException {
        PolicyException(String message) {
            super(message);
        }
    }

    // ---------------------------------------------------
    // 3. BUSINESS DOMAIN RECORDS
    // ---------------------------------------------------

    record Dimensions(
        String region,
        String product,
        String channel,
        String period
    ) {
        Dimensions {
            requireText(region, "region");
            requireText(product, "product");
            requireText(channel, "channel");
            requireText(period, "period");
        }
    }

    record BusinessRecord(
        long id,
        Dimensions dimensions,
        double revenue,
        double cost,
        long orders,
        long visitors,
        long customers,
        long returningCustomers,
        double marketingSpend,
        long unitsSold,
        long unitsReturned
    ) {
        BusinessRecord {
            Objects.requireNonNull(
                dimensions,
                "Dimensions are required."
            );

            if (id <= 0) {
                throw new DataValidationException(
                    "Record ID must be positive."
                );
            }

            validateMoney(revenue, "revenue");
            validateMoney(cost, "cost");
            validateMoney(marketingSpend, "marketingSpend");

            validateCount(orders, "orders");
            validateCount(visitors, "visitors");
            validateCount(customers, "customers");
            validateCount(returningCustomers, "returningCustomers");
            validateCount(unitsSold, "unitsSold");
            validateCount(unitsReturned, "unitsReturned");

            if (orders > visitors) {
                throw new DataValidationException(
                    "Orders exceed visitors."
                );
            }

            if (returningCustomers > customers) {
                throw new DataValidationException(
                    "Returning customers exceed customers."
                );
            }

            if (unitsReturned > unitsSold) {
                throw new DataValidationException(
                    "Returned units exceed sold units."
                );
            }

            if (revenue > 0 && orders == 0) {
                throw new DataValidationException(
                    "Revenue requires orders."
                );
            }
        }
    }

    record KpiPolicy(
        String name,
        MetricCategory category,
        double target,
        Direction direction,
        double tolerance,
        String unit
    ) {
        KpiPolicy {
            requireText(name, "KPI name");

            Objects.requireNonNull(category);
            Objects.requireNonNull(direction);

            if (
                !Double.isFinite(target) ||
                !Double.isFinite(tolerance) ||
                target < 0 ||
                tolerance < 0
            ) {
                throw new PolicyException(
                    "Invalid KPI target or tolerance."
                );
            }

            requireText(unit, "unit");
        }
    }

    record KPIResult(
        String name,
        MetricCategory category,
        Double actual,
        double target,
        Double variance,
        Double achievement,
        PerformanceStatus status,
        String unit
    ) {}

    record Driver(
        String name,
        String observation,
        String investigation
    ) {}

    record PeriodComparison(
        String firstPeriod,
        String secondPeriod,
        double firstRevenue,
        double secondRevenue,
        double absoluteChange,
        Double growthPercentage
    ) {}

    // ---------------------------------------------------
    // 4. VALIDATION UTILITIES
    // ---------------------------------------------------

    private static void requireText(
        String value,
        String field
    ) {
        if (value == null || value.isBlank()) {
            throw new DataValidationException(
                field + " cannot be empty."
            );
        }
    }

    private static void validateMoney(
        double value,
        String field
    ) {
        if (!Double.isFinite(value) || value < 0) {
            throw new DataValidationException(
                field + " must be finite and nonnegative."
            );
        }
    }

    private static void validateCount(
        long value,
        String field
    ) {
        if (value < 0) {
            throw new DataValidationException(
                field + " cannot be negative."
            );
        }
    }

    // ---------------------------------------------------
    // 5. METRIC SNAPSHOT
    // ---------------------------------------------------

    record MetricSnapshot(
        double revenue,
        double cost,
        double grossProfit,
        Double profitMargin,
        Double conversionRate,
        Double averageOrderValue,
        Double customerRetention,
        Double returnRate,
        Double marketingROI
    ) {}

    // ---------------------------------------------------
    // 6. METRIC SERVICE
    // ---------------------------------------------------

    interface MetricService {
        MetricSnapshot calculate(List<BusinessRecord> records);
    }

    static class DefaultMetricService implements MetricService {

        private static double percentage(
            double numerator,
            double denominator
        ) {
            return denominator == 0
                ? Double.NaN
                : numerator / denominator * 100;
        }

        @Override
        public MetricSnapshot calculate(
            List<BusinessRecord> records
        ) {

            if (records == null || records.isEmpty()) {
                throw new DataValidationException(
                    "Dataset cannot be empty."
                );
            }

            double revenue = 0;
            double cost = 0;
            double marketingSpend = 0;

            long orders = 0;
            long visitors = 0;
            long customers = 0;
            long returning = 0;
            long unitsSold = 0;
            long unitsReturned = 0;

            for (BusinessRecord record : records) {
                Objects.requireNonNull(record);

                revenue += record.revenue();
                cost += record.cost();
                marketingSpend += record.marketingSpend();

                orders = Math.addExact(
                    orders, record.orders()
                );

                visitors = Math.addExact(
                    visitors, record.visitors()
                );

                customers = Math.addExact(
                    customers, record.customers()
                );

                returning = Math.addExact(
                    returning, record.returningCustomers()
                );

                unitsSold = Math.addExact(
                    unitsSold, record.unitsSold()
                );

                unitsReturned = Math.addExact(
                    unitsReturned, record.unitsReturned()
                );
            }

            double profit = revenue - cost;

            Double margin = revenue == 0
                ? null
                : percentage(profit, revenue);

            Double conversion = visitors == 0
                ? null
                : percentage(orders, visitors);

            Double averageOrderValue = orders == 0
                ? null
                : revenue / orders;

            Double retention = customers == 0
                ? null
                : percentage(returning, customers);

            Double returnRate = unitsSold == 0
                ? null
                : percentage(unitsReturned, unitsSold);

            Double marketingROI = marketingSpend == 0
                ? null
                : percentage(
                    profit - marketingSpend,
                    marketingSpend
                );

            return new MetricSnapshot(
                revenue,
                cost,
                profit,
                margin,
                conversion,
                averageOrderValue,
                retention,
                returnRate,
                marketingROI
            );
        }
    }

    // ---------------------------------------------------
    // 7. KPI EVALUATION SERVICE
    // ---------------------------------------------------

    static class KPIEvaluationService {

        public KPIResult evaluate(
            KpiPolicy policy,
            Double actual
        ) {

            if (actual == null) {
                return new KPIResult(
                    policy.name(),
                    policy.category(),
                    null,
                    policy.target(),
                    null,
                    null,
                    PerformanceStatus.NO_DATA,
                    policy.unit()
                );
            }

            if (!Double.isFinite(actual)) {
                throw new PolicyException(
                    "KPI actual must be finite."
                );
            }

            double variance = policy.direction() == Direction.HIGHER
                ? actual - policy.target()
                : policy.target() - actual;

            PerformanceStatus status;

            if (policy.direction() == Direction.HIGHER) {
                if (
                    actual >
                    policy.target() + policy.tolerance()
                ) {
                    status = PerformanceStatus.ABOVE_TARGET;
                } else if (
                    actual >=
                    policy.target() - policy.tolerance()
                ) {
                    status = PerformanceStatus.ON_TARGET;
                } else {
                    status = PerformanceStatus.BELOW_TARGET;
                }
            } else {
                if (
                    actual <
                    policy.target() - policy.tolerance()
                ) {
                    status = PerformanceStatus.ABOVE_TARGET;
                } else if (
                    actual <=
                    policy.target() + policy.tolerance()
                ) {
                    status = PerformanceStatus.ON_TARGET;
                } else {
                    status = PerformanceStatus.BELOW_TARGET;
                }
            }

            Double achievement;

            if (policy.target() == 0) {
                achievement = actual == 0 ? 100.0 : null;
            } else if (policy.direction() == Direction.HIGHER) {
                achievement = actual / policy.target() * 100;
            } else {
                achievement = actual == 0
                    ? 100.0
                    : policy.target() / actual * 100;
            }

            return new KPIResult(
                policy.name(),
                policy.category(),
                actual,
                policy.target(),
                variance,
                achievement,
                status,
                policy.unit()
            );
        }
    }

    // ---------------------------------------------------
    // 8. BUSINESS DIMENSION SERVICE
    // ---------------------------------------------------

    static class DimensionService {

        public Map<String, Double> aggregate(
            List<BusinessRecord> records,
            String dimension
        ) {

            Map<String, Double> result = new HashMap<>();

            for (BusinessRecord record : records) {

                String key = switch (dimension) {
                    case "region" -> record.dimensions().region();
                    case "product" -> record.dimensions().product();
                    case "channel" -> record.dimensions().channel();
                    case "period" -> record.dimensions().period();
                    default -> throw new DataValidationException(
                        "Unsupported dimension: " + dimension
                    );
                };

                result.merge(
                    key,
                    record.revenue(),
                    Double::sum
                );
            }

            return result.entrySet()
                .stream()
                .sorted(
                    Map.Entry.<String, Double>
                        comparingByValue(Comparator.reverseOrder())
                )
                .collect(
                    Collectors.toMap(
                        Map.Entry::getKey,
                        Map.Entry::getValue,
                        (a, b) -> a,
                        java.util.LinkedHashMap::new
                    )
                );
        }
    }

    // ---------------------------------------------------
    // 9. DRIVER ANALYSIS SERVICE
    // ---------------------------------------------------

    static class DriverAnalysisService {

        public List<Driver> analyze(
            MetricSnapshot metrics
        ) {

            List<Driver> drivers = new ArrayList<>();

            if (
                metrics.profitMargin() != null &&
                metrics.profitMargin() < 25
            ) {
                drivers.add(new Driver(
                    "Cost structure",
                    "Gross margin is below target.",
                    "Examine purchasing and operating expenses."
                ));
            }

            if (
                metrics.conversionRate() != null &&
                metrics.conversionRate() < 5
            ) {
                drivers.add(new Driver(
                    "Customer conversion",
                    "Conversion is below target.",
                    "Review customer journeys and checkout behavior."
                ));
            }

            if (
                metrics.returnRate() != null &&
                metrics.returnRate() > 5
            ) {
                drivers.add(new Driver(
                    "Product returns",
                    "Product returns exceed the threshold.",
                    "Review quality and return reasons."
                ));
            }

            if (
                metrics.marketingROI() != null &&
                metrics.marketingROI() < 100
            ) {
                drivers.add(new Driver(
                    "Marketing efficiency",
                    "Marketing ROI is below target.",
                    "Analyze campaign contribution and acquisition costs."
                ));
            }

            return List.copyOf(drivers);
        }
    }

    // ---------------------------------------------------
    // 10. PERIOD COMPARISON SERVICE
    // ---------------------------------------------------

    static class PeriodService {

        public PeriodComparison compare(
            List<BusinessRecord> records,
            String firstPeriod,
            String secondPeriod
        ) {

            List<BusinessRecord> first = records.stream()
                .filter(
                    r -> r.dimensions().period().equals(firstPeriod)
                )
                .toList();

            List<BusinessRecord> second = records.stream()
                .filter(
                    r -> r.dimensions().period().equals(secondPeriod)
                )
                .toList();

            if (first.isEmpty() || second.isEmpty()) {
                throw new DataValidationException(
                    "Both periods require business records."
                );
            }

            double firstRevenue = first.stream()
                .mapToDouble(BusinessRecord::revenue)
                .sum();

            double secondRevenue = second.stream()
                .mapToDouble(BusinessRecord::revenue)
                .sum();

            double change = secondRevenue - firstRevenue;

            Double growth = firstRevenue == 0
                ? null
                : change / firstRevenue * 100;

            return new PeriodComparison(
                firstPeriod,
                secondPeriod,
                firstRevenue,
                secondRevenue,
                change,
                growth
            );
        }
    }

    // ---------------------------------------------------
    // 11. ENTERPRISE REPORT
    // ---------------------------------------------------

    record AnalyticsReport(
        MetricSnapshot metrics,
        List<KPIResult> kpis,
        Map<String, Double> regionalRevenue,
        Map<String, Double> productRevenue,
        Map<String, Double> channelRevenue,
        List<Driver> drivers,
        PeriodComparison periodComparison
    ) {}

    // ---------------------------------------------------
    // 12. ENTERPRISE ANALYTICS SERVICE
    // ---------------------------------------------------

    static class AnalyticsService {

        private final List<BusinessRecord> records;
        private final MetricService metricService;
        private final KPIEvaluationService kpiService;
        private final DimensionService dimensionService;
        private final DriverAnalysisService driverService;
        private final PeriodService periodService;

        private final List<KpiPolicy> policies;

        AnalyticsService(List<BusinessRecord> input) {

            if (input == null || input.isEmpty()) {
                throw new DataValidationException(
                    "Business records are required."
                );
            }

            Set<Long> ids = new HashSet<>();

            for (BusinessRecord record : input) {
                if (!ids.add(record.id())) {
                    throw new DataValidationException(
                        "Duplicate record ID."
                    );
                }
            }

            records = List.copyOf(input);

            metricService = new DefaultMetricService();
            kpiService = new KPIEvaluationService();
            dimensionService = new DimensionService();
            driverService = new DriverAnalysisService();
            periodService = new PeriodService();

            policies = List.of(
                new KpiPolicy(
                    "Revenue",
                    MetricCategory.FINANCIAL,
                    1000000,
                    Direction.HIGHER,
                    0,
                    "INR"
                ),
                new KpiPolicy(
                    "Profit Margin",
                    MetricCategory.FINANCIAL,
                    25,
                    Direction.HIGHER,
                    2,
                    "%"
                ),
                new KpiPolicy(
                    "Conversion Rate",
                    MetricCategory.MARKETING,
                    5,
                    Direction.HIGHER,
                    0.5,
                    "%"
                ),
                new KpiPolicy(
                    "Average Order Value",
                    MetricCategory.CUSTOMER,
                    3000,
                    Direction.HIGHER,
                    100,
                    "INR"
                ),
                new KpiPolicy(
                    "Customer Retention",
                    MetricCategory.CUSTOMER,
                    40,
                    Direction.HIGHER,
                    2,
                    "%"
                ),
                new KpiPolicy(
                    "Return Rate",
                    MetricCategory.OPERATIONAL,
                    5,
                    Direction.LOWER,
                    0.5,
                    "%"
                )
            );
        }

        public AnalyticsReport generateReport() {

            MetricSnapshot metrics =
                metricService.calculate(records);

            List<KPIResult> results = new ArrayList<>();

            Map<String, Double> values = new HashMap<>();

            values.put("Revenue", metrics.revenue());
            values.put("Profit Margin", metrics.profitMargin());
            values.put("Conversion Rate", metrics.conversionRate());
            values.put("Average Order Value", metrics.averageOrderValue());
            values.put("Customer Retention", metrics.customerRetention());
            values.put("Return Rate", metrics.returnRate());

            for (KpiPolicy policy : policies) {
                results.add(
                    kpiService.evaluate(
                        policy,
                        values.get(policy.name())
                    )
                );
            }

            return new AnalyticsReport(
                metrics,
                List.copyOf(results),
                Collections.unmodifiableMap(
                    dimensionService.aggregate(records, "region")
                ),
                Collections.unmodifiableMap(
                    dimensionService.aggregate(records, "product")
                ),
                Collections.unmodifiableMap(
                    dimensionService.aggregate(records, "channel")
                ),
                driverService.analyze(metrics),
                periodService.compare(
                    records,
                    "2026-Q1",
                    "2026-Q2"
                )
            );
        }
    }

    // ---------------------------------------------------
    // 13. SAMPLE DATA
    // ---------------------------------------------------

    static List<BusinessRecord> createSampleData() {

        return List.of(
            new BusinessRecord(
                1,
                new Dimensions("North", "Laptop", "Online", "2026-Q1"),
                250000, 175000, 50, 1000,
                45, 20, 25000, 50, 2
            ),
            new BusinessRecord(
                2,
                new Dimensions("South", "Laptop", "Retail", "2026-Q1"),
                180000, 135000, 36, 900,
                32, 15, 18000, 36, 3
            ),
            new BusinessRecord(
                3,
                new Dimensions("East", "Mobile", "Online", "2026-Q1"),
                300000, 210000, 100, 2000,
                90, 40, 30000, 100, 5
            ),
            new BusinessRecord(
                4,
                new Dimensions("West", "Mobile", "Retail", "2026-Q1"),
                160000, 128000, 80, 1000,
                70, 30, 20000, 80, 4
            ),
            new BusinessRecord(
                5,
                new Dimensions("North", "Tablet", "Online", "2026-Q2"),
                220000, 154000, 55, 1100,
                50, 25, 22000, 55, 2
            ),
            new BusinessRecord(
                6,
                new Dimensions("South", "Tablet", "Retail", "2026-Q2"),
                140000, 112000, 35, 700,
                33, 12, 16000, 35, 3
            )
        );
    }

    // ---------------------------------------------------
    // 14. REPORT PRESENTATION
    // ---------------------------------------------------

    static void printReport(AnalyticsReport report) {

        MetricSnapshot m = report.metrics();

        System.out.println("\nBUSINESS ANALYTICS REPORT");
        System.out.println("====================================");

        System.out.printf("Revenue: %.2f%n", m.revenue());
        System.out.printf("Cost: %.2f%n", m.cost());
        System.out.printf("Gross Profit: %.2f%n", m.grossProfit());
        System.out.printf("Profit Margin: %.2f%%%n", m.profitMargin());
        System.out.printf("Conversion Rate: %.2f%%%n", m.conversionRate());
        System.out.printf("Average Order Value: %.2f%n", m.averageOrderValue());
        System.out.printf("Customer Retention: %.2f%%%n", m.customerRetention());
        System.out.printf("Return Rate: %.2f%%%n", m.returnRate());
        System.out.printf("Marketing ROI: %.2f%%%n", m.marketingROI());

        System.out.println("\nKPI RESULTS");

        for (KPIResult result : report.kpis()) {
            System.out.printf(
                "%-25s Actual=%s Target=%.2f Variance=%s Status=%s%n",
                result.name(),
                result.actual(),
                result.target(),
                result.variance(),
                result.status()
            );
        }

        System.out.println("\nREGIONAL REVENUE");
        report.regionalRevenue().forEach(
            (key, value) -> System.out.println(key + ": " + value)
        );

        System.out.println("\nPRODUCT REVENUE");
        report.productRevenue().forEach(
            (key, value) -> System.out.println(key + ": " + value)
        );

        System.out.println("\nCHANNEL REVENUE");
        report.channelRevenue().forEach(
            (key, value) -> System.out.println(key + ": " + value)
        );

        System.out.println("\nBUSINESS DRIVERS");

        report.drivers().forEach(driver -> {
            System.out.println(
                driver.name() + ": " + driver.observation()
            );

            System.out.println(
                "Investigation: " + driver.investigation()
            );
        });

        System.out.println("\nPERIOD COMPARISON");
        System.out.println(report.periodComparison());
    }

    // ---------------------------------------------------
    // 15. APPLICATION ENTRY POINT
    // ---------------------------------------------------

    public static void main(String[] args) {

        try {
            AnalyticsService service = new AnalyticsService(
                createSampleData()
            );

            AnalyticsReport report = service.generateReport();

            printReport(report);

            if (
                Math.abs(
                    report.metrics().revenue() - 1250000
                ) > 0.001
            ) {
                throw new AnalyticsException(
                    "Revenue validation failed."
                );
            }

            if (
                Math.abs(
                    report.metrics().grossProfit() - 366000
                ) > 0.001
            ) {
                throw new AnalyticsException(
                    "Gross profit validation failed."
                );
            }

            System.out.println(
                "\nAll enterprise validation checks passed."
            );

        } catch (AnalyticsException exception) {
            System.err.println(
                "Analytics error: " + exception.getMessage()
            );

            System.exit(1);

        } catch (ArithmeticException exception) {
            System.err.println(
                "Numeric overflow: " + exception.getMessage()
            );

            System.exit(1);
        }
    }
}
