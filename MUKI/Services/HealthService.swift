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
    case workoutNotSaved

    var errorDescription: String? {
        switch self {
        case .notAvailable: String(localized: "Apple Health ist auf diesem Gerät nicht verfügbar.")
        case .workoutNotSaved: String(localized: "Das Training konnte nicht in Apple Health gespeichert werden.")
        }
    }
}

/// Eine Zeile der Datenprüfung.
struct SourceDiagnostic: Sendable, Identifiable {
    enum Kind: String, Sendable, CaseIterable {
        case steps, activeEnergy, heartRate, heartRateWeek, sleep
    }

    let kind: Kind
    let source: String
    let count: Int
    /// Summe (Schritte, kcal), Mittel (Puls) bzw. Stunden (Schlaf).
    let value: Double
    let latest: Date?

    var id: String { "\(kind.rawValue)-\(source)" }
}

/// Eine Ausdauer-Einheit für Apple Health.
struct CardioWorkoutSample: Sendable {
    let sessionID: UUID
    let activity: CardioActivity
    let start: Date
    let end: Date
    let distanceMeters: Double
    let route: [[RoutePoint]]
}

/// Eine Mahlzeiten-Position, wie sie nach Apple Health geschrieben wird.
struct FoodHealthSample: Sendable {
    let entryID: UUID
    let date: Date
    let meal: MealType
    let name: String
    let nutrients: Nutrients
}

/// Eine Blutdruckmessung (z. B. Withings-Blutdruckmessgerät).
struct BloodPressureReading: Sendable, Equatable {
    let date: Date
    let systolic: Double
    let diastolic: Double
}

/// Alle Herz-Kreislauf-Werte, die Apple Health liefern kann – je nach Gerät ist vieles leer.
struct HeartHealthData: Sendable {
    var restingByDay: [DayKey: Double] = [:]
    var hrvByDay: [DayKey: Double] = [:]
    /// HRV aus Polar Nightly Recharge (RMSSD) statt Apple Health (SDNN).
    var hrvIsRMSSD = false
    /// Ø Puls beim Gehen (Apple Watch).
    var walkingByDay: [DayKey: Double] = [:]
    /// Atemfrequenz (meist im Schlaf gemessen).
    var respiratoryByDay: [DayKey: Double] = [:]
    /// VO2max / Cardio-Fitness (ml/kg/min).
    var vo2max: [MeasuredValue] = []
    /// Herzfrequenz-Erholung nach 1 Minute (bpm).
    var recovery: [MeasuredValue] = []
    var bloodPressure: [BloodPressureReading] = []
    /// Sauerstoffsättigung als Anteil 0…1.
    var oxygen: [MeasuredValue] = []
    /// Mitteilungen zu unregelmäßigem Herzrhythmus (Apple Watch).
    var irregularRhythmEvents: [Date] = []
}

/// Zugriff auf Gesundheitsdaten. Als Protokoll, damit Previews und Tests Mock-Daten nutzen können.
protocol HealthService: Sendable {
    var isAvailable: Bool { get }

    /// Fragt Lese- und Schreibberechtigungen an. Apple Health fragt nur nach Typen, die noch nicht beantwortet wurden.
    func requestAuthorization() async throws

    /// Grundumsatz + aktiver Verbrauch je Kalendertag im Zeitraum [from, to].
    func dailyEnergy(from: DayKey, to: DayKey, calendar: Calendar) async throws -> [DailyEnergy]

    /// Datenprüfung: Was hat welche Quelle (Polar, Apple Watch, iPhone …) heute geliefert?
    func sourceDiagnostics(from: Date, to: Date) async -> [SourceDiagnostic]

    /// Schritte je Kalendertag im Zeitraum [from, to].
    func dailySteps(from: DayKey, to: DayKey, calendar: Calendar) async throws -> [DayKey: Double]

    /// Alle Messungen eines Körperwerts im Zeitraum, aufsteigend sortiert.
    func bodyMeasurements(_ metric: BodyMetric, from: Date, to: Date) async throws -> [MeasuredValue]

    /// Ruhepuls, HRV (letzte `days` Tage), Puls heute und Ø-Puls des letzten Trainings.
    func heartSummary(today: DayKey, days: Int, calendar: Calendar) async throws -> HeartSummary

    /// Herzgesundheit: alle verfügbaren Herz-Kreislauf-Werte im Zeitraum.
    func heartHealth(from: Date, to: Date, calendar: Calendar) async throws -> HeartHealthData

    /// Einzelne Pulsmessungen mit Zeitpunkt (für Cardio Load), aufsteigend.
    func heartRateSamples(from: Date, to: Date) async throws -> [MeasuredValue]

    /// Schlafabschnitte im Zeitraum (z. B. von Polar), aufsteigend.
    func sleepSegments(from: Date, to: Date) async throws -> [SleepSegment]

    /// Workouts im Zeitraum (z. B. von Polar), inkl. aktivem Verbrauch und Ø-Puls, falls vorhanden.
    func workouts(from: Date, to: Date) async throws -> [ExternalWorkout]

    /// Schreibt Kalorien und Makros eines Eintrags; liefert die UUIDs der erzeugten Samples.
    func saveFood(_ sample: FoodHealthSample) async throws -> [UUID]

    /// Löscht von MUKI geschriebene Ernährungs-Samples.
    func deleteFoodSamples(_ uuids: [UUID]) async throws

    /// Schreibt ein Krafttraining (nur wenn kein Geräte-Workout im selben Zeitraum existiert).
    func saveStrengthWorkout(start: Date, end: Date, sessionID: UUID) async throws -> UUID

    /// Schreibt eine Ausdauer-Einheit mit Strecke (ohne Energie-Samples – die liefert der Tracker, sonst doppelt).
    func saveCardioWorkout(_ workout: CardioWorkoutSample) async throws -> UUID

    /// Meldet, wenn neue Daten in Apple Health ankommen (auch verspätete Synchronisierungen).
    func changes() -> AsyncStream<Void>
}
