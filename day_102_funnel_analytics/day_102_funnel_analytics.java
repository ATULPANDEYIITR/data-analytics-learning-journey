import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.EnumMap;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.TreeSet;
import java.util.UUID;
import java.util.stream.Collectors;

/**
 * Enterprise Funnel Analytics
 *
 * Java 17
 *
 * Models:
 * - Funnel definitions
 * - Event ingestion and deduplication
 * - Sequential user progression
 * - Conversion and drop-off
 * - Bottleneck identification
 * - Channel and campaign attribution
 * - Cohort analysis
 * - Immutable reporting
 */

public class FunnelAnalytics {

    enum Stage {
        VISIT,
        SIGNUP,
        ACTIVATION,
        ADD_TO_CART,
        CHECKOUT,
        PURCHASE
    }

    enum AttributionModel {
        FIRST_TOUCH,
        LAST_TOUCH
    }

    enum EventStatus {
        ACCEPTED,
        DUPLICATE
    }

    record FunnelEvent(
        String eventId,
        String userId,
        Stage stage,
        Instant timestamp,
        String source,
        String campaign
    ) {
        FunnelEvent {
            requireText(eventId, "eventId");
            requireText(userId, "userId");
            requireText(source, "source");
            requireText(campaign, "campaign");

            Objects.requireNonNull(stage, "stage");
            Objects.requireNonNull(timestamp, "timestamp");
        }
    }

    record StageMetric(
        Stage stage,
        long users,
        long previousUsers,
        long droppedUsers,
        double conversionRate,
        double dropOffRate
    ) {}

    record FunnelReport(
        long totalUsers,
        long completedConversions,
        double overallConversionRate,
        double overallDropOffRate,
        Stage bottleneck,
        List<StageMetric> metrics,
        Double averageConversionSeconds,
        Double medianConversionSeconds
    ) {
        FunnelReport {
            metrics = List.copyOf(metrics);
        }
    }

    record SegmentMetric(
        String segment,
        long users,
        double conversionRate
    ) {}

    static class AnalyticsException extends RuntimeException {
        AnalyticsException(String message) {
            super(message);
        }
    }

    static class ValidationException extends AnalyticsException {
        ValidationException(String message) {
            super(message);
        }
    }

    static class FunnelConfiguration {
        private final List<Stage> stages;
        private final Duration conversionWindow;

        FunnelConfiguration(
            List<Stage> stages,
            Duration conversionWindow
        ) {
            if (stages == null || stages.size() < 2) {
                throw new ValidationException(
                    "A funnel requires at least two stages."
                );
            }

            if (new HashSet<>(stages).size() != stages.size()) {
                throw new ValidationException(
                    "Funnel stages must be unique."
                );
            }

            if (conversionWindow == null ||
                conversionWindow.isZero() ||
                conversionWindow.isNegative()) {
                throw new ValidationException(
                    "Conversion window must be positive."
                );
            }

            this.stages = List.copyOf(stages);
            this.conversionWindow = conversionWindow;
        }

        List<Stage> stages() {
            return stages;
        }

        Duration conversionWindow() {
            return conversionWindow;
        }
    }

    interface AttributionPolicy {
        String determine(FunnelEvent first, FunnelEvent last);
    }

    static class FirstTouchPolicy implements AttributionPolicy {
        @Override
        public String determine(
            FunnelEvent first,
            FunnelEvent last
        ) {
            return first.source();
        }
    }

    static class LastTouchPolicy implements AttributionPolicy {
        @Override
        public String determine(
            FunnelEvent first,
            FunnelEvent last
        ) {
            return last.source();
        }
    }

    static class FunnelService {
        private final FunnelConfiguration configuration;

        // LinkedHashMap preserves insertion order for deterministic exports.
        private final Map<String, FunnelEvent> events =
            new LinkedHashMap<>();

        FunnelService(FunnelConfiguration configuration) {
            this.configuration = configuration;
        }

        synchronized EventStatus ingest(FunnelEvent event) {
            Objects.requireNonNull(event, "event");

            FunnelEvent existing = events.get(event.eventId());

            if (existing != null) {
                if (!existing.equals(event)) {
                    throw new ValidationException(
                        "Conflicting duplicate event ID."
                    );
                }

                return EventStatus.DUPLICATE;
            }

            if (!configuration.stages().contains(event.stage())) {
                throw new ValidationException(
                    "Event stage is not part of the funnel."
                );
            }

            events.put(event.eventId(), event);
            return EventStatus.ACCEPTED;
        }

        synchronized int ingestBatch(List<FunnelEvent> batch) {
            if (batch == null) {
                throw new ValidationException("Batch cannot be null.");
            }

            // Validate the entire batch before modifying shared state.
            Set<String> batchIds = new HashSet<>();

            for (FunnelEvent event : batch) {
                Objects.requireNonNull(event, "event");

                if (!configuration.stages().contains(event.stage())) {
                    throw new ValidationException(
                        "Unknown configured stage."
                    );
                }

                if (!batchIds.add(event.eventId())) {
                    throw new ValidationException(
                        "Duplicate event ID within batch."
                    );
                }

                FunnelEvent existing = events.get(event.eventId());

                if (existing != null && !existing.equals(event)) {
                    throw new ValidationException(
                        "Batch conflicts with stored event."
                    );
                }
            }

            int inserted = 0;

            for (FunnelEvent event : batch) {
                if (!events.containsKey(event.eventId())) {
                    events.put(event.eventId(), event);
                    inserted++;
                }
            }

            return inserted;
        }

        private Map<String, List<FunnelEvent>> groupByUser() {
            Map<String, List<FunnelEvent>> groups = new HashMap<>();

            for (FunnelEvent event : events.values()) {
                groups.computeIfAbsent(
                    event.userId(),
                    ignored -> new ArrayList<>()
                ).add(event);
            }

            Comparator<FunnelEvent> ordering =
                Comparator.comparing(FunnelEvent::timestamp)
                    .thenComparing(FunnelEvent::eventId);

            groups.values().forEach(
                list -> list.sort(ordering)
            );

            return groups;
        }

        private List<Instant> qualify(List<FunnelEvent> userEvents) {
            List<Instant> timestamps = new ArrayList<>();

            if (userEvents.isEmpty()) {
                return timestamps;
            }

            Instant first = userEvents.get(0).timestamp();
            Instant previous = null;
            int cursor = 0;

            for (Stage required : configuration.stages()) {
                boolean found = false;

                while (cursor < userEvents.size()) {
                    FunnelEvent event = userEvents.get(cursor++);

                    if (event.stage() != required) {
                        continue;
                    }

                    if (previous != null &&
                        !event.timestamp().isAfter(previous)) {
                        continue;
                    }

                    if (Duration.between(
                        first,
                        event.timestamp()
                    ).compareTo(
                        configuration.conversionWindow()
                    ) > 0) {
                        return timestamps;
                    }

                    timestamps.add(event.timestamp());
                    previous = event.timestamp();
                    found = true;
                    break;
                }

                if (!found) {
                    break;
                }
            }

            return timestamps;
        }

        synchronized FunnelReport analyze() {
            Map<String, List<FunnelEvent>> grouped = groupByUser();

            long[] counts =
                new long[configuration.stages().size()];

            List<Double> conversionTimes = new ArrayList<>();

            for (List<FunnelEvent> userEvents : grouped.values()) {
                List<Instant> progression = qualify(userEvents);

                for (int i = 0; i < progression.size(); i++) {
                    counts[i]++;
                }

                if (progression.size() == counts.length) {
                    conversionTimes.add(
                        Duration.between(
                            progression.get(0),
                            progression.get(progression.size() - 1)
                        ).toMillis() / 1000.0
                    );
                }
            }

            List<StageMetric> metrics = new ArrayList<>();
            Stage bottleneck = null;
            double worstDropOff = -1;

            for (int i = 0; i < counts.length; i++) {
                long previous = i == 0
                    ? grouped.size()
                    : counts[i - 1];

                long dropped = Math.max(0, previous - counts[i]);

                double conversion = previous == 0
                    ? 0
                    : counts[i] * 100.0 / previous;

                double dropOff = previous == 0
                    ? 0
                    : dropped * 100.0 / previous;

                Stage stage = configuration.stages().get(i);

                metrics.add(new StageMetric(
                    stage,
                    counts[i],
                    previous,
                    dropped,
                    round(conversion),
                    round(dropOff)
                ));

                if (dropOff > worstDropOff) {
                    worstDropOff = dropOff;
                    bottleneck = stage;
                }
            }

            Collections.sort(conversionTimes);

            Double average = conversionTimes.isEmpty()
                ? null
                : conversionTimes.stream()
                    .mapToDouble(Double::doubleValue)
                    .average()
                    .orElse(0);

            Double median = calculateMedian(conversionTimes);

            long total = grouped.size();
            long completed = counts[counts.length - 1];

            double overall = total == 0
                ? 0
                : completed * 100.0 / total;

            return new FunnelReport(
                total,
                conversionTimes.size(),
                round(overall),
                round(100.0 - overall),
                bottleneck,
                metrics,
                average == null ? null : round(average),
                median == null ? null : round(median)
            );
        }

        synchronized List<SegmentMetric> analyzeBySource(
            AttributionPolicy policy
        ) {
            Objects.requireNonNull(policy, "policy");

            Map<String, List<FunnelEvent>> groups = groupByUser();
            Map<String, Set<String>> partitions = new HashMap<>();

            for (Map.Entry<String, List<FunnelEvent>> entry :
                groups.entrySet()) {

                List<FunnelEvent> items = entry.getValue();

                String source = policy.determine(
                    items.get(0),
                    items.get(items.size() - 1)
                );

                partitions.computeIfAbsent(
                    source,
                    ignored -> new HashSet<>()
                ).add(entry.getKey());
            }

            List<SegmentMetric> result = new ArrayList<>();

            for (Map.Entry<String, Set<String>> partition :
                partitions.entrySet()) {

                FunnelService subset = new FunnelService(configuration);

                for (FunnelEvent event : events.values()) {
                    if (partition.getValue().contains(event.userId())) {
                        subset.ingest(event);
                    }
                }

                FunnelReport report = subset.analyze();

                result.add(new SegmentMetric(
                    partition.getKey(),
                    report.totalUsers(),
                    report.overallConversionRate()
                ));
            }

            return result.stream()
                .sorted(
                    Comparator.comparing(SegmentMetric::segment)
                )
                .toList();
        }

        synchronized long eventCount() {
            return events.size();
        }
    }

    private static void requireText(String value, String field) {
        if (value == null || value.isBlank()) {
            throw new ValidationException(
                field + " cannot be empty."
            );
        }
    }

    private static double round(double value) {
        return Math.round(value * 100.0) / 100.0;
    }

    private static Double calculateMedian(List<Double> values) {
        if (values.isEmpty()) {
            return null;
        }

        int size = values.size();

        if (size % 2 == 1) {
            return values.get(size / 2);
        }

        return (
            values.get(size / 2 - 1) +
            values.get(size / 2)
        ) / 2.0;
    }

    private static List<FunnelEvent> createDemoEvents() {
        Map<String, List<Stage>> scenarios = new LinkedHashMap<>();

        scenarios.put("U001", List.of(Stage.values()));
        scenarios.put("U002", List.of(Stage.values()));
        scenarios.put("U003", List.of(
            Stage.VISIT, Stage.SIGNUP, Stage.ACTIVATION,
            Stage.CHECKOUT
        ));
        scenarios.put("U004", List.of(
            Stage.VISIT, Stage.SIGNUP, Stage.ACTIVATION
        ));
        scenarios.put("U005", List.of(
            Stage.VISIT, Stage.SIGNUP
        ));
        scenarios.put("U006", List.of(
            Stage.VISIT, Stage.SIGNUP, Stage.ACTIVATION,
            Stage.ADD_TO_CART, Stage.CHECKOUT
        ));
        scenarios.put("U007", List.of(Stage.values()));
        scenarios.put("U008", List.of(Stage.VISIT));
        scenarios.put("U009", List.of(
            Stage.VISIT, Stage.SIGNUP,
            Stage.ACTIVATION, Stage.ADD_TO_CART
        ));
        scenarios.put("U010", List.of(Stage.values()));

        Instant base = Instant.parse("2026-12-01T09:00:00Z");

        List<FunnelEvent> events = new ArrayList<>();
        int userIndex = 0;

        for (Map.Entry<String, List<Stage>> entry :
            scenarios.entrySet()) {

            String user = entry.getKey();

            for (Stage stage : entry.getValue()) {
                Instant timestamp = base
                    .plus(Duration.ofDays(userIndex))
                    .plus(Duration.ofMinutes(
                        stage.ordinal() * 15L
                    ));

                events.add(new FunnelEvent(
                    "E-" + user + "-" + stage.ordinal(),
                    user,
                    stage,
                    timestamp,
                    userIndex % 2 == 0 ? "organic" : "advertising",
                    userIndex % 3 == 0
                        ? "winter_campaign"
                        : "general"
                ));
            }

            userIndex++;
        }

        return events;
    }

    private static void printReport(FunnelReport report) {
        System.out.println("\nENTERPRISE FUNNEL REPORT");
        System.out.println("=".repeat(78));

        System.out.println("Unique users: " + report.totalUsers());
        System.out.println(
            "Completed conversions: " + report.completedConversions()
        );
        System.out.println(
            "Overall conversion: " +
            report.overallConversionRate() + "%"
        );
        System.out.println(
            "Bottleneck: " + report.bottleneck()
        );

        System.out.printf(
            "%-16s %10s %14s %12s %10s%n",
            "Stage", "Users", "Conversion", "Drop-off", "Dropped"
        );

        for (StageMetric metric : report.metrics()) {
            System.out.printf(
                "%-16s %10d %13.2f%% %11.2f%% %10d%n",
                metric.stage(),
                metric.users(),
                metric.conversionRate(),
                metric.dropOffRate(),
                metric.droppedUsers()
            );
        }

        System.out.println(
            "Average conversion seconds: " +
            report.averageConversionSeconds()
        );

        System.out.println(
            "Median conversion seconds: " +
            report.medianConversionSeconds()
        );
    }

    private static void runTests(FunnelConfiguration configuration) {
        FunnelService service = new FunnelService(configuration);

        List<FunnelEvent> demo = createDemoEvents();

        int inserted = service.ingestBatch(demo);

        if (inserted != 35) {
            throw new AssertionError("Unexpected insertion count.");
        }

        FunnelReport report = service.analyze();

        if (report.totalUsers() != 10 ||
            report.completedConversions() != 4 ||
            report.overallConversionRate() != 40.0 ||
            report.metrics().get(1).users() != 9) {
            throw new AssertionError("Funnel calculation failed.");
        }

        if (service.ingest(demo.get(0)) != EventStatus.DUPLICATE) {
            throw new AssertionError("Duplicate handling failed.");
        }

        FunnelService empty = new FunnelService(configuration);

        if (empty.analyze().overallConversionRate() != 0.0) {
            throw new AssertionError("Empty funnel test failed.");
        }

        try {
            new FunnelConfiguration(
                List.of(Stage.VISIT, Stage.VISIT),
                Duration.ofDays(30)
            );
            throw new AssertionError("Invalid configuration accepted.");
        } catch (ValidationException expected) {
            // Expected validation failure.
        }

        try {
            service.ingest(new FunnelEvent(
                "INVALID",
                "U001",
                Stage.PURCHASE,
                Instant.now(),
                "organic",
                "general"
            ));
        } catch (RuntimeException unexpected) {
            throw new AssertionError(unexpected);
        }

        System.out.println("All Java 17 assertions passed.");
    }

    public static void main(String[] args) {
        try {
            FunnelConfiguration configuration =
                new FunnelConfiguration(
                    List.of(Stage.values()),
                    Duration.ofDays(30)
                );

            runTests(configuration);

            FunnelService service = new FunnelService(configuration);

            service.ingestBatch(createDemoEvents());

            printReport(service.analyze());

            System.out.println("\nFIRST-TOUCH SOURCE ANALYSIS");

            service.analyzeBySource(new FirstTouchPolicy())
                .forEach(System.out::println);

            System.out.println("\nLAST-TOUCH SOURCE ANALYSIS");

            service.analyzeBySource(new LastTouchPolicy())
                .forEach(System.out::println);

            System.out.println(
                "\nStored event count: " + service.eventCount()
            );

        } catch (AnalyticsException error) {
            System.err.println(
                "Analytics failure: " + error.getMessage()
            );
            System.exit(1);
        }
    }
}
