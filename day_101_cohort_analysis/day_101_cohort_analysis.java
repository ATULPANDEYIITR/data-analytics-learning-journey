import java.util.*;
import java.util.stream.Collectors;

/**
 * COHORT ANALYSIS ENTERPRISE PLATFORM
 *
 * Java 17
 *
 * Implements:
 * - Immutable customer and event records
 * - Acquisition cohort assignment
 * - Retention policy evaluation
 * - Revenue cohort reporting
 * - Acquisition channel comparison
 * - Data integrity validation
 * - Service-oriented analytical processing
 */

public class CohortAnalysis {

    enum EventType {
        ACTIVITY,
        PURCHASE,
        REFUND
    }

    record Customer(
        String id,
        int acquisitionMonth,
        String channel
    ) {
        Customer {
            Objects.requireNonNull(id);
            Objects.requireNonNull(channel);

            if (id.isBlank() || channel.isBlank()) {
                throw new IllegalArgumentException(
                    "Customer ID and channel are required."
                );
            }

            if (acquisitionMonth < 0) {
                throw new IllegalArgumentException(
                    "Invalid acquisition month."
                );
            }
        }
    }

    record CustomerEvent(
        String id,
        String customerId,
        int month,
        EventType type,
        double amount
    ) {
        CustomerEvent {
            Objects.requireNonNull(id);
            Objects.requireNonNull(customerId);
            Objects.requireNonNull(type);

            if (id.isBlank() || customerId.isBlank()) {
                throw new IllegalArgumentException(
                    "Event identifiers are required."
                );
            }

            if (month < 0 || !Double.isFinite(amount) || amount < 0) {
                throw new IllegalArgumentException(
                    "Invalid event month or amount."
                );
            }

            if (type == EventType.PURCHASE && amount <= 0) {
                throw new IllegalArgumentException(
                    "Purchase amount must be positive."
                );
            }

            if (type == EventType.REFUND && amount <= 0) {
                throw new IllegalArgumentException(
                    "Refund amount must be positive."
                );
            }

            if (type == EventType.ACTIVITY && amount != 0) {
                throw new IllegalArgumentException(
                    "Activity cannot contain revenue."
                );
            }
        }
    }

    record CohortKey(
        int acquisitionMonth,
        int period
    ) {}

    record CohortMetric(
        int acquisitionMonth,
        int period,
        int cohortSize,
        int activeCustomers,
        double retentionPercentage,
        double revenue,
        double revenuePerCustomer
    ) {}

    record ChannelMetric(
        String channel,
        int customers,
        int activeCustomers,
        double retentionPercentage,
        double revenue,
        double revenuePerCustomer
    ) {}

    static class CohortException extends RuntimeException {
        CohortException(String message) {
            super(message);
        }
    }

    interface RetentionPolicy {
        boolean countsAsActive(CustomerEvent event);
    }

    static final class StandardRetentionPolicy
            implements RetentionPolicy {

        @Override
        public boolean countsAsActive(CustomerEvent event) {
            return event.type() == EventType.ACTIVITY ||
                   event.type() == EventType.PURCHASE;
        }
    }

    static final class RevenuePolicy {
        double contribution(CustomerEvent event) {
            return switch (event.type()) {
                case PURCHASE -> event.amount();
                case REFUND -> -event.amount();
                case ACTIVITY -> 0.0;
            };
        }
    }

    static final class Repository {
        private final Map<String, Customer> customers =
            new LinkedHashMap<>();

        private final Map<String, CustomerEvent> events =
            new LinkedHashMap<>();

        public synchronized void addCustomer(Customer customer) {
            Objects.requireNonNull(customer);

            if (customers.putIfAbsent(
                customer.id(), customer
            ) != null) {
                throw new CohortException(
                    "Duplicate customer: " + customer.id()
                );
            }
        }

        public synchronized void addEvent(CustomerEvent event) {
            Objects.requireNonNull(event);

            Customer customer = customers.get(event.customerId());

            if (customer == null) {
                throw new CohortException(
                    "Unknown customer: " + event.customerId()
                );
            }

            if (event.month() < customer.acquisitionMonth()) {
                throw new CohortException(
                    "Event predates customer acquisition."
                );
            }

            if (events.containsKey(event.id())) {
                throw new CohortException(
                    "Duplicate event: " + event.id()
                );
            }

            events.put(event.id(), event);
        }

        public synchronized List<Customer> customers() {
            return List.copyOf(customers.values());
        }

        public synchronized List<CustomerEvent> events() {
            return List.copyOf(events.values());
        }

        public synchronized Customer customer(String id) {
            return customers.get(id);
        }
    }

    static final class CohortService {
        private final Repository repository;
        private final RetentionPolicy retentionPolicy;
        private final RevenuePolicy revenuePolicy;

        private Map<Integer, Set<String>> cohortMembers;
        private Map<CohortKey, Set<String>> activeCustomers;
        private Map<CohortKey, Double> cohortRevenue;

        CohortService(
            Repository repository,
            RetentionPolicy retentionPolicy,
            RevenuePolicy revenuePolicy
        ) {
            this.repository = Objects.requireNonNull(repository);
            this.retentionPolicy =
                Objects.requireNonNull(retentionPolicy);
            this.revenuePolicy =
                Objects.requireNonNull(revenuePolicy);
        }

        private void construct() {
            cohortMembers = new TreeMap<>();
            activeCustomers = new HashMap<>();
            cohortRevenue = new HashMap<>();

            for (Customer customer : repository.customers()) {
                cohortMembers.computeIfAbsent(
                    customer.acquisitionMonth(),
                    ignored -> new HashSet<>()
                ).add(customer.id());
            }

            for (CustomerEvent event : repository.events()) {
                Customer customer = repository.customer(
                    event.customerId()
                );

                int period = event.month() -
                    customer.acquisitionMonth();

                CohortKey key = new CohortKey(
                    customer.acquisitionMonth(),
                    period
                );

                if (retentionPolicy.countsAsActive(event)) {
                    activeCustomers.computeIfAbsent(
                        key,
                        ignored -> new HashSet<>()
                    ).add(event.customerId());
                }

                double contribution =
                    revenuePolicy.contribution(event);

                if (contribution != 0) {
                    cohortRevenue.merge(
                        key,
                        contribution,
                        Double::sum
                    );
                }
            }
        }

        public List<CohortMetric> calculate() {
            construct();

            int latestMonth = repository.events().stream()
                .mapToInt(CustomerEvent::month)
                .max()
                .orElseGet(() ->
                    repository.customers().stream()
                        .mapToInt(Customer::acquisitionMonth)
                        .max()
                        .orElse(0)
                );

            List<CohortMetric> result = new ArrayList<>();

            for (var cohort : cohortMembers.entrySet()) {
                int acquisitionMonth = cohort.getKey();
                int size = cohort.getValue().size();

                for (int period = 0;
                     acquisitionMonth + period <= latestMonth;
                     period++) {

                    CohortKey key = new CohortKey(
                        acquisitionMonth, period
                    );

                    int active = activeCustomers
                        .getOrDefault(key, Set.of())
                        .size();

                    if (active > size) {
                        throw new CohortException(
                            "Active customers exceed cohort size."
                        );
                    }

                    double revenue = cohortRevenue
                        .getOrDefault(key, 0.0);

                    result.add(new CohortMetric(
                        acquisitionMonth,
                        period,
                        size,
                        active,
                        round((double) active / size * 100),
                        round(revenue),
                        round(revenue / size)
                    ));
                }
            }

            return List.copyOf(result);
        }

        public List<ChannelMetric> channelAnalysis() {
            construct();

            Map<String, Set<String>> members = new TreeMap<>();
            Map<String, Set<String>> active = new TreeMap<>();
            Map<String, Double> revenue = new TreeMap<>();

            for (Customer customer : repository.customers()) {
                members.computeIfAbsent(
                    customer.channel(),
                    ignored -> new HashSet<>()
                ).add(customer.id());
            }

            for (var entry : activeCustomers.entrySet()) {
                for (String customerId : entry.getValue()) {
                    String channel = repository.customer(
                        customerId
                    ).channel();

                    active.computeIfAbsent(
                        channel,
                        ignored -> new HashSet<>()
                    ).add(customerId);
                }
            }

            for (CustomerEvent event : repository.events()) {
                String channel = repository.customer(
                    event.customerId()
                ).channel();

                revenue.merge(
                    channel,
                    revenuePolicy.contribution(event),
                    Double::sum
                );
            }

            return members.entrySet().stream()
                .map(entry -> {
                    String channel = entry.getKey();
                    int size = entry.getValue().size();

                    int activeCount = active
                        .getOrDefault(channel, Set.of())
                        .size();

                    double amount = revenue.getOrDefault(
                        channel, 0.0
                    );

                    return new ChannelMetric(
                        channel,
                        size,
                        activeCount,
                        round((double) activeCount / size * 100),
                        round(amount),
                        round(amount / size)
                    );
                })
                .toList();
        }

        public Map<Integer, Map<Integer, Double>>
                retentionMatrix() {

            Map<Integer, Map<Integer, Double>> matrix =
                new TreeMap<>();

            for (CohortMetric metric : calculate()) {
                matrix.computeIfAbsent(
                    metric.acquisitionMonth(),
                    ignored -> new TreeMap<>()
                ).put(
                    metric.period(),
                    metric.retentionPercentage()
                );
            }

            return matrix;
        }

        public Map<Integer, Map<Integer, Double>>
                revenueMatrix() {

            Map<Integer, Map<Integer, Double>> matrix =
                new TreeMap<>();

            for (CohortMetric metric : calculate()) {
                matrix.computeIfAbsent(
                    metric.acquisitionMonth(),
                    ignored -> new TreeMap<>()
                ).put(
                    metric.period(),
                    metric.revenue()
                );
            }

            return matrix;
        }
    }

    static double round(double value) {
        return Math.round(value * 100.0) / 100.0;
    }

    static void printRetention(
        Map<Integer, Map<Integer, Double>> matrix
    ) {
        System.out.println("\nRETENTION MATRIX (%)");

        for (var row : matrix.entrySet()) {
            System.out.print("Cohort " + row.getKey() + " | ");

            row.getValue().forEach((period, value) ->
                System.out.printf("M%d=%.2f%%  ", period, value)
            );

            System.out.println();
        }
    }

    static void printRevenue(
        Map<Integer, Map<Integer, Double>> matrix
    ) {
        System.out.println("\nREVENUE MATRIX");

        for (var row : matrix.entrySet()) {
            System.out.print("Cohort " + row.getKey() + " | ");

            row.getValue().forEach((period, value) ->
                System.out.printf("M%d=%.2f  ", period, value)
            );

            System.out.println();
        }
    }

    static Repository createDemoRepository() {
        Repository repository = new Repository();

        List<Customer> customers = List.of(
            new Customer("C001", 312, "Organic"),
            new Customer("C002", 312, "Paid Search"),
            new Customer("C003", 312, "Referral"),
            new Customer("C004", 313, "Organic"),
            new Customer("C005", 313, "Paid Search"),
            new Customer("C006", 313, "Referral"),
            new Customer("C007", 314, "Organic"),
            new Customer("C008", 314, "Paid Search"),
            new Customer("C009", 314, "Referral"),
            new Customer("C010", 314, "Organic"),
            new Customer("C011", 315, "Paid Search"),
            new Customer("C012", 315, "Referral")
        );

        customers.forEach(repository::addCustomer);

        List<CustomerEvent> events = List.of(
            new CustomerEvent("E001", "C001", 312,
                EventType.PURCHASE, 300),
            new CustomerEvent("E002", "C001", 313,
                EventType.ACTIVITY, 0),
            new CustomerEvent("E003", "C001", 313,
                EventType.PURCHASE, 150),
            new CustomerEvent("E004", "C001", 314,
                EventType.ACTIVITY, 0),
            new CustomerEvent("E005", "C002", 312,
                EventType.PURCHASE, 200),
            new CustomerEvent("E006", "C002", 313,
                EventType.ACTIVITY, 0),
            new CustomerEvent("E007", "C003", 312,
                EventType.PURCHASE, 450),
            new CustomerEvent("E008", "C003", 313,
                EventType.REFUND, 50),
            new CustomerEvent("E009", "C004", 313,
                EventType.PURCHASE, 250),
            new CustomerEvent("E010", "C004", 314,
                EventType.ACTIVITY, 0),
            new CustomerEvent("E011", "C004", 314,
                EventType.PURCHASE, 125),
            new CustomerEvent("E012", "C005", 313,
                EventType.PURCHASE, 180),
            new CustomerEvent("E013", "C005", 314,
                EventType.ACTIVITY, 0),
            new CustomerEvent("E014", "C006", 313,
                EventType.PURCHASE, 350),
            new CustomerEvent("E015", "C007", 314,
                EventType.PURCHASE, 275),
            new CustomerEvent("E016", "C007", 315,
                EventType.ACTIVITY, 0),
            new CustomerEvent("E017", "C008", 314,
                EventType.PURCHASE, 220),
            new CustomerEvent("E018", "C009", 314,
                EventType.PURCHASE, 400),
            new CustomerEvent("E019", "C010", 314,
                EventType.PURCHASE, 175),
            new CustomerEvent("E020", "C011", 315,
                EventType.PURCHASE, 325),
            new CustomerEvent("E021", "C012", 315,
                EventType.PURCHASE, 240)
        );

        events.forEach(repository::addEvent);

        return repository;
    }

    static void runValidation(CohortService service) {
        List<CohortMetric> metrics = service.calculate();

        if (metrics.isEmpty()) {
            throw new CohortException("No cohort metrics generated.");
        }

        for (CohortMetric metric : metrics) {
            if (metric.cohortSize() <= 0 ||
                metric.activeCustomers() > metric.cohortSize() ||
                metric.retentionPercentage() < 0 ||
                metric.retentionPercentage() > 100) {

                throw new CohortException(
                    "Cohort integrity validation failed."
                );
            }

            if (metric.period() == 0 &&
                metric.retentionPercentage() != 100.0) {

                throw new CohortException(
                    "Period-zero retention must be 100%."
                );
            }
        }

        System.out.println("Enterprise cohort validation passed.");
    }

    public static void main(String[] args) {
        try {
            Repository repository = createDemoRepository();

            CohortService service = new CohortService(
                repository,
                new StandardRetentionPolicy(),
                new RevenuePolicy()
            );

            runValidation(service);

            printRetention(service.retentionMatrix());
            printRevenue(service.revenueMatrix());

            System.out.println("\nDETAILED COHORT METRICS");

            service.calculate().forEach(System.out::println);

            System.out.println("\nACQUISITION CHANNEL REPORT");

            service.channelAnalysis().forEach(
                System.out::println
            );

            // Verify rejection of duplicate customer registration.
            try {
                repository.addCustomer(
                    new Customer("C001", 316, "Organic")
                );
            } catch (CohortException error) {
                System.out.println(
                    "Expected failure: " + error.getMessage()
                );
            }

        } catch (RuntimeException error) {
            System.err.println(
                "Cohort processing failed: " + error.getMessage()
            );

            System.exit(1);
        }
    }
}
