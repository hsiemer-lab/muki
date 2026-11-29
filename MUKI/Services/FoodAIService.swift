import CoreGraphics
import Foundation
import MUKICore

/// Ob und wie die KI auf diesem iPhone verfügbar ist.
enum FoodAIAvailability: Equatable, Sendable {
    /// Apple Intelligence ist bereit. `supportsImages`: Fotos direkt verstehen (ab iOS 27).
    case available(supportsImages: Bool)
    /// Gerät unterstützt Apple Intelligence nicht (vor iPhone 15 Pro).
    case deviceNotEligible
    /// In den Einstellungen ausgeschaltet.
    case notEnabled
    /// Modell wird noch geladen.
    case modelNotReady
    case unavailable

    var isAvailable: Bool {
        if case .available = self { return true }
        return false
    }

    var explanation: String {
        switch self {
        case .available(let images):
            images
                ? String(localized: "Apple Intelligence ist bereit. Fotos und Text werden direkt auf deinem iPhone ausgewertet – kostenlos, ohne Internet, nichts verlässt das Gerät.")
                : String(localized: "Apple Intelligence ist bereit für Text. Fotos erkennt MUKI über die Bilderkennung des iPhones und schätzt dann die Mengen (Fotos direkt verstehen ab iOS 27).")
        case .deviceNotEligible:
            String(localized: "Dieses iPhone unterstützt Apple Intelligence nicht. Suche, Basisliste, Barcode und Etikett-Foto funktionieren trotzdem.")
        case .notEnabled:
            String(localized: "Apple Intelligence ist ausgeschaltet. Einschalten unter Einstellungen → Apple Intelligence & Siri.")
        case .modelNotReady:
            String(localized: "Apple Intelligence lädt gerade das Sprachmodell. Bitte später noch einmal versuchen (WLAN und Strom helfen).")
        case .unavailable:
            String(localized: "Die KI ist gerade nicht verfügbar.")
        }
    }
}

enum FoodAIError: LocalizedError {
    case unavailable(FoodAIAvailability)
    case nothingRecognized
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .unavailable(let availability): availability.explanation
        case .nothingRecognized: String(localized: "Ich konnte darin kein Essen erkennen. Versuch es mit einer kurzen Beschreibung, z. B. „200 g Magerquark, eine Banane“.")
        case .failed(let message): message
        }
    }
}

/// Eine Komponente, wie die KI sie liefert (Rohdaten, noch ungeprüft).
struct AIComponent: Sendable, Equatable {
    var name: String
    var grams: Double
    /// Nährwerte der ganzen Portion.
    var portion: Nutrients
    var confidence: Double
}

/// KI für Essen: Freitext zerlegen, Foto auswerten, Nährwerte eines Lebensmittels schätzen.
/// Als Protokoll, damit Previews und Simulator ohne Apple Intelligence funktionieren.
protocol FoodAIService: Sendable {
    func availability() async -> FoodAIAvailability
    /// „200 g Magerquark und eine Banane“ → Komponenten.
    func parseMeal(text: String) async throws -> [AIComponent]
    /// Foto einer Mahlzeit → Komponenten. `hint`: optionaler Kontext („mit Öl gebraten“).
    func analyzeMeal(image: CGImage, hint: String) async throws -> [AIComponent]
    /// Nährwerte pro 100 g für ein Lebensmittel ohne Datenbanktreffer.
    func estimatePer100g(food: String) async throws -> AIComponent
}

/// Für Previews: feste Antworten.
struct MockFoodAIService: FoodAIService {
    var state: FoodAIAvailability = .available(supportsImages: true)

    func availability() async -> FoodAIAvailability { state }

    func parseMeal(text: String) async throws -> [AIComponent] {
        try await Task.sleep(for: .milliseconds(500))
        return [
            AIComponent(name: "Magerquark", grams: 200, portion: Nutrients(kcal: 134, proteinGrams: 24, carbsGrams: 8, fatGrams: 0.6), confidence: 0.9),
            AIComponent(name: "Banane", grams: 120, portion: Nutrients(kcal: 107, proteinGrams: 1.3, carbsGrams: 24, fatGrams: 0.4), confidence: 0.8),
        ]
    }

    func analyzeMeal(image: CGImage, hint: String) async throws -> [AIComponent] {
        try await Task.sleep(for: .milliseconds(800))
        return [
            AIComponent(name: "Spaghetti", grams: 250, portion: Nutrients(kcal: 395, proteinGrams: 14.5, carbsGrams: 73, fatGrams: 2.3), confidence: 0.75),
            AIComponent(name: "Tomatensoße", grams: 150, portion: Nutrients(kcal: 90, proteinGrams: 2.4, carbsGrams: 12, fatGrams: 3.5), confidence: 0.55),
            AIComponent(name: "Parmesan", grams: 10, portion: Nutrients(kcal: 39, proteinGrams: 3.6, carbsGrams: 0, fatGrams: 2.8), confidence: 0.5),
        ]
    }

    func estimatePer100g(food: String) async throws -> AIComponent {
        AIComponent(name: food, grams: 100, portion: Nutrients(kcal: 120, proteinGrams: 5, carbsGrams: 15, fatGrams: 4), confidence: 0.5)
    }
}
