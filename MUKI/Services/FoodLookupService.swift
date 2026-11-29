import Foundation
import MUKICore

enum FoodLookupError: LocalizedError {
    case invalidBarcode
    case server(status: Int)
    case offline

    var errorDescription: String? {
        switch self {
        case .invalidBarcode: String(localized: "Der Barcode ist ungültig.")
        case .server(let status): String(localized: "Open Food Facts antwortet nicht (Fehler \(status)). Versuch es später noch einmal.")
        case .offline: String(localized: "Keine Internetverbindung.")
        }
    }
}

/// Sucht Produkte per Barcode. Als Protokoll, damit Previews ohne Netzwerk auskommen.
protocol FoodLookupService: Sendable {
    /// `nil`, wenn das Produkt nicht in der Datenbank ist.
    func product(barcode: String) async throws -> FoodProductData?
    /// Volltextsuche nach Produkten (z. B. „Skyr“, „Fromed Whey“).
    func search(query: String) async throws -> [FoodProductData]
}

/// Open Food Facts (freie Datenbank, kein API-Key nötig).
struct OpenFoodFactsService: FoodLookupService {
    /// Open Food Facts verlangt einen eigenen User-Agent.
    static let userAgent = "MUKI/1.0 (privat)"

    var session: URLSession = .shared

    func search(query: String) async throws -> [FoodProductData] {
        guard let url = OpenFoodFactsParser.searchURL(query: query) else { return [] }
        let (data, status) = try await fetch(url, timeout: 15)
        guard (200..<300).contains(status) else { throw FoodLookupError.server(status: status) }
        return try OpenFoodFactsParser.parseSearch(data)
    }

    func product(barcode: String) async throws -> FoodProductData? {
        guard let url = OpenFoodFactsParser.url(barcode: barcode) else { throw FoodLookupError.invalidBarcode }
        let (data, status) = try await fetch(url, timeout: 10)
        // Bei unbekannten Produkten antwortet die API mit 404 und `status: 0`.
        if status == 404 { return nil }
        guard (200..<300).contains(status) else { throw FoodLookupError.server(status: status) }
        return try OpenFoodFactsParser.parse(data, barcode: barcode)
    }

    private func fetch(_ url: URL, timeout: TimeInterval) async throws -> (Data, Int) {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where [.notConnectedToInternet, .networkConnectionLost, .timedOut].contains(error.code) {
            throw FoodLookupError.offline
        }
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 200)
    }
}

/// Für Previews und Simulator.
struct MockFoodLookupService: FoodLookupService {
    func search(query: String) async throws -> [FoodProductData] {
        try await Task.sleep(for: .milliseconds(400))
        return [
            FoodProductData(
                barcode: "4000000000017", name: "\(query) (Beispielprodukt)", brand: "Beispielmarke",
                per100g: Nutrients(kcal: 60, proteinGrams: 0.8, carbsGrams: 13, fatGrams: 0.3),
                servingGrams: nil, servingLabel: nil
            ),
        ]
    }

    func product(barcode: String) async throws -> FoodProductData? {
        try await Task.sleep(for: .milliseconds(400))
        if barcode.hasSuffix("0000") { return nil }
        return FoodProductData(
            barcode: barcode,
            name: "Skyr Natur",
            brand: "Beispielmarke",
            per100g: Nutrients(kcal: 63, proteinGrams: 11, carbsGrams: 4, fatGrams: 0.2),
            servingGrams: 150,
            servingLabel: "1 Becher (150 g)"
        )
    }
}
