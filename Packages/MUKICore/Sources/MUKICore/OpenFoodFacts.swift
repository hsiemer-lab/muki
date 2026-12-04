import Foundation

/// Ein Produkt aus einer Lebensmitteldatenbank, bereits in MUKI-Einheiten.
public struct FoodProductData: Sendable, Equatable {
    public let barcode: String
    public let name: String
    public let brand: String?
    /// Nährwerte pro 100 g (bzw. 100 ml); `nil`, wenn die Datenbank keine vollständigen Werte hat.
    public let per100g: Nutrients?
    /// Portionsgröße in Gramm, falls angegeben.
    public let servingGrams: Double?
    /// Portionsangabe, wie sie auf der Packung steht (z. B. „1 Becher (150 g)“).
    public let servingLabel: String?
    /// `true`, wenn die Energie aus kJ umgerechnet werden musste.
    public let energyConvertedFromKJ: Bool

    public init(
        barcode: String, name: String, brand: String?, per100g: Nutrients?,
        servingGrams: Double?, servingLabel: String?, energyConvertedFromKJ: Bool = false
    ) {
        self.barcode = barcode
        self.name = name
        self.brand = brand
        self.per100g = per100g
        self.servingGrams = servingGrams
        self.servingLabel = servingLabel
        self.energyConvertedFromKJ = energyConvertedFromKJ
    }
}

/// Liest Antworten der Open-Food-Facts-API v2 (`/api/v2/product/{barcode}.json`).
///
/// Die API liefert Zahlen mal als Zahl, mal als Text – deshalb wird tolerant gelesen.
public enum OpenFoodFactsParser {
    public static let kilojoulePerKilocalorie = 4.184

    public enum ParseError: Error, Equatable {
        case invalidJSON
    }

    /// Felder, die MUKI abfragt (kleinere Antworten).
    public static let requestedFields = [
        "code", "product_name", "product_name_de", "generic_name_de", "brands",
        "nutriments", "serving_size", "serving_quantity",
    ]

    public static func url(barcode: String) -> URL? {
        guard isValidBarcode(barcode) else { return nil }
        var components = URLComponents(string: "https://world.openfoodfacts.org/api/v2/product/\(barcode).json")
        components?.queryItems = [URLQueryItem(name: "fields", value: requestedFields.joined(separator: ","))]
        return components?.url
    }

    /// EAN-8, UPC-A (12), EAN-13 oder GTIN-14 – nur Ziffern.
    public static func isValidBarcode(_ barcode: String) -> Bool {
        [8, 12, 13, 14].contains(barcode.count) && barcode.allSatisfy(\.isASCII) && barcode.allSatisfy(\.isNumber)
    }

    /// Prüfziffer nach GS1 (für EAN-8/-13, UPC-A, GTIN-14).
    public static func hasValidCheckDigit(_ barcode: String) -> Bool {
        guard isValidBarcode(barcode) else { return false }
        let digits = barcode.compactMap { $0.wholeNumberValue }
        guard let check = digits.last else { return false }
        let body = digits.dropLast().reversed()
        let sum = body.enumerated().reduce(0) { sum, pair in
            sum + pair.element * (pair.offset.isMultiple(of: 2) ? 3 : 1)
        }
        return (10 - sum % 10) % 10 == check
    }

    /// Volltextsuche (z. B. „Mandarine“, „Skyr“). Open Food Facts erlaubt nur wenige Suchanfragen
    /// pro Minute – deshalb sucht MUKI erst, wenn du die Suche abschickst.
    public static func searchURL(query: String, pageSize: Int = 20) -> URL? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return nil }
        var components = URLComponents(string: "https://world.openfoodfacts.org/cgi/search.pl")
        components?.queryItems = [
            URLQueryItem(name: "search_terms", value: trimmed),
            URLQueryItem(name: "search_simple", value: "1"),
            URLQueryItem(name: "action", value: "process"),
            URLQueryItem(name: "json", value: "1"),
            URLQueryItem(name: "lc", value: "de"),
            URLQueryItem(name: "page_size", value: String(pageSize)),
            URLQueryItem(name: "fields", value: requestedFields.joined(separator: ",")),
        ]
        return components?.url
    }

    /// Treffer einer Suche – nur Produkte mit vollständigen Nährwerten und Barcode.
    public static func parseSearch(_ data: Data) throws -> [FoodProductData] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ParseError.invalidJSON
        }
        let products = root["products"] as? [[String: Any]] ?? []
        return products.compactMap { product in
            guard let code = product["code"] as? String, !code.isEmpty else { return nil }
            let parsed = parseProduct(product, fallbackBarcode: code)
            return parsed.per100g == nil ? nil : parsed
        }
    }

    /// `nil`, wenn das Produkt nicht gefunden wurde (`status` 0).
    public static func parse(_ data: Data, barcode: String) throws -> FoodProductData? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ParseError.invalidJSON
        }
        if let status = number(root["status"]), status == 0 { return nil }
        guard let product = root["product"] as? [String: Any] else { return nil }
        return parseProduct(product, fallbackBarcode: (root["code"] as? String) ?? barcode)
    }

    static func parseProduct(_ product: [String: Any], fallbackBarcode barcode: String) -> FoodProductData {

        let name = [product["product_name_de"], product["product_name"], product["generic_name_de"]]
            .compactMap { ($0 as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? "Unbekanntes Produkt"
        let brand = (product["brands"] as? String)?
            .split(separator: ",").first
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .flatMap { $0.isEmpty ? nil : $0 }

        let nutriments = product["nutriments"] as? [String: Any] ?? [:]
        var convertedFromKJ = false
        var kcal = number(nutriments["energy-kcal_100g"])
        if kcal == nil, let kJ = number(nutriments["energy-kj_100g"]) ?? number(nutriments["energy_100g"]) {
            // `energy_100g` ist laut API-Doku in kJ.
            kcal = kJ / kilojoulePerKilocalorie
            convertedFromKJ = true
        }
        let protein = number(nutriments["proteins_100g"])
        let carbs = number(nutriments["carbohydrates_100g"])
        let fat = number(nutriments["fat_100g"])
        let fiber = number(nutriments["fiber_100g"])

        var per100g: Nutrients?
        if let kcal, let protein, let carbs, let fat {
            per100g = Nutrients(kcal: kcal, proteinGrams: protein, carbsGrams: carbs, fatGrams: fat, fiberGrams: fiber)
        }

        let servingGrams = number(product["serving_quantity"]).flatMap { $0 > 0 ? $0 : nil }
        let servingLabel = (product["serving_size"] as? String).flatMap { $0.isEmpty ? nil : $0 }

        return FoodProductData(
            barcode: (product["code"] as? String) ?? barcode,
            name: name,
            brand: brand,
            per100g: per100g,
            servingGrams: servingGrams,
            servingLabel: servingLabel,
            energyConvertedFromKJ: convertedFromKJ
        )
    }

    /// Zahl aus JSON-Zahl oder Text („12,5“ / „12.5“).
    static func number(_ value: Any?) -> Double? {
        switch value {
        case let value as Double: return value.isFinite ? value : nil
        case let value as Int: return Double(value)
        case let value as NSNumber: return value.doubleValue
        case let value as String:
            let normalized = value.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
            return Double(normalized)
        default: return nil
        }
    }
}
