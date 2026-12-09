import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.LocalDate;
import java.time.YearMonth;
import java.time.format.DateTimeParseException;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.UUID;
import java.util.function.Predicate;

/**
 * Enterprise Financial Analytics Platform
 *
 * Java 17
 * No third-party dependencies.
 *
 * Implements:
 * - Financial transaction domain
 * - Revenue and profitability analysis
 * - Cash flow calculations
 * - Budget variance evaluation
 * - Departmental performance
 * - Approval-based period closing
 * - Immutable financial reports
 */

public class FinancialAnalytics {

    private static final BigDecimal ZERO = new BigDecimal("0.00");
    private static final BigDecimal MAX_AMOUNT =
            new BigDecimal("1000000000000.00");

    enum TransactionType {
        REVENUE,
        COGS,
        OPERATING_EXPENSE,
        CASH_INFLOW,
        CASH_OUTFLOW
    }

    enum PeriodState {
        OPEN,
        UNDER_REVIEW,
        APPROVED,
        CLOSED
    }

    enum VarianceDirection {
        HIGHER_IS_BETTER,
        LOWER_IS_BETTER
    }

    enum ReviewDecision {
        APPROVE,
        REJECT
    }

    static BigDecimal money(BigDecimal value) {
        return value.setScale(2, RoundingMode.HALF_UP);
    }

    static BigDecimal validateAmount(BigDecimal value) {
        if (value == null ||
                value.compareTo(ZERO) <= 0 ||
                value.compareTo(MAX_AMOUNT) > 0) {
            throw new FinancialException(
                    "Financial amount is outside permitted limits."
            );
        }

        return money(value);
    }

    static BigDecimal percent(
            BigDecimal numerator,
            BigDecimal denominator
    ) {
        if (denominator.compareTo(ZERO) == 0) {
            return ZERO;
        }

        return numerator.multiply(new BigDecimal("100"))
                .divide(denominator, 2, RoundingMode.HALF_UP);
    }

    static class FinancialException extends RuntimeException {
        FinancialException(String message) {
            super(message);
        }
    }

    record FinancialTransaction(
            String id,
            LocalDate date,
            TransactionType type,
            BigDecimal amount,
            String department,
            String reference
    ) {
        FinancialTransaction {
            if (id == null || id.isBlank()) {
                throw new FinancialException("Transaction ID required.");
            }

            if (date == null || type == null) {
                throw new FinancialException(
                        "Date and transaction type are required."
                );
            }

            if (department == null || department.isBlank()) {
                throw new FinancialException("Department required.");
            }

            amount = validateAmount(amount);

            if (reference != null && reference.length() > 100) {
                throw new FinancialException("Reference is too long.");
            }
        }

        String period() {
            return YearMonth.from(date).toString();
        }
    }

    record FinancialBudget(
            String period,
            BigDecimal revenue,
            BigDecimal cogs,
            BigDecimal operatingExpenses
    ) {
        FinancialBudget {
            try {
                YearMonth.parse(period);
            } catch (DateTimeParseException | NullPointerException e) {
                throw new FinancialException("Invalid budget period.");
            }

            revenue = validateBudgetValue(revenue);
            cogs = validateBudgetValue(cogs);
            operatingExpenses = validateBudgetValue(operatingExpenses);
        }

        private static BigDecimal validateBudgetValue(BigDecimal value) {
            if (value == null || value.compareTo(ZERO) < 0) {
                throw new FinancialException(
                        "Budget values cannot be negative."
                );
            }

            return money(value);
        }
    }

    record Kpi(
            String name,
            BigDecimal value,
            String unit
    ) {}

    record VarianceResult(
            BigDecimal actual,
            BigDecimal budget,
            BigDecimal variance,
            BigDecimal variancePercentage,
            boolean favorable
    ) {}

    record DepartmentPerformance(
            String department,
            BigDecimal revenue,
            BigDecimal cogs,
            BigDecimal operatingExpenses,
            BigDecimal grossProfit,
            BigDecimal operatingProfit
    ) {}

    record FinancialReport(
            String period,
            BigDecimal revenue,
            BigDecimal cogs,
            BigDecimal grossProfit,
            BigDecimal grossMargin,
            BigDecimal operatingExpenses,
            BigDecimal operatingProfit,
            BigDecimal operatingMargin,
            BigDecimal netMargin,
            BigDecimal cashInflow,
            BigDecimal cashOutflow,
            BigDecimal netCashFlow,
            List<Kpi> kpis
    ) {
        FinancialReport {
            kpis = List.copyOf(kpis);
        }
    }

    record VariancePolicy(
            String metric,
            VarianceDirection direction
    ) {
        VariancePolicy {
            if (metric == null || direction == null) {
                throw new FinancialException("Invalid variance policy.");
            }
        }

        VarianceResult evaluate(
                BigDecimal actual,
                BigDecimal budget
        ) {
            BigDecimal difference = money(actual.subtract(budget));

            BigDecimal variancePercentage =
                    budget.compareTo(ZERO) == 0
                            ? ZERO
                            : percent(difference, budget.abs());

            boolean favorable =
                    direction == VarianceDirection.HIGHER_IS_BETTER
                            ? difference.compareTo(ZERO) >= 0
                            : difference.compareTo(ZERO) <= 0;

            return new VarianceResult(
                    money(actual),
                    money(budget),
                    difference,
                    variancePercentage,
                    favorable
            );
        }
    }

    record PeriodReview(
            String reviewer,
            String role,
            ReviewDecision decision,
            String comments
    ) {
        PeriodReview {
            if (reviewer == null || reviewer.isBlank() ||
                    role == null || role.isBlank() ||
                    decision == null) {
                throw new FinancialException("Invalid review.");
            }

            if (comments != null && comments.length() > 500) {
                throw new FinancialException("Review comment too long.");
            }
        }
    }

    static class FinancialRepository {

        private final Map<String, FinancialTransaction> transactions =
                new HashMap<>();

        private final Map<String, FinancialBudget> budgets =
                new HashMap<>();

        private final Map<String, PeriodState> periodStates =
                new HashMap<>();

        private final Map<String, List<PeriodReview>> reviews =
                new HashMap<>();

        public synchronized void addTransaction(
                FinancialTransaction transaction
        ) {
            if (transaction == null) {
                throw new FinancialException("Transaction required.");
            }

            String period = transaction.period();

            if (getState(period) != PeriodState.OPEN) {
                throw new FinancialException(
                        "Transactions can only be added to open periods."
                );
            }

            if (transactions.containsKey(transaction.id())) {
                throw new FinancialException("Duplicate transaction ID.");
            }

            transactions.put(transaction.id(), transaction);
        }

        public synchronized void addBatch(
                List<FinancialTransaction> batch
        ) {
            if (batch == null || batch.isEmpty()) {
                throw new FinancialException("Empty transaction batch.");
            }

            Set<String> identifiers = new HashSet<>();

            // Validate the whole batch before inserting any record.
            for (FinancialTransaction transaction : batch) {
                if (transaction == null ||
                        !identifiers.add(transaction.id()) ||
                        transactions.containsKey(transaction.id())) {
                    throw new FinancialException(
                            "Invalid or duplicate batch transaction."
                    );
                }

                if (getState(transaction.period()) != PeriodState.OPEN) {
                    throw new FinancialException(
                            "Batch contains a non-open period."
                    );
                }
            }

            for (FinancialTransaction transaction : batch) {
                transactions.put(transaction.id(), transaction);
            }
        }

        public synchronized void addBudget(FinancialBudget budget) {
            if (budget == null) {
                throw new FinancialException("Budget required.");
            }

            if (getState(budget.period()) != PeriodState.OPEN) {
                throw new FinancialException("Period is not open.");
            }

            if (budgets.putIfAbsent(budget.period(), budget) != null) {
                throw new FinancialException("Budget already exists.");
            }
        }

        public synchronized PeriodState getState(String period) {
            return periodStates.getOrDefault(period, PeriodState.OPEN);
        }

        public synchronized void transition(
                String period,
                PeriodState expected,
                PeriodState next
        ) {
            PeriodState current = getState(period);

            if (current != expected) {
                throw new FinancialException(
                        "Invalid period state transition: " +
                                current + " to " + next
                );
            }

            boolean allowed =
                    (current == PeriodState.OPEN &&
                            next == PeriodState.UNDER_REVIEW) ||
                    (current == PeriodState.UNDER_REVIEW &&
                            (next == PeriodState.APPROVED ||
                                    next == PeriodState.OPEN)) ||
                    (current == PeriodState.APPROVED &&
                            next == PeriodState.CLOSED);

            if (!allowed) {
                throw new FinancialException(
                        "Transition is not permitted."
                );
            }

            periodStates.put(period, next);
        }

        public synchronized void addReview(
                String period,
                PeriodReview review
        ) {
            if (getState(period) != PeriodState.UNDER_REVIEW) {
                throw new FinancialException(
                        "Reviews require an active review period."
                );
            }

            reviews.computeIfAbsent(
                    period,
                    ignored -> new ArrayList<>()
            ).add(review);
        }

        public synchronized List<FinancialTransaction> getTransactions(
                String period
        ) {
            return transactions.values().stream()
                    .filter(t -> t.period().equals(period))
                    .toList();
        }

        public synchronized FinancialBudget getBudget(String period) {
            FinancialBudget budget = budgets.get(period);

            if (budget == null) {
                throw new FinancialException("Budget not found.");
            }

            return budget;
        }

        public synchronized List<PeriodReview> getReviews(String period) {
            return List.copyOf(
                    reviews.getOrDefault(period, List.of())
            );
        }
    }

    static class FinancialAnalyticsService {

        private final FinancialRepository repository;

        private final Map<String, VariancePolicy> policies = Map.of(
                "revenue",
                new VariancePolicy(
                        "Revenue",
                        VarianceDirection.HIGHER_IS_BETTER
                ),
                "cogs",
                new VariancePolicy(
                        "COGS",
                        VarianceDirection.LOWER_IS_BETTER
                ),
                "grossProfit",
                new VariancePolicy(
                        "Gross Profit",
                        VarianceDirection.HIGHER_IS_BETTER
                ),
                "operatingExpenses",
                new VariancePolicy(
                        "Operating Expenses",
                        VarianceDirection.LOWER_IS_BETTER
                ),
                "operatingProfit",
                new VariancePolicy(
                        "Operating Profit",
                        VarianceDirection.HIGHER_IS_BETTER
                )
        );

        FinancialAnalyticsService(FinancialRepository repository) {
            this.repository = repository;
        }

        FinancialReport generateReport(String period) {
            List<FinancialTransaction> records =
                    repository.getTransactions(period);

            Map<TransactionType, BigDecimal> totals =
                    new HashMap<>();

            for (TransactionType type : TransactionType.values()) {
                totals.put(type, ZERO);
            }

            for (FinancialTransaction transaction : records) {
                totals.merge(
                        transaction.type(),
                        transaction.amount(),
                        BigDecimal::add
                );
            }

            BigDecimal revenue = money(
                    totals.get(TransactionType.REVENUE)
            );

            BigDecimal cogs = money(
                    totals.get(TransactionType.COGS)
            );

            BigDecimal expenses = money(
                    totals.get(TransactionType.OPERATING_EXPENSE)
            );

            BigDecimal grossProfit = money(revenue.subtract(cogs));

            BigDecimal operatingProfit =
                    money(grossProfit.subtract(expenses));

            BigDecimal cashInflow = money(
                    totals.get(TransactionType.CASH_INFLOW)
            );

            BigDecimal cashOutflow = money(
                    totals.get(TransactionType.CASH_OUTFLOW)
            );

            BigDecimal netCashFlow =
                    money(cashInflow.subtract(cashOutflow));

            BigDecimal grossMargin = percent(grossProfit, revenue);
            BigDecimal operatingMargin = percent(operatingProfit, revenue);

            // Net margin is approximated by operating margin until
            // interest, tax and non-operating transactions are recorded.
            BigDecimal netMargin = operatingMargin;

            List<Kpi> kpis = List.of(
                    new Kpi("Revenue", revenue, "INR"),
                    new Kpi("Gross Profit", grossProfit, "INR"),
                    new Kpi("Gross Margin", grossMargin, "%"),
                    new Kpi("Operating Profit", operatingProfit, "INR"),
                    new Kpi("Operating Margin", operatingMargin, "%"),
                    new Kpi("Net Cash Flow", netCashFlow, "INR")
            );

            return new FinancialReport(
                    period,
                    revenue,
                    cogs,
                    grossProfit,
                    grossMargin,
                    expenses,
                    operatingProfit,
                    operatingMargin,
                    netMargin,
                    cashInflow,
                    cashOutflow,
                    netCashFlow,
                    kpis
            );
        }

        Map<String, VarianceResult> analyzeBudget(String period) {
            FinancialReport actual = generateReport(period);
            FinancialBudget budget = repository.getBudget(period);

            Map<String, VarianceResult> result = new TreeMap<>();

            result.put(
                    "Revenue",
                    policies.get("revenue").evaluate(
                            actual.revenue(), budget.revenue()
                    )
            );

            result.put(
                    "COGS",
                    policies.get("cogs").evaluate(
                            actual.cogs(), budget.cogs()
                    )
            );

            result.put(
                    "Gross Profit",
                    policies.get("grossProfit").evaluate(
                            actual.grossProfit(),
                            budget.revenue().subtract(budget.cogs())
                    )
            );

            result.put(
                    "Operating Expenses",
                    policies.get("operatingExpenses").evaluate(
                            actual.operatingExpenses(),
                            budget.operatingExpenses()
                    )
            );

            result.put(
                    "Operating Profit",
                    policies.get("operatingProfit").evaluate(
                            actual.operatingProfit(),
                            budget.revenue()
                                    .subtract(budget.cogs())
                                    .subtract(budget.operatingExpenses())
                    )
            );

            return Collections.unmodifiableMap(result);
        }

        List<DepartmentPerformance> departmentPerformance(String period) {
            Map<String, BigDecimal[]> departments = new TreeMap<>();

            for (FinancialTransaction transaction :
                    repository.getTransactions(period)) {

                BigDecimal[] values = departments.computeIfAbsent(
                        transaction.department(),
                        ignored -> new BigDecimal[]{
                                ZERO, ZERO, ZERO
                        }
                );

                switch (transaction.type()) {
                    case REVENUE ->
                            values[0] = values[0].add(transaction.amount());

                    case COGS ->
                            values[1] = values[1].add(transaction.amount());

                    case OPERATING_EXPENSE ->
                            values[2] = values[2].add(transaction.amount());

                    default -> {
                        // Treasury transactions are excluded from
                        // departmental profitability.
                    }
                }
            }

            return departments.entrySet().stream()
                    .map(entry -> {
                        BigDecimal[] v = entry.getValue();

                        BigDecimal revenue = money(v[0]);
                        BigDecimal cogs = money(v[1]);
                        BigDecimal expenses = money(v[2]);

                        BigDecimal gross = money(revenue.subtract(cogs));

                        BigDecimal operating = money(
                                gross.subtract(expenses)
                        );

                        return new DepartmentPerformance(
                                entry.getKey(),
                                revenue,
                                cogs,
                                expenses,
                                gross,
                                operating
                        );
                    })
                    .toList();
        }
    }

    static class PeriodClosingService {

        private final FinancialRepository repository;
        private final FinancialAnalyticsService analytics;

        PeriodClosingService(
                FinancialRepository repository,
                FinancialAnalyticsService analytics
        ) {
            this.repository = repository;
            this.analytics = analytics;
        }

        void submitForReview(String period) {
            if (repository.getBudget(period) == null) {
                throw new FinancialException("Budget is required.");
            }

            analytics.generateReport(period);

            repository.transition(
                    period,
                    PeriodState.OPEN,
                    PeriodState.UNDER_REVIEW
            );
        }

        void recordReview(String period, PeriodReview review) {
            repository.addReview(period, review);
        }

        void approveAndClose(String period) {
            List<PeriodReview> reviews = repository.getReviews(period);

            Predicate<PeriodReview> validApproval = review ->
                    review.decision() == ReviewDecision.APPROVE &&
                            review.role().equals("FINANCE_MANAGER");

            boolean approved = reviews.stream()
                    .anyMatch(validApproval);

            boolean rejected = reviews.stream()
                    .anyMatch(review ->
                            review.decision() == ReviewDecision.REJECT
                    );

            if (rejected || !approved) {
                throw new FinancialException(
                        "Period cannot be approved."
                );
            }

            // Validate calculations and variance reporting before closing.
            analytics.generateReport(period);
            analytics.analyzeBudget(period);

            repository.transition(
                    period,
                    PeriodState.UNDER_REVIEW,
                    PeriodState.APPROVED
            );

            repository.transition(
                    period,
                    PeriodState.APPROVED,
                    PeriodState.CLOSED
            );
        }
    }

    private static FinancialRepository createDemoRepository() {
        FinancialRepository repository = new FinancialRepository();

        String period = "2026-12";

        repository.addBudget(new FinancialBudget(
                period,
                new BigDecimal("850000"),
                new BigDecimal("340000"),
                new BigDecimal("120000")
        ));

        repository.addBatch(List.of(
                new FinancialTransaction(
                        "TX001",
                        LocalDate.of(2026, 12, 2),
                        TransactionType.REVENUE,
                        new BigDecimal("500000"),
                        "Sales",
                        "Enterprise contracts"
                ),
                new FinancialTransaction(
                        "TX002",
                        LocalDate.of(2026, 12, 3),
                        TransactionType.REVENUE,
                        new BigDecimal("300000"),
                        "Sales",
                        "Subscriptions"
                ),
                new FinancialTransaction(
                        "TX003",
                        LocalDate.of(2026, 12, 4),
                        TransactionType.COGS,
                        new BigDecimal("320000"),
                        "Operations",
                        "Production costs"
                ),
                new FinancialTransaction(
                        "TX004",
                        LocalDate.of(2026, 12, 5),
                        TransactionType.OPERATING_EXPENSE,
                        new BigDecimal("110000"),
                        "Administration",
                        "Payroll and rent"
                ),
                new FinancialTransaction(
                        "TX005",
                        LocalDate.of(2026, 12, 6),
                        TransactionType.CASH_INFLOW,
                        new BigDecimal("650000"),
                        "Treasury",
                        "Customer collections"
                ),
                new FinancialTransaction(
                        "TX006",
                        LocalDate.of(2026, 12, 7),
                        TransactionType.CASH_OUTFLOW,
                        new BigDecimal("390000"),
                        "Treasury",
                        "Supplier payments"
                )
        ));

        return repository;
    }

    public static void main(String[] args) {
        try {
            FinancialRepository repository = createDemoRepository();

            FinancialAnalyticsService analytics =
                    new FinancialAnalyticsService(repository);

            PeriodClosingService closing =
                    new PeriodClosingService(repository, analytics);

            String period = "2026-12";

            FinancialReport report = analytics.generateReport(period);

            System.out.println("\nFINANCIAL PERFORMANCE");
            System.out.println("=====================");

            report.kpis().forEach(kpi ->
                    System.out.printf(
                            "%-22s %12s %s%n",
                            kpi.name(),
                            kpi.value(),
                            kpi.unit()
                    )
            );

            System.out.println("\nBUDGET VARIANCE");

            analytics.analyzeBudget(period).forEach((name, variance) ->
                    System.out.printf(
                            "%-22s Variance: %10s | %s%n",
                            name,
                            variance.variance(),
                            variance.favorable()
                                    ? "FAVORABLE"
                                    : "UNFAVORABLE"
                    )
            );

            System.out.println("\nDEPARTMENT PERFORMANCE");

            analytics.departmentPerformance(period).forEach(
                    System.out::println
            );

            System.out.println("\nPERIOD APPROVAL");

            closing.submitForReview(period);

            closing.recordReview(
                    period,
                    new PeriodReview(
                            "finance.manager",
                            "FINANCE_MANAGER",
                            ReviewDecision.APPROVE,
                            "Financial statements reviewed."
                    )
            );

            closing.approveAndClose(period);

            System.out.println(
                    "Period state: " + repository.getState(period)
            );

            if (report.revenue().compareTo(
                    new BigDecimal("800000.00")) != 0) {
                throw new FinancialException("Revenue assertion failed.");
            }

            if (report.operatingProfit().compareTo(
                    new BigDecimal("370000.00")) != 0) {
                throw new FinancialException(
                        "Operating profit assertion failed."
                );
            }

            System.out.println("Financial validation successful.");

        } catch (FinancialException error) {
            System.err.println("FINANCIAL ERROR: " + error.getMessage());
            System.exit(1);
        }
    }
}
