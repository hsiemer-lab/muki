import Foundation
import Testing
@testable import MUKICore

@Suite("Open Food Facts")
struct OpenFoodFactsTests {
    @Test("Vollständiges Produkt")
    func fullProduct() throws {
        let json = """
        {"code":"4000417025005","status":1,"status_verbose":"product found","product":{
          "code":"4000417025005","product_name":"Magerquark","product_name_de":"Magerquark 0,2 %",
          "brands":"Milsani, Aldi","serving_quantity":"250","serving_size":"250 g",
          "nutriments":{"energy-kcal_100g":67,"proteins_100g":12,"carbohydrates_100g":"4,1","fat_100g":0.2,"fiber_100g":0}
        }}
        """
        let product = try #require(try OpenFoodFactsParser.parse(Data(json.utf8), barcode: "4000417025005"))
        #expect(product.name == "Magerquark 0,2 %")
        #expect(product.brand == "Milsani")
        #expect(product.servingGrams == 250)
        #expect(product.servingLabel == "250 g")
        let per100g = try #require(product.per100g)
        #expect(per100g.kcal == 67)
        #expect(abs(per100g.carbsGrams - 4.1) < 0.0001)
        #expect(!product.energyConvertedFromKJ)
    }

    @Test("Nicht gefunden → nil")
    func notFound() throws {
        let json = #"{"code":"1234567890128","status":0,"status_verbose":"product not found"}"#
        #expect(try OpenFoodFactsParser.parse(Data(json.utf8), barcode: "1234567890128") == nil)
    }

    @Test("Nur kJ angegeben → umgerechnet")
    func kilojoules() throws {
        let json = """
        {"status":1,"product":{"product_name":"Saft","nutriments":{"energy-kj_100g":192,"proteins_100g":0.5,"carbohydrates_100g":10,"fat_100g":0}}}
        """
        let product = try #require(try OpenFoodFactsParser.parse(Data(json.utf8), barcode: "40000000"))
        #expect(product.energyConvertedFromKJ)
        #expect(abs((product.per100g?.kcal ?? 0) - 45.89) < 0.01)
        #expect(product.barcode == "40000000")
    }

    @Test("Fehlende Nährwerte → per100g nil, Name-Fallback")
    func incomplete() throws {
        let json = #"{"status":1,"product":{"product_name":"","nutriments":{"proteins_100g":3}}}"#
        let product = try #require(try OpenFoodFactsParser.parse(Data(json.utf8), barcode: "40000000"))
        #expect(product.per100g == nil)
        #expect(product.name == "Unbekanntes Produkt")
    }

    @Test("Ungültiges JSON wirft Fehler")
    func invalid() {
        #expect(throws: OpenFoodFactsParser.ParseError.invalidJSON) {
            try OpenFoodFactsParser.parse(Data("<html>".utf8), barcode: "40000000")
        }
    }

    @Test("Barcode-Prüfung")
    func barcodes() {
        #expect(OpenFoodFactsParser.isValidBarcode("4000417025005"))
        #expect(!OpenFoodFactsParser.isValidBarcode("40004170250"))
        #expect(!OpenFoodFactsParser.isValidBarcode("40004170250a5"))
        #expect(OpenFoodFactsParser.hasValidCheckDigit("4006381333931"))
        #expect(!OpenFoodFactsParser.hasValidCheckDigit("4006381333932"))
        #expect(OpenFoodFactsParser.hasValidCheckDigit("96385074"))
    }

    @Test("URL mit Feldauswahl")
    func url() throws {
        let url = try #require(OpenFoodFactsParser.url(barcode: "4000417025005"))
        #expect(url.absoluteString.hasPrefix("https://world.openfoodfacts.org/api/v2/product/4000417025005.json?fields="))
        #expect(OpenFoodFactsParser.url(barcode: "abc") == nil)
    }
}
