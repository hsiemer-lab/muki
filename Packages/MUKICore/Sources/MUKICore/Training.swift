import Foundation

// MARK: - Grundtypen

public enum MuscleGroup: String, Codable, Sendable, CaseIterable, Hashable {
    case chest
    case back
    case shoulders
    case biceps
    case triceps
    case forearms
    case abs
    case quads
    case hamstrings
    case glutes
    case calves
}

/// Für die Progression: Unterkörper-Übungen werden in größeren Schritten gesteigert.
public enum BodyRegion: String, Codable, Sendable, CaseIterable, Hashable {
    case upper
    case lower
    /// Rumpf – gesteigert wie Oberkörper.
    case core

    public var defaultIncrementKg: Double {
        switch self {
        case .upper, .core: 2.5
        case .lower: 5
        }
    }
}

public enum Equipment: String, Codable, Sendable, CaseIterable, Hashable {
    case machine
    case cable
    case barbell
    case dumbbell
    case bodyweight
    case other
}

public struct RepRange: Sendable, Equatable, Codable, Hashable {
    public let lower: Int
    public let upper: Int

    public init(_ lower: Int, _ upper: Int) {
        self.lower = min(lower, upper)
        self.upper = max(lower, upper)
    }
}

/// Ein ausgeführter Satz. Bei Körpergewichtsübungen ist `weightKg` das Zusatzgewicht.
public struct PerformedSet: Sendable, Equatable {
    public let weightKg: Double
    public let reps: Int
    /// Wiederholungen im Tank (optional).
    public let rir: Int?
    public let completed: Bool

    public init(weightKg: Double, reps: Int, rir: Int? = nil, completed: Bool = true) {
        self.weightKg = weightKg
        self.reps = reps
        self.rir = rir
        self.completed = completed
    }
}

/// Alle Sätze einer Übung in einer Trainingseinheit.
public struct ExercisePerformance: Sendable, Equatable {
    public let date: Date
    public let sets: [PerformedSet]

    public init(date: Date, sets: [PerformedSet]) {
        self.date = date
        self.sets = sets
    }

    public var completedSets: [PerformedSet] { sets.filter { $0.completed && $0.reps > 0 } }

    /// Schwerstes Gewicht unter den erledigten Sätzen.
    public var topWeightKg: Double? { completedSets.map(\.weightKg).max() }

    /// Leistung für den Vergleich zwischen Einheiten: zuerst Gewicht, dann Wiederholungen mit diesem Gewicht.
    public var score: PerformanceScore? {
        guard let top = topWeightKg else { return nil }
        let reps = completedSets.filter { $0.weightKg == top }.map(\.reps).reduce(0, +)
        return PerformanceScore(weightKg: top, repsAtWeight: reps)
    }
}

public struct PerformanceScore: Sendable, Equatable, Comparable {
    public let weightKg: Double
    public let repsAtWeight: Int

    public static func < (lhs: PerformanceScore, rhs: PerformanceScore) -> Bool {
        (lhs.weightKg, lhs.repsAtWeight) < (rhs.weightKg, rhs.repsAtWeight)
    }
}

// MARK: - 1RM

public enum OneRepMax {
    /// Epley: 1RM = Gewicht × (1 + Wdh. / 30). Bei 1 Wdh. das Gewicht selbst.
    /// Über ca. 12 Wdh. wird die Schätzung ungenau.
    public static func epley(weightKg: Double, reps: Int) -> Double? {
        guard reps > 0, weightKg > 0 else { return nil }
        if reps == 1 { return weightKg }
        return weightKg * (1 + Double(reps) / 30)
    }

    public static let reliableRepLimit = 12

    /// Bestes geschätztes 1RM aus einer Liste von Sätzen.
    public static func best(of sets: [PerformedSet]) -> Double? {
        sets.filter(\.completed).compactMap { epley(weightKg: $0.weightKg, reps: $0.reps) }.max()
    }
}

// MARK: - Progression (Double Progression)

public struct ProgressionSuggestion: Sendable, Equatable {
    public enum Reason: Sendable, Equatable {
        /// Noch keine frühere Einheit.
        case firstTime
        /// Alle Sätze am oberen Ende → Gewicht steigern.
        case increase(previousKg: Double, incrementKg: Double)
        /// Gewicht halten, Wiederholungen steigern.
        case keepWeight(missingSets: Int)
    }

    /// Vorschlag für das Arbeitsgewicht; `nil` ohne frühere Einheit.
    public let weightKg: Double?
    /// Ziel-Wiederholungen pro Satz.
    public let targetReps: Int
    public let reason: Reason
    /// Seit wie vielen Einheiten keine Steigerung (0 = zuletzt gesteigert).
    public let sessionsWithoutProgress: Int
    public let isStalled: Bool
}

/// Double Progression: Erst die Wiederholungen bis zum oberen Ende des Bereichs steigern,
/// dann das Gewicht erhöhen (Oberkörper +2,5 kg, Unterkörper +5 kg) und wieder unten im Bereich beginnen.
public enum ProgressionAdvisor {
    /// Nach so vielen Einheiten ohne Steigerung → Hinweis „Stillstand“.
    public static let stallThreshold = 3

    /// - Parameter history: frühere Einheiten dieser Übung, beliebig sortiert.
    public static func suggest(
        history: [ExercisePerformance],
        repRange: RepRange,
        targetSets: Int,
        incrementKg: Double
    ) -> ProgressionSuggestion {
        let sessions = history.filter { $0.score != nil }.sorted { $0.date < $1.date }
        let stall = sessionsWithoutProgress(sessions)
        guard let last = sessions.last, let top = last.topWeightKg else {
            return ProgressionSuggestion(
                weightKg: nil, targetReps: repRange.lower, reason: .firstTime,
                sessionsWithoutProgress: 0, isStalled: false
            )
        }
        let working = last.completedSets.filter { $0.weightKg == top }
        let atTop = working.filter { $0.reps >= repRange.upper }.count
        let required = max(targetSets, 1)
        if working.count >= required && atTop >= required {
            return ProgressionSuggestion(
                weightKg: top + incrementKg, targetReps: repRange.lower,
                reason: .increase(previousKg: top, incrementKg: incrementKg),
                sessionsWithoutProgress: stall, isStalled: stall >= stallThreshold
            )
        }
        let bestReps = working.map(\.reps).max() ?? repRange.lower
        return ProgressionSuggestion(
            weightKg: top,
            targetReps: min(max(bestReps + 1, repRange.lower), repRange.upper),
            reason: .keepWeight(missingSets: required - min(atTop, required)),
            sessionsWithoutProgress: stall,
            isStalled: stall >= stallThreshold
        )
    }

    /// Anzahl der letzten Einheiten in Folge, die die bisherige Bestleistung nicht übertroffen haben.
    /// Die allererste Einheit zählt als Fortschritt.
    public static func sessionsWithoutProgress(_ chronological: [ExercisePerformance]) -> Int {
        var best: PerformanceScore?
        var streak = 0
        for session in chronological {
            guard let score = session.score else { continue }
            if let current = best, score <= current {
                streak += 1
            } else {
                best = score
                streak = 0
            }
        }
        return streak
    }
}

// MARK: - Bestleistungen

public struct PersonalRecords: Sendable, Equatable {
    public struct Record: Sendable, Equatable {
        public let value: Double
        public let weightKg: Double
        public let reps: Int
        public let date: Date
    }

    public let bestEstimatedOneRepMax: Record?
    public let heaviestWeight: Record?
    /// Höchstes Volumen (kg × Wdh.) einer Einheit.
    public let bestSessionVolume: Record?

    public static func compute(_ sessions: [ExercisePerformance]) -> PersonalRecords {
        var oneRM: Record?
        var heaviest: Record?
        var volume: Record?
        for session in sessions.sorted(by: { $0.date < $1.date }) {
            for set in session.completedSets {
                if let estimate = OneRepMax.epley(weightKg: set.weightKg, reps: set.reps),
                   estimate > (oneRM?.value ?? 0) {
                    oneRM = Record(value: estimate, weightKg: set.weightKg, reps: set.reps, date: session.date)
                }
                if set.weightKg > (heaviest?.value ?? -1) {
                    heaviest = Record(value: set.weightKg, weightKg: set.weightKg, reps: set.reps, date: session.date)
                }
            }
            let sessionVolume = TrainingVolume.tonnage(session.completedSets)
            if sessionVolume > (volume?.value ?? 0) {
                volume = Record(value: sessionVolume, weightKg: 0, reps: 0, date: session.date)
            }
        }
        return PersonalRecords(bestEstimatedOneRepMax: oneRM, heaviestWeight: heaviest, bestSessionVolume: volume)
    }

    /// Ob ein Satz eine neue Bestleistung (geschätztes 1RM) gegenüber der Historie wäre.
    public static func isNewBest(_ set: PerformedSet, comparedTo history: [ExercisePerformance]) -> Bool {
        guard set.completed, let estimate = OneRepMax.epley(weightKg: set.weightKg, reps: set.reps) else { return false }
        guard let best = compute(history).bestEstimatedOneRepMax else { return false }
        return estimate > best.value + 0.01
    }
}

// MARK: - Volumen

/// Ein erledigter Satz mit Muskelzuordnung – für Wochenauswertungen.
public struct MuscleSet: Sendable, Equatable {
    public let date: Date
    public let primary: MuscleGroup
    public let secondary: [MuscleGroup]
    public let weightKg: Double
    public let reps: Int

    public init(date: Date, primary: MuscleGroup, secondary: [MuscleGroup] = [], weightKg: Double, reps: Int) {
        self.date = date
        self.primary = primary
        self.secondary = secondary
        self.weightKg = weightKg
        self.reps = reps
    }
}

public enum TrainingVolume {
    /// Ein Satz zählt für den Hauptmuskel voll, für Hilfsmuskeln halb
    /// (übliche Zählweise für „harte Sätze pro Muskel und Woche“).
    public static let secondaryWeight = 0.5

    /// Summe kg × Wdh. (bei Körpergewichtsübungen nur das Zusatzgewicht).
    public static func tonnage(_ sets: [PerformedSet]) -> Double {
        sets.filter(\.completed).reduce(0) { $0 + $1.weightKg * Double($1.reps) }
    }

    /// Sätze pro Muskelgruppe im Zeitraum [start, end).
    public static func setsPerMuscle(_ sets: [MuscleSet], from start: Date, to end: Date) -> [MuscleGroup: Double] {
        var result: [MuscleGroup: Double] = [:]
        for set in sets where set.date >= start && set.date < end && set.reps > 0 {
            result[set.primary, default: 0] += 1
            for muscle in Set(set.secondary) where muscle != set.primary {
                result[muscle, default: 0] += secondaryWeight
            }
        }
        return result
    }

    /// Beginn der Woche (Montag 00:00) für ein Datum.
    public static func weekStart(for date: Date, calendar: Calendar) -> Date {
        var monday = calendar
        monday.firstWeekday = 2
        return monday.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
    }
}

// MARK: - Supersätze & Reihenfolge

/// Eine Übung im Plan mit Satzzahl und optionaler Supersatz-Gruppe.
public struct PlannedSlot: Sendable, Equatable {
    public let sets: Int
    /// Aufeinanderfolgende Übungen mit derselben Gruppe bilden einen Supersatz.
    public let supersetGroup: Int?

    public init(sets: Int, supersetGroup: Int? = nil) {
        self.sets = sets
        self.supersetGroup = supersetGroup
    }
}

public struct SetStep: Sendable, Equatable {
    public let exerciseIndex: Int
    public let setIndex: Int
    /// Nach diesem Satz folgt eine Pause (im Supersatz erst nach der Runde).
    public let restAfter: Bool
}

public enum WorkoutSequencer {
    /// Reihenfolge der Sätze. Ohne Supersatz: alle Sätze einer Übung nacheinander.
    /// Im Supersatz abwechselnd A1, B1, (Pause), A2, B2, (Pause) …
    public static func steps(_ slots: [PlannedSlot]) -> [SetStep] {
        var steps: [SetStep] = []
        var index = 0
        while index < slots.count {
            var end = index + 1
            if let group = slots[index].supersetGroup {
                while end < slots.count, slots[end].supersetGroup == group { end += 1 }
            }
            let block = Array(index..<end)
            let rounds = block.map { slots[$0].sets }.max() ?? 0
            for round in 0..<rounds {
                let active = block.filter { slots[$0].sets > round }
                for (position, exercise) in active.enumerated() {
                    steps.append(SetStep(exerciseIndex: exercise, setIndex: round, restAfter: position == active.count - 1))
                }
            }
            index = end
        }
        if let last = steps.indices.last {
            steps[last] = SetStep(exerciseIndex: steps[last].exerciseIndex, setIndex: steps[last].setIndex, restAfter: false)
        }
        return steps
    }
}

/// Welcher Plan als Nächstes dran ist (z. B. Ganzkörper A → B → A …).
public enum PlanRotation {
    public static func next<ID: Equatable>(orderedPlans: [ID], lastCompleted: ID?) -> ID? {
        guard !orderedPlans.isEmpty else { return nil }
        guard let lastCompleted, let index = orderedPlans.firstIndex(of: lastCompleted) else { return orderedPlans.first }
        return orderedPlans[(index + 1) % orderedPlans.count]
    }
}

// MARK: - Pausen-Timer

/// Wanduhr-basierter Timer: überlebt App-Wechsel, weil nur Start und Dauer gespeichert werden.
public struct RestTimer: Sendable, Equatable, Codable {
    public var startedAt: Date
    public var duration: TimeInterval

    public init(startedAt: Date, duration: TimeInterval) {
        self.startedAt = startedAt
        self.duration = duration
    }

    public var endsAt: Date { startedAt.addingTimeInterval(duration) }

    public func remaining(at now: Date) -> TimeInterval {
        max(0, endsAt.timeIntervalSince(now))
    }

    public func isFinished(at now: Date) -> Bool { remaining(at: now) <= 0 }

    /// Pause verlängern/verkürzen (z. B. ±15 s), nie unter die bereits vergangene Zeit.
    public func adjusted(by seconds: TimeInterval, now: Date) -> RestTimer {
        let elapsed = max(0, now.timeIntervalSince(startedAt))
        return RestTimer(startedAt: startedAt, duration: max(elapsed, duration + seconds))
    }
}
