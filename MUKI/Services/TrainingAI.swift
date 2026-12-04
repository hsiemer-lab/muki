import Foundation
import FoundationModels
import MUKICore

/// Ein KI-Planvorschlag für eine Sportart, schon geprüft (nur bekannte Übungen).
struct AISportPlan: Identifiable, Sendable {
    let id = UUID()
    let title: String
    let rationale: String
    let exercises: [ProgramExercise]
}

/// KI für Trainingspläne zu Sportarten ohne fertiges Programm.
protocol TrainingAIService: Sendable {
    func availability() async -> FoodAIAvailability
    /// `exercises`: Schlüssel und Name aller Übungen, aus denen gewählt werden darf.
    func suggestPlans(sport: String, exercises: [(key: String, name: String)]) async throws -> [AISportPlan]
}

@Generable
struct GeneratedSportPlans {
    @Guide(description: "Genau zwei Krafttrainings-Einheiten (A und B) als Ergänzung zur Sportart.")
    var plans: [GeneratedSportPlan]
}

@Generable
struct GeneratedSportPlan {
    @Guide(description: "Kurzer Titel, z. B. „Kraft & Basis“ oder „Schnellkraft & Stabilität“.")
    var title: String
    @Guide(description: "Zwei bis drei Sätze, warum diese Übungen für die Sportart helfen (Leistung und Verletzungsvorbeugung).")
    var rationale: String
    @Guide(description: "5 bis 7 Übungen. exerciseKey muss exakt einer der vorgegebenen Schlüssel sein.")
    var exercises: [GeneratedPlanExercise]
}

@Generable
struct GeneratedPlanExercise {
    @Guide(description: "Schlüssel aus der vorgegebenen Liste, exakt so geschrieben.")
    var exerciseKey: String
    @Guide(description: "Anzahl Sätze, meist 2 bis 4.")
    var sets: Int
    @Guide(description: "Untere Grenze der Wiederholungen.")
    var repsMin: Int
    @Guide(description: "Obere Grenze der Wiederholungen.")
    var repsMax: Int
}

struct OnDeviceTrainingAI: TrainingAIService {
    func availability() async -> FoodAIAvailability {
        await OnDeviceFoodAI().availability()
    }

    func suggestPlans(sport: String, exercises: [(key: String, name: String)]) async throws -> [AISportPlan] {
        let state = await availability()
        guard state.isAvailable else { throw FoodAIError.unavailable(state) }
        let catalog = exercises.map { "\($0.key): \($0.name)" }.joined(separator: "\n")
        let instructions = """
        Du bist ein erfahrener Athletiktrainer und stellst Krafttraining als Ergänzung zu einer Sportart zusammen. \
        Halte dich an gut belegte Prinzipien: 2 Einheiten pro Woche, schwere Grundübungen mit 3–6 Wiederholungen für Kraft, \
        Sprünge oder Würfe für Schnellkraft, wenn die Sportart sie braucht, einbeinige Übungen und Rumpfstabilität, \
        verletzungsvorbeugende Übungen für die typisch belasteten Körperteile. \
        Verwende ausschließlich Übungen aus dieser Liste (Schlüssel: Name):
        \(catalog)
        """
        let session = LanguageModelSession(instructions: instructions)
        do {
            let response = try await session.respond(to: "Sportart: \(sport)", generating: GeneratedSportPlans.self)
            let known = Set(exercises.map(\.key))
            let plans = response.content.plans.prefix(2).compactMap { plan -> AISportPlan? in
                let raw = plan.exercises.map {
                    AIPlanValidator.RawExercise(key: $0.exerciseKey, sets: $0.sets, repsMin: $0.repsMin, repsMax: $0.repsMax)
                }
                let checked = AIPlanValidator.sanitize(raw, knownKeys: known)
                guard checked.count >= 3 else { return nil }
                return AISportPlan(title: plan.title, rationale: plan.rationale, exercises: checked)
            }
            guard !plans.isEmpty else {
                throw FoodAIError.failed(String(localized: "Die KI hat keinen brauchbaren Plan geliefert. Versuch es noch einmal oder wähle eine Sportart aus der Liste."))
            }
            return Array(plans)
        } catch let error as FoodAIError {
            throw error
        } catch {
            throw FoodAIError.failed(error.localizedDescription)
        }
    }
}

struct MockTrainingAI: TrainingAIService {
    func availability() async -> FoodAIAvailability { .available(supportsImages: true) }

    func suggestPlans(sport: String, exercises: [(key: String, name: String)]) async throws -> [AISportPlan] {
        try await Task.sleep(for: .milliseconds(600))
        return [
            AISportPlan(title: "Kraft & Basis", rationale: "Beispiel-Vorschlag für \(sport).", exercises: [
                ProgramExercise("squat", 3, RepRange(4, 6), rest: 150),
                ProgramExercise("lat_pulldown", 3, RepRange(6, 8)),
                ProgramExercise("pallof_press", 2, RepRange(10, 12), rest: 60),
            ]),
        ]
    }
}
