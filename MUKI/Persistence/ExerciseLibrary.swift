import Foundation
import MUKICore
import SwiftData

/// Vorbefüllte Übungsbibliothek (gängige Geräte- und Freihantelübungen) und zwei Startpläne.
/// Wird nur einmal angelegt; danach kann alles frei bearbeitet werden.
enum ExerciseLibrary {
    struct Seed {
        let key: String
        let name: String
        let primary: MuscleGroup
        let secondary: [MuscleGroup]
        let region: BodyRegion
        let equipment: Equipment
    }

    static let seeds: [Seed] = [
        // Brust
        Seed(key: "chest_press_machine", name: "Brustpresse (Gerät)", primary: .chest, secondary: [.triceps, .shoulders], region: .upper, equipment: .machine),
        Seed(key: "bench_press", name: "Bankdrücken (Langhantel)", primary: .chest, secondary: [.triceps, .shoulders], region: .upper, equipment: .barbell),
        Seed(key: "incline_db_press", name: "Schrägbankdrücken (Kurzhantel)", primary: .chest, secondary: [.shoulders, .triceps], region: .upper, equipment: .dumbbell),
        Seed(key: "pec_deck", name: "Butterfly (Gerät)", primary: .chest, secondary: [], region: .upper, equipment: .machine),
        Seed(key: "cable_fly", name: "Cable Crossover (Kabelzug)", primary: .chest, secondary: [.shoulders], region: .upper, equipment: .cable),
        Seed(key: "push_up", name: "Liegestütz", primary: .chest, secondary: [.triceps, .shoulders], region: .upper, equipment: .bodyweight),
        // Rücken
        Seed(key: "lat_pulldown", name: "Latzug", primary: .back, secondary: [.biceps], region: .upper, equipment: .cable),
        Seed(key: "seated_row_machine", name: "Rudern sitzend (Gerät)", primary: .back, secondary: [.biceps], region: .upper, equipment: .machine),
        Seed(key: "cable_row", name: "Rudern am Kabelzug", primary: .back, secondary: [.biceps], region: .upper, equipment: .cable),
        Seed(key: "db_row", name: "Kurzhantelrudern einarmig", primary: .back, secondary: [.biceps], region: .upper, equipment: .dumbbell),
        Seed(key: "pull_up", name: "Klimmzug", primary: .back, secondary: [.biceps], region: .upper, equipment: .bodyweight),
        Seed(key: "assisted_pull_up", name: "Klimmzug mit Unterstützung (Gerät)", primary: .back, secondary: [.biceps], region: .upper, equipment: .machine),
        Seed(key: "back_extension", name: "Rückenstrecker", primary: .back, secondary: [.glutes, .hamstrings], region: .core, equipment: .machine),
        Seed(key: "deadlift", name: "Kreuzheben (Langhantel)", primary: .hamstrings, secondary: [.glutes, .back], region: .lower, equipment: .barbell),
        // Schultern
        Seed(key: "shoulder_press_machine", name: "Schulterdrücken (Gerät)", primary: .shoulders, secondary: [.triceps], region: .upper, equipment: .machine),
        Seed(key: "db_shoulder_press", name: "Schulterdrücken (Kurzhantel)", primary: .shoulders, secondary: [.triceps], region: .upper, equipment: .dumbbell),
        Seed(key: "lateral_raise", name: "Seitheben (Kurzhantel)", primary: .shoulders, secondary: [], region: .upper, equipment: .dumbbell),
        Seed(key: "cable_lateral_raise", name: "Seitheben am Kabelzug", primary: .shoulders, secondary: [], region: .upper, equipment: .cable),
        Seed(key: "reverse_fly", name: "Reverse Butterfly (Gerät)", primary: .shoulders, secondary: [.back], region: .upper, equipment: .machine),
        Seed(key: "face_pull", name: "Face Pull (Kabelzug)", primary: .shoulders, secondary: [.back], region: .upper, equipment: .cable),
        // Arme
        Seed(key: "biceps_curl_db", name: "Bizepscurl (Kurzhantel)", primary: .biceps, secondary: [.forearms], region: .upper, equipment: .dumbbell),
        Seed(key: "biceps_curl_machine", name: "Bizepscurl (Gerät)", primary: .biceps, secondary: [], region: .upper, equipment: .machine),
        Seed(key: "cable_curl", name: "Bizepscurl am Kabelzug", primary: .biceps, secondary: [.forearms], region: .upper, equipment: .cable),
        Seed(key: "hammer_curl", name: "Hammercurl (Kurzhantel)", primary: .biceps, secondary: [.forearms], region: .upper, equipment: .dumbbell),
        Seed(key: "triceps_pushdown", name: "Trizepsdrücken am Kabelzug", primary: .triceps, secondary: [], region: .upper, equipment: .cable),
        Seed(key: "overhead_triceps", name: "Trizeps über Kopf (Kabelzug)", primary: .triceps, secondary: [], region: .upper, equipment: .cable),
        Seed(key: "dips_machine", name: "Dips (Gerät)", primary: .triceps, secondary: [.chest, .shoulders], region: .upper, equipment: .machine),
        // Beine
        Seed(key: "leg_press", name: "Beinpresse", primary: .quads, secondary: [.glutes, .hamstrings], region: .lower, equipment: .machine),
        Seed(key: "squat", name: "Kniebeuge (Langhantel)", primary: .quads, secondary: [.glutes, .hamstrings], region: .lower, equipment: .barbell),
        Seed(key: "goblet_squat", name: "Goblet Squat (Kurzhantel)", primary: .quads, secondary: [.glutes], region: .lower, equipment: .dumbbell),
        Seed(key: "leg_extension", name: "Beinstrecker", primary: .quads, secondary: [], region: .lower, equipment: .machine),
        Seed(key: "leg_curl_seated", name: "Beinbeuger sitzend", primary: .hamstrings, secondary: [], region: .lower, equipment: .machine),
        Seed(key: "leg_curl_lying", name: "Beinbeuger liegend", primary: .hamstrings, secondary: [], region: .lower, equipment: .machine),
        Seed(key: "romanian_deadlift", name: "Rumänisches Kreuzheben (Kurzhantel)", primary: .hamstrings, secondary: [.glutes, .back], region: .lower, equipment: .dumbbell),
        Seed(key: "hip_thrust", name: "Hip Thrust", primary: .glutes, secondary: [.hamstrings], region: .lower, equipment: .machine),
        Seed(key: "abductor", name: "Abduktoren (Gerät)", primary: .glutes, secondary: [], region: .lower, equipment: .machine),
        Seed(key: "adductor", name: "Adduktoren (Gerät)", primary: .quads, secondary: [], region: .lower, equipment: .machine),
        Seed(key: "lunge", name: "Ausfallschritte (Kurzhantel)", primary: .quads, secondary: [.glutes], region: .lower, equipment: .dumbbell),
        Seed(key: "calf_raise", name: "Wadenheben (Gerät)", primary: .calves, secondary: [], region: .lower, equipment: .machine),
        // Bauch
        Seed(key: "ab_crunch_machine", name: "Bauchmaschine", primary: .abs, secondary: [], region: .core, equipment: .machine),
        Seed(key: "cable_crunch", name: "Crunch am Kabelzug", primary: .abs, secondary: [], region: .core, equipment: .cable),
        Seed(key: "hanging_leg_raise", name: "Beinheben hängend", primary: .abs, secondary: [], region: .core, equipment: .bodyweight),
        // Athletik & Verletzungsprävention (für die Sportarten-Pläne)
        Seed(key: "cmj", name: "Strecksprung", primary: .quads, secondary: [.glutes, .calves], region: .lower, equipment: .bodyweight),
        Seed(key: "box_jump", name: "Box Jump", primary: .quads, secondary: [.glutes, .calves], region: .lower, equipment: .bodyweight),
        Seed(key: "lateral_bound", name: "Seitsprünge (Skater Jumps)", primary: .glutes, secondary: [.quads, .calves], region: .lower, equipment: .bodyweight),
        Seed(key: "nordic_curl", name: "Nordic Hamstring Curl", primary: .hamstrings, secondary: [], region: .lower, equipment: .bodyweight),
        Seed(key: "copenhagen", name: "Copenhagen Adduktion (Seitstütz)", primary: .quads, secondary: [.abs], region: .lower, equipment: .bodyweight),
        Seed(key: "single_leg_rdl", name: "Einbeiniges Kreuzheben (Kurzhantel)", primary: .hamstrings, secondary: [.glutes], region: .lower, equipment: .dumbbell),
        Seed(key: "bulgarian_split_squat", name: "Bulgarische Kniebeuge (Kurzhantel)", primary: .quads, secondary: [.glutes], region: .lower, equipment: .dumbbell),
        Seed(key: "step_up", name: "Step-ups (Kurzhantel)", primary: .quads, secondary: [.glutes], region: .lower, equipment: .dumbbell),
        Seed(key: "calf_raise_single", name: "Wadenheben einbeinig", primary: .calves, secondary: [], region: .lower, equipment: .bodyweight),
        Seed(key: "pallof_press", name: "Pallof Press (Kabelzug)", primary: .abs, secondary: [], region: .core, equipment: .cable),
        Seed(key: "cable_woodchop", name: "Holzhacker am Kabelzug", primary: .abs, secondary: [.shoulders], region: .core, equipment: .cable),
        Seed(key: "med_ball_rot_throw", name: "Rotationswurf mit Medizinball", primary: .abs, secondary: [.shoulders, .glutes], region: .core, equipment: .other),
        Seed(key: "external_rotation", name: "Außenrotation am Kabelzug", primary: .shoulders, secondary: [], region: .upper, equipment: .cable),
    ]

    /// Startpläne: Ganzkörper A/B (überwiegend Geräte, einsteigerfreundlich).
    static let starterPlans: [(name: String, exercises: [(key: String, sets: Int, reps: RepRange)])] = [
        ("Ganzkörper A", [
            ("leg_press", 3, RepRange(8, 12)),
            ("chest_press_machine", 3, RepRange(8, 12)),
            ("lat_pulldown", 3, RepRange(8, 12)),
            ("leg_curl_seated", 3, RepRange(10, 15)),
            ("shoulder_press_machine", 2, RepRange(8, 12)),
            ("ab_crunch_machine", 2, RepRange(10, 15)),
        ]),
        ("Ganzkörper B", [
            ("leg_extension", 3, RepRange(10, 15)),
            ("romanian_deadlift", 3, RepRange(8, 12)),
            ("seated_row_machine", 3, RepRange(8, 12)),
            ("incline_db_press", 3, RepRange(8, 12)),
            ("lateral_raise", 2, RepRange(12, 15)),
            ("triceps_pushdown", 2, RepRange(10, 15)),
            ("biceps_curl_db", 2, RepRange(10, 15)),
        ]),
    ]

    /// Legt fehlende Bibliotheksübungen an; beim ersten Mal auch die Startpläne.
    @MainActor
    static func seedIfNeeded(in context: ModelContext) {
        let existing = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        let existingKeys = Set(existing.compactMap(\.seedKey))
        let isFirstSeed = existing.isEmpty
        var byKey: [String: Exercise] = [:]
        for exercise in existing { if let key = exercise.seedKey { byKey[key] = exercise } }

        for seed in seeds where !existingKeys.contains(seed.key) {
            let exercise = Exercise(
                name: seed.name, primary: seed.primary, secondary: seed.secondary,
                region: seed.region, equipment: seed.equipment, seedKey: seed.key
            )
            context.insert(exercise)
            byKey[seed.key] = exercise
        }

        let planCount = (try? context.fetchCount(FetchDescriptor<WorkoutPlan>())) ?? 0
        if isFirstSeed && planCount == 0 {
            for (index, template) in starterPlans.enumerated() {
                let plan = WorkoutPlan(name: template.name, position: index)
                context.insert(plan)
                for (position, entry) in template.exercises.enumerated() {
                    guard let exercise = byKey[entry.key] else { continue }
                    let planned = PlannedExercise(exercise: exercise, position: position, targetSets: entry.sets, repRange: entry.reps)
                    planned.plan = plan
                    context.insert(planned)
                }
            }
        }
        try? context.save()
    }
}
