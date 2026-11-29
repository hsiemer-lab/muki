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
    let latestWeight: MeasuredValue?
    let latestBodyFat: MeasuredValue?
    /// Gewichtstrend der letzten 30 Tage (für den Mini-Chart).
    let weightTrend: [TrendPoint]
    let weightChange7Days: Double?
    let bodyFatTrend: Double?
    let leanMassTrend: Double?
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

    init(health: any HealthService, calendar: Calendar = .current, now: @escaping @Sendable () -> Date = { .now }) {
        self.health = health
        self.calendar = calendar
        self.now = now
    }

    func load(profile: UserProfile) async {
        if snapshot == nil { state = .loading }
        do {
            snapshot = try await Self.makeSnapshot(profile: profile, health: health, calendar: calendar, now: now())
            state = .loaded
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    /// Lädt neu, sobald Apple Health neue Daten meldet (z. B. verspätete Withings-Synchronisierung).
    func observeHealthChanges(profile: UserProfile) async {
        for await _ in health.changes() {
            await load(profile: profile)
        }
    }

    // MARK: - Berechnung (ohne UI-Zustand, dadurch gut prüfbar)

    nonisolated static func makeSnapshot(
        profile: UserProfile,
        health: any HealthService,
        calendar: Calendar,
        now: Date
    ) async throws -> TodaySnapshot {
        let today = DayKey(now, calendar: calendar)
        let energyStart = today.adding(days: -StartTDEE.windowDays, calendar: calendar)
        let bodyStart = today.adding(days: -bodyHistoryDays, calendar: calendar).startDate(in: calendar)

        async let energy = health.dailyEnergy(from: energyStart, to: today, calendar: calendar)
        async let steps = health.dailySteps(from: today, to: today, calendar: calendar)
        async let weights = health.bodyMeasurements(.bodyMass, from: bodyStart, to: now)
        async let bodyFat = health.bodyMeasurements(.bodyFatFraction, from: bodyStart, to: now)
        async let leanMass = health.bodyMeasurements(.leanBodyMass, from: bodyStart, to: now)

        let (energyDays, stepsByDay, weightSamples, fatSamples, leanSamples) =
            try await (energy, steps, weights, bodyFat, leanMass)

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

        // Gegessenes wird in der View aus SwiftData eingesetzt (siehe `withIntake`).
        let input = DailyBalanceInput(
            profile: profile,
            today: today,
            energy: energyDays,
            weightTrend: weightTrend,
            leanMassKg: leanTrend.last?.trend
        )
        let balance = DailyBalanceCalculator.compute(input, calendar: calendar)

        return TodaySnapshot(
            balance: balance,
            balanceInput: input,
            stepsToday: stepsByDay[today],
            latestWeight: weightSamples.last,
            latestBodyFat: fatSamples.last,
            weightTrend: Array(weightTrend.suffix(chartDays)),
            weightChange7Days: TrendCalculator.change(of: weightTrend, overDays: 7),
            bodyFatTrend: fatTrend.last?.trend,
            leanMassTrend: leanTrend.last?.trend,
            loadedAt: now
        )
    }
}
