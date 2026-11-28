import Foundation
import MUKICore

/// Körperwerte, die aus Apple Health gelesen werden.
enum BodyMetric: Sendable, CaseIterable {
    /// kg
    case bodyMass
    /// Anteil 0…1
    case bodyFatFraction
    /// kg
    case leanBodyMass
}

enum HealthServiceError: LocalizedError {
    case notAvailable

    var errorDescription: String? {
        switch self {
        case .notAvailable: "Apple Health ist auf diesem Gerät nicht verfügbar."
        }
    }
}

/// Zugriff auf Gesundheitsdaten. Als Protokoll, damit Previews und Tests Mock-Daten nutzen können.
protocol HealthService: Sendable {
    var isAvailable: Bool { get }

    /// Fragt die Leseberechtigungen für Phase 1 an.
    func requestAuthorization() async throws

    /// Grundumsatz + aktiver Verbrauch je Kalendertag im Zeitraum [from, to].
    func dailyEnergy(from: DayKey, to: DayKey, calendar: Calendar) async throws -> [DailyEnergy]

    /// Schritte je Kalendertag im Zeitraum [from, to].
    func dailySteps(from: DayKey, to: DayKey, calendar: Calendar) async throws -> [DayKey: Double]

    /// Alle Messungen eines Körperwerts im Zeitraum, aufsteigend sortiert.
    func bodyMeasurements(_ metric: BodyMetric, from: Date, to: Date) async throws -> [MeasuredValue]

    /// Meldet, wenn neue Daten in Apple Health ankommen (auch verspätete Synchronisierungen).
    func changes() -> AsyncStream<Void>
}
