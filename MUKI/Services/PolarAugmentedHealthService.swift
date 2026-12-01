import Foundation
import MUKICore

/// Apple Health plus Polar AccessLink: reicht alles an Apple Health durch und ergänzt Herzwerte aus Polar,
/// wo Apple Health nichts hat (Tagespuls, Ruhepuls und HRV aus Nightly Recharge, Atemfrequenz).
/// Ohne Polar-Verbindung verhält es sich genau wie Apple Health.
struct PolarAugmentedHealthService: HealthService {
    let base: any HealthService
    let polar: PolarAccessLinkService

    var isAvailable: Bool { base.isAvailable }

    func requestAuthorization() async throws { try await base.requestAuthorization() }

    func dailyEnergy(from: DayKey, to: DayKey, calendar: Calendar) async throws -> [DailyEnergy] {
        try await base.dailyEnergy(from: from, to: to, calendar: calendar)
    }

    func sourceDiagnostics(from: Date, to: Date) async -> [SourceDiagnostic] {
        await base.sourceDiagnostics(from: from, to: to)
    }

    func dailySteps(from: DayKey, to: DayKey, calendar: Calendar) async throws -> [DayKey: Double] {
        try await base.dailySteps(from: from, to: to, calendar: calendar)
    }

    func bodyMeasurements(_ metric: BodyMetric, from: Date, to: Date) async throws -> [MeasuredValue] {
        try await base.bodyMeasurements(metric, from: from, to: to)
    }

    func heartSummary(today: DayKey, days: Int, calendar: Calendar) async throws -> HeartSummary {
        var summary = try await base.heartSummary(today: today, days: days, calendar: calendar)
        guard await isConnected else { return summary }
        // Puls heute: aus dem zusammengeführten Verlauf.
        let start = today.startDate(in: calendar)
        let merged = try await heartRateSamples(from: start, to: min(Date.now, today.endDate(in: calendar)))
        if !merged.isEmpty {
            let values = merged.map(\.value)
            summary.todayMin = values.min()
            summary.todayAverage = values.reduce(0, +) / Double(values.count)
            summary.todayMax = values.max()
            summary.todayHourly = PolarAccessLink.hourly(merged, calendar: calendar)
        }
        // Nachtwerte nur ergänzen, wo Apple Health nichts hat; HRV nur, wenn Apple Health gar keine hat (SDNN ≠ RMSSD).
        let nights = await polar.nightlyRecharge()
        summary.restingByDay = PolarAccessLink.fill(summary.restingByDay, with: PolarAccessLink.nightlyByDay(nights, \.heartRateAverage))
        if summary.hrvByDay.isEmpty {
            summary.hrvByDay = PolarAccessLink.nightlyByDay(nights, \.hrvAverage)
            summary.hrvIsRMSSD = !summary.hrvByDay.isEmpty
        }
        return summary
    }

    func heartHealth(from: Date, to: Date, calendar: Calendar) async throws -> HeartHealthData {
        var data = try await base.heartHealth(from: from, to: to, calendar: calendar)
        guard await isConnected else { return data }
        let nights = await polar.nightlyRecharge()
        data.restingByDay = PolarAccessLink.fill(data.restingByDay, with: PolarAccessLink.nightlyByDay(nights, \.heartRateAverage))
        data.respiratoryByDay = PolarAccessLink.fill(data.respiratoryByDay, with: PolarAccessLink.nightlyByDay(nights, \.breathingRateAverage))
        if data.hrvByDay.isEmpty {
            data.hrvByDay = PolarAccessLink.nightlyByDay(nights, \.hrvAverage)
            data.hrvIsRMSSD = !data.hrvByDay.isEmpty
        }
        return data
    }

    func heartRateSamples(from: Date, to: Date) async throws -> [MeasuredValue] {
        let health = (try? await base.heartRateSamples(from: from, to: to)) ?? []
        guard await isConnected else { return health }
        let polarSamples = await polar.heartRate(from: from, to: to, calendar: .current)
        return PolarAccessLink.merge(health: health, polar: polarSamples)
    }

    func sleepSegments(from: Date, to: Date) async throws -> [SleepSegment] {
        try await base.sleepSegments(from: from, to: to)
    }

    func workouts(from: Date, to: Date) async throws -> [ExternalWorkout] {
        try await base.workouts(from: from, to: to)
    }

    func saveFood(_ sample: FoodHealthSample) async throws -> [UUID] { try await base.saveFood(sample) }

    func deleteFoodSamples(_ uuids: [UUID]) async throws { try await base.deleteFoodSamples(uuids) }

    func saveStrengthWorkout(start: Date, end: Date, sessionID: UUID) async throws -> UUID {
        try await base.saveStrengthWorkout(start: start, end: end, sessionID: sessionID)
    }

    func saveCardioWorkout(_ workout: CardioWorkoutSample) async throws -> UUID {
        try await base.saveCardioWorkout(workout)
    }

    /// Änderungen aus Apple Health und Verbinden/Trennen von Polar.
    func changes() -> AsyncStream<Void> {
        let upstream = base.changes()
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let health = Task {
                for await _ in upstream { continuation.yield(()) }
            }
            let polarChanges = Task {
                for await _ in NotificationCenter.default.notifications(named: PolarSettings.didChange) { continuation.yield(()) }
            }
            continuation.onTermination = { _ in
                health.cancel()
                polarChanges.cancel()
            }
        }
    }

    private var isConnected: Bool {
        get async { await MainActor.run { PolarSettings.isConnected } }
    }
}
