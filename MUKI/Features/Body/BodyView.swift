import Charts
import MUKICore
import SwiftData
import SwiftUI

/// Alles für den Körper-Tab – fertig berechnet.
struct BodySnapshot: Sendable {
    let weight: [TrendPoint]
    let fatMass: [TrendPoint]
    let leanMass: [TrendPoint]
    let bodyFat: [TrendPoint]
    let today: TodaySnapshot
    /// Herzgesundheit (60 Tage) und aktive Herzminuten der letzten 7 Tage.
    let heartHealth: HeartHealthData
    let activeMinutes: HeartHealth.ActiveMinutes?
}

@MainActor
@Observable
final class BodyViewModel {
    private(set) var snapshot: BodySnapshot?
    private(set) var errorMessage: String?
    private let health: any HealthService

    nonisolated static let historyDays = 365

    init(health: any HealthService) {
        self.health = health
    }

    func load(profile: UserProfile, local: LocalHistory) async {
        let calendar = Calendar.current
        let now = Date.now
        let today = DayKey(now, calendar: calendar)
        let start = today.adding(days: -Self.historyDays, calendar: calendar).startDate(in: calendar)
        let health = self.health
        do {
            async let todaySnapshot = TodayViewModel.makeSnapshot(profile: profile, health: health, local: local, calendar: calendar, now: now)
            async let weights = health.bodyMeasurements(.bodyMass, from: start, to: now)
            async let fat = health.bodyMeasurements(.bodyFatFraction, from: start, to: now)
            async let heartData = health.heartHealth(
                from: today.adding(days: -60, calendar: calendar).startDate(in: calendar), to: now, calendar: calendar
            )
            async let weekPulse = health.heartRateSamples(
                from: today.adding(days: -6, calendar: calendar).startDate(in: calendar), to: now
            )
            let (snapshotToday, weightSamples, fatSamples) = try await (todaySnapshot, weights, fat)
            let heartHealth = (try? await heartData) ?? HeartHealthData()
            let pulse = (try? await weekPulse) ?? []
            let resting = heartHealth.restingByDay.max { $0.key < $1.key }?.value ?? snapshotToday.heart.latestResting?.bpm ?? 60
            let activeMinutes = pulse.isEmpty ? nil : HeartHealth.activeMinutes(
                samples: pulse, restingHR: resting,
                maxHR: CardioLoad.maxHeartRate(ageYears: profile.age(in: today.year))
            )

            let dailyWeights = TrendCalculator.firstMeasurementPerDay(weightSamples, calendar: calendar)
            let dailyFat = TrendCalculator.firstMeasurementPerDay(fatSamples, calendar: calendar)
            snapshot = BodySnapshot(
                weight: TrendCalculator.exponentialTrend(daily: dailyWeights, through: today, calendar: calendar),
                fatMass: TrendCalculator.exponentialTrend(
                    daily: TrendCalculator.fatMass(weights: dailyWeights, bodyFatFractions: dailyFat), through: today, calendar: calendar
                ),
                leanMass: TrendCalculator.exponentialTrend(
                    daily: TrendCalculator.leanMass(weights: dailyWeights, bodyFatFractions: dailyFat), through: today, calendar: calendar
                ),
                bodyFat: TrendCalculator.exponentialTrend(daily: dailyFat, through: today, calendar: calendar),
                today: snapshotToday,
                heartHealth: heartHealth,
                activeMinutes: activeMinutes
            )
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct BodyView: View {
    let profile: UserProfile
    @State private var model: BodyViewModel
    @State private var range: ChartRange = .month
    @State private var explanation: Explanation?
    @Environment(\.modelContext) private var context
    @AppStorage(AppSettings.Key.weeklyBudget) private var weeklyBudget = true
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @Query(sort: \SmokingEntry.date) private var smokingEntries: [SmokingEntry]
    @Environment(\.healthService) private var health
    @State private var recap: WeeklyRecapContent?
    @State private var patterns: [PatternFinder.Pattern]?

    init(profile: UserProfile, health: any HealthService) {
        self.profile = profile
        _model = State(initialValue: BodyViewModel(health: health))
    }

    enum ChartRange: Int, CaseIterable, Identifiable {
        case week = 7, month = 30, quarter = 90, year = 365
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .week: String(localized: "7 T.")
            case .month: String(localized: "30 T.")
            case .quarter: String(localized: "90 T.")
            case .year: String(localized: "1 Jahr")
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.spacing) {
                    if let snapshot = model.snapshot {
                        content(snapshot)
                    } else if let message = model.errorMessage {
                        ContentUnavailableView("Daten konnten nicht geladen werden", systemImage: "exclamationmark.triangle", description: Text(message))
                    } else {
                        ProgressView("Lade Körperwerte …").frame(maxWidth: .infinity, minHeight: 300)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 32)
            }
            .navigationTitle("Körper")
            .refreshable { await reload() }
            .sheet(item: $explanation) { ExplanationSheet(explanation: $0) }
            .fullScreenCover(item: $recap) { content in
                WeeklyRecapView(content: content) { recap = nil }
            }
        }
        .task(id: profile) {
            await reload()
            patterns = await PatternLoader.load(context: context, health: health)
        }
    }

    private func reload() async {
        let calendar = Calendar.current
        let today = DayKey(.now, calendar: calendar)
        let local = LocalHistory(
            intake: IntakeHistory.records(
                from: today.adding(days: -BodyViewModel.historyDays, calendar: calendar),
                through: today.adding(days: -1, calendar: calendar), context: context, calendar: calendar
            ),
            plannedExtras: IntakeHistory.plannedExtras(from: WeeklyBudget.weekStart(of: today, calendar: calendar), context: context),
            weeklyBudget: weeklyBudget,
            trainingWeekdays: AppSettings.trainingWeekdays,
            manualActivityGoal: AppSettings.manualActivityGoal
        )
        await model.load(profile: profile, local: local)
    }

    @ViewBuilder
    private func content(_ snapshot: BodySnapshot) -> some View {
        Picker("Zeitraum", selection: $range) {
            ForEach(ChartRange.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)

        weightCard(snapshot)
        forecastCard(snapshot)
        if !snapshot.fatMass.isEmpty { compositionCard(snapshot) }
        tdeeCard(snapshot)
        HeartHealthCard(
            data: snapshot.heartHealth, activeMinutes: snapshot.activeMinutes,
            today: DayKey(.now, calendar: .current),
            age: profile.age(in: Calendar.current.component(.year, from: .now)), sex: profile.sex,
            onExplain: { explanation = $0 }
        )
        SleepBodyCard(
            nights: snapshot.today.sleepNights, evaluation: snapshot.today.sleepEvaluation, rangeDays: range.rawValue,
            onTap: { explanation = SleepTexts.explanation(nights: snapshot.today.sleepNights, evaluation: snapshot.today.sleepEvaluation) }
        )
        PatternsCard(patterns: patterns) { explanation = $0 }
        recapButtons(snapshot)
        WeeklyReviewCard(intake: localIntake(), weightTrend: snapshot.weight, sessions: sessions)
    }

    private func recapButtons(_ snapshot: BodySnapshot) -> some View {
        let calendar = Calendar.current
        let thisWeek = WeeklyBudget.weekStart(of: DayKey(.now, calendar: calendar), calendar: calendar)
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                CardHeader(title: String(localized: "Wochenrückblick"), systemImage: "sparkles")
                HStack {
                    Button("Diese Woche") { openRecap(week: thisWeek, snapshot: snapshot) }
                    Button("Letzte Woche") { openRecap(week: thisWeek.adding(days: -7, calendar: calendar), snapshot: snapshot) }
                }
                .buttonStyle(.bordered)
                Text("Kommt automatisch sonntags ab 19 Uhr.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func openRecap(week: DayKey, snapshot: BodySnapshot) {
        Task {
            recap = await WeeklyRecapLoader.content(
                week: week, profile: profile, snapshot: snapshot.today,
                sessions: sessions, smokingEntries: smokingEntries, context: context, health: health
            )
        }
    }

    private func recent(_ points: [TrendPoint]) -> [TrendPoint] {
        Array(points.suffix(range.rawValue))
    }

    // MARK: - Gewicht

    private func weightCard(_ snapshot: BodySnapshot) -> some View {
        let points = recent(snapshot.weight)
        return Card(action: { explanation = TodayExplanations.weight(snapshot.today) }) {
            VStack(alignment: .leading, spacing: 10) {
                CardHeader(title: String(localized: "Gewicht"), systemImage: "scalemass")
                if let last = points.last, let first = points.first {
                    HStack(alignment: .firstTextBaseline) {
                        BigValue(value: Fmt.kg(last.trend), caption: String(localized: "Trend"))
                        Spacer()
                        Text("\(Fmt.signedKg(last.trend - first.trend)) in \(range.title)")
                            .font(.subheadline.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    TrendChart(points: points, unit: "kg", showsMeasurements: true)
                        .frame(height: 180)
                    Text("Punkte = Messungen, Linie = Trend (glättet Wasser- und Salzschwankungen).")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Noch keine Waagen-Messung in Apple Health").foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - Prognose

    private func forecastCard(_ snapshot: BodySnapshot) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Label("Prognose", systemImage: "flag.checkered")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                if let target = profile.targetWeightKg {
                    forecastText(Forecast.toTarget(trend: snapshot.weight, target: target, calendar: .current), target: Fmt.kg(target), unitPerWeek: "kg")
                }
                if let targetFat = profile.targetBodyFatFraction, !snapshot.bodyFat.isEmpty {
                    let percentTrend = snapshot.bodyFat.map { TrendPoint(day: $0.day, measured: $0.measured.map { $0 * 100 }, trend: $0.trend * 100) }
                    forecastText(
                        Forecast.toTarget(trend: percentTrend, target: targetFat * 100, tolerance: 0.3, calendar: .current),
                        target: Fmt.percent(fraction: targetFat) + " " + String(localized: "Körperfett"),
                        unitPerWeek: "%"
                    )
                }
                if profile.targetWeightKg == nil && profile.targetBodyFatFraction == nil {
                    Text("Leg in den Einstellungen ein Zielgewicht oder Ziel-Körperfett fest, dann zeigt MUKI hier, wann du es voraussichtlich erreichst.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Text("Aus der Trend-Steigung der letzten 28 Tage. Das ist eine Hochrechnung, kein Versprechen – das Tempo ändert sich mit der Zeit.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func forecastText(_ result: Forecast.Result, target: String, unitPerWeek: String) -> some View {
        switch result {
        case .reached:
            Label("Ziel \(target) erreicht – stark!", systemImage: "party.popper").font(.headline)
        case let .expected(day, days, perWeek):
            VStack(alignment: .leading, spacing: 2) {
                Text("\(target) voraussichtlich am \(Fmt.date(day.startDate(in: .current)))")
                    .font(.headline)
                Text("in etwa \(days / 7) Wochen · aktuell \(Fmt.number(perWeek, decimals: 2)) \(unitPerWeek) pro Woche")
                    .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            }
        case let .notHeadingThere(perWeek):
            VStack(alignment: .leading, spacing: 2) {
                Text("Ziel \(target): gerade keine Prognose").font(.headline)
                Text("Der Trend zeigt im Moment nicht Richtung Ziel (\(Fmt.number(perWeek, decimals: 2)) \(unitPerWeek)/Woche). Das ist normal, z. B. nach Feiertagen – die Prognose erscheint wieder, sobald es weitergeht.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        case .notEnoughData:
            Text("Für eine Prognose braucht es mindestens 2 Wochen Gewichtsverlauf.").foregroundStyle(.secondary)
        }
    }

    // MARK: - Zusammensetzung

    private func compositionCard(_ snapshot: BodySnapshot) -> some View {
        let fat = recent(snapshot.fatMass)
        let lean = recent(snapshot.leanMass)
        return Card {
            VStack(alignment: .leading, spacing: 12) {
                Label("Fett & Magermasse", systemImage: "figure.arms.open")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                figure(snapshot)
                HStack(spacing: Theme.spacing) {
                    massColumn(title: String(localized: "Fettmasse"), points: fat, goodDirection: -1)
                    massColumn(title: String(localized: "Magermasse"), points: lean, goodDirection: 1)
                }
                Text("Aus Gewicht × Körperfett der Waage (Bioimpedanz). Einzelwerte schwanken stark mit dem Wasserhaushalt – nur der Trend zählt.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    /// Realistische Figur: breiter mit mehr Fett, kräftiger mit mehr Magermasse. Gestrichelt: vor 30 Tagen.
    @ViewBuilder
    private func figure(_ snapshot: BodySnapshot) -> some View {
        if let fat = snapshot.bodyFat.last?.trend {
            let height = profile.heightCm
            let leanNow = snapshot.leanMass.last?.trend
            let current = BodyFigure.proportions(bodyFat: fat, leanMassKg: leanNow, heightCm: height, sex: profile.sex)
            let inner = BodyFigure.leanProportions(leanMassKg: leanNow, heightCm: height, sex: profile.sex)
            let monthAgo = snapshot.bodyFat.count > 30 ? snapshot.bodyFat[snapshot.bodyFat.count - 31].trend : nil
            let leanMonthAgo = snapshot.leanMass.count > 30 ? snapshot.leanMass[snapshot.leanMass.count - 31].trend : nil
            let previous = monthAgo.map { BodyFigure.proportions(bodyFat: $0, leanMassKg: leanMonthAgo, heightCm: height, sex: profile.sex) }
            HStack(alignment: .center, spacing: Theme.spacing) {
                BodyFigureView(current: current, lean: inner, previous: previous)
                    .frame(height: 220)
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(Fmt.number(fat * 100, decimals: 1)) % Körperfett")
                        .font(.title3.weight(.semibold)).monospacedDigit()
                    Label("Magermasse (Muskeln, Knochen, Wasser)", systemImage: "circle.fill")
                        .foregroundStyle(Theme.accent)
                    Label("Fettmasse", systemImage: "circle.fill")
                        .foregroundStyle(Theme.accent.opacity(0.35))
                    if previous != nil {
                        Label("vor 30 Tagen", systemImage: "circle.dashed")
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.caption)
                .labelStyle(.titleAndIcon)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Körperfigur: \(Fmt.number(fat * 100, decimals: 1)) Prozent Körperfett")
        }
    }

    private func massColumn(title: String, points: [TrendPoint], goodDirection: Double) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.medium))
            if let last = points.last, let first = points.first {
                let change = last.trend - first.trend
                Text(Fmt.kg(last.trend)).font(.title3.weight(.semibold)).monospacedDigit()
                Label(Fmt.signedKg(change), systemImage: change * goodDirection > 0.05 ? "arrow.up.forward.circle.fill" : "minus.circle")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(change * goodDirection > 0.05 ? Theme.accent : .secondary)
                TrendChart(points: points, unit: "kg", showsMeasurements: false)
                    .frame(height: 70)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Tagesbedarf

    private func tdeeCard(_ snapshot: BodySnapshot) -> some View {
        let calibration = snapshot.today.calibration
        let history = (calibration?.history ?? []).suffix(range.rawValue)
        return Card(action: { explanation = TodayExplanations.tdee(snapshot.today.balance) }) {
            VStack(alignment: .leading, spacing: 10) {
                CardHeader(
                    title: String(localized: "Tagesbedarf"),
                    systemImage: "flame",
                    badge: (calibration?.isCalibrated ?? false)
                        ? StatusBadge(text: String(localized: "Kalibriert seit \(calibration?.calibratedDays ?? 0) Tagen"), kind: .calibrated)
                        : StatusBadge(text: String(localized: "Schätzung"), kind: .estimate)
                )
                if let tdee = snapshot.today.balance.tdee {
                    BigValue(value: Fmt.kcal(tdee.kcal), caption: String(localized: "aktuell"))
                }
                if history.contains(where: { $0.tdeeKcal != nil }) {
                    Chart {
                        ForEach(Array(history), id: \.day) { point in
                            if let kcal = point.tdeeKcal {
                                LineMark(x: .value("Tag", point.day.startDate(in: .current), unit: .day), y: .value("Bedarf", kcal))
                                    .foregroundStyle(Theme.accent)
                                    .interpolationMethod(.monotone)
                            }
                        }
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 120)
                    .accessibilityLabel("Verlauf des Tagesbedarfs")
                } else {
                    Text(calibrationProgress(snapshot))
                        .font(.callout).foregroundStyle(.secondary)
                }
                if let density = snapshot.today.energyDensity {
                    Text("Energiedichte: \(Fmt.kcal(density.kcalPerKg)) pro kg Gewichtsänderung (\(density.source == .scale ? String(localized: "aus deinem Körperfett") : String(localized: "aus BMI geschätzt"))).")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func calibrationProgress(_ snapshot: BodySnapshot) -> String {
        String(localized: "Noch Schätzung. Nach 14 Tagen mit mindestens 10 vollständig erfassten Tagen und 8 Wiegungen rechnet MUKI deinen echten Bedarf aus – je ehrlicher erfasst, desto genauer.")
    }

    private func localIntake() -> [DailyIntakeRecord] {
        let calendar = Calendar.current
        let today = DayKey(.now, calendar: calendar)
        return IntakeHistory.records(
            from: today.adding(days: -35, calendar: calendar), through: today.adding(days: -1, calendar: calendar),
            context: context, calendar: calendar
        )
    }
}

/// Liniendiagramm für Trends, optional mit Messpunkten.
struct TrendChart: View {
    let points: [TrendPoint]
    let unit: String
    var showsMeasurements: Bool
    var calendar: Calendar = .current

    var body: some View {
        let values = points.flatMap { [$0.trend] + (showsMeasurements ? ($0.measured.map { [$0] } ?? []) : []) }
        let lower = (values.min() ?? 0) - 0.3
        let upper = (values.max() ?? 1) + 0.3
        Chart {
            ForEach(points, id: \.day) { point in
                LineMark(x: .value("Tag", point.day.startDate(in: calendar), unit: .day), y: .value("Trend", point.trend))
                    .foregroundStyle(Theme.accent)
                    .interpolationMethod(.monotone)
                if showsMeasurements, let measured = point.measured {
                    PointMark(x: .value("Tag", point.day.startDate(in: calendar), unit: .day), y: .value("Messung", measured))
                        .symbolSize(16)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .chartYScale(domain: lower...upper)
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) }
        .accessibilityLabel("Verlauf über \(points.count) Tage")
        .accessibilityValue(points.last.map { "aktuell \(Fmt.number($0.trend, decimals: 1)) \(unit)" } ?? "")
    }
}

/// Wochenrückblick: Ø Zufuhr, Ø Eiweiß, Trainings, Trendänderung – die letzten 4 Wochen.
struct WeeklyReviewCard: View {
    let intake: [DailyIntakeRecord]
    let weightTrend: [TrendPoint]
    let sessions: [WorkoutSession]
    var calendar: Calendar = .current

    struct Week: Identifiable {
        let start: DayKey
        let meanKcal: Double?
        let meanProtein: Double?
        let trainings: Int
        let trendChange: Double?
        var id: DayKey { start }
    }

    private var weeks: [Week] {
        let today = DayKey(.now, calendar: calendar)
        let thisWeek = WeeklyBudget.weekStart(of: today, calendar: calendar)
        return (1...4).map { back in
            let start = thisWeek.adding(days: -7 * back, calendar: calendar)
            let end = start.adding(days: 6, calendar: calendar)
            let days = intake.filter { $0.day >= start && $0.day <= end && $0.isComplete }
            let trainings = sessions.filter {
                let day = DayKey($0.startedAt, calendar: calendar)
                return !$0.isRunning && day >= start && day <= end
            }.count
            let startTrend = weightTrend.last { $0.day <= start }?.trend
            let endTrend = weightTrend.last { $0.day <= end }?.trend
            return Week(
                start: start,
                meanKcal: days.isEmpty ? nil : days.map(\.kcal).reduce(0, +) / Double(days.count),
                meanProtein: days.isEmpty ? nil : days.map(\.proteinGrams).reduce(0, +) / Double(days.count),
                trainings: trainings,
                trendChange: zip2(startTrend, endTrend).map { pair in pair.1 - pair.0 }
            )
        }
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Label("Wochenrückblick", systemImage: "calendar")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                ForEach(weeks) { week in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Woche ab \(Fmt.date(week.start.startDate(in: calendar)))").font(.subheadline.weight(.medium))
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 16) { stats(week) }
                            VStack(alignment: .leading, spacing: 4) { stats(week) }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
                Text("Ø nur aus vollständig erfassten Tagen.").font(.caption2).foregroundStyle(.tertiary)
            }
        }
    }

    @ViewBuilder
    private func stats(_ week: Week) -> some View {
        Label(week.meanKcal.map { Fmt.kcal($0) } ?? "–", systemImage: "fork.knife")
        Label(week.meanProtein.map { Fmt.grams($0) } ?? "–", systemImage: "bolt")
        Label("\(week.trainings)", systemImage: "dumbbell")
        Label(week.trendChange.map { Fmt.signedKg($0) } ?? "–", systemImage: "scalemass")
    }

    private func zip2<A, B>(_ a: A?, _ b: B?) -> (A, B)? {
        guard let a, let b else { return nil }
        return (a, b)
    }
}

#Preview {
    BodyView(profile: .preview, health: MockHealthService())
        .modelContainer(PreviewData.container)
}
