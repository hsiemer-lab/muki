import Foundation

/// Ein Vorschlag der KI (Foto oder Text) – immer nur ein Vorschlag, den du bestätigst.
public struct MealComponentSuggestion: Sendable, Equatable, Identifiable {
    public let id: UUID
    public var name: String
    /// Geschätzte Menge der Portion.
    public var grams: Double
    /// Nährwerte pro 100 g – beim Ändern der Menge bleiben sie gleich, die Summe skaliert.
    public var per100g: Nutrients
    /// 0…1
    public var confidence: Double
    /// Woher die Nährwerte stammen.
    public var valueSource: ValueSource

    public enum ValueSource: Sendable, Equatable {
        /// Aus der eingebauten Basisliste (verlässlicher als die KI-Schätzung).
        case catalog(id: String)
        /// Aus deinen eigenen Lebensmitteln.
        case myFoods
        /// Von der KI geschätzt.
        case aiEstimate
    }

    public init(id: UUID = UUID(), name: String, grams: Double, per100g: Nutrients, confidence: Double, valueSource: ValueSource) {
        self.id = id
        self.name = name
        self.grams = grams
        self.per100g = per100g
        self.confidence = confidence
        self.valueSource = valueSource
    }

    public var nutrients: Nutrients { PortionCalculator.nutrients(per100g: per100g, grams: grams) }
}

/// Prüft und bereinigt KI-Antworten. Kleine Modelle verrechnen sich gern – deshalb wird nichts
/// ungeprüft übernommen.
public enum SuggestionReview {
    /// Darunter wird ein Eintrag gelb markiert.
    public static let lowConfidenceThreshold = 0.6
    /// Ab dieser Menge weist MUKI darauf hin, dass große Portionen oft unterschätzt werden.
    public static let largePortionGrams = 400.0
    public static let gramsRange: ClosedRange<Double> = 1...2000

    public enum Flag: Sendable, Equatable {
        case lowConfidence
        case largePortion
        /// Energie passt nicht zu den Makros (Atwater) – Energie wurde aus den Makros neu berechnet.
        case energyRecalculated(originalKcal: Double)
    }

    /// Nährwerte pro 100 g aus den Angaben der KI für die ganze Portion.
    public static func per100g(portion: Nutrients, grams: Double) -> Nutrients {
        let safe = max(grams, 1)
        return portion.scaled(by: 100 / safe)
    }

    /// Bereinigt eine Schätzung: negative Werte auf 0, Menge begrenzen, Energie bei grobem
    /// Widerspruch zu den Makros aus den Makros berechnen.
    public static func sanitize(per100g raw: Nutrients) -> (Nutrients, Flag?) {
        var value = Nutrients(
            kcal: max(raw.kcal, 0),
            proteinGrams: max(raw.proteinGrams, 0),
            carbsGrams: max(raw.carbsGrams, 0),
            fatGrams: max(raw.fatGrams, 0),
            fiberGrams: raw.fiberGrams.map { max($0, 0) },
            alcoholGrams: raw.alcoholGrams.map { max($0, 0) }
        )
        let check = NutritionPlausibility.check(per100g: value)
        if check.deviation > 0.25, check.expectedKcal > 0 {
            let original = value.kcal
            value.kcal = check.expectedKcal
            return (value, .energyRecalculated(originalKcal: original))
        }
        return (value, nil)
    }

    public static func flags(for suggestion: MealComponentSuggestion) -> [Flag] {
        var flags: [Flag] = []
        if suggestion.valueSource == .aiEstimate && suggestion.confidence < lowConfidenceThreshold {
            flags.append(.lowConfidence)
        }
        if suggestion.grams >= largePortionGrams { flags.append(.largePortion) }
        return flags
    }

    public static func clampGrams(_ grams: Double) -> Double {
        grams.isFinite ? grams.clamped(to: gramsRange) : 100
    }
}
