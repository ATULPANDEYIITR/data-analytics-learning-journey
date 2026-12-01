import java.time.Instant;
import java.util.ArrayList;
import java.util.Collection;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.TreeMap;
import java.util.function.Function;
import java.util.stream.Collectors;

/*
 * Tableau Data Preparation Enterprise Model
 *
 * Java 17
 *
 * Covers:
 * connections, physical joins, logical relationships,
 * unions, calculated fields, extracts, validation,
 * aggregation, and preparation workflow management.
 *
 * Compile:
 * javac TableauDataPreparation.java
 *
 * Run:
 * java TableauDataPreparation
 */

public class TableauDataPreparation {

    enum ConnectionMode {
        LIVE,
        EXTRACT
    }

    enum JoinType {
        INNER,
        LEFT,
        RIGHT,
        FULL
    }

    enum ExtractStatus {
        CREATED,
        REFRESHED,
        FAILED
    }

    enum PreparationState {
        INITIALIZED,
        CONNECTED,
        PREPARED,
        VALIDATED,
        EXTRACTED,
        FAILED
    }

    static class PreparationException extends RuntimeException {
        PreparationException(String message) {
            super(message);
        }
    }

    static class ValidationException extends PreparationException {
        ValidationException(String message) {
            super(message);
        }
    }

    record Customer(
        int id,
        String name,
        String region
    ) {
        Customer {
            if (id <= 0 || name == null || name.isBlank()) {
                throw new ValidationException(
                    "Invalid customer record."
                );
            }
        }
    }

    record Sale(
        int orderId,
        int customerId,
        double sales,
        int quantity,
        int year
    ) {
        Sale {
            if (orderId <= 0 || customerId <= 0) {
                throw new ValidationException(
                    "Invalid order identifiers."
                );
            }

            if (!Double.isFinite(sales) || sales < 0) {
                throw new ValidationException(
                    "Invalid sales value."
                );
            }

            if (quantity < 0) {
                throw new ValidationException(
                    "Quantity cannot be negative."
                );
            }
        }
    }

    record Connection(
        String name,
        ConnectionMode mode,
        int rowCount,
        Instant connectedAt
    ) {
        Connection {
            Objects.requireNonNull(name);
            Objects.requireNonNull(mode);
            Objects.requireNonNull(connectedAt);

            if (name.isBlank() || rowCount <= 0) {
                throw new ValidationException(
                    "Invalid connection metadata."
                );
            }
        }
    }

    record Relationship(
        String leftSource,
        String rightSource,
        String leftKey,
        String rightKey,
        String cardinality
    ) {}

    record PreparedSale(
        Sale sale,
        Customer customer,
        Double salesPerUnit,
        String salesCategory
    ) {}

    record ExtractMetadata(
        String name,
        int rowCount,
        ExtractStatus status,
        Instant generatedAt
    ) {}

    interface CalculatedField<T> {
        String name();
        Function<Sale, T> expression();
    }

    static class FieldDefinition<T>
        implements CalculatedField<T> {

        private final String name;
        private final Function<Sale, T> expression;

        FieldDefinition(
            String name,
            Function<Sale, T> expression
        ) {
            if (name == null || name.isBlank()) {
                throw new ValidationException(
                    "Calculation name cannot be empty."
                );
            }

            this.name = name;
            this.expression = Objects.requireNonNull(expression);
        }

        @Override
        public String name() {
            return name;
        }

        @Override
        public Function<Sale, T> expression() {
            return expression;
        }
    }

    static class ConnectionService {

        private final Map<String, Connection> connections =
            new LinkedHashMap<>();

        public void connect(
            String name,
            ConnectionMode mode,
            int rows
        ) {
            if (connections.containsKey(name)) {
                throw new PreparationException(
                    "Duplicate connection: " + name
                );
            }

            Connection connection = new Connection(
                name,
                mode,
                rows,
                Instant.now()
            );

            connections.put(name, connection);
        }

        public Connection get(String name) {
            Connection result = connections.get(name);

            if (result == null) {
                throw new PreparationException(
                    "Unknown connection: " + name
                );
            }

            return result;
        }

        public Collection<Connection> all() {
            return Collections.unmodifiableCollection(
                connections.values()
            );
        }
    }

    static class RelationshipService {

        public Map<String, Integer> analyze(
            Collection<Sale> sales,
            Collection<Customer> customers,
            Relationship relationship
        ) {
            Objects.requireNonNull(relationship);

            Set<Integer> salesKeys = sales.stream()
                .map(Sale::customerId)
                .collect(Collectors.toSet());

            Set<Integer> customerKeys = customers.stream()
                .map(Customer::id)
                .collect(Collectors.toSet());

            Set<Integer> intersection =
                new HashSet<>(salesKeys);

            intersection.retainAll(customerKeys);

            Set<Integer> unmatchedSales =
                new HashSet<>(salesKeys);

            unmatchedSales.removeAll(customerKeys);

            Set<Integer> unmatchedCustomers =
                new HashSet<>(customerKeys);

            unmatchedCustomers.removeAll(salesKeys);

            Map<String, Integer> result = new LinkedHashMap<>();

            result.put("matchingKeys", intersection.size());
            result.put("unmatchedSalesKeys", unmatchedSales.size());
            result.put(
                "unmatchedCustomerKeys",
                unmatchedCustomers.size()
            );

            return Collections.unmodifiableMap(result);
        }
    }

    static class JoinService {

        public List<PreparedSale> join(
            List<Sale> sales,
            List<Customer> customers,
            JoinType type
        ) {
            Map<Integer, Customer> customerIndex =
                customers.stream().collect(
                    Collectors.toMap(
                        Customer::id,
                        Function.identity()
                    )
                );

            List<PreparedSale> result = new ArrayList<>();

            for (Sale sale : sales) {
                Customer customer =
                    customerIndex.get(sale.customerId());

                if (customer == null && type == JoinType.INNER) {
                    continue;
                }

                Double salesPerUnit =
                    sale.quantity() == 0
                        ? null
                        : sale.sales() / sale.quantity();

                String category =
                    sale.sales() >= 10000
                        ? "High"
                        : "Standard";

                result.add(
                    new PreparedSale(
                        sale,
                        customer,
                        salesPerUnit,
                        category
                    )
                );
            }

            return List.copyOf(result);
        }
    }

    static class UnionService {

        public List<Sale> union(
            List<Sale> first,
            List<Sale> second
        ) {
            List<Sale> combined = new ArrayList<>(
                first.size() + second.size()
            );

            combined.addAll(first);
            combined.addAll(second);

            Set<Integer> orderIds = new HashSet<>();

            for (Sale sale : combined) {
                if (!orderIds.add(sale.orderId())) {
                    throw new ValidationException(
                        "Duplicate order ID in union."
                    );
                }
            }

            return List.copyOf(combined);
        }
    }

    static class CalculationService {

        private final List<CalculatedField<?>> fields =
            new ArrayList<>();

        public void register(CalculatedField<?> field) {
            boolean exists = fields.stream()
                .anyMatch(existing ->
                    existing.name().equals(field.name())
                );

            if (exists) {
                throw new ValidationException(
                    "Duplicate calculated field."
                );
            }

            fields.add(field);
        }

        public void displayCalculations(List<Sale> sales) {
            for (Sale sale : sales) {
                Map<String, Object> calculated =
                    new LinkedHashMap<>();

                for (CalculatedField<?> field : fields) {
                    calculated.put(
                        field.name(),
                        field.expression().apply(sale)
                    );
                }

                System.out.println(
                    "Order " + sale.orderId() + ": " + calculated
                );
            }
        }
    }

    static class ExtractService {

        private ExtractMetadata metadata;

        public ExtractMetadata create(
            String name,
            List<PreparedSale> records
        ) {
            if (records.isEmpty()) {
                throw new PreparationException(
                    "Cannot create empty extract."
                );
            }

            metadata = new ExtractMetadata(
                name,
                records.size(),
                ExtractStatus.CREATED,
                Instant.now()
            );

            return metadata;
        }

        public ExtractMetadata refresh(
            List<PreparedSale> records
        ) {
            if (metadata == null) {
                throw new PreparationException(
                    "Extract does not exist."
                );
            }

            if (records.isEmpty()) {
                throw new ValidationException(
                    "Refresh data cannot be empty."
                );
            }

            metadata = new ExtractMetadata(
                metadata.name(),
                records.size(),
                ExtractStatus.REFRESHED,
                Instant.now()
            );

            return metadata;
        }
    }

    static class AggregationService {

        public Map<String, Double> regionalSales(
            List<PreparedSale> records
        ) {
            Map<String, Double> totals = new TreeMap<>();

            for (PreparedSale record : records) {
                String region =
                    record.customer() == null
                        ? "Unknown"
                        : record.customer().region();

                totals.merge(
                    region,
                    record.sale().sales(),
                    Double::sum
                );
            }

            return Collections.unmodifiableMap(totals);
        }
    }

    static class PreparationWorkflow {

        private PreparationState state =
            PreparationState.INITIALIZED;

        public PreparationState getState() {
            return state;
        }

        public void transition(PreparationState next) {
            boolean valid = switch (state) {
                case INITIALIZED ->
                    next == PreparationState.CONNECTED ||
                    next == PreparationState.FAILED;

                case CONNECTED ->
                    next == PreparationState.PREPARED ||
                    next == PreparationState.FAILED;

                case PREPARED ->
                    next == PreparationState.VALIDATED ||
                    next == PreparationState.FAILED;

                case VALIDATED ->
                    next == PreparationState.EXTRACTED ||
                    next == PreparationState.FAILED;

                case EXTRACTED, FAILED -> false;
            };

            if (!valid) {
                throw new PreparationException(
                    "Invalid workflow transition: " +
                    state + " -> " + next
                );
            }

            state = next;
        }
    }

    public static void main(String[] args) {

        System.out.println(
            "\nTABLEAU DATA PREPARATION ENTERPRISE MODEL"
        );

        System.out.println("=".repeat(55));

        List<Customer> customers = List.of(
            new Customer(1, "Aarav", "North"),
            new Customer(2, "Diya", "South"),
            new Customer(3, "Kabir", "West"),
            new Customer(4, "Meera", "East")
        );

        List<Sale> sales2025 = List.of(
            new Sale(101, 1, 12000, 3, 2025),
            new Sale(102, 2, 8500, 2, 2025),
            new Sale(103, 1, 5000, 1, 2025)
        );

        List<Sale> sales2026 = List.of(
            new Sale(201, 3, 18000, 4, 2026),
            new Sale(202, 2, 9000, 3, 2026),
            new Sale(203, 5, 7000, 2, 2026)
        );

        PreparationWorkflow workflow =
            new PreparationWorkflow();

        try {
            ConnectionService connectionService =
                new ConnectionService();

            connectionService.connect(
                "customers",
                ConnectionMode.LIVE,
                customers.size()
            );

            connectionService.connect(
                "sales_2025",
                ConnectionMode.LIVE,
                sales2025.size()
            );

            connectionService.connect(
                "sales_2026",
                ConnectionMode.EXTRACT,
                sales2026.size()
            );

            workflow.transition(PreparationState.CONNECTED);

            System.out.println("\n1. CONNECTIONS");

            connectionService.all().forEach(
                System.out::println
            );

            List<Sale> combined =
                new UnionService().union(
                    sales2025,
                    sales2026
                );

            workflow.transition(PreparationState.PREPARED);

            System.out.println("\n2. UNION");

            System.out.println(
                "Combined rows: " + combined.size()
            );

            Relationship relationship = new Relationship(
                "sales",
                "customers",
                "customerId",
                "id",
                "many-to-one"
            );

            System.out.println("\n3. RELATIONSHIPS");

            System.out.println(
                new RelationshipService().analyze(
                    combined,
                    customers,
                    relationship
                )
            );

            System.out.println("\n4. PHYSICAL LEFT JOIN");

            List<PreparedSale> prepared =
                new JoinService().join(
                    combined,
                    customers,
                    JoinType.LEFT
                );

            prepared.forEach(System.out::println);

            System.out.println("\n5. CALCULATED FIELDS");

            CalculationService calculation =
                new CalculationService();

            calculation.register(
                new FieldDefinition<>(
                    "salesPerUnit",
                    sale -> sale.quantity() == 0
                        ? null
                        : sale.sales() / sale.quantity()
                )
            );

            calculation.register(
                new FieldDefinition<>(
                    "salesCategory",
                    sale -> sale.sales() >= 10000
                        ? "High"
                        : "Standard"
                )
            );

            calculation.register(
                new FieldDefinition<>(
                    "yearLabel",
                    sale -> "FY-" + sale.year()
                )
            );

            calculation.displayCalculations(combined);

            System.out.println("\n6. DATA QUALITY");

            long unmatched = prepared.stream()
                .filter(row -> row.customer() == null)
                .count();

            double totalSales = combined.stream()
                .mapToDouble(Sale::sales)
                .sum();

            System.out.println("Rows: " + prepared.size());
            System.out.println("Unmatched: " + unmatched);
            System.out.println("Total sales: " + totalSales);

            if (prepared.size() != 6 || unmatched != 1) {
                throw new ValidationException(
                    "Data quality validation failed."
                );
            }

            workflow.transition(PreparationState.VALIDATED);

            System.out.println("\n7. EXTRACT");

            ExtractMetadata extract =
                new ExtractService().create(
                    "sales_extract",
                    prepared
                );

            System.out.println(extract);

            workflow.transition(PreparationState.EXTRACTED);

            System.out.println("\n8. REGIONAL AGGREGATION");

            new AggregationService()
                .regionalSales(prepared)
                .forEach(
                    (region, amount) ->
                        System.out.printf(
                            "%s: %.2f%n",
                            region,
                            amount
                        )
                );

            System.out.println(
                "\nWorkflow state: " + workflow.getState()
            );

        } catch (PreparationException error) {
            System.err.println(
                "Preparation failed: " + error.getMessage()
            );

            if (workflow.getState() != PreparationState.FAILED &&
                workflow.getState() != PreparationState.EXTRACTED) {
                workflow.transition(PreparationState.FAILED);
            }

            System.exit(1);
        }
    }
}
