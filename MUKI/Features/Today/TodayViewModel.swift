import Foundation
import MUKICore
import Observation

/// Alles, was der Heute-Screen anzeigt – fertig berechnet.
struct TodaySnapshot: Sendable {
    let balance: DailyBalance
    let stepsToday: Double?
    let latestWeight: MeasuredValue?
    let latestBodyFat: MeasuredValue?
    /// Gewichtstrend der letzten 30 Tage (für den Mini-Chart).
    let weightTrend: [TrendPoint]
    let weightChange7Days: Double?
    let bodyFatTrend: Double?
    let leanMassTrend: Double?
    let loadedAt: Date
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

        let balance = DailyBalanceCalculator.compute(
            DailyBalanceInput(
                profile: profile,
                today: today,
                energy: energyDays,
                weightTrend: weightTrend,
                leanMassKg: leanTrend.last?.trend,
                eatenKcal: 0,           // Essen erfassen folgt in Phase 2
                eatenProteinGrams: 0
            ),
            calendar: calendar
        )

        return TodaySnapshot(
            balance: balance,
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
