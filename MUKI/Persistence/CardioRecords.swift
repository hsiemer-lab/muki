import Foundation
import MUKICore
import SwiftData

/// Eine Ausdauer-Einheit (Laufen, Crosstrainer …), von MUKI aufgezeichnet.
@Model
final class CardioSession {
    var id: UUID = UUID()
    var activityRaw: String = CardioActivity.running.rawValue
    var intensityRaw: String = CardioIntensity.moderate.rawValue
    var startedAt: Date = Date.now
    var endedAt: Date?
    /// Bewegungszeit ohne Pausen.
    var movingSeconds: Double = 0
    var distanceMeters: Double = 0
    var elevationGainMeters: Double = 0
    var usesRoute: Bool = false
    /// Strecke als JSON (`[[RoutePoint]]`, ein Abschnitt je Pause).
    @Attribute(.externalStorage) var routeData: Data?
    /// MET-Schätzung, falls kein Tracker-Workout verknüpft ist.
    var estimatedKcal: Double = 0
    var note: String = ""

    var linkedHKWorkoutUUID: UUID?
    var linkedKcal: Double?
    var linkedAverageHeartRate: Double?
    var linkedSourceName: String?
    var exportedHKWorkoutUUID: UUID?

    init(activity: CardioActivity, intensity: CardioIntensity = .moderate, usesRoute: Bool, startedAt: Date = .now) {
        self.activityRaw = activity.rawValue
        self.intensityRaw = intensity.rawValue
        self.usesRoute = usesRoute
        self.startedAt = startedAt
    }

    var activity: CardioActivity { CardioActivity(rawValue: activityRaw) ?? .other }
    var intensity: CardioIntensity { CardioIntensity(rawValue: intensityRaw) ?? .moderate }
    var isRunning: Bool { endedAt == nil }
    var isHandledInHealth: Bool { linkedHKWorkoutUUID != nil || exportedHKWorkoutUUID != nil }
    /// Tracker-Wert, sonst Schätzung.
    var kcal: Double { linkedKcal ?? estimatedKcal }

    var route: [[RoutePoint]] {
        get { routeData.flatMap { try? JSONDecoder().decode([[RoutePoint]].self, from: $0) } ?? [] }
        set { routeData = try? JSONEncoder().encode(newValue) }
    }
}
