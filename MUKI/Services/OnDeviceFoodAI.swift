import CoreGraphics
import Foundation
import FoundationModels
import MUKICore
import Vision

// MARK: - Strukturierte Antworten (Guided Generation)

@Generable
struct GeneratedMeal {
    @Guide(description: "Alle erkennbaren Lebensmittel und Getränke, jedes einzeln.")
    var items: [GeneratedFood]
}

@Generable
struct GeneratedFood {
    @Guide(description: "Kurzer, gebräuchlicher Name des Lebensmittels in der Sprache der Eingabe, z. B. Magerquark, Banane, Spaghetti.")
    var name: String
    @Guide(description: "Geschätzte essbare Menge in Gramm (Getränke in Milliliter). Bei Stückangaben typisches Gewicht, z. B. eine Banane ohne Schale 120.")
    var estimatedGrams: Double
    @Guide(description: "Kilokalorien für die ganze geschätzte Menge.")
    var kcal: Double
    @Guide(description: "Eiweiß in Gramm für die ganze Menge.")
    var proteinGrams: Double
    @Guide(description: "Kohlenhydrate ohne Ballaststoffe in Gramm für die ganze Menge.")
    var carbsGrams: Double
    @Guide(description: "Fett in Gramm für die ganze Menge.")
    var fatGrams: Double
    @Guide(description: "Wie sicher die Schätzung ist, von 0 (geraten) bis 1 (sehr sicher).")
    var confidence: Double
}

/// On-Device-KI über Apples Foundation Models (Apple Intelligence).
/// Kostenlos, ohne API-Key, ohne Internet – Fotos und Texte verlassen das iPhone nicht.
struct OnDeviceFoodAI: FoodAIService {
    static let instructions = """
    Du hilfst beim Erfassen von Mahlzeiten in einer Ernährungs-App. \
    Zerlege die Mahlzeit in einzelne Lebensmittel und schätze realistische Mengen und Nährwerte. \
    Große Portionen werden oft unterschätzt – schätze eher ehrlich als zu knapp. \
    Öl, Butter und Soßen nicht vergessen, wenn sie wahrscheinlich dabei sind. \
    Alkoholische Getränke normal erfassen, ohne Kommentar. \
    Antworte nur mit Lebensmitteln, nicht mit Ratschlägen.
    """

    func availability() async -> FoodAIAvailability {
        switch SystemLanguageModel.default.availability {
        case .available:
            if #available(iOS 27.0, *) { return .available(supportsImages: true) }
            return .available(supportsImages: false)
        case .unavailable(.deviceNotEligible):
            return .deviceNotEligible
        case .unavailable(.appleIntelligenceNotEnabled):
            return .notEnabled
        case .unavailable(.modelNotReady):
            return .modelNotReady
        case .unavailable:
            return .unavailable
        }
    }

    func parseMeal(text: String) async throws -> [AIComponent] {
        try await requireModel()
        let session = LanguageModelSession(instructions: Self.instructions)
        let prompt = "Mahlzeit: \(text)"
        do {
            let response = try await session.respond(to: prompt, generating: GeneratedMeal.self)
            return try components(response.content)
        } catch let error as FoodAIError {
            throw error
        } catch {
            throw FoodAIError.failed(error.localizedDescription)
        }
    }

    func analyzeMeal(image: CGImage, hint: String) async throws -> [AIComponent] {
        let state = await availability()
        if case .available(supportsImages: true) = state, #available(iOS 27.0, *) {
            return try await analyzeWithImageModel(image, hint: hint)
        }
        // Sonst: Bilderkennung des iPhones (Vision, läuft auf jedem Gerät) liefert Begriffe …
        let labels = try await Self.foodLabels(in: image)
        guard !labels.isEmpty else { throw FoodAIError.nothingRecognized }
        if state.isAvailable {
            // … und das Sprachmodell schätzt Mengen und Nährwerte.
            var description = "Auf dem Foto erkannt (englische Begriffe der Bilderkennung, nicht alles ist Essen): \(labels.map(\.label).joined(separator: ", "))."
            if !hint.isEmpty { description += " Zusatzinfo: \(hint)" }
            return try await parseMeal(text: description)
        }
        // Ohne Apple Intelligence: Begriffe mit der Basisliste abgleichen (übliche Portion).
        let matches = labels.compactMap { label -> AIComponent? in
            guard let food = FoodCatalog.search(label.label.replacingOccurrences(of: "_", with: " "), limit: 1).first else { return nil }
            let grams = food.portion?.grams ?? 100
            return AIComponent(
                name: food.name(languageCode: Locale.current.language.languageCode?.identifier),
                grams: grams,
                portion: PortionCalculator.nutrients(per100g: food.per100g, grams: grams),
                confidence: min(label.confidence, 0.5)
            )
        }
        guard !matches.isEmpty else { throw FoodAIError.unavailable(state) }
        return matches
    }

    func estimatePer100g(food: String) async throws -> AIComponent {
        try await requireModel()
        let session = LanguageModelSession(instructions: Self.instructions)
        let prompt = "Nährwerte für genau 100 g \(food). Gib 100 als Menge an."
        do {
            let response = try await session.respond(to: prompt, generating: GeneratedFood.self)
            let generated = response.content
            let grams = max(generated.estimatedGrams, 1)
            // Auf 100 g normieren, falls das Modell eine andere Menge gewählt hat.
            let portion = Nutrients(
                kcal: generated.kcal, proteinGrams: generated.proteinGrams,
                carbsGrams: generated.carbsGrams, fatGrams: generated.fatGrams
            )
            let name = generated.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return AIComponent(
                name: name.isEmpty ? food : name,
                grams: 100,
                portion: SuggestionReview.per100g(portion: portion, grams: grams),
                confidence: min(max(generated.confidence, 0), 1)
            )
        } catch {
            throw FoodAIError.failed(error.localizedDescription)
        }
    }

    // MARK: - iOS 27: Foto direkt an das Modell

    @available(iOS 27.0, *)
    private func analyzeWithImageModel(_ image: CGImage, hint: String) async throws -> [AIComponent] {
        let session = LanguageModelSession(instructions: Self.instructions)
        let context = hint.isEmpty ? "" : " Zusatzinfo vom Nutzer: \(hint)"
        do {
            let response = try await session.respond(generating: GeneratedMeal.self, options: GenerationOptions()) {
                "Welche Lebensmittel und Getränke sind auf diesem Foto, wie viel davon, und welche Nährwerte haben sie?\(context)"
                Attachment(image)
            }
            return try components(response.content)
        } catch let error as FoodAIError {
            throw error
        } catch {
            throw FoodAIError.failed(error.localizedDescription)
        }
    }

    // MARK: - Hilfen

    private func requireModel() async throws {
        let state = await availability()
        guard state.isAvailable else { throw FoodAIError.unavailable(state) }
    }

    private func components(_ meal: GeneratedMeal) throws -> [AIComponent] {
        let result = meal.items.compactMap { item -> AIComponent? in
            let name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            return AIComponent(
                name: name,
                grams: SuggestionReview.clampGrams(item.estimatedGrams),
                portion: Nutrients(kcal: item.kcal, proteinGrams: item.proteinGrams, carbsGrams: item.carbsGrams, fatGrams: item.fatGrams),
                confidence: min(max(item.confidence, 0), 1)
            )
        }
        guard !result.isEmpty else { throw FoodAIError.nothingRecognized }
        return result
    }

    /// Essensbegriffe aus der Bilderkennung des iPhones (läuft auf dem Gerät, auch ohne Apple Intelligence).
    static func foodLabels(in image: CGImage) async throws -> [(label: String, confidence: Double)] {
        let observations = try await ClassifyImageRequest().perform(on: image)
        return observations
            .filter { $0.confidence >= 0.3 }
            .prefix(8)
            .map { (label: $0.identifier, confidence: Double($0.confidence)) }
    }
}
