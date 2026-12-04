import Foundation

/// Liest eine Nährwerttabelle aus Texterkennung (Foto der Packung, alles auf dem iPhone).
///
/// Erkennt deutsche und englische Bezeichnungen. Genommen wird jeweils der **erste** Wert nach der
/// Bezeichnung – auf EU-Etiketten ist das die Spalte „pro 100 g / 100 ml“.
/// „davon …“-Zeilen (Zucker, gesättigte Fettsäuren) werden übersprungen.
public enum NutritionLabelParser {
    public struct Result: Sendable, Equatable {
        public var kcal: Double?
        public var proteinGrams: Double?
        public var carbsGrams: Double?
        public var fatGrams: Double?
        public var fiberGrams: Double?
        /// `true`, wenn die Energie nur in kJ gefunden und umgerechnet wurde.
        public var energyFromKJ: Bool = false

        public var nutrients: Nutrients? {
            guard let kcal, let proteinGrams, let carbsGrams, let fatGrams else { return nil }
            return Nutrients(kcal: kcal, proteinGrams: proteinGrams, carbsGrams: carbsGrams, fatGrams: fatGrams, fiberGrams: fiberGrams)
        }

        /// Wie viele der fünf Werte gefunden wurden.
        public var foundCount: Int {
            [kcal, proteinGrams, carbsGrams, fatGrams, fiberGrams].compactMap { $0 }.count
        }
    }

    static let fatKeywords = ["fett", "fat", "lipides"]
    static let carbKeywords = ["kohlenhydrate", "kohlenhydrat", "carbohydrate", "carbohydrates", "glucides"]
    static let proteinKeywords = ["eiweiß", "eiweiss", "protein", "proteine", "protéines"]
    static let fiberKeywords = ["ballaststoffe", "fibre", "fiber", "fibres"]

    public static func parse(_ text: String) -> Result {
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let lowered = lines.map { $0.lowercased() }

        var result = Result()
        result.kcal = energyKcal(in: lowered)
        if result.kcal == nil, let kJ = energyKJ(in: lowered) {
            result.kcal = kJ / OpenFoodFactsParser.kilojoulePerKilocalorie
            result.energyFromKJ = true
        }
        result.fatGrams = gramValue(for: fatKeywords, in: lowered, excluding: ["säuren", "acids", "gesättigt", "saturated"])
        result.carbsGrams = gramValue(for: carbKeywords, in: lowered, excluding: [])
        result.proteinGrams = gramValue(for: proteinKeywords, in: lowered, excluding: [])
        result.fiberGrams = gramValue(for: fiberKeywords, in: lowered, excluding: [])
        return result
    }

    // MARK: - Energie

    static func energyKcal(in lines: [String]) -> Double? {
        for line in lines {
            if let value = firstMatch(#"(\d+(?:[.,]\d+)?)\s*kcal"#, in: line) { return value }
        }
        // „kcal“ steht manchmal in der Kopfzeile, die Zahl eine Zeile darunter.
        for (index, line) in lines.enumerated() where line.contains("kcal") && index + 1 < lines.count {
            if let value = firstNumber(in: lines[index + 1]) { return value }
        }
        return nil
    }

    static func energyKJ(in lines: [String]) -> Double? {
        for line in lines {
            if let value = firstMatch(#"(\d+(?:[.,]\d+)?)\s*kj"#, in: line) { return value }
        }
        return nil
    }

    // MARK: - Gramm-Werte

    static func gramValue(for keywords: [String], in lines: [String], excluding: [String]) -> Double? {
        for (index, line) in lines.enumerated() {
            guard !line.hasPrefix("davon"), !line.hasPrefix("of which"), !line.hasPrefix("- davon") else { continue }
            guard let keyword = keywords.first(where: { containsWord($0, in: line) }) else { continue }
            if excluding.contains(where: { line.contains($0) }) { continue }
            let afterKeyword = line.components(separatedBy: keyword).dropFirst().joined(separator: keyword)
            if let value = firstNumber(in: afterKeyword) { return value }
            // Wert in der nächsten Zeile (OCR trennt Spalten oft).
            if index + 1 < lines.count, let value = firstNumber(in: lines[index + 1]) { return value }
        }
        return nil
    }

    /// Wort am Wortanfang (damit „fett“ nicht in „Fettsäuren“ … wird über `excluding` gelöst).
    static func containsWord(_ word: String, in line: String) -> Bool {
        guard let range = line.range(of: word) else { return false }
        if range.lowerBound == line.startIndex { return true }
        let before = line[line.index(before: range.lowerBound)]
        return !before.isLetter
    }

    static func firstNumber(in text: String) -> Double? {
        // „< 0,5 g“ → 0,5 · „0.5g“ → 0,5
        firstMatch(#"(\d+(?:[.,]\d+)?)"#, in: text)
    }

    static func firstMatch(_ pattern: String, in text: String) -> Double? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges > 1,
              let valueRange = Range(match.range(at: 1), in: text) else { return nil }
        return Double(text[valueRange].replacingOccurrences(of: ",", with: "."))
    }
}
