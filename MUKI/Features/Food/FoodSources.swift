import Foundation
import MUKICore
import SwiftData

/// Legt Lebensmittel aus Basisliste, Online-Suche oder KI-Schätzung im eigenen Katalog an –
/// ohne Duplikate (Basisliste über `catalogID`, Produkte über den Barcode).
@MainActor
enum FoodSources {
    static var languageCode: String? { Locale.current.language.languageCode?.identifier }

    static func item(for catalog: CatalogFood, in context: ModelContext) -> FoodItem {
        // #Predicate vergleicht Optionals nur mit Optionals.
        let id: String? = catalog.id
        var descriptor = FetchDescriptor<FoodItem>(predicate: #Predicate { $0.catalogID == id })
        descriptor.fetchLimit = 1
        if let existing = try? context.fetch(descriptor).first { return existing }
        let item = FoodItem(name: catalog.name(languageCode: languageCode), per100g: catalog.per100g, source: .catalog)
        item.catalogID = catalog.id
        item.servingGrams = catalog.portion?.grams
        item.servingLabel = catalog.portion.map { languageCode == "de" ? $0.de : $0.en }
        context.insert(item)
        try? context.save()
        return item
    }

    static func item(for product: FoodProductData, in context: ModelContext) -> FoodItem? {
        guard let per100g = product.per100g else { return nil }
        let code: String? = product.barcode
        var descriptor = FetchDescriptor<FoodItem>(predicate: #Predicate { $0.barcode == code })
        descriptor.fetchLimit = 1
        if let existing = try? context.fetch(descriptor).first { return existing }
        let item = FoodItem(product: product, per100g: per100g)
        context.insert(item)
        try? context.save()
        return item
    }

    static func item(forAIEstimate estimate: AIComponent, in context: ModelContext) -> FoodItem {
        let (per100g, _) = SuggestionReview.sanitize(per100g: estimate.portion)
        let item = FoodItem(name: estimate.name, per100g: per100g, source: .aiEstimate)
        context.insert(item)
        try? context.save()
        return item
    }

    /// Für einen KI-Vorschlag die verlässlichsten Werte finden:
    /// eigene Lebensmittel → Basisliste → KI-Schätzung.
    static func suggestion(for component: AIComponent, myFoods: [FoodItem]) -> MealComponentSuggestion {
        let grams = SuggestionReview.clampGrams(component.grams)
        let normalized = component.name.lowercased()
        if let own = myFoods.first(where: { $0.name.lowercased() == normalized }) {
            return MealComponentSuggestion(name: own.name, grams: grams, per100g: own.per100g, confidence: component.confidence, valueSource: .myFoods)
        }
        if let catalog = FoodCatalog.search(component.name, limit: 1).first,
           FoodCatalog.normalize(catalog.de) == FoodCatalog.normalize(component.name)
            || FoodCatalog.normalize(catalog.en) == FoodCatalog.normalize(component.name)
            || catalog.synonyms.map(FoodCatalog.normalize).contains(FoodCatalog.normalize(component.name)) {
            return MealComponentSuggestion(
                name: catalog.name(languageCode: languageCode), grams: grams, per100g: catalog.per100g,
                confidence: component.confidence, valueSource: .catalog(id: catalog.id)
            )
        }
        let (per100g, _) = SuggestionReview.sanitize(per100g: SuggestionReview.per100g(portion: component.portion, grams: max(component.grams, 1)))
        return MealComponentSuggestion(name: component.name, grams: grams, per100g: per100g, confidence: component.confidence, valueSource: .aiEstimate)
    }

    /// FoodItem für einen bestätigten Vorschlag.
    static func item(for suggestion: MealComponentSuggestion, myFoods: [FoodItem], in context: ModelContext) -> FoodItem {
        switch suggestion.valueSource {
        case .myFoods:
            if let own = myFoods.first(where: { $0.name == suggestion.name }) { return own }
        case .catalog(let id):
            if let catalog = FoodCatalog.all.first(where: { $0.id == id }) { return item(for: catalog, in: context) }
        case .aiEstimate:
            break
        }
        let item = FoodItem(name: suggestion.name, per100g: suggestion.per100g, source: .aiEstimate)
        context.insert(item)
        return item
    }
}
