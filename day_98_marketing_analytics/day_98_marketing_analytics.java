import java.util.*;
import java.util.stream.Collectors;

public class MarketingGovernance {

    enum Channel {
        SEARCH, SOCIAL, EMAIL, DISPLAY, AFFILIATE
    }

    enum Segment {
        HIGH_VALUE, REGULAR, NEW, INACTIVE
    }

    enum AttributionModel {
        FIRST_TOUCH, LAST_TOUCH, LINEAR
    }

    enum CampaignDecision {
        SCALE, MAINTAIN, OPTIMIZE, INVESTIGATE
    }

    record Campaign(
        String id,
        String name,
        Channel channel,
        double spend,
        long impressions,
        long clicks,
        long conversions,
        double revenue
    ) {
        Campaign {
            if (id == null || id.isBlank()) {
                throw new ValidationException("Campaign ID is required");
            }

            if (name == null || name.isBlank()) {
                throw new ValidationException("Campaign name is required");
            }

            Objects.requireNonNull(channel, "Channel is required");

            if (!Double.isFinite(spend) || !Double.isFinite(revenue)
                    || spend < 0 || revenue < 0) {
                throw new ValidationException("Invalid financial values");
            }

            if (impressions < 0 || clicks < 0 || conversions < 0) {
                throw new ValidationException("Negative campaign counts");
            }

            if (clicks > impressions || conversions > clicks) {
                throw new ValidationException("Invalid campaign funnel");
            }
        }
    }

    record Customer(
        String id,
        int age,
        String location,
        int purchases,
        double lifetimeValue,
        int daysSincePurchase,
        double acquisitionCost
    ) {
        Customer {
            if (id == null || id.isBlank()) {
                throw new ValidationException("Customer ID is required");
            }

            if (age < 18 || age > 120) {
                throw new ValidationException("Invalid age");
            }

            if (purchases < 0 || lifetimeValue < 0
                    || daysSincePurchase < 0 || acquisitionCost < 0) {
                throw new ValidationException("Invalid customer metrics");
            }
        }
    }

    record Touchpoint(
        String customerId,
        String campaignId,
        int day,
        boolean converted
    ) {
        Touchpoint {
            if (customerId == null || campaignId == null
                    || customerId.isBlank() || campaignId.isBlank()) {
                throw new ValidationException("Touchpoint identifiers required");
            }

            if (day < 0) {
                throw new ValidationException("Invalid touchpoint day");
            }
        }
    }

    record CampaignMetrics(
        String campaignId,
        double ctr,
        double conversionRate,
        double cpc,
        double cpa,
        double roas,
        double profit
    ) {}

    record PortfolioMetrics(
        double spend,
        double revenue,
        double profit,
        double roas,
        double ctr,
        double conversionRate,
        double blendedCAC
    ) {}

    record CampaignReport(
        CampaignMetrics metrics,
        CampaignDecision decision
    ) {}

    static final class ValidationException extends RuntimeException {
        ValidationException(String message) {
            super(message);
        }
    }

    interface AttributionStrategy {
        Map<String, Double> attribute(
            Map<String, List<Touchpoint>> journeys
        );
    }

    static final class LastTouchAttribution implements AttributionStrategy {

        @Override
        public Map<String, Double> attribute(
                Map<String, List<Touchpoint>> journeys) {

            Map<String, Double> result = new TreeMap<>();

            for (List<Touchpoint> events : journeys.values()) {
                List<Touchpoint> ordered = events.stream()
                    .sorted(Comparator.comparingInt(Touchpoint::day))
                    .toList();

                Optional<Touchpoint> conversion = ordered.stream()
                    .filter(Touchpoint::converted)
                    .findFirst();

                if (conversion.isEmpty()) {
                    continue;
                }

                int conversionDay = conversion.get().day();

                ordered.stream()
                    .filter(event -> !event.converted()
                            && event.day() <= conversionDay)
                    .max(Comparator.comparingInt(Touchpoint::day))
                    .ifPresent(event ->
                        result.merge(event.campaignId(), 1.0, Double::sum)
                    );
            }

            return Collections.unmodifiableMap(result);
        }
    }

    static final class FirstTouchAttribution implements AttributionStrategy {

        @Override
        public Map<String, Double> attribute(
                Map<String, List<Touchpoint>> journeys) {

            Map<String, Double> result = new TreeMap<>();

            for (List<Touchpoint> events : journeys.values()) {
                List<Touchpoint> ordered = events.stream()
                    .sorted(Comparator.comparingInt(Touchpoint::day))
                    .toList();

                Optional<Touchpoint> conversion = ordered.stream()
                    .filter(Touchpoint::converted)
                    .findFirst();

                if (conversion.isEmpty()) {
                    continue;
                }

                ordered.stream()
                    .filter(event ->
                        !event.converted()
                            && event.day() <= conversion.get().day()
                    )
                    .findFirst()
                    .ifPresent(event ->
                        result.merge(event.campaignId(), 1.0, Double::sum)
                    );
            }

            return Collections.unmodifiableMap(result);
        }
    }

    static final class LinearAttribution implements AttributionStrategy {

        @Override
        public Map<String, Double> attribute(
                Map<String, List<Touchpoint>> journeys) {

            Map<String, Double> result = new TreeMap<>();

            for (List<Touchpoint> events : journeys.values()) {
                List<Touchpoint> ordered = events.stream()
                    .sorted(Comparator.comparingInt(Touchpoint::day))
                    .toList();

                Optional<Touchpoint> conversion = ordered.stream()
                    .filter(Touchpoint::converted)
                    .findFirst();

                if (conversion.isEmpty()) {
                    continue;
                }

                List<Touchpoint> eligible = ordered.stream()
                    .filter(event ->
                        !event.converted()
                            && event.day() <= conversion.get().day()
                    )
                    .toList();

                if (eligible.isEmpty()) {
                    continue;
                }

                double credit = 1.0 / eligible.size();

                eligible.forEach(event ->
                    result.merge(
                        event.campaignId(),
                        credit,
                        Double::sum
                    )
                );
            }

            return Collections.unmodifiableMap(result);
        }
    }

    static final class MarketingService {

        private final Map<String, Campaign> campaigns = new LinkedHashMap<>();
        private final Map<String, Customer> customers = new LinkedHashMap<>();
        private final Map<String, List<Touchpoint>> journeys = new HashMap<>();

        public void registerCampaign(Campaign campaign) {
            Objects.requireNonNull(campaign);

            if (campaigns.putIfAbsent(campaign.id(), campaign) != null) {
                throw new ValidationException("Duplicate campaign ID");
            }
        }

        public void registerCustomer(Customer customer) {
            Objects.requireNonNull(customer);

            if (customers.putIfAbsent(customer.id(), customer) != null) {
                throw new ValidationException("Duplicate customer ID");
            }
        }

        public void recordTouchpoint(Touchpoint event) {
            Objects.requireNonNull(event);

            if (!customers.containsKey(event.customerId())) {
                throw new ValidationException("Unknown customer");
            }

            if (!campaigns.containsKey(event.campaignId())) {
                throw new ValidationException("Unknown campaign");
            }

            List<Touchpoint> existing = journeys.computeIfAbsent(
                event.customerId(),
                ignored -> new ArrayList<>()
            );

            if (event.converted()
                    && existing.stream().anyMatch(Touchpoint::converted)) {
                throw new ValidationException("Duplicate conversion");
            }

            existing.add(event);
        }

        private static double divide(double a, double b) {
            return b == 0 ? 0 : a / b;
        }

        public CampaignMetrics calculate(Campaign campaign) {
            return new CampaignMetrics(
                campaign.id(),
                divide(campaign.clicks(), campaign.impressions()) * 100,
                divide(campaign.conversions(), campaign.clicks()) * 100,
                divide(campaign.spend(), campaign.clicks()),
                divide(campaign.spend(), campaign.conversions()),
                divide(campaign.revenue(), campaign.spend()),
                campaign.revenue() - campaign.spend()
            );
        }

        public List<CampaignMetrics> campaignPerformance() {
            return campaigns.values().stream()
                .map(this::calculate)
                .sorted(
                    Comparator.comparingDouble(CampaignMetrics::roas)
                        .reversed()
                )
                .toList();
        }

        public PortfolioMetrics portfolioPerformance() {
            double spend = 0;
            double revenue = 0;
            long impressions = 0;
            long clicks = 0;
            long conversions = 0;

            for (Campaign campaign : campaigns.values()) {
                spend += campaign.spend();
                revenue += campaign.revenue();
                impressions += campaign.impressions();
                clicks += campaign.clicks();
                conversions += campaign.conversions();
            }

            return new PortfolioMetrics(
                spend,
                revenue,
                revenue - spend,
                divide(revenue, spend),
                divide(clicks, impressions) * 100,
                divide(conversions, clicks) * 100,
                divide(spend, conversions)
            );
        }

        public Segment classify(Customer customer) {
            if (customer.daysSincePurchase() > 180) {
                return Segment.INACTIVE;
            }

            if (customer.purchases() == 0) {
                return Segment.NEW;
            }

            if (customer.lifetimeValue() >= 50000) {
                return Segment.HIGH_VALUE;
            }

            return Segment.REGULAR;
        }

        public Map<Segment, List<String>> segmentCustomers() {
            Map<Segment, List<String>> result =
                new EnumMap<>(Segment.class);

            for (Segment segment : Segment.values()) {
                result.put(segment, new ArrayList<>());
            }

            customers.values().forEach(customer ->
                result.get(classify(customer)).add(customer.id())
            );

            Map<Segment, List<String>> immutable = new EnumMap<>(Segment.class);

            result.forEach((segment, identifiers) ->
                immutable.put(segment, List.copyOf(identifiers))
            );

            return Collections.unmodifiableMap(immutable);
        }

        public Map<String, Double> attribution(
                AttributionStrategy strategy) {

            Objects.requireNonNull(strategy);

            Map<String, List<Touchpoint>> snapshot = journeys.entrySet()
                .stream()
                .collect(Collectors.toMap(
                    Map.Entry::getKey,
                    entry -> List.copyOf(entry.getValue())
                ));

            return strategy.attribute(snapshot);
        }

        public CampaignDecision evaluate(CampaignMetrics metrics) {
            if (metrics.roas() >= 4 && metrics.conversionRate() >= 3) {
                return CampaignDecision.SCALE;
            }

            if (metrics.roas() >= 2) {
                return CampaignDecision.MAINTAIN;
            }

            if (metrics.roas() >= 1) {
                return CampaignDecision.OPTIMIZE;
            }

            return CampaignDecision.INVESTIGATE;
        }

        public List<CampaignReport> campaignReports() {
            return campaignPerformance().stream()
                .map(metric -> new CampaignReport(
                    metric,
                    evaluate(metric)
                ))
                .toList();
        }
    }

    private static void printReport(MarketingService service) {
        System.out.println("\nCAMPAIGN REPORT");
        System.out.println("=".repeat(90));

        service.campaignReports().forEach(report -> {
            CampaignMetrics metric = report.metrics();

            System.out.printf(
                Locale.ROOT,
                "%s | CTR %.2f%% | CVR %.2f%% | CPC %.2f "
                    + "| CPA %.2f | ROAS %.2f | Profit %.2f | %s%n",
                metric.campaignId(),
                metric.ctr(),
                metric.conversionRate(),
                metric.cpc(),
                metric.cpa(),
                metric.roas(),
                metric.profit(),
                report.decision()
            );
        });

        System.out.println("\nPORTFOLIO");
        System.out.println(service.portfolioPerformance());

        System.out.println("\nCUSTOMER SEGMENTS");
        service.segmentCustomers().forEach(
            (segment, identifiers) ->
                System.out.println(segment + ": " + identifiers)
        );

        System.out.println("\nLAST-TOUCH ATTRIBUTION");
        System.out.println(
            service.attribution(new LastTouchAttribution())
        );

        System.out.println("\nFIRST-TOUCH ATTRIBUTION");
        System.out.println(
            service.attribution(new FirstTouchAttribution())
        );

        System.out.println("\nLINEAR ATTRIBUTION");
        System.out.println(
            service.attribution(new LinearAttribution())
        );
    }

    public static void main(String[] args) {
        try {
            MarketingService service = new MarketingService();

            service.registerCampaign(new Campaign(
                "C001", "Search Brand", Channel.SEARCH,
                20000, 100000, 8000, 480, 120000
            ));

            service.registerCampaign(new Campaign(
                "C002", "Social Awareness", Channel.SOCIAL,
                30000, 300000, 6000, 180, 75000
            ));

            service.registerCampaign(new Campaign(
                "C003", "Email Retention", Channel.EMAIL,
                5000, 50000, 7500, 900, 90000
            ));

            service.registerCampaign(new Campaign(
                "C004", "Display Retargeting", Channel.DISPLAY,
                15000, 200000, 5000, 250, 60000
            ));

            service.registerCampaign(new Campaign(
                "C005", "Affiliate Growth", Channel.AFFILIATE,
                12000, 80000, 4000, 320, 72000
            ));

            service.registerCustomer(new Customer(
                "U001", 28, "Delhi", 8, 75000, 10, 1500
            ));

            service.registerCustomer(new Customer(
                "U002", 35, "Mumbai", 3, 18000, 30, 2200
            ));

            service.registerCustomer(new Customer(
                "U003", 22, "Lucknow", 0, 0, 0, 0
            ));

            service.registerCustomer(new Customer(
                "U004", 45, "Pune", 12, 95000, 210, 1200
            ));

            service.recordTouchpoint(
                new Touchpoint("U001", "C001", 1, false)
            );

            service.recordTouchpoint(
                new Touchpoint("U001", "C002", 3, false)
            );

            service.recordTouchpoint(
                new Touchpoint("U001", "C003", 5, true)
            );

            service.recordTouchpoint(
                new Touchpoint("U002", "C002", 2, false)
            );

            service.recordTouchpoint(
                new Touchpoint("U002", "C004", 4, true)
            );

            service.recordTouchpoint(
                new Touchpoint("U003", "C001", 6, false)
            );

            service.recordTouchpoint(
                new Touchpoint("U003", "C005", 7, true)
            );

            printReport(service);

            PortfolioMetrics portfolio = service.portfolioPerformance();

            if (Math.abs(portfolio.spend() - 82000) > 0.001) {
                throw new IllegalStateException("Spend validation failed");
            }

            if (service.campaignPerformance().size() != 5) {
                throw new IllegalStateException("Campaign count mismatch");
            }

            System.out.println("\nAll validation checks passed.");

            try {
                service.registerCampaign(new Campaign(
                    "C001", "Duplicate", Channel.SEARCH,
                    100, 1000, 100, 10, 500
                ));
            } catch (ValidationException expected) {
                System.out.println(
                    "Expected validation: " + expected.getMessage()
                );
            }

        } catch (RuntimeException exception) {
            System.err.println(
                "Marketing analytics failure: " + exception.getMessage()
            );
            System.exit(1);
        }
    }
}
