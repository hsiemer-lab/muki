import Charts
import MUKICore
import SwiftUI

struct TodayView: View {
    let profile: UserProfile
    @State private var model: TodayViewModel
    @State private var explanation: Explanation?
    @State private var showsSettings = false
    @Environment(\.scenePhase) private var scenePhase

    init(profile: UserProfile, health: any HealthService) {
        self.profile = profile
        _model = State(initialValue: TodayViewModel(health: health))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                content
                    .padding(.horizontal)
                    .padding(.bottom, 32)
            }
            .navigationTitle("Heute")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Einstellungen", systemImage: "gearshape") { showsSettings = true }
                }
            }
            .refreshable { await model.load(profile: profile) }
            .sheet(item: $explanation) { ExplanationSheet(explanation: $0) }
            .sheet(isPresented: $showsSettings) { SettingsView() }
        }
        .task(id: profile) { await model.load(profile: profile) }
        .task(id: profile) { await model.observeHealthChanges(profile: profile) }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.load(profile: profile) } }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch (model.state, model.snapshot) {
        case (_, .some(let snapshot)):
            loaded(snapshot)
        case (.failed(let message), nil):
            ContentUnavailableView("Daten konnten nicht geladen werden", systemImage: "exclamationmark.triangle", description: Text(message))
        default:
            ProgressView("Lade Daten aus Apple Health …")
                .frame(maxWidth: .infinity, minHeight: 300)
        }
    }

    private func loaded(_ snapshot: TodaySnapshot) -> some View {
        let balance = snapshot.balance
        return VStack(spacing: Theme.spacing) {
            if balance.energyToday == nil && snapshot.latestWeight == nil {
                MissingDataCard()
            }
            budgetCard(balance)
            ForEach(Self.cardOrder(for: balance.mode), id: \.self) { kind in
                switch kind {
                case .weight: weightCard(snapshot)
                case .energy: energyCard(snapshot)
                case .steps: stepsCard(snapshot)
                }
            }
        }
    }

    // MARK: - Karten

    private func budgetCard(_ balance: DailyBalance) -> some View {
        Card(action: { explanation = TodayExplanations.calorieTarget(balance) }) {
            VStack(alignment: .leading, spacing: Theme.spacing) {
                CardHeader(title: "Tagesbilanz", systemImage: "flame", badge: tdeeBadge(balance.tdee))
                if let target = balance.calorieTarget {
                    CalorieRing(eaten: balance.eatenKcal, target: target.targetKcal)
                        .frame(maxWidth: 230)
                        .frame(maxWidth: .infinity)
                    Text("Ziel \(Fmt.kcal(target.targetKcal)) · gegessen \(Fmt.kcal(balance.eatenKcal))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .frame(maxWidth: .infinity)
                } else {
                    Text(balance.mode == .overview ? "Kein Kalorienziel (Nur Überblick)" : "Noch nicht genug Daten für ein Kalorienziel")
                        .foregroundStyle(.secondary)
                }
                if let protein = balance.protein {
                    Button { explanation = TodayExplanations.protein(balance) } label: {
                        NutrientBar(
                            title: "Eiweiß",
                            current: balance.eatenProteinGrams,
                            target: protein.grams,
                            unit: "g",
                            large: balance.mode == .recomposition || balance.mode == .buildMuscle
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Zeigt, wie das Eiweißziel berechnet wird")
                }
                HStack {
                    smallNutrient("Kohlenhydrate", grams: 0)
                    Spacer()
                    smallNutrient("Fett", grams: 0)
                }
            }
        }
    }

    private func energyCard(_ snapshot: TodaySnapshot) -> some View {
        Card(action: { explanation = TodayExplanations.energyToday(snapshot) }) {
            VStack(alignment: .leading, spacing: 10) {
                CardHeader(title: "Verbrauch heute", systemImage: "bolt.heart")
                if let kcal = snapshot.balance.energyTodayCorrectedKcal {
                    BigValue(value: Fmt.kcal(kcal), caption: "bisher, Stand \(Fmt.time(snapshot.loadedAt))")
                } else {
                    Text("Noch keine Polar-Daten für heute").foregroundStyle(.secondary)
                }
                if let tdee = snapshot.balance.tdee {
                    Button { explanation = TodayExplanations.tdee(snapshot.balance) } label: {
                        LabeledContent("Tagesbedarf (Ø)", value: Fmt.kcal(tdee.kcal))
                            .font(.subheadline)
                            .monospacedDigit()
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func stepsCard(_ snapshot: TodaySnapshot) -> some View {
        Card(action: { explanation = TodayExplanations.steps(snapshot) }) {
            VStack(alignment: .leading, spacing: 10) {
                CardHeader(title: "Schritte", systemImage: "figure.walk")
                BigValue(value: snapshot.stepsToday.map { Fmt.number($0) } ?? "–")
            }
        }
    }

    private func weightCard(_ snapshot: TodaySnapshot) -> some View {
        Card(action: { explanation = TodayExplanations.weight(snapshot) }) {
            VStack(alignment: .leading, spacing: 10) {
                CardHeader(title: "Gewichtstrend", systemImage: "scalemass")
                if let trend = snapshot.weightTrend.last {
                    HStack(alignment: .firstTextBaseline) {
                        BigValue(value: Fmt.kg(trend.trend), caption: weightCaption(snapshot))
                        Spacer()
                        if let change = snapshot.weightChange7Days {
                            Text("\(Fmt.signedKg(change)) / 7 T.")
                                .font(.subheadline.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                    WeightMiniChart(points: snapshot.weightTrend)
                        .frame(height: 90)
                } else {
                    Text("Noch keine Waagen-Messung in Apple Health").foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Hilfen

    private func smallNutrient(_ title: String, grams: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(Fmt.grams(grams)).font(.subheadline.weight(.medium)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private func weightCaption(_ snapshot: TodaySnapshot) -> String {
        guard let latest = snapshot.latestWeight else { return "Trend" }
        return "Trend · zuletzt gewogen \(Fmt.kg(latest.value)) am \(Fmt.date(latest.date))"
    }

    private func tdeeBadge(_ tdee: TDEEEstimate?) -> StatusBadge? {
        guard tdee != nil else { return nil }
        // Kalibrierung („Kalibriert seit X Tagen“, grün) folgt in Phase 3.
        return StatusBadge(text: "Schätzung", kind: .estimate)
    }

    enum CardKind: Hashable { case weight, energy, steps }

    /// Reihenfolge der Karten richtet sich nach dem Ziel.
    static func cardOrder(for mode: GoalMode) -> [CardKind] {
        switch mode {
        case .loseWeight, .recomposition, .buildMuscle, .maintain: [.weight, .energy, .steps]
        case .endurance: [.energy, .steps, .weight]
        case .overview: [.energy, .weight, .steps]
        }
    }
}

/// Hinweis, wenn Apple Health (noch) keine Daten liefert.
private struct MissingDataCard: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Label("Noch keine Daten aus Apple Health", systemImage: "heart.text.square")
                    .font(.headline)
                Text("Prüfe, ob Polar Flow und Withings mit Apple Health verbunden sind und MUKI Lesezugriff hat (Health-App → Profil → Apps → MUKI).")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Health-App öffnen") {
                    if let url = URL(string: "x-apple-health://") { openURL(url) }
                }
                .buttonStyle(.bordered)
            }
        }
    }
}

/// Mini-Chart: Tageswerte als Punkte, Trend als Linie.
struct WeightMiniChart: View {
    let points: [TrendPoint]
    var calendar: Calendar = .current

    var body: some View {
        let values = points.flatMap { [$0.trend] + ($0.measured.map { [$0] } ?? []) }
        let lower = (values.min() ?? 0) - 0.5
        let upper = (values.max() ?? 1) + 0.5
        Chart {
            ForEach(points, id: \.day) { point in
                LineMark(
                    x: .value("Tag", point.day.startDate(in: calendar), unit: .day),
                    y: .value("Trend", point.trend)
                )
                .foregroundStyle(Theme.accent)
                .interpolationMethod(.monotone)
                if let measured = point.measured {
                    PointMark(
                        x: .value("Tag", point.day.startDate(in: calendar), unit: .day),
                        y: .value("Messung", measured)
                    )
                    .symbolSize(14)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .chartYScale(domain: lower...upper)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3))
        }
        .accessibilityLabel("Gewichtsverlauf der letzten \(points.count) Tage")
        .accessibilityValue(
            points.last.map { "Trend aktuell \(Fmt.kg($0.trend))" } ?? ""
        )
    }
}

#Preview("Typisch") {
    TodayView(profile: .preview, health: MockHealthService())
}

#Preview("Keine Daten") {
    TodayView(profile: .preview, health: MockHealthService(scenario: .empty))
}
