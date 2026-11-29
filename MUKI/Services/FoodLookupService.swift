import Foundation
import MUKICore

enum FoodLookupError: LocalizedError {
    case invalidBarcode
    case server(status: Int)
    case offline

    var errorDescription: String? {
        switch self {
        case .invalidBarcode: "Der Barcode ist ungültig."
        case .server(let status): "Open Food Facts antwortet nicht (Fehler \(status)). Versuch es später noch einmal."
        case .offline: "Keine Internetverbindung."
        }
    }
}

/// Sucht Produkte per Barcode. Als Protokoll, damit Previews ohne Netzwerk auskommen.
protocol FoodLookupService: Sendable {
    /// `nil`, wenn das Produkt nicht in der Datenbank ist.
    func product(barcode: String) async throws -> FoodProductData?
}

/// Open Food Facts (freie Datenbank, kein API-Key nötig).
struct OpenFoodFactsService: FoodLookupService {
    /// Open Food Facts verlangt einen eigenen User-Agent.
    static let userAgent = "MUKI/1.0 (privat)"

    var session: URLSession = .shared

    func product(barcode: String) async throws -> FoodProductData? {
        guard let url = OpenFoodFactsParser.url(barcode: barcode) else { throw FoodLookupError.invalidBarcode }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where [.notConnectedToInternet, .networkConnectionLost, .timedOut].contains(error.code) {
            throw FoodLookupError.offline
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 200
        // Bei unbekannten Produkten antwortet die API mit 404 und `status: 0`.
        if status == 404 { return nil }
        guard (200..<300).contains(status) else { throw FoodLookupError.server(status: status) }
        return try OpenFoodFactsParser.parse(data, barcode: barcode)
    }
}

/// Für Previews und Simulator.
struct MockFoodLookupService: FoodLookupService {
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
