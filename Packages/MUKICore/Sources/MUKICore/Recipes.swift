import Foundation

/// Rezept: Zutaten (roh) → Nährwerte pro Portion und pro 100 g gekochtes Gericht.
public enum RecipeCalculator {
    public struct Ingredient: Codable, Sendable, Equatable, Identifiable {
        public var id: UUID
        public var name: String
        public var grams: Double
        public var per100g: Nutrients

        public init(id: UUID = UUID(), name: String, grams: Double, per100g: Nutrients) {
            self.id = id
            self.name = name
            self.grams = grams
            self.per100g = per100g
        }

        public var nutrients: Nutrients { per100g.scaled(by: grams / 100) }
    }

    public struct Result: Sendable, Equatable {
        /// Ganzes Rezept.
        public let total: Nutrients
        /// Gewicht des fertigen Gerichts (gekocht, falls angegeben, sonst Summe der Zutaten).
        public let finishedGrams: Double
        public let per100g: Nutrients
        public let perPortion: Nutrients
        public let portionGrams: Double
    }

    /// - Parameter cookedWeight: Gewicht nach dem Kochen (Wasser verdampft oder wird aufgenommen).
    ///   Ohne Angabe gilt die Summe der Zutaten.
    public static func calculate(_ ingredients: [Ingredient], portions: Int, cookedWeight: Double?) -> Result? {
        let rawWeight = ingredients.reduce(0) { $0 + max($1.grams, 0) }
        guard rawWeight > 0, portions > 0 else { return nil }
        let total = ingredients.reduce(Nutrients.zero) { $0 + $1.nutrients }
        let finished = (cookedWeight ?? 0) > 0 ? cookedWeight! : rawWeight
        return Result(
            total: total,
            finishedGrams: finished,
            per100g: total.scaled(by: 100 / finished),
            perPortion: total.scaled(by: 1 / Double(portions)),
            portionGrams: finished / Double(portions)
        )
    }
}

/// „Was passt heute noch?“ – Vorschläge aus Bekanntem (Favoriten, Zuletzt, Rezepte, Basisliste),
/// sortiert danach, wie gut sie ins Restbudget passen und die Eiweißlücke schließen.
public enum FitSuggestions {
    public struct Candidate: Sendable, Equatable, Identifiable {
        public let id: String
        public let name: String
        public let portionGrams: Double
        public let per100g: Nutrients
        /// Wie oft in den letzten Wochen gegessen (0 = nie).
        public let timesEaten: Int

        public init(id: String, name: String, portionGrams: Double, per100g: Nutrients, timesEaten: Int) {
            self.id = id
            self.name = name
            self.portionGrams = portionGrams
            self.per100g = per100g
            self.timesEaten = timesEaten
        }

        public var portion: Nutrients { per100g.scaled(by: portionGrams / 100) }
    }

    public enum Reason: Sendable, Equatable {
        case proteinRich
        case fitsBudget
        case light
        case favorite
    }

    public struct Suggestion: Sendable, Equatable, Identifiable {
        public let candidate: Candidate
        public let score: Double
        public let reasons: [Reason]
        public var id: String { candidate.id }
    }

    /// Zielgröße einer Portion: bei kleinem Rest der Rest, sonst etwa eine Mahlzeit (höchstens 650 kcal).
    public static func targetKcal(remaining: Double) -> Double {
        min(max(remaining, 0), 650)
    }

    public static func rank(_ candidates: [Candidate], remainingKcal: Double, proteinGapGrams: Double, limit: Int = 8) -> [Suggestion] {
        guard remainingKcal > 60 else { return [] }
        let target = targetKcal(remaining: remainingKcal)
        let maxFrequency = Double(max(candidates.map(\.timesEaten).max() ?? 1, 1))
        let gap = max(proteinGapGrams, 0)
        var seen = Set<String>()
        let ranked: [Suggestion] = candidates.compactMap { candidate in
            let portion = candidate.portion
            guard portion.kcal > 20, portion.kcal <= remainingKcal + 50 else { return nil }
            let key = candidate.name.lowercased()
            guard !seen.contains(key) else { return nil }
            seen.insert(key)
            // Wie nah an der Zielgröße (1 = genau, 0 = weit daneben).
            let sizeFit = max(0, 1 - abs(portion.kcal - target) / max(target, 1))
            // Eiweiß je 100 kcal, gedeckelt (20 g/100 kcal ≈ Magerquark).
            let density = min(portion.proteinGrams / max(portion.kcal, 1) * 100 / 20, 1)
            let coverage = gap > 0 ? min(portion.proteinGrams / gap, 1) : 0
            let familiarity = Double(candidate.timesEaten) / maxFrequency
            let proteinWeight = gap >= 15 ? 0.5 : 0.2
            let score = proteinWeight * (0.6 * density + 0.4 * coverage) + 0.35 * sizeFit + 0.15 * familiarity
            var reasons: [Reason] = []
            if density >= 0.5 { reasons.append(.proteinRich) }
            if portion.kcal <= remainingKcal { reasons.append(.fitsBudget) }
            if portion.kcal <= 150 { reasons.append(.light) }
            if candidate.timesEaten >= 3 { reasons.append(.favorite) }
            return Suggestion(candidate: candidate, score: score, reasons: reasons)
        }
        return Array(ranked.sorted { $0.score > $1.score }.prefix(limit))
    }
}
