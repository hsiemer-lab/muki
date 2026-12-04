import Foundation

/// Sportarten, für die MUKI passende Kraft- und Athletikpläne vorschlägt.
public enum Sport: String, Codable, Sendable, CaseIterable, Hashable {
    case general
    case basketball
    case football
    case golf
    case racket
    case running
    case cycling
    case swimming
    case skiing
    case hiking
}

/// Eine Übung in einem Programm (Schlüssel aus der Übungsbibliothek).
public struct ProgramExercise: Sendable, Equatable {
    public let key: String
    public let sets: Int
    public let reps: RepRange
    public let restSeconds: Int

    public init(_ key: String, _ sets: Int, _ reps: RepRange, rest: Int = 90) {
        self.key = key
        self.sets = sets
        self.reps = reps
        self.restSeconds = rest
    }
}

/// Ein Plan für eine Sportart (A oder B, je 1× pro Woche – zusammen 2 Krafteinheiten).
public struct SportProgram: Sendable, Equatable, Identifiable {
    public let sport: Sport
    /// „A“ oder „B“.
    public let variant: String
    public let exercises: [ProgramExercise]

    public var id: String { "\(sport.rawValue)-\(variant)" }
}

/// Programme nach Studienlage (Begründungen und Quellen: docs/RESEARCH.md §16 und die App-Texte).
///
/// Grundprinzip für alle Sportarten: 2 Krafteinheiten pro Woche zusätzlich zum Sport, schwere
/// Grundübungen (wenige Wiederholungen, lange Pausen) für Kraft und Ökonomie, Sprünge/Würfe für
/// Schnellkraft, dazu verletzungsvorbeugende Übungen mit guter Evidenz (Nordic Hamstring, Copenhagen).
public enum SportPrograms {
    static func r(_ lower: Int, _ upper: Int) -> RepRange { RepRange(lower, upper) }

    public static let all: [SportProgram] = [
        // Allgemeine Fitness / Muskelaufbau: ≥ 10 Sätze pro Muskel und Woche, jeder Muskel 2×.
        SportProgram(sport: .general, variant: "A", exercises: [
            .init("leg_press", 3, r(8, 12)), .init("chest_press_machine", 3, r(8, 12)), .init("lat_pulldown", 3, r(8, 12)),
            .init("leg_curl_seated", 3, r(10, 15)), .init("shoulder_press_machine", 2, r(8, 12)), .init("ab_crunch_machine", 2, r(10, 15)),
        ]),
        SportProgram(sport: .general, variant: "B", exercises: [
            .init("leg_extension", 3, r(10, 15)), .init("romanian_deadlift", 3, r(8, 12)), .init("seated_row_machine", 3, r(8, 12)),
            .init("incline_db_press", 3, r(8, 12)), .init("lateral_raise", 2, r(12, 15), rest: 60), .init("triceps_pushdown", 2, r(10, 15), rest: 60),
            .init("biceps_curl_db", 2, r(10, 15), rest: 60),
        ]),
        // Basketball: Sprungkraft (Plyometrie), Beinkraft, Landestabilität, Oberschenkelschutz.
        SportProgram(sport: .basketball, variant: "A", exercises: [
            .init("cmj", 3, r(4, 6)), .init("squat", 4, r(4, 6), rest: 180), .init("romanian_deadlift", 3, r(6, 8), rest: 120),
            .init("nordic_curl", 3, r(4, 6), rest: 120), .init("db_shoulder_press", 3, r(6, 8), rest: 120), .init("calf_raise_single", 3, r(10, 15), rest: 60),
        ]),
        SportProgram(sport: .basketball, variant: "B", exercises: [
            .init("box_jump", 3, r(4, 6)), .init("bulgarian_split_squat", 3, r(6, 8), rest: 120), .init("single_leg_rdl", 3, r(8, 10)),
            .init("lateral_bound", 3, r(5, 6)), .init("lat_pulldown", 3, r(6, 8), rest: 120), .init("pallof_press", 2, r(10, 12), rest: 60),
        ]),
        // Fußball: Verletzungsprävention mit starker Evidenz + Schnellkraft.
        SportProgram(sport: .football, variant: "A", exercises: [
            .init("nordic_curl", 3, r(4, 6), rest: 120), .init("copenhagen", 3, r(6, 10)), .init("squat", 3, r(4, 6), rest: 180),
            .init("cmj", 3, r(4, 6)), .init("single_leg_rdl", 3, r(8, 10)), .init("pallof_press", 2, r(10, 12), rest: 60),
        ]),
        SportProgram(sport: .football, variant: "B", exercises: [
            .init("lateral_bound", 3, r(5, 6)), .init("bulgarian_split_squat", 3, r(6, 8), rest: 120), .init("hip_thrust", 3, r(6, 8), rest: 120),
            .init("nordic_curl", 2, r(4, 6), rest: 120), .init("calf_raise_single", 3, r(10, 15), rest: 60), .init("lat_pulldown", 2, r(8, 10)),
        ]),
        // Golf: Schlägerkopf-Geschwindigkeit über Kraft, Rotationskraft und Beinarbeit.
        SportProgram(sport: .golf, variant: "A", exercises: [
            .init("deadlift", 3, r(4, 6), rest: 180), .init("leg_press", 3, r(6, 8), rest: 120), .init("db_row", 3, r(8, 10)),
            .init("pallof_press", 3, r(10, 12), rest: 60), .init("single_leg_rdl", 2, r(8, 10)), .init("external_rotation", 2, r(12, 15), rest: 60),
        ]),
        SportProgram(sport: .golf, variant: "B", exercises: [
            .init("med_ball_rot_throw", 4, r(4, 6)), .init("cable_woodchop", 3, r(8, 10)), .init("cmj", 3, r(4, 6)),
            .init("bulgarian_split_squat", 3, r(6, 8), rest: 120), .init("push_up", 3, r(8, 12)), .init("face_pull", 2, r(12, 15), rest: 60),
        ]),
        // Tennis / Padel: Rotationskraft, schnelle Seitwärtsbewegung, Schultergesundheit.
        SportProgram(sport: .racket, variant: "A", exercises: [
            .init("med_ball_rot_throw", 4, r(4, 6)), .init("goblet_squat", 3, r(6, 8), rest: 120), .init("external_rotation", 3, r(12, 15), rest: 60),
            .init("db_row", 3, r(8, 10)), .init("lateral_bound", 3, r(5, 6)), .init("pallof_press", 2, r(10, 12), rest: 60),
        ]),
        SportProgram(sport: .racket, variant: "B", exercises: [
            .init("cable_woodchop", 3, r(8, 10)), .init("bulgarian_split_squat", 3, r(6, 8), rest: 120), .init("face_pull", 3, r(12, 15), rest: 60),
            .init("single_leg_rdl", 3, r(8, 10)), .init("push_up", 3, r(8, 12)), .init("calf_raise_single", 2, r(10, 15), rest: 60),
        ]),
        // Laufen: schwere Kraft + Sprünge verbessern die Laufökonomie; Waden für die Belastbarkeit.
        SportProgram(sport: .running, variant: "A", exercises: [
            .init("squat", 4, r(4, 6), rest: 180), .init("romanian_deadlift", 3, r(5, 6), rest: 150), .init("calf_raise_single", 3, r(8, 12), rest: 60),
            .init("step_up", 3, r(6, 8)), .init("cmj", 3, r(4, 6)), .init("pallof_press", 2, r(10, 12), rest: 60),
        ]),
        SportProgram(sport: .running, variant: "B", exercises: [
            .init("deadlift", 3, r(4, 6), rest: 180), .init("bulgarian_split_squat", 3, r(6, 8), rest: 120), .init("box_jump", 3, r(4, 6)),
            .init("nordic_curl", 2, r(4, 6), rest: 120), .init("calf_raise", 3, r(6, 10), rest: 90), .init("hip_thrust", 3, r(6, 8), rest: 120),
        ]),
        // Radfahren: schweres Beintraining verbessert Ökonomie und Leistung.
        SportProgram(sport: .cycling, variant: "A", exercises: [
            .init("squat", 4, r(4, 6), rest: 180), .init("leg_press", 3, r(5, 6), rest: 150), .init("romanian_deadlift", 3, r(6, 8), rest: 120),
            .init("step_up", 3, r(6, 8)), .init("db_row", 2, r(8, 10)), .init("pallof_press", 2, r(10, 12), rest: 60),
        ]),
        SportProgram(sport: .cycling, variant: "B", exercises: [
            .init("deadlift", 3, r(4, 6), rest: 180), .init("bulgarian_split_squat", 3, r(6, 8), rest: 120), .init("hip_thrust", 3, r(6, 8), rest: 120),
            .init("back_extension", 2, r(10, 12), rest: 60), .init("lat_pulldown", 2, r(8, 10)), .init("calf_raise", 2, r(8, 12), rest: 60),
        ]),
        // Schwimmen: Zugkraft, Start/Wende-Schnellkraft, Schultergesundheit.
        SportProgram(sport: .swimming, variant: "A", exercises: [
            .init("lat_pulldown", 4, r(6, 8), rest: 120), .init("db_shoulder_press", 3, r(6, 8), rest: 120), .init("external_rotation", 3, r(12, 15), rest: 60),
            .init("squat", 3, r(4, 6), rest: 180), .init("cmj", 3, r(4, 6)), .init("pallof_press", 2, r(10, 12), rest: 60),
        ]),
        SportProgram(sport: .swimming, variant: "B", exercises: [
            .init("pull_up", 3, r(4, 8), rest: 150), .init("cable_row", 3, r(8, 10)), .init("face_pull", 3, r(12, 15), rest: 60),
            .init("push_up", 3, r(8, 12)), .init("box_jump", 3, r(4, 6)), .init("single_leg_rdl", 2, r(8, 10)),
        ]),
        // Ski alpin: exzentrische Beinkraft, einbeinige Stabilität, Seitwärts-Sprünge.
        SportProgram(sport: .skiing, variant: "A", exercises: [
            .init("squat", 4, r(5, 6), rest: 180), .init("bulgarian_split_squat", 3, r(6, 8), rest: 120), .init("lateral_bound", 3, r(5, 6)),
            .init("single_leg_rdl", 3, r(8, 10)), .init("nordic_curl", 2, r(4, 6), rest: 120), .init("pallof_press", 2, r(10, 12), rest: 60),
        ]),
        SportProgram(sport: .skiing, variant: "B", exercises: [
            .init("step_up", 3, r(6, 8)), .init("leg_press", 3, r(8, 10), rest: 120), .init("box_jump", 3, r(4, 6)),
            .init("copenhagen", 2, r(6, 8)), .init("hip_thrust", 3, r(8, 10), rest: 120), .init("cable_woodchop", 2, r(8, 10)),
        ]),
        // Wandern / Bergsport: Bergauf (Step-ups) und bergab (exzentrisch), Waden, Rumpf.
        SportProgram(sport: .hiking, variant: "A", exercises: [
            .init("step_up", 3, r(8, 10)), .init("goblet_squat", 3, r(8, 10)), .init("romanian_deadlift", 3, r(8, 10)),
            .init("calf_raise_single", 3, r(12, 15), rest: 60), .init("db_row", 2, r(8, 12)), .init("pallof_press", 2, r(10, 12), rest: 60),
        ]),
        SportProgram(sport: .hiking, variant: "B", exercises: [
            .init("bulgarian_split_squat", 3, r(8, 10)), .init("leg_press", 3, r(10, 12)), .init("hip_thrust", 3, r(8, 12)),
            .init("back_extension", 2, r(10, 15), rest: 60), .init("lat_pulldown", 2, r(8, 12)), .init("calf_raise", 2, r(12, 15), rest: 60),
        ]),
    ]

    public static func programs(for sport: Sport) -> [SportProgram] {
        all.filter { $0.sport == sport }
    }

    /// Alle Übungen, die in der Bibliothek vorhanden sein müssen (Abgleich mit `ExerciseLibrary.seeds`).
    public static var requiredExerciseKeys: Set<String> {
        Set(all.flatMap { $0.exercises.map(\.key) })
    }
}

/// Prüft KI-Planvorschläge: nur bekannte Übungen, keine Doppelungen, sinnvolle Sätze/Wiederholungen.
public enum AIPlanValidator {
    public static let maxExercises = 8
    public static let setsRange = 1...6
    public static let repsRange = 1...30

    public struct RawExercise: Sendable, Equatable {
        public let key: String
        public let sets: Int
        public let repsMin: Int
        public let repsMax: Int

        public init(key: String, sets: Int, repsMin: Int, repsMax: Int) {
            self.key = key
            self.sets = sets
            self.repsMin = repsMin
            self.repsMax = repsMax
        }
    }

    public static func sanitize(_ raw: [RawExercise], knownKeys: Set<String>) -> [ProgramExercise] {
        var seen: Set<String> = []
        var result: [ProgramExercise] = []
        for item in raw {
            let key = item.key.trimmingCharacters(in: .whitespacesAndNewlines)
            guard knownKeys.contains(key), !seen.contains(key) else { continue }
            seen.insert(key)
            let sets = min(max(item.sets, setsRange.lowerBound), setsRange.upperBound)
            var low = min(max(item.repsMin, repsRange.lowerBound), repsRange.upperBound)
            var high = min(max(item.repsMax, repsRange.lowerBound), repsRange.upperBound)
            if low > high { swap(&low, &high) }
            // Pause nach Wiederholungsbereich: schwer = länger.
            let rest = high <= 6 ? 150 : (high <= 10 ? 90 : 60)
            result.append(ProgramExercise(key, sets, RepRange(low, high), rest: rest))
            if result.count == maxExercises { break }
        }
        return result
    }
}
