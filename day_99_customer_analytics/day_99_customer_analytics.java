import java.math.BigDecimal;
import java.math.MathContext;
import java.math.RoundingMode;
import java.time.LocalDate;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.EnumMap;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.UUID;
import java.util.stream.Collectors;

/*
 * Enterprise Customer Analytics Platform
 *
 * Java 17
 * No third-party dependencies.
 *
 * Domain areas:
 * - Customer lifetime value
 * - RFM segmentation
 * - Churn-risk assessment
 * - Customer profitability
 * - Acquisition cohorts
 * - Analytics governance
 */

public class CustomerAnalyticsEnterprise {

    private static final MathContext MC = new MathContext(
        16,
        RoundingMode.HALF_UP
    );

    private static final BigDecimal ZERO = BigDecimal.ZERO;
    private static final BigDecimal ONE = BigDecimal.ONE;
    private static final BigDecimal HUNDRED = new BigDecimal("100");

    enum Segment {
        CHAMPIONS,
        LOYAL,
        POTENTIAL_LOYALISTS,
        NEW_CUSTOMERS,
        AT_RISK,
        CANNOT_LOSE,
        HIBERNATING,
        PROMISING,
        NEEDS_ATTENTION
    }

    enum ChurnLevel {
        LOW,
        MEDIUM,
        HIGH
    }

    enum CustomerLifecycle {
        ACQUIRED,
        ACTIVE,
        INACTIVE,
        CHURNED
    }

    record Customer(
        String id,
        String name,
        LocalDate acquisitionDate,
        BigDecimal acquisitionCost
    ) {
        Customer {
            if (id == null || id.isBlank()) {
                throw new IllegalArgumentException(
                    "Customer ID is required."
                );
            }

            if (name == null || name.isBlank()) {
                throw new IllegalArgumentException(
                    "Customer name is required."
                );
            }

            if (acquisitionDate == null || acquisitionCost == null) {
                throw new IllegalArgumentException(
                    "Customer fields cannot be null."
                );
            }

            if (acquisitionCost.compareTo(ZERO) < 0) {
                throw new IllegalArgumentException(
                    "Acquisition cost cannot be negative."
                );
            }
        }
    }

    record Transaction(
        String id,
        String customerId,
        LocalDate transactionDate,
        BigDecimal revenue,
        BigDecimal productCost,
        BigDecimal serviceCost
    ) {
        Transaction {
            if (
                id == null || id.isBlank() ||
                customerId == null || customerId.isBlank()
            ) {
                throw new IllegalArgumentException(
                    "Transaction identity is required."
                );
            }

            if (
                transactionDate == null ||
                revenue == null ||
                productCost == null ||
                serviceCost == null
            ) {
                throw new IllegalArgumentException(
                    "Transaction fields cannot be null."
                );
            }

            if (
                revenue.compareTo(ZERO) < 0 ||
                productCost.compareTo(ZERO) < 0 ||
                serviceCost.compareTo(ZERO) < 0
            ) {
                throw new IllegalArgumentException(
                    "Financial values cannot be negative."
                );
            }
        }

        BigDecimal totalCost() {
            return productCost.add(serviceCost);
        }
    }

    record AnalyticsPolicy(
        int inactivityDays,
        int forecastYears,
        BigDecimal annualDiscountRate,
        BigDecimal highChurnThreshold,
        BigDecimal mediumChurnThreshold
    ) {
        AnalyticsPolicy {
            if (inactivityDays <= 0) {
                throw new IllegalArgumentException(
                    "Inactivity threshold must be positive."
                );
            }

            if (forecastYears < 1 || forecastYears > 50) {
                throw new IllegalArgumentException(
                    "Forecast period must be between 1 and 50."
                );
            }

            if (
                annualDiscountRate == null ||
                annualDiscountRate.compareTo(ZERO) < 0
            ) {
                throw new IllegalArgumentException(
                    "Invalid discount rate."
                );
            }

            if (
                highChurnThreshold.compareTo(mediumChurnThreshold) <= 0 ||
                mediumChurnThreshold.compareTo(ZERO) <= 0 ||
                highChurnThreshold.compareTo(ONE) > 0
            ) {
                throw new IllegalArgumentException(
                    "Invalid churn thresholds."
                );
            }
        }
    }

    record RFMResult(
        String customerId,
        int recency,
        int frequency,
        BigDecimal monetary,
        int rScore,
        int fScore,
        int mScore,
        int combinedScore,
        Segment segment
    ) {}

    record Profitability(
        String customerId,
        BigDecimal revenue,
        BigDecimal operatingCosts,
        BigDecimal grossProfit,
        BigDecimal acquisitionCost,
        BigDecimal netProfit,
        BigDecimal profitMargin,
        BigDecimal averageOrderValue,
        BigDecimal clv,
        BigDecimal churnProbability,
        ChurnLevel churnLevel
    ) {}

    record CustomerReport(
        Customer customer,
        RFMResult rfm,
        Profitability profitability,
        CustomerLifecycle lifecycle
    ) {}

    record CohortReport(
        String acquisitionMonth,
        int customerCount,
        BigDecimal totalRevenue,
        BigDecimal revenuePerCustomer
    ) {}

    static class CustomerNotFoundException extends RuntimeException {
        CustomerNotFoundException(String message) {
            super(message);
        }
    }

    static class DataIntegrityException extends RuntimeException {
        DataIntegrityException(String message) {
            super(message);
        }
    }

    static class CustomerRepository {

        private final Map<String, Customer> customers = new HashMap<>();

        private final Map<String, List<Transaction>> transactions =
            new HashMap<>();

        private final Set<String> transactionIds = new HashSet<>();

        public synchronized void addCustomer(Customer customer) {
            if (customers.containsKey(customer.id())) {
                throw new DataIntegrityException(
                    "Duplicate customer: " + customer.id()
                );
            }

            customers.put(customer.id(), customer);
            transactions.put(customer.id(), new ArrayList<>());
        }

        public synchronized void addTransaction(
            Transaction transaction,
            LocalDate analysisDate
        ) {
            Customer customer = customers.get(transaction.customerId());

            if (customer == null) {
                throw new CustomerNotFoundException(
                    "Unknown customer: " + transaction.customerId()
                );
            }

            if (transactionIds.contains(transaction.id())) {
                throw new DataIntegrityException(
                    "Duplicate transaction ID."
                );
            }

            if (
                transaction.transactionDate().isAfter(analysisDate) ||
                transaction.transactionDate().isBefore(
                    customer.acquisitionDate()
                )
            ) {
                throw new DataIntegrityException(
                    "Transaction date violates customer lifecycle."
                );
            }

            transactionIds.add(transaction.id());

            transactions.get(transaction.customerId()).add(transaction);
        }

        public Customer getCustomer(String id) {
            Customer customer = customers.get(id);

            if (customer == null) {
                throw new CustomerNotFoundException(
                    "Unknown customer: " + id
                );
            }

            return customer;
        }

        public List<Customer> getAllCustomers() {
            return List.copyOf(customers.values());
        }

        public List<Transaction> getTransactions(String customerId) {
            getCustomer(customerId);

            return transactions.get(customerId)
                .stream()
                .sorted(
                    Comparator.comparing(Transaction::transactionDate)
                )
                .toList();
        }

        public int transactionCount() {
            return transactionIds.size();
        }
    }

    interface CustomerScoringPolicy {
        Segment determine(
            int recency,
            int frequency,
            int rScore,
            int fScore,
            int mScore,
            int inactivityDays
        );
    }

    static class DefaultScoringPolicy implements CustomerScoringPolicy {

        @Override
        public Segment determine(
            int recency,
            int frequency,
            int rScore,
            int fScore,
            int mScore,
            int inactivityDays
        ) {
            if (recency > inactivityDays) {
                return Segment.HIBERNATING;
            }

            if (rScore >= 4 && fScore >= 4 && mScore >= 4) {
                return Segment.CHAMPIONS;
            }

            if (rScore <= 2 && fScore >= 4 && mScore >= 4) {
                return Segment.CANNOT_LOSE;
            }

            if (rScore <= 2 && fScore >= 3) {
                return Segment.AT_RISK;
            }

            if (rScore >= 3 && fScore >= 4) {
                return Segment.LOYAL;
            }

            if (recency <= 30 && frequency == 1) {
                return Segment.NEW_CUSTOMERS;
            }

            if (rScore >= 3 && fScore >= 2) {
                return Segment.POTENTIAL_LOYALISTS;
            }

            if (rScore >= 3) {
                return Segment.PROMISING;
            }

            return Segment.NEEDS_ATTENTION;
        }
    }

    static class CustomerAnalyticsService {

        private final CustomerRepository repository;
        private final AnalyticsPolicy policy;
        private final CustomerScoringPolicy scoringPolicy;
        private final LocalDate analysisDate;

        CustomerAnalyticsService(
            CustomerRepository repository,
            AnalyticsPolicy policy,
            CustomerScoringPolicy scoringPolicy,
            LocalDate analysisDate
        ) {
            this.repository = repository;
            this.policy = policy;
            this.scoringPolicy = scoringPolicy;
            this.analysisDate = analysisDate;
        }

        private int calculateScore(
            List<BigDecimal> values,
            BigDecimal target,
            boolean reverse
        ) {
            List<BigDecimal> ordered = values.stream()
                .distinct()
                .sorted(reverse
                    ? Comparator.reverseOrder()
                    : Comparator.naturalOrder())
                .toList();

            if (ordered.size() <= 1) {
                return 3;
            }

            int index = ordered.indexOf(target);

            if (index < 0) {
                throw new DataIntegrityException(
                    "Customer score value is missing."
                );
            }

            return Math.max(
                1,
                Math.min(5, 1 + index * 5 / ordered.size())
            );
        }

        public Map<String, RFMResult> calculateRFM() {
            List<Customer> customers = repository.getAllCustomers();

            Map<String, int[]> rawCounts = new HashMap<>();
            Map<String, BigDecimal> monetary = new HashMap<>();

            List<BigDecimal> recencies = new ArrayList<>();
            List<BigDecimal> frequencies = new ArrayList<>();
            List<BigDecimal> monetaryValues = new ArrayList<>();

            for (Customer customer : customers) {
                List<Transaction> records =
                    repository.getTransactions(customer.id());

                int recency = records.isEmpty()
                    ? policy.inactivityDays() + 1
                    : (int) ChronoUnit.DAYS.between(
                        records.get(records.size() - 1).transactionDate(),
                        analysisDate
                    );

                BigDecimal total = records.stream()
                    .map(Transaction::revenue)
                    .reduce(ZERO, BigDecimal::add);

                rawCounts.put(
                    customer.id(),
                    new int[]{recency, records.size()}
                );

                monetary.put(customer.id(), total);

                recencies.add(BigDecimal.valueOf(recency));
                frequencies.add(
                    BigDecimal.valueOf(records.size())
                );
                monetaryValues.add(total);
            }

            Map<String, RFMResult> results = new TreeMap<>();

            for (Customer customer : customers) {
                int[] values = rawCounts.get(customer.id());

                int recency = values[0];
                int frequency = values[1];

                BigDecimal money = monetary.get(customer.id());

                int rs = calculateScore(
                    recencies,
                    BigDecimal.valueOf(recency),
                    true
                );

                int fs = calculateScore(
                    frequencies,
                    BigDecimal.valueOf(frequency),
                    false
                );

                int ms = calculateScore(
                    monetaryValues,
                    money,
                    false
                );

                Segment segment = scoringPolicy.determine(
                    recency,
                    frequency,
                    rs,
                    fs,
                    ms,
                    policy.inactivityDays()
                );

                results.put(
                    customer.id(),
                    new RFMResult(
                        customer.id(),
                        recency,
                        frequency,
                        money,
                        rs,
                        fs,
                        ms,
                        rs * 100 + fs * 10 + ms,
                        segment
                    )
                );
            }

            return Map.copyOf(results);
        }

        public BigDecimal calculateChurn(String customerId) {
            List<Transaction> records =
                repository.getTransactions(customerId);

            if (records.isEmpty()) {
                return new BigDecimal("0.95");
            }

            int recency = (int) ChronoUnit.DAYS.between(
                records.get(records.size() - 1).transactionDate(),
                analysisDate
            );

            BigDecimal inactivity = BigDecimal.valueOf(recency)
                .divide(
                    BigDecimal.valueOf(
                        policy.inactivityDays() * 2L
                    ),
                    MC
                )
                .min(new BigDecimal("0.70"));

            BigDecimal frequency = records.size() == 1
                ? new BigDecimal("0.20")
                : records.size() == 2
                    ? new BigDecimal("0.10")
                    : ZERO;

            return new BigDecimal("0.10")
                .add(inactivity)
                .add(frequency)
                .min(new BigDecimal("0.99"))
                .setScale(2, RoundingMode.HALF_UP);
        }

        public ChurnLevel churnLevel(BigDecimal probability) {
            if (
                probability.compareTo(
                    policy.highChurnThreshold()
                ) >= 0
            ) {
                return ChurnLevel.HIGH;
            }

            if (
                probability.compareTo(
                    policy.mediumChurnThreshold()
                ) >= 0
            ) {
                return ChurnLevel.MEDIUM;
            }

            return ChurnLevel.LOW;
        }

        public BigDecimal calculateCLV(
            String customerId,
            BigDecimal annualMargin,
            BigDecimal retentionRate
        ) {
            repository.getCustomer(customerId);

            if (
                annualMargin.compareTo(ZERO) < 0 ||
                retentionRate.compareTo(ZERO) < 0 ||
                retentionRate.compareTo(ONE) > 0
            ) {
                throw new IllegalArgumentException(
                    "Invalid CLV calculation parameters."
                );
            }

            BigDecimal survival = ONE;
            BigDecimal clv = ZERO;

            BigDecimal discountBase = ONE.add(
                policy.annualDiscountRate()
            );

            for (
                int year = 1;
                year <= policy.forecastYears();
                year++
            ) {
                survival = survival.multiply(
                    retentionRate,
                    MC
                );

                BigDecimal discount = discountBase.pow(
                    year,
                    MC
                );

                BigDecimal contribution = annualMargin
                    .multiply(survival, MC)
                    .divide(discount, MC);

                clv = clv.add(contribution, MC);
            }

            return clv.setScale(2, RoundingMode.HALF_UP);
        }

        public Profitability calculateProfitability(
            String customerId
        ) {
            Customer customer = repository.getCustomer(customerId);

            List<Transaction> records =
                repository.getTransactions(customerId);

            BigDecimal revenue = records.stream()
                .map(Transaction::revenue)
                .reduce(ZERO, BigDecimal::add);

            BigDecimal costs = records.stream()
                .map(Transaction::totalCost)
                .reduce(ZERO, BigDecimal::add);

            BigDecimal grossProfit = revenue.subtract(costs);

            BigDecimal netProfit = grossProfit.subtract(
                customer.acquisitionCost()
            );

            BigDecimal margin = revenue.compareTo(ZERO) > 0
                ? grossProfit.multiply(HUNDRED)
                    .divide(revenue, MC)
                : ZERO;

            BigDecimal averageOrderValue = records.isEmpty()
                ? ZERO
                : revenue.divide(
                    BigDecimal.valueOf(records.size()),
                    MC
                );

            long elapsedDays = Math.max(
                1,
                ChronoUnit.DAYS.between(
                    customer.acquisitionDate(),
                    analysisDate
                )
            );

            BigDecimal annualMargin = grossProfit.max(ZERO)
                .multiply(BigDecimal.valueOf(365), MC)
                .divide(BigDecimal.valueOf(elapsedDays), MC);

            BigDecimal churn = calculateChurn(customerId);

            BigDecimal retention = ONE.subtract(
                churn.divide(new BigDecimal("2"), MC)
            ).max(new BigDecimal("0.05"))
             .min(new BigDecimal("0.95"));

            BigDecimal clv = calculateCLV(
                customerId,
                annualMargin,
                retention
            );

            return new Profitability(
                customerId,
                revenue,
                costs,
                grossProfit,
                customer.acquisitionCost(),
                netProfit,
                margin.setScale(2, RoundingMode.HALF_UP),
                averageOrderValue.setScale(
                    2,
                    RoundingMode.HALF_UP
                ),
                clv,
                churn,
                churnLevel(churn)
            );
        }

        public CustomerLifecycle determineLifecycle(
            Customer customer,
            Profitability profitability
        ) {
            if (profitability.transactionCount() == 0) {
                return CustomerLifecycle.ACQUIRED;
            }

            if (
                profitability.churnLevel() == ChurnLevel.HIGH
            ) {
                return CustomerLifecycle.CHURNED;
            }

            if (
                profitability.churnLevel() == ChurnLevel.MEDIUM
            ) {
                return CustomerLifecycle.INACTIVE;
            }

            return CustomerLifecycle.ACTIVE;
        }

        public List<CustomerReport> generateCustomerReports() {
            Map<String, RFMResult> rfm = calculateRFM();

            return repository.getAllCustomers()
                .stream()
                .map(customer -> {
                    Profitability profitability =
                        calculateProfitability(customer.id());

                    return new CustomerReport(
                        customer,
                        rfm.get(customer.id()),
                        profitability,
                        determineLifecycle(customer, profitability)
                    );
                })
                .sorted(
                    Comparator.comparing(
                        report -> report.profitability().netProfit(),
                        Comparator.reverseOrder()
                    )
                )
                .toList();
        }

        public List<CohortReport> generateCohortReports() {
            Map<String, List<Customer>> cohorts =
                repository.getAllCustomers()
                    .stream()
                    .collect(
                        Collectors.groupingBy(
                            customer -> customer.acquisitionDate()
                                .withDayOfMonth(1)
                                .toString(),
                            TreeMap::new,
                            Collectors.toList()
                        )
                    );

            List<CohortReport> results = new ArrayList<>();

            for (var entry : cohorts.entrySet()) {
                List<Customer> cohort = entry.getValue();

                Set<String> customerIds = cohort.stream()
                    .map(Customer::id)
                    .collect(Collectors.toSet());

                BigDecimal revenue = customerIds.stream()
                    .flatMap(id ->
                        repository.getTransactions(id).stream()
                    )
                    .map(Transaction::revenue)
                    .reduce(ZERO, BigDecimal::add);

                BigDecimal perCustomer = revenue.divide(
                    BigDecimal.valueOf(cohort.size()),
                    2,
                    RoundingMode.HALF_UP
                );

                results.add(
                    new CohortReport(
                        entry.getKey(),
                        cohort.size(),
                        revenue,
                        perCustomer
                    )
                );
            }

            return List.copyOf(results);
        }
    }

    static class ReportingService {

        public void print(
            List<CustomerReport> reports,
            List<CohortReport> cohorts
        ) {
            BigDecimal totalRevenue = ZERO;
            BigDecimal totalProfit = ZERO;
            BigDecimal totalCLV = ZERO;

            System.out.println(
                "\nENTERPRISE CUSTOMER ANALYTICS REPORT"
            );

            System.out.println(
                "--------------------------------------------------------------------------"
            );

            System.out.printf(
                "%-8s %-22s %10s %10s %12s %12s%n",
                "ID",
                "SEGMENT",
                "RFM",
                "CHURN",
                "REVENUE",
                "PROFIT"
            );

            for (CustomerReport report : reports) {
                Profitability p = report.profitability();

                totalRevenue = totalRevenue.add(p.revenue());
                totalProfit = totalProfit.add(p.netProfit());
                totalCLV = totalCLV.add(p.clv());

                System.out.printf(
                    "%-8s %-22s %10d %10s %12s %12s%n",
                    report.customer().id(),
                    report.rfm().segment(),
                    report.rfm().combinedScore(),
                    p.churnLevel(),
                    p.revenue(),
                    p.netProfit()
                );
            }

            System.out.println("\nFINANCIAL REPORT");
            System.out.println("Total revenue: " + totalRevenue);
            System.out.println("Net profit: " + totalProfit);
            System.out.println("Projected CLV: " + totalCLV);

            System.out.println("\nACQUISITION COHORTS");

            for (CohortReport cohort : cohorts) {
                System.out.println(
                    cohort.acquisitionMonth()
                    + " | Customers: " + cohort.customerCount()
                    + " | Revenue: " + cohort.totalRevenue()
                    + " | Revenue/customer: "
                    + cohort.revenuePerCustomer()
                );
            }
        }
    }

    private static CustomerRepository buildSampleRepository(
        LocalDate analysisDate
    ) {
        CustomerRepository repository = new CustomerRepository();

        List<Customer> customers = List.of(
            new Customer(
                "C001", "Alpha",
                LocalDate.of(2025, 1, 10),
                new BigDecimal("100")
            ),
            new Customer(
                "C002", "Beta",
                LocalDate.of(2025, 3, 15),
                new BigDecimal("150")
            ),
            new Customer(
                "C003", "Gamma",
                LocalDate.of(2025, 6, 20),
                new BigDecimal("80")
            ),
            new Customer(
                "C004", "Delta",
                LocalDate.of(2026, 1, 5),
                new BigDecimal("120")
            ),
            new Customer(
                "C005", "Epsilon",
                LocalDate.of(2026, 7, 1),
                new BigDecimal("90")
            ),
            new Customer(
                "C006", "Zeta",
                LocalDate.of(2026, 9, 1),
                new BigDecimal("75")
            ),
            new Customer(
                "C007", "Eta",
                LocalDate.of(2026, 10, 1),
                new BigDecimal("60")
            )
        );

        customers.forEach(repository::addCustomer);

        List<Transaction> transactions = List.of(
            new Transaction(
                "T001", "C001", LocalDate.of(2026, 10, 10),
                new BigDecimal("1200"),
                new BigDecimal("600"),
                new BigDecimal("80")
            ),
            new Transaction(
                "T002", "C001", LocalDate.of(2026, 11, 10),
                new BigDecimal("1500"),
                new BigDecimal("700"),
                new BigDecimal("100")
            ),
            new Transaction(
                "T003", "C001", LocalDate.of(2026, 12, 1),
                new BigDecimal("1800"),
                new BigDecimal("850"),
                new BigDecimal("120")
            ),
            new Transaction(
                "T004", "C002", LocalDate.of(2026, 11, 15),
                new BigDecimal("900"),
                new BigDecimal("400"),
                new BigDecimal("50")
            ),
            new Transaction(
                "T005", "C002", LocalDate.of(2026, 12, 2),
                new BigDecimal("1100"),
                new BigDecimal("500"),
                new BigDecimal("60")
            ),
            new Transaction(
                "T006", "C003", LocalDate.of(2026, 6, 10),
                new BigDecimal("700"),
                new BigDecimal("350"),
                new BigDecimal("40")
            ),
            new Transaction(
                "T007", "C003", LocalDate.of(2026, 7, 15),
                new BigDecimal("800"),
                new BigDecimal("400"),
                new BigDecimal("50")
            ),
            new Transaction(
                "T008", "C004", LocalDate.of(2026, 11, 20),
                new BigDecimal("500"),
                new BigDecimal("200"),
                new BigDecimal("30")
            ),
            new Transaction(
                "T009", "C005", LocalDate.of(2026, 12, 5),
                new BigDecimal("600"),
                new BigDecimal("250"),
                new BigDecimal("40")
            ),
            new Transaction(
                "T010", "C006", LocalDate.of(2026, 10, 15),
                new BigDecimal("450"),
                new BigDecimal("180"),
                new BigDecimal("25")
            )
        );

        transactions.forEach(
            transaction -> repository.addTransaction(
                transaction,
                analysisDate
            )
        );

        return repository;
    }

    public static void main(String[] args) {
        try {
            LocalDate analysisDate = LocalDate.of(2026, 12, 8);

            CustomerRepository repository =
                buildSampleRepository(analysisDate);

            AnalyticsPolicy policy = new AnalyticsPolicy(
                90,
                5,
                new BigDecimal("0.10"),
                new BigDecimal("0.70"),
                new BigDecimal("0.40")
            );

            CustomerAnalyticsService service =
                new CustomerAnalyticsService(
                    repository,
                    policy,
                    new DefaultScoringPolicy(),
                    analysisDate
                );

            List<CustomerReport> reports =
                service.generateCustomerReports();

            List<CohortReport> cohorts =
                service.generateCohortReports();

            if (repository.getAllCustomers().size() != 7) {
                throw new DataIntegrityException(
                    "Customer reconciliation failed."
                );
            }

            if (repository.transactionCount() != 10) {
                throw new DataIntegrityException(
                    "Transaction reconciliation failed."
                );
            }

            BigDecimal revenue = reports.stream()
                .map(report -> report.profitability().revenue())
                .reduce(ZERO, BigDecimal::add);

            if (revenue.compareTo(new BigDecimal("9550")) != 0) {
                throw new DataIntegrityException(
                    "Revenue reconciliation failed."
                );
            }

            new ReportingService().print(reports, cohorts);

            System.out.println(
                "\nEnterprise analytics validation successful."
            );

        } catch (RuntimeException exception) {
            System.err.println(
                "Customer analytics failure: "
                + exception.getMessage()
            );

            System.exit(1);
        }
    }
}
