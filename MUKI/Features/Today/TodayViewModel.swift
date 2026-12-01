import Foundation
import MUKICore
import Observation

/// Alles, was der Heute-Screen anzeigt – fertig berechnet.
struct TodaySnapshot: Sendable {
    /// Tagesbilanz; `withIntake` setzt das tatsächlich Gegessene ein.
    var balance: DailyBalance
    /// Eingaben der Bilanz (ohne Essen), damit sie ohne neue Health-Abfrage neu berechnet werden kann.
    let balanceInput: DailyBalanceInput
    let stepsToday: Double?
    /// Schritte am Vortag (für den Tipp „wenig Schritte gestern“).
    var stepsYesterday: Double? = nil
    let latestWeight: MeasuredValue?
    let latestBodyFat: MeasuredValue?
    /// Gewichtstrend der letzten 30 Tage (für den Mini-Chart).
    let weightTrend: [TrendPoint]
    let weightChange7Days: Double?
    let bodyFatTrend: Double?
    let leanMassTrend: Double?
    /// Energiedichte der Gewichtsänderung (Forbes/Hall), für Erklärungen.
    let energyDensity: EnergyDensity.Estimate?
    /// Kalibrierung inkl. Verlauf (Körper-Tab).
    let calibration: Calibration?
    /// Schlaf der letzten 30 Nächte (älteste zuerst) und Bewertung der letzten Nacht.
    let sleepNights: [SleepNight]
    let sleepEvaluation: SleepAnalysis.Evaluation?
    /// Herz-Werte (Ruhepuls, HRV, Puls heute) – leer, wenn der Tracker nichts liefert.
    let heart: HeartSummary
    /// Cardio Load (TRIMP) heute und Ø der 7 Tage davor (nur Tage mit Pulsdaten).
    let cardioLoadToday: Double?
    let cardioLoadAverage7: Double?
    /// Minuten mit Pulsdaten heute (für die Erklärung).
    var pulseMinutesToday: Int = 0
    /// Pulsverlauf heute in 5-Minuten-Schritten (so wie er ist, ohne Schwelle).
    var pulseCurveToday: [MeasuredValue] = []
    /// Letzter Pulswert der letzten 7 Tage (für den Hinweis, wenn heute noch nichts da ist).
    var lastPulseDate: Date?

    /// Aktivitätsziel (kcal aktiv) für den zweiten Ring; `nil`, solange es keinen Vergleichswert gibt.
    let activityGoalKcal: Double?
    /// Ob das Ziel automatisch bestimmt wurde.
    let activityGoalIsAutomatic: Bool

    /// Aktive kcal heute, mit dem Korrekturfaktor der Kalibrierung.
    var activeTodayKcal: Double? {
        balance.energyToday.map { $0.activeKcal * balance.wearableCorrectionFactor }
    }
    let loadedAt: Date

    /// Bilanz mit dem erfassten Essen von heute (lokal, ohne neue Health-Abfrage).
    func withIntake(_ intake: Nutrients, calendar: Calendar = .current) -> TodaySnapshot {
        var input = balanceInput
        input.eatenKcal = intake.kcal
        input.eatenProteinGrams = intake.proteinGrams
        var copy = self
        copy.balance = DailyBalanceCalculator.compute(input, calendar: calendar)
        return copy
    }
}

/// Was nur lokal (SwiftData) liegt und in die Berechnung einfließt.
struct LocalHistory: Sendable {
    var intake: [DailyIntakeRecord]
    var plannedExtras: [DayKey: Double]
    var weeklyBudget: Bool
    var trainingWeekdays: Set<Int> = []
    /// Fest eingestelltes Aktivitätsziel (kcal), `nil` = automatisch.
    var manualActivityGoal: Double?

    static let empty = LocalHistory(intake: [], plannedExtras: [:], weeklyBudget: false)
}

@MainActor
@Observable
final class TodayViewModel {
    enum State: Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    private(set) var state: State = .idle
    private(set) var snapshot: TodaySnapshot?

    private let health: any HealthService
    private let calendar: Calendar
    private let now: @Sendable () -> Date

    /// Wie weit zurück Körperwerte gelesen werden (Trend braucht Vorlauf).
    nonisolated static let bodyHistoryDays = 120
    nonisolated static let chartDays = 30
    nonisolated static let sleepHistoryDays = 31

    init(health: any HealthService, calendar: Calendar = .current, now: @escaping @Sendable () -> Date = { .now }) {
        self.health = health
        self.calendar = calendar
        self.now = now
    }

    func load(profile: UserProfile, local: LocalHistory = .empty) async {
        if snapshot == nil { state = .loading }
        do {
            snapshot = try await Self.makeSnapshot(profile: profile, health: health, local: local, calendar: calendar, now: now())
            state = .loaded
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// Lädt neu, sobald Apple Health neue Daten meldet (z. B. verspätete Withings-Synchronisierung).
    func observeHealthChanges(profile: UserProfile, local: @MainActor () -> LocalHistory) async {
        for await _ in health.changes() {
            await load(profile: profile, local: local())
        }
    }

    // MARK: - Berechnung (ohne UI-Zustand, dadurch gut prüfbar)

    nonisolated static func makeSnapshot(
        profile: UserProfile,
        health: any HealthService,
        local: LocalHistory = .empty,
        calendar: Calendar,
        now: Date
    ) async throws -> TodaySnapshot {
        let today = DayKey(now, calendar: calendar)
        // Für die Kalibrierung: so weit zurück wie die Körperwerte.
        let energyStart = today.adding(days: -bodyHistoryDays, calendar: calendar)
        let bodyStart = today.adding(days: -bodyHistoryDays, calendar: calendar).startDate(in: calendar)

        async let energy = health.dailyEnergy(from: energyStart, to: today, calendar: calendar)
        async let steps = health.dailySteps(from: today.adding(days: -1, calendar: calendar), to: today, calendar: calendar)
        async let weights = health.bodyMeasurements(.bodyMass, from: bodyStart, to: now)
        async let bodyFat = health.bodyMeasurements(.bodyFatFraction, from: bodyStart, to: now)
        async let leanMass = health.bodyMeasurements(.leanBodyMass, from: bodyStart, to: now)

        let (energyDays, stepsByDay, weightSamples, fatSamples, leanSamples) =
            try await (energy, steps, weights, bodyFat, leanMass)

        // Schlaf ist Zusatzinfo: fehlt die Berechtigung, bleibt der Rest trotzdem nutzbar.
        let sleepStart = today.adding(days: -sleepHistoryDays, calendar: calendar).startDate(in: calendar)
        let sleepSegments = (try? await health.sleepSegments(from: sleepStart, to: now)) ?? []
        let heartSummary = (try? await health.heartSummary(today: today, days: 35, calendar: calendar)) ?? HeartSummary()
        // Cardio Load: heute minutengenau, die 7 Tage davor in 5-Minuten-Schritten (zwei kleine statt einer großen Abfrage).
        let todayStart = today.startDate(in: calendar)
        let loadStart = today.adding(days: -7, calendar: calendar).startDate(in: calendar)
        async let todayPulse = health.heartRateSamples(from: todayStart, to: now)
        async let earlierPulse = health.heartRateSamples(from: loadStart, to: todayStart)
        let todayPulseSamples = (try? await todayPulse) ?? []
        let pulseSamples = ((try? await earlierPulse) ?? []) + todayPulseSamples
        // Fehlt der Tagesschnitt aus der Einzelabfrage, aus dem Verlauf rechnen.
        var heart = heartSummary
        if heart.todayAverage == nil, !todayPulseSamples.isEmpty {
            let values = todayPulseSamples.map(\.value)
            heart = HeartSummary(
                restingByDay: heart.restingByDay, hrvByDay: heart.hrvByDay,
                todayMin: values.min(), todayAverage: values.reduce(0, +) / Double(values.count), todayMax: values.max(),
                lastWorkoutAverage: heart.lastWorkoutAverage, todayHourly: heart.todayHourly
            )
        }
        let age = profile.age(in: today.year)
        let resting = heart.latestResting?.bpm ?? heart.todayMin.map { min($0, 70) } ?? 60
        var samplesByDay: [DayKey: [MeasuredValue]] = [:]
        for sample in pulseSamples { samplesByDay[DayKey(sample.date, calendar: calendar), default: []].append(sample) }
        func load(_ day: DayKey) -> Double? {
            guard let samples = samplesByDay[day], !samples.isEmpty else { return nil }
            return CardioLoad.trimp(samples: samples, restingHR: resting, maxHR: CardioLoad.maxHeartRate(ageYears: age), sex: profile.sex)
        }
        let cardioLoadToday = load(today)
        let todaySamples = samplesByDay[today] ?? []
        let pastLoads = (1...7).compactMap { load(today.adding(days: -$0, calendar: calendar)) }
        let cardioLoadAverage7 = pastLoads.isEmpty ? nil : pastLoads.reduce(0, +) / Double(pastLoads.count)

        let sleepNights = SleepAnalysis.nights(from: sleepSegments, calendar: calendar)
        let sleepEvaluation = SleepAnalysis.evaluate(
            nights: sleepNights, ageYears: profile.age(in: today.year), segments: sleepSegments, calendar: calendar
        )

        let dailyWeights = TrendCalculator.firstMeasurementPerDay(weightSamples, calendar: calendar)
        let dailyFat = TrendCalculator.firstMeasurementPerDay(fatSamples, calendar: calendar)
        let weightTrend = TrendCalculator.exponentialTrend(daily: dailyWeights, through: today, calendar: calendar)
        let fatTrend = TrendCalculator.exponentialTrend(daily: dailyFat, through: today, calendar: calendar)

        // Magermasse: bevorzugt aus Gewicht × (1 − KF), sonst direkt gemessene Magermasse.
        var leanDaily = TrendCalculator.leanMass(weights: dailyWeights, bodyFatFractions: dailyFat)
        if leanDaily.isEmpty {
            leanDaily = TrendCalculator.firstMeasurementPerDay(leanSamples, calendar: calendar)
        }
        let leanTrend = TrendCalculator.exponentialTrend(daily: leanDaily, through: today, calendar: calendar)

        // Adaptiver TDEE: Zufuhr (SwiftData) + Gewicht (Apple Health) + Energiedichte nach Forbes/Hall.
        var calibration: Calibration?
        var density: EnergyDensity.Estimate?
        if let currentWeight = weightTrend.last?.trend {
            let age = profile.age(in: today.year)
            let estimate = EnergyDensity.estimate(
                weightKg: currentWeight, bodyFatFraction: fatTrend.last?.trend,
                heightCm: profile.heightCm, ageYears: age, sex: profile.sex
            )
            density = estimate
            let bmr = BMRFormula.mifflinStJeor(weightKg: currentWeight, heightCm: profile.heightCm, ageYears: age, sex: profile.sex)
            let pastIntake = local.intake.filter { $0.day < today }
            calibration = CalibrationCalculator.calibrate(
                CalibrationCalculator.Input(
                    today: today,
                    historyStart: energyStart,
                    intake: pastIntake,
                    energy: energyDays,
                    weights: dailyWeights,
                    energyDensityKcalPerKg: estimate.kcalPerKg,
                    formulaTDEEKcal: bmr * ActivityFactor.forTrainingDays(profile.trainingDaysPerWeek),
                    minimumWearableDayKcal: bmr * StartTDEE.minimumFractionOfBMR
                ),
                calendar: calendar
            )
        }

        // Wochenbudget: Zufuhr der vergangenen Tage dieser Woche.
        var weekIntake: [DayKey: DailyIntakeRecord]?
        if local.weeklyBudget {
            let weekStart = WeeklyBudget.weekStart(of: today, calendar: calendar)
            weekIntake = Dictionary(
                local.intake.filter { $0.day >= weekStart && $0.day < today }.map { ($0.day, $0) },
                uniquingKeysWith: { first, _ in first }
            )
        }

        // Gegessenes von heute wird in der View aus SwiftData eingesetzt (siehe `withIntake`).
        let input = DailyBalanceInput(
            profile: profile,
            today: today,
            energy: energyDays,
            weightTrend: weightTrend,
            leanMassKg: leanTrend.last?.trend,
            calibration: calibration,
            weekIntake: weekIntake,
            plannedExtras: local.plannedExtras,
            trainingWeekdays: local.trainingWeekdays
        )
        let balance = DailyBalanceCalculator.compute(input, calendar: calendar)

        return TodaySnapshot(
            balance: balance,
            balanceInput: input,
            stepsToday: stepsByDay[today],
            stepsYesterday: stepsByDay[today.adding(days: -1, calendar: calendar)],
            latestWeight: weightSamples.last,
            latestBodyFat: fatSamples.last,
            weightTrend: Array(weightTrend.suffix(chartDays)),
            weightChange7Days: TrendCalculator.change(of: weightTrend, overDays: 7),
            bodyFatTrend: fatTrend.last?.trend,
            leanMassTrend: leanTrend.last?.trend,
            energyDensity: density,
            calibration: calibration,
            sleepNights: sleepNights,
            sleepEvaluation: sleepEvaluation,
            heart: heart,
            cardioLoadToday: cardioLoadToday,
            cardioLoadAverage7: cardioLoadAverage7,
            pulseMinutesToday: todaySamples.count,
            pulseCurveToday: PulseCurve.bins(todaySamples),
            lastPulseDate: pulseSamples.map(\.date).max(),
            activityGoalKcal: ActivityGoal.goal(manual: local.manualActivityGoal, energy: energyDays, today: today, calendar: calendar)
                .map { local.manualActivityGoal == nil ? $0 * balance.wearableCorrectionFactor : $0 },
            activityGoalIsAutomatic: local.manualActivityGoal == nil,
            loadedAt: now
        )
    }
}
