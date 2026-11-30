import java.time.LocalDate;
import java.time.YearMonth;
import java.time.Instant;
import java.util.*;
import java.util.stream.Collectors;

/*
 * Executive Business Intelligence Portfolio
 *
 * Java 17 enterprise implementation.
 *
 * Features:
 * - Explicit domain models
 * - Immutable transaction records
 * - Validation services
 * - KPI calculations
 * - Regional and product drilldowns
 * - Monthly reporting
 * - Management insights
 * - Interactive filtering
 * - Target and profitability policies
 * - Exception handling
 */

public class ExecutiveBIPortfolio {

    enum Region {
        NORTH, SOUTH, EAST, WEST
    }

    enum BusinessUnit {
        TECHNOLOGY, CONSULTING, SERVICES
    }

    enum AlertLevel {
        INFORMATION, WARNING, CRITICAL
    }

    record Transaction(
        String id,
        LocalDate transactionDate,
        Region region,
        BusinessUnit businessUnit,
        String product,
        double revenue,
        double cost,
        int units,
        double target
    ) {
        Transaction {
            Objects.requireNonNull(id);
            Objects.requireNonNull(transactionDate);
            Objects.requireNonNull(region);
            Objects.requireNonNull(businessUnit);
            Objects.requireNonNull(product);

            if (id.isBlank() || product.isBlank()) {
                throw new IllegalArgumentException(
                    "ID and product are required"
                );
            }

            if (!Double.isFinite(revenue) ||
                !Double.isFinite(cost) ||
                !Double.isFinite(target) ||
                revenue < 0 ||
                cost < 0 ||
                cost > revenue ||
                target <= 0 ||
                units <= 0) {
                throw new IllegalArgumentException(
                    "Invalid transaction metrics"
                );
            }
        }
    }

    record KPI(
        long transactions,
        double revenue,
        double cost,
        double profit,
        double margin,
        long units,
        double averageTransaction,
        double target,
        double targetAchievement
    ) {}

    record Drilldown(
        String dimension,
        String name,
        KPI kpi
    ) {}

    record ManagementAlert(
        AlertLevel level,
        String message
    ) {}

    record DashboardReport(
        Instant generatedAt,
        KPI executiveKpis,
        List<Drilldown> regional,
        List<Drilldown> businessUnits,
        List<Drilldown> products,
        List<Drilldown> monthly,
        List<ManagementAlert> alerts
    ) {
        DashboardReport {
            regional = List.copyOf(regional);
            businessUnits = List.copyOf(businessUnits);
            products = List.copyOf(products);
            monthly = List.copyOf(monthly);
            alerts = List.copyOf(alerts);
        }
    }

    static class PortfolioException extends RuntimeException {
        PortfolioException(String message) {
            super(message);
        }
    }

    static class DuplicateTransactionException
        extends PortfolioException {

        DuplicateTransactionException(String message) {
            super(message);
        }
    }

    static class TransactionRepository {

        private final Map<String, Transaction> records =
            new LinkedHashMap<>();

        public synchronized void add(Transaction transaction) {
            Objects.requireNonNull(transaction);

            if (records.containsKey(transaction.id())) {
                throw new DuplicateTransactionException(
                    "Duplicate transaction: " + transaction.id()
                );
            }

            records.put(transaction.id(), transaction);
        }

        public synchronized List<Transaction> findAll() {
            return List.copyOf(records.values());
        }

        public synchronized List<Transaction> search(
            Optional<Region> region,
            Optional<BusinessUnit> unit,
            Optional<String> product,
            Optional<LocalDate> startDate,
            Optional<LocalDate> endDate
        ) {
            if (startDate.isPresent() &&
                endDate.isPresent() &&
                startDate.get().isAfter(endDate.get())) {
                throw new IllegalArgumentException(
                    "Invalid reporting date range"
                );
            }

            return records.values().stream()
                .filter(t -> region.isEmpty() ||
                    t.region() == region.get())
                .filter(t -> unit.isEmpty() ||
                    t.businessUnit() == unit.get())
                .filter(t -> product.isEmpty() ||
                    t.product().equals(product.get()))
                .filter(t -> startDate.isEmpty() ||
                    !t.transactionDate().isBefore(startDate.get()))
                .filter(t -> endDate.isEmpty() ||
                    !t.transactionDate().isAfter(endDate.get()))
                .toList();
        }
    }

    static class KPIService {

        public KPI calculate(List<Transaction> records) {
            double revenue = 0;
            double cost = 0;
            double target = 0;
            long units = 0;

            for (Transaction transaction : records) {
                revenue += transaction.revenue();
                cost += transaction.cost();
                target += transaction.target();
                units += transaction.units();
            }

            double profit = revenue - cost;

            return new KPI(
                records.size(),
                revenue,
                cost,
                profit,
                revenue == 0 ? 0 : profit / revenue * 100,
                units,
                records.isEmpty() ? 0 : revenue / records.size(),
                target,
                target == 0 ? 0 : revenue / target * 100
            );
        }

        public List<Drilldown> groupBy(
            List<Transaction> records,
            java.util.function.Function<Transaction, String> classifier,
            String dimension
        ) {
            return records.stream()
                .collect(Collectors.groupingBy(
                    classifier,
                    TreeMap::new,
                    Collectors.toList()
                ))
                .entrySet()
                .stream()
                .map(entry -> new Drilldown(
                    dimension,
                    entry.getKey(),
                    calculate(entry.getValue())
                ))
                .sorted(
                    Comparator.comparingDouble(
                        (Drilldown d) -> d.kpi().revenue()
                    ).reversed()
                )
                .toList();
        }

        public List<Drilldown> monthly(
            List<Transaction> records
        ) {
            return groupBy(
                records,
                t -> YearMonth.from(t.transactionDate()).toString(),
                "month"
            );
        }
    }

    static class ManagementInsightService {

        private static final double MINIMUM_MARGIN = 20.0;

        public List<ManagementAlert> evaluate(
            KPI kpi,
            List<Drilldown> regions,
            List<Drilldown> products
        ) {
            List<ManagementAlert> alerts = new ArrayList<>();

            if (kpi.targetAchievement() < 100) {
                alerts.add(new ManagementAlert(
                    AlertLevel.WARNING,
                    "Revenue is below the aggregate target."
                ));
            } else {
                alerts.add(new ManagementAlert(
                    AlertLevel.INFORMATION,
                    "Aggregate revenue target achieved."
                ));
            }

            if (kpi.margin() < MINIMUM_MARGIN) {
                alerts.add(new ManagementAlert(
                    AlertLevel.CRITICAL,
                    "Profit margin is below the management threshold."
                ));
            }

            if (!regions.isEmpty()) {
                alerts.add(new ManagementAlert(
                    AlertLevel.INFORMATION,
                    "Leading region: " + regions.getFirst().name()
                ));

                if (regions.size() > 1) {
                    alerts.add(new ManagementAlert(
                        AlertLevel.WARNING,
                        "Lowest revenue region: " +
                        regions.getLast().name()
                    ));
                }
            }

            if (!products.isEmpty()) {
                alerts.add(new ManagementAlert(
                    AlertLevel.INFORMATION,
                    "Leading product: " + products.getFirst().name()
                ));
            }

            return List.copyOf(alerts);
        }
    }

    static class DashboardService {

        private final TransactionRepository repository;
        private final KPIService kpiService;
        private final ManagementInsightService insightService;

        DashboardService(TransactionRepository repository) {
            this.repository = repository;
            this.kpiService = new KPIService();
            this.insightService = new ManagementInsightService();
        }

        public DashboardReport generate() {
            List<Transaction> records = repository.findAll();

            KPI executive = kpiService.calculate(records);

            List<Drilldown> regions = kpiService.groupBy(
                records,
                t -> t.region().name(),
                "region"
            );

            List<Drilldown> units = kpiService.groupBy(
                records,
                t -> t.businessUnit().name(),
                "business_unit"
            );

            List<Drilldown> products = kpiService.groupBy(
                records,
                Transaction::product,
                "product"
            );

            List<Drilldown> months = kpiService.monthly(records);

            List<ManagementAlert> alerts =
                insightService.evaluate(
                    executive,
                    regions,
                    products
                );

            return new DashboardReport(
                Instant.now(),
                executive,
                regions,
                units,
                products,
                months,
                alerts
            );
        }
    }

    static List<Transaction> sampleData() {
        return List.of(
            new Transaction(
                "TX001", LocalDate.of(2026, 1, 10),
                Region.NORTH, BusinessUnit.TECHNOLOGY,
                "Cloud Platform", 150000, 90000, 15, 140000
            ),
            new Transaction(
                "TX002", LocalDate.of(2026, 1, 15),
                Region.SOUTH, BusinessUnit.CONSULTING,
                "Analytics Consulting", 95000, 57000, 10, 110000
            ),
            new Transaction(
                "TX003", LocalDate.of(2026, 2, 5),
                Region.EAST, BusinessUnit.SERVICES,
                "Managed Services", 120000, 72000, 12, 115000
            ),
            new Transaction(
                "TX004", LocalDate.of(2026, 2, 12),
                Region.WEST, BusinessUnit.TECHNOLOGY,
                "Cloud Platform", 180000, 99000, 18, 170000
            ),
            new Transaction(
                "TX005", LocalDate.of(2026, 3, 8),
                Region.NORTH, BusinessUnit.CONSULTING,
                "Analytics Consulting", 135000, 81000, 14, 130000
            ),
            new Transaction(
                "TX006", LocalDate.of(2026, 3, 19),
                Region.SOUTH, BusinessUnit.TECHNOLOGY,
                "Cybersecurity Suite", 200000, 120000, 20, 190000
            ),
            new Transaction(
                "TX007", LocalDate.of(2026, 4, 11),
                Region.EAST, BusinessUnit.TECHNOLOGY,
                "Cloud Platform", 165000, 99000, 16, 160000
            ),
            new Transaction(
                "TX008", LocalDate.of(2026, 4, 23),
                Region.WEST, BusinessUnit.SERVICES,
                "Managed Services", 110000, 66000, 11, 120000
            )
        );
    }

    static void printKpis(KPI kpi) {
        System.out.println("\nEXECUTIVE KPIs");
        System.out.printf("Transactions: %d%n", kpi.transactions());
        System.out.printf("Revenue: %.2f%n", kpi.revenue());
        System.out.printf("Cost: %.2f%n", kpi.cost());
        System.out.printf("Profit: %.2f%n", kpi.profit());
        System.out.printf("Margin: %.2f%%%n", kpi.margin());
        System.out.printf("Units Sold: %d%n", kpi.units());
        System.out.printf(
            "Average Transaction: %.2f%n",
            kpi.averageTransaction()
        );
        System.out.printf(
            "Target Achievement: %.2f%%%n",
            kpi.targetAchievement()
        );
    }

    static void printDrilldown(
        String heading,
        List<Drilldown> data
    ) {
        System.out.println("\n" + heading);

        for (Drilldown item : data) {
            System.out.printf(
                "%-25s Revenue: %12.2f Profit: %12.2f Margin: %6.2f%%%n",
                item.name(),
                item.kpi().revenue(),
                item.kpi().profit(),
                item.kpi().margin()
            );
        }
    }

    public static void main(String[] args) {
        try {
            TransactionRepository repository =
                new TransactionRepository();

            for (Transaction transaction : sampleData()) {
                repository.add(transaction);
            }

            DashboardService dashboard =
                new DashboardService(repository);

            DashboardReport report = dashboard.generate();

            System.out.println(
                "EXECUTIVE BUSINESS INTELLIGENCE PORTFOLIO"
            );

            System.out.println(
                "Generated: " + report.generatedAt()
            );

            printKpis(report.executiveKpis());

            printDrilldown(
                "REGIONAL PERFORMANCE",
                report.regional()
            );

            printDrilldown(
                "BUSINESS UNIT PERFORMANCE",
                report.businessUnits()
            );

            printDrilldown(
                "PRODUCT PERFORMANCE",
                report.products()
            );

            printDrilldown(
                "MONTHLY PERFORMANCE",
                report.monthly()
            );

            System.out.println("\nMANAGEMENT ALERTS");

            report.alerts().forEach(alert ->
                System.out.println(
                    "[" + alert.level() + "] " + alert.message()
                )
            );

            System.out.println("\nFILTERED ANALYSIS: NORTH");

            List<Transaction> north = repository.search(
                Optional.of(Region.NORTH),
                Optional.empty(),
                Optional.empty(),
                Optional.empty(),
                Optional.empty()
            );

            printKpis(new KPIService().calculate(north));

            System.out.println("\nVALIDATION TESTS");

            try {
                repository.add(sampleData().getFirst());
                throw new IllegalStateException(
                    "Duplicate transaction was accepted"
                );
            } catch (DuplicateTransactionException expected) {
                System.out.println("Duplicate transaction rejected.");
            }

            try {
                new Transaction(
                    "INVALID",
                    LocalDate.of(2026, 5, 1),
                    Region.NORTH,
                    BusinessUnit.TECHNOLOGY,
                    "Invalid Product",
                    100, 150, 1, 100
                );

                throw new IllegalStateException(
                    "Invalid transaction was accepted"
                );
            } catch (IllegalArgumentException expected) {
                System.out.println("Invalid metrics rejected.");
            }

            System.out.println(
                "Records processed: " + repository.findAll().size()
            );

        } catch (PortfolioException |
                 IllegalArgumentException error) {
            System.err.println(
                "Dashboard execution failed: " + error.getMessage()
            );
            System.exit(1);
        }
    }
}
