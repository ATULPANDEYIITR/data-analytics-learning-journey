import java.time.Instant;
import java.time.LocalDate;
import java.time.temporal.ChronoUnit;
import java.time.DayOfWeek;
import java.time.temporal.TemporalAdjusters;
import java.util.*;
import java.util.stream.Collectors;

/**
 * Enterprise Product Analytics System.
 * Requires Java 17.
 */
public class ProductAnalytics {

    enum EventType {
        SIGNUP,
        ONBOARDING_COMPLETED,
        ACTIVATION,
        LOGIN,
        FEATURE_USED,
        PURCHASE,
        SUBSCRIPTION_CANCELLED
    }

    enum CustomerStatus {
        ACTIVE,
        AT_RISK,
        CHURNED
    }

    record AnalyticsEvent(
        String eventId,
        String userId,
        EventType type,
        Instant timestamp,
        Map<String, String> properties
    ) {
        AnalyticsEvent {
            if (eventId == null || eventId.isBlank()
                || userId == null || userId.isBlank()) {
                throw new IllegalArgumentException(
                    "Event and user identifiers are required."
                );
            }

            Objects.requireNonNull(type, "Event type is required.");
            Objects.requireNonNull(timestamp, "Timestamp is required.");

            properties = properties == null
                ? Map.of()
                : Map.copyOf(properties);

            if (properties.size() > 50) {
                throw new IllegalArgumentException(
                    "Maximum 50 event properties allowed."
                );
            }

            if (type == EventType.FEATURE_USED
                && !properties.containsKey("feature")) {
                throw new IllegalArgumentException(
                    "Feature usage requires a feature name."
                );
            }
        }
    }

    record FunnelStep(EventType event, long users, double conversion) {}

    record FeatureMetric(
        String feature,
        long uniqueUsers,
        double adoptionRate
    ) {}

    record CohortMetric(
        LocalDate cohort,
        int period,
        int cohortSize,
        int retainedUsers,
        double retentionRate
    ) {}

    record ChurnAssessment(
        int eligibleUsers,
        int churnedUsers,
        double churnRate,
        Map<String, CustomerStatus> statuses
    ) {
        ChurnAssessment {
            statuses = Map.copyOf(statuses);
        }
    }

    interface EventValidator {
        void validate(AnalyticsEvent event);
    }

    static final class DefaultEventValidator
        implements EventValidator {

        @Override
        public void validate(AnalyticsEvent event) {
            Objects.requireNonNull(event);

            if (event.timestamp().isAfter(Instant.now().plusSeconds(300))) {
                throw new IllegalArgumentException(
                    "Event timestamp is too far in the future."
                );
            }

            if (event.type() == EventType.FEATURE_USED) {
                String feature = event.properties().get("feature");

                if (feature == null || feature.isBlank()) {
                    throw new IllegalArgumentException(
                        "Invalid feature identifier."
                    );
                }
            }
        }
    }

    static final class EventStore {
        private final Map<String, AnalyticsEvent> events =
            new LinkedHashMap<>();

        private final Map<String, List<AnalyticsEvent>> byUser =
            new HashMap<>();

        private final EventValidator validator;

        EventStore(EventValidator validator) {
            this.validator = Objects.requireNonNull(validator);
        }

        synchronized boolean append(AnalyticsEvent event) {
            validator.validate(event);

            if (events.containsKey(event.eventId())) {
                return false;
            }

            events.put(event.eventId(), event);

            byUser.computeIfAbsent(
                event.userId(),
                ignored -> new ArrayList<>()
            ).add(event);

            byUser.get(event.userId()).sort(
                Comparator.comparing(AnalyticsEvent::timestamp)
            );

            return true;
        }

        synchronized List<AnalyticsEvent> allEvents() {
            return List.copyOf(events.values());
        }

        synchronized List<AnalyticsEvent> userEvents(String userId) {
            return List.copyOf(
                byUser.getOrDefault(userId, List.of())
            );
        }

        synchronized Set<String> users() {
            return Set.copyOf(byUser.keySet());
        }

        synchronized int size() {
            return events.size();
        }
    }

    static final class FunnelService {
        private final EventStore store;

        FunnelService(EventStore store) {
            this.store = store;
        }

        List<FunnelStep> evaluate(List<EventType> steps) {
            if (steps == null || steps.isEmpty()
                || new HashSet<>(steps).size() != steps.size()) {
                throw new IllegalArgumentException(
                    "Funnel steps must be nonempty and unique."
                );
            }

            long[] counts = new long[steps.size()];

            for (String user : store.users()) {
                List<AnalyticsEvent> history = store.userEvents(user);
                int position = 0;

                for (AnalyticsEvent event : history) {
                    if (event.type() == steps.get(position)) {
                        counts[position]++;

                        if (++position == steps.size()) {
                            break;
                        }
                    }
                }
            }

            List<FunnelStep> result = new ArrayList<>();

            for (int i = 0; i < steps.size(); i++) {
                double conversion = i == 0
                    ? 1.0
                    : counts[i - 1] == 0
                        ? 0.0
                        : (double) counts[i] / counts[i - 1];

                result.add(new FunnelStep(
                    steps.get(i),
                    counts[i],
                    conversion
                ));
            }

            return List.copyOf(result);
        }
    }

    static final class ActivationService {
        private final EventStore store;

        ActivationService(EventStore store) {
            this.store = store;
        }

        double rate() {
            Set<String> signups = new HashSet<>();
            Set<String> activated = new HashSet<>();

            for (AnalyticsEvent event : store.allEvents()) {
                if (event.type() == EventType.SIGNUP) {
                    signups.add(event.userId());
                }

                if (event.type() == EventType.ACTIVATION) {
                    activated.add(event.userId());
                }
            }

            long converted = signups.stream()
                .filter(activated::contains)
                .count();

            return signups.isEmpty()
                ? 0.0
                : (double) converted / signups.size();
        }
    }

    static final class EngagementService {
        private final EventStore store;

        EngagementService(EventStore store) {
            this.store = store;
        }

        Map<String, Double> calculate(
            Instant start,
            Instant end
        ) {
            if (start == null || end == null || start.isAfter(end)) {
                throw new IllegalArgumentException(
                    "Invalid reporting interval."
                );
            }

            Map<String, Long> interactions = new HashMap<>();
            Map<String, Set<LocalDate>> activeDays = new HashMap<>();

            for (AnalyticsEvent event : store.allEvents()) {
                if (event.timestamp().isBefore(start)
                    || event.timestamp().isAfter(end)) {
                    continue;
                }

                if (!isActiveEvent(event.type())) {
                    continue;
                }

                interactions.merge(event.userId(), 1L, Long::sum);

                activeDays.computeIfAbsent(
                    event.userId(),
                    ignored -> new HashSet<>()
                ).add(event.timestamp().atZone(
                    java.time.ZoneOffset.UTC
                ).toLocalDate());
            }

            long total = interactions.values().stream()
                .mapToLong(Long::longValue).sum();

            double average = interactions.isEmpty()
                ? 0.0
                : (double) total / interactions.size();

            double averageDays = activeDays.isEmpty()
                ? 0.0
                : activeDays.values().stream()
                    .mapToInt(Set::size)
                    .average().orElse(0.0);

            return Map.of(
                "activeUsers", (double) interactions.size(),
                "totalInteractions", (double) total,
                "averageInteractions", average,
                "averageActiveDays", averageDays
            );
        }
    }

    static final class FeatureAdoptionService {
        private final EventStore store;

        FeatureAdoptionService(EventStore store) {
            this.store = store;
        }

        List<FeatureMetric> calculate() {
            Map<String, Set<String>> featureUsers = new HashMap<>();

            for (AnalyticsEvent event : store.allEvents()) {
                if (event.type() == EventType.FEATURE_USED) {
                    String feature = event.properties().get("feature");

                    featureUsers.computeIfAbsent(
                        feature,
                        ignored -> new HashSet<>()
                    ).add(event.userId());
                }
            }

            int totalUsers = store.users().size();

            return featureUsers.entrySet().stream()
                .map(entry -> new FeatureMetric(
                    entry.getKey(),
                    entry.getValue().size(),
                    totalUsers == 0
                        ? 0.0
                        : (double) entry.getValue().size() / totalUsers
                ))
                .sorted(
                    Comparator.comparingLong(
                        FeatureMetric::uniqueUsers
                    ).reversed()
                )
                .toList();
        }
    }

    static final class RetentionService {
        private final EventStore store;

        RetentionService(EventStore store) {
            this.store = store;
        }

        List<CohortMetric> calculate(int periods) {
            if (periods < 1 || periods > 52) {
                throw new IllegalArgumentException(
                    "Periods must be between 1 and 52."
                );
            }

            Map<String, LocalDate> firstSignup = new HashMap<>();

            for (AnalyticsEvent event : store.allEvents()) {
                if (event.type() == EventType.SIGNUP) {
                    LocalDate date = event.timestamp()
                        .atZone(java.time.ZoneOffset.UTC)
                        .toLocalDate();

                    firstSignup.merge(
                        event.userId(),
                        date,
                        (a, b) -> a.isBefore(b) ? a : b
                    );
                }
            }

            Map<LocalDate, Set<String>> cohorts = new TreeMap<>();

            firstSignup.forEach((user, signupDate) -> {
                LocalDate week = signupDate.with(
                    TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY)
                );

                cohorts.computeIfAbsent(
                    week,
                    ignored -> new HashSet<>()
                ).add(user);
            });

            Map<LocalDate, Set<String>> activity = new HashMap<>();

            for (AnalyticsEvent event : store.allEvents()) {
                if (!isActiveEvent(event.type())) {
                    continue;
                }

                LocalDate date = event.timestamp()
                    .atZone(java.time.ZoneOffset.UTC)
                    .toLocalDate();

                LocalDate week = date.with(
                    TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY)
                );

                activity.computeIfAbsent(
                    week,
                    ignored -> new HashSet<>()
                ).add(event.userId());
            }

            List<CohortMetric> result = new ArrayList<>();

            cohorts.forEach((cohort, members) -> {
                for (int period = 0; period < periods; period++) {
                    LocalDate week = cohort.plusWeeks(period);

                    Set<String> active = activity.getOrDefault(
                        week,
                        Set.of()
                    );

                    long retained = members.stream()
                        .filter(active::contains)
                        .count();

                    result.add(new CohortMetric(
                        cohort,
                        period,
                        members.size(),
                        (int) retained,
                        (double) retained / members.size()
                    ));
                }
            });

            return List.copyOf(result);
        }
    }

    static final class ChurnService {
        private final EventStore store;
        private final int inactivityDays;

        ChurnService(EventStore store, int inactivityDays) {
            if (inactivityDays < 1) {
                throw new IllegalArgumentException(
                    "Inactivity threshold must be positive."
                );
            }

            this.store = store;
            this.inactivityDays = inactivityDays;
        }

        ChurnAssessment assess(LocalDate asOf) {
            Objects.requireNonNull(asOf);

            Map<String, LocalDate> lastActivity = new HashMap<>();

            for (AnalyticsEvent event : store.allEvents()) {
                if (!isActiveEvent(event.type())) {
                    continue;
                }

                LocalDate day = event.timestamp()
                    .atZone(java.time.ZoneOffset.UTC)
                    .toLocalDate();

                lastActivity.merge(
                    event.userId(),
                    day,
                    (a, b) -> a.isAfter(b) ? a : b
                );
            }

            Map<String, CustomerStatus> statuses = new TreeMap<>();

            lastActivity.forEach((user, lastSeen) -> {
                long inactive = ChronoUnit.DAYS.between(
                    lastSeen,
                    asOf
                );

                CustomerStatus status =
                    inactive > inactivityDays
                        ? CustomerStatus.CHURNED
                        : inactive > inactivityDays / 2
                            ? CustomerStatus.AT_RISK
                            : CustomerStatus.ACTIVE;

                statuses.put(user, status);
            });

            long churned = statuses.values().stream()
                .filter(status -> status == CustomerStatus.CHURNED)
                .count();

            int eligible = statuses.size();

            return new ChurnAssessment(
                eligible,
                (int) churned,
                eligible == 0 ? 0.0 : (double) churned / eligible,
                statuses
            );
        }
    }

    private static boolean isActiveEvent(EventType type) {
        return type == EventType.LOGIN
            || type == EventType.FEATURE_USED
            || type == EventType.PURCHASE;
    }

    private static AnalyticsEvent event(
        String id,
        String user,
        EventType type,
        int day,
        String feature
    ) {
        Instant timestamp = Instant.parse("2026-10-05T09:00:00Z")
            .plus(day, ChronoUnit.DAYS);

        Map<String, String> properties = feature == null
            ? Map.of()
            : Map.of("feature", feature);

        return new AnalyticsEvent(
            id, user, type, timestamp, properties
        );
    }

    private static List<AnalyticsEvent> sampleEvents() {
        return List.of(
            event("e01", "u001", EventType.SIGNUP, 0, null),
            event("e02", "u001", EventType.ONBOARDING_COMPLETED, 0, null),
            event("e03", "u001", EventType.ACTIVATION, 1, null),
            event("e04", "u001", EventType.LOGIN, 2, null),
            event("e05", "u001", EventType.FEATURE_USED, 3, "dashboard"),
            event("e06", "u001", EventType.PURCHASE, 4, null),
            event("e07", "u002", EventType.SIGNUP, 0, null),
            event("e08", "u002", EventType.ONBOARDING_COMPLETED, 2, null),
            event("e09", "u002", EventType.ACTIVATION, 3, null),
            event("e10", "u002", EventType.LOGIN, 5, null),
            event("e11", "u002", EventType.FEATURE_USED, 6, "dashboard"),
            event("e12", "u002", EventType.PURCHASE, 7, null),
            event("e13", "u003", EventType.SIGNUP, 7, null),
            event("e14", "u003", EventType.LOGIN, 8, null),
            event("e15", "u003", EventType.FEATURE_USED, 8, "reports"),
            event("e16", "u004", EventType.SIGNUP, 14, null),
            event("e17", "u004", EventType.ACTIVATION, 16, null),
            event("e18", "u004", EventType.LOGIN, 17, null),
            event("e19", "u004", EventType.FEATURE_USED, 18, "dashboard"),
            event("e20", "u005", EventType.SIGNUP, 21, null),
            event("e21", "u005", EventType.LOGIN, 21, null),
            event("e22", "u005", EventType.FEATURE_USED, 21, "export"),
            event("e23", "u006", EventType.SIGNUP, 0, null),
            event("e24", "u006", EventType.ACTIVATION, 2, null),
            event("e25", "u006", EventType.LOGIN, 3, null),
            event("e26", "u006", EventType.PURCHASE, 4, null)
        );
    }

    public static void main(String[] args) {
        try {
            EventStore store = new EventStore(
                new DefaultEventValidator()
            );

            for (AnalyticsEvent event : sampleEvents()) {
                store.append(event);
            }

            // Duplicate events are rejected without changing metrics.
            boolean duplicateAccepted = store.append(
                sampleEvents().get(0)
            );

            if (duplicateAccepted) {
                throw new IllegalStateException(
                    "Duplicate event accepted."
                );
            }

            FunnelService funnel = new FunnelService(store);
            ActivationService activation = new ActivationService(store);
            EngagementService engagement = new EngagementService(store);
            FeatureAdoptionService features =
                new FeatureAdoptionService(store);
            RetentionService retention = new RetentionService(store);
            ChurnService churn = new ChurnService(store, 30);

            System.out.println("PRODUCT ANALYTICS REPORT");
            System.out.println("========================");
            System.out.println("Users: " + store.users().size());
            System.out.println("Events: " + store.size());

            System.out.printf(
                "Activation rate: %.4f%n",
                activation.rate()
            );

            System.out.println("\nCONVERSION FUNNEL");

            funnel.evaluate(List.of(
                EventType.SIGNUP,
                EventType.ONBOARDING_COMPLETED,
                EventType.ACTIVATION,
                EventType.PURCHASE
            )).forEach(System.out::println);

            System.out.println("\nENGAGEMENT");

            System.out.println(engagement.calculate(
                Instant.parse("2026-10-01T00:00:00Z"),
                Instant.parse("2026-11-15T23:59:59Z")
            ));

            System.out.println("\nCOHORT RETENTION");

            retention.calculate(4).forEach(System.out::println);

            System.out.println("\nFEATURE ADOPTION");

            features.calculate().forEach(System.out::println);

            System.out.println("\nCHURN ASSESSMENT");

            System.out.println(
                churn.assess(LocalDate.of(2026, 11, 15))
            );

            System.out.println("\nProcessing completed.");

        } catch (RuntimeException exception) {
            System.err.println(
                "Analytics failure: " + exception.getMessage()
            );
            System.exit(1);
        }
    }
}
