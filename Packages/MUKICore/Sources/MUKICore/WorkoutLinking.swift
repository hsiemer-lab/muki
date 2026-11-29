import Foundation

/// Ein Workout aus Apple Health (z. B. von Polar), reduziert auf das, was die Verknüpfung braucht.
public struct ExternalWorkout: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let start: Date
    public let end: Date
    /// Aktiver Verbrauch laut Gerät.
    public let activeKcal: Double?
    public let averageHeartRate: Double?
    /// Name der Quelle (z. B. „Polar Flow“).
    public let sourceName: String
    /// `true`, wenn das Workout von MUKI selbst geschrieben wurde.
    public let isFromThisApp: Bool

    public init(
        id: UUID, start: Date, end: Date, activeKcal: Double? = nil, averageHeartRate: Double? = nil,
        sourceName: String, isFromThisApp: Bool = false
    ) {
        self.id = id
        self.start = start
        self.end = end
        self.activeKcal = activeKcal
        self.averageHeartRate = averageHeartRate
        self.sourceName = sourceName
        self.isFromThisApp = isFromThisApp
    }

    public var duration: TimeInterval { end.timeIntervalSince(start) }
}

/// Verknüpft ein MUKI-Trainingsprotokoll mit einem Workout aus Apple Health.
///
/// Regel: Die zeitliche Überschneidung muss mindestens 50 % der **kürzeren** der beiden Dauern betragen.
/// So passt es auch, wenn die Polar-Aufzeichnung etwas später startet oder früher endet als das Protokoll.
/// Workouts unter 5 Minuten werden ignoriert (z. B. versehentlich gestartete Aufzeichnungen).
/// Bei mehreren Kandidaten gewinnt die größte Überschneidung.
public enum WorkoutMatcher {
    public static let minimumOverlapFraction = 0.5
    public static let minimumWorkoutDuration: TimeInterval = 5 * 60

    public static func overlap(_ a: DateInterval, _ b: DateInterval) -> TimeInterval {
        a.intersection(with: b)?.duration ?? 0
    }

    public static func overlapFraction(log: DateInterval, workout: DateInterval) -> Double {
        let shorter = min(log.duration, workout.duration)
        guard shorter > 0 else { return 0 }
        return overlap(log, workout) / shorter
    }

    public static func bestMatch(logStart: Date, logEnd: Date, candidates: [ExternalWorkout]) -> ExternalWorkout? {
        guard logEnd > logStart else { return nil }
        let log = DateInterval(start: logStart, end: logEnd)
        return candidates
            .filter { !$0.isFromThisApp && $0.duration >= minimumWorkoutDuration }
            .map { ($0, overlapFraction(log: log, workout: DateInterval(start: $0.start, end: $0.end))) }
            .filter { $0.1 >= minimumOverlapFraction }
            .max { lhs, rhs in
                overlap(log, DateInterval(start: lhs.0.start, end: lhs.0.end))
                    < overlap(log, DateInterval(start: rhs.0.start, end: rhs.0.end))
            }?.0
    }
}

/// Ob MUKI ein eigenes Krafttraining nach Apple Health schreiben soll.
///
/// Polar überträgt Workouts oft erst später. Damit keine Duplikate entstehen, wartet MUKI nach
/// Trainingsende eine Frist ab und schreibt nur, wenn bis dahin kein überlappendes Workout existiert.
public enum StrengthWorkoutExport {
    public static let waitAfterEnd: TimeInterval = 2 * 3600

    public enum Decision: Sendable, Equatable {
        /// Einstellung aus oder schon erledigt.
        case nothing
        /// Frist noch nicht abgelaufen.
        case wait(until: Date)
        /// Überlappendes Geräte-Workout gefunden → verknüpfen statt schreiben.
        case link(ExternalWorkout)
        case export
    }

    public static func decide(
        enabled: Bool,
        alreadyHandled: Bool,
        logStart: Date,
        logEnd: Date,
        now: Date,
        candidates: [ExternalWorkout]
    ) -> Decision {
        if let match = WorkoutMatcher.bestMatch(logStart: logStart, logEnd: logEnd, candidates: candidates) {
            return alreadyHandled ? .nothing : .link(match)
        }
        guard enabled, !alreadyHandled else { return .nothing }
        let due = logEnd.addingTimeInterval(waitAfterEnd)
        return now < due ? .wait(until: due) : .export
    }
}
