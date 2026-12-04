import Foundation
import MUKICore
import SwiftData

/// Woher ein Lebensmittel stammt.
enum FoodItemSource: String, Codable, CaseIterable {
    case openFoodFacts
    case manual
    /// Aus der eingebauten Basisliste (Richtwerte).
    case catalog
    /// Von der On-Device-KI geschätzt.
    case aiEstimate
    /// Supplement mit Nährwerten (z. B. Proteinpulver).
    case supplement
    /// Getränk aus dem Getränkezähler.
    case drink
    /// Eigenes Rezept (aus Zutaten berechnet).
    case recipe
}

/// Wie ein Eintrag erfasst wurde.
enum FoodEntrySource: String, Codable, CaseIterable {
    case barcode
    case photo
    case text
    case manual
    /// Aus Favoriten, „Zuletzt“ oder Suche.
    case list
    /// „Gestern wiederholen“.
    case repeated
    /// Eigene Mahlzeit.
    case template
    /// Abgehaktes Supplement mit Nährwerten.
    case supplement
    /// Portion aus dem Getränkezähler.
    case drink
}

/// Ein Lebensmittel mit Nährwerten pro 100 g (lokaler Katalog und Cache für Open Food Facts).
@Model
final class FoodItem {
    var id: UUID = UUID()
    var name: String = ""
    var brand: String?
    var barcode: String?
    var kcalPer100g: Double = 0
    var proteinPer100g: Double = 0
    var carbsPer100g: Double = 0
    var fatPer100g: Double = 0
    var fiberPer100g: Double?
    /// Alkohol in g pro 100 g (bei Getränken pro 100 ml) – in den kcal enthalten.
    var alcoholPer100g: Double?
    /// ID in der eingebauten Basisliste (`CatalogFood.id`), damit sie nicht doppelt angelegt wird.
    var catalogID: String?
    var servingGrams: Double?
    var servingLabel: String?
    var sourceRaw: String = FoodItemSource.manual.rawValue
    /// `true`, wenn die Energie aus kJ umgerechnet wurde (Hinweis im UI).
    var energyConvertedFromKJ: Bool = false
    var isFavorite: Bool = false
    var lastUsedGrams: Double?
    var lastUsedAt: Date?
    var createdAt: Date = Date.now

    @Relationship(deleteRule: .nullify, inverse: \FoodEntry.item)
    var entries: [FoodEntry] = []
    @Relationship(deleteRule: .cascade, inverse: \MealTemplateItem.item)
    var templateUses: [MealTemplateItem] = []

    init(name: String, brand: String? = nil, barcode: String? = nil, per100g: Nutrients, source: FoodItemSource) {
        self.name = name
        self.brand = brand
        self.barcode = barcode
        self.sourceRaw = source.rawValue
        self.per100g = per100g
    }

    convenience init(product: FoodProductData, per100g: Nutrients) {
        self.init(name: product.name, brand: product.brand, barcode: product.barcode, per100g: per100g, source: .openFoodFacts)
        servingGrams = product.servingGrams
        servingLabel = product.servingLabel
        energyConvertedFromKJ = product.energyConvertedFromKJ
    }

    var source: FoodItemSource { FoodItemSource(rawValue: sourceRaw) ?? .manual }

    var per100g: Nutrients {
        get {
            Nutrients(
                kcal: kcalPer100g, proteinGrams: proteinPer100g, carbsGrams: carbsPer100g, fatGrams: fatPer100g,
                fiberGrams: fiberPer100g, alcoholGrams: alcoholPer100g
            )
        }
        set {
            kcalPer100g = newValue.kcal
            proteinPer100g = newValue.proteinGrams
            carbsPer100g = newValue.carbsGrams
            fatPer100g = newValue.fatGrams
            fiberPer100g = newValue.fiberGrams
            alcoholPer100g = newValue.alcoholGrams
        }
    }

    var plausibility: NutritionPlausibility.Result { NutritionPlausibility.check(per100g: per100g) }

    var isAlcoholic: Bool { (alcoholPer100g ?? 0) >= 0.5 }

    /// Lesbare Herkunft der Nährwerte.
    var sourceDescription: String {
        switch source {
        case .openFoodFacts: "Open Food Facts"
        case .manual: String(localized: "selbst eingegeben")
        case .catalog: String(localized: "MUKI-Basisliste (Richtwerte)")
        case .aiEstimate: String(localized: "KI-Schätzung auf dem iPhone – bitte prüfen")
        case .supplement: String(localized: "Supplement")
        case .drink: String(localized: "Getränkezähler")
        case .recipe: String(localized: "Eigenes Rezept (aus den Zutaten berechnet)")
        }
    }

    /// Anzeigename inkl. Marke.
    var displayName: String {
        guard let brand, !brand.isEmpty else { return name }
        return "\(name) · \(brand)"
    }
}

/// Ein gegessener Eintrag. Name und Nährwerte werden beim Erfassen kopiert,
/// damit spätere Änderungen am Lebensmittel das Tagebuch nicht rückwirkend verändern.
@Model
final class FoodEntry {
    var id: UUID = UUID()
    var item: FoodItem?
    var name: String = ""
    var brand: String?
    var grams: Double = 0
    var kcalPer100g: Double = 0
    var proteinPer100g: Double = 0
    var carbsPer100g: Double = 0
    var fatPer100g: Double = 0
    var fiberPer100g: Double?
    var alcoholPer100g: Double?
    var mealRaw: String = MealType.snack.rawValue
    var date: Date = Date.now
    var sourceRaw: String = FoodEntrySource.manual.rawValue
    /// UUIDs der Samples in Apple Health (zum Aktualisieren/Löschen).
    var healthKitUUIDs: [UUID] = []
    /// `true`, solange der aktuelle Stand noch nicht nach Apple Health geschrieben wurde.
    var healthSyncPending: Bool = true
    var createdAt: Date = Date.now

    init(item: FoodItem, grams: Double, meal: MealType, date: Date, source: FoodEntrySource) {
        self.item = item
        self.name = item.name
        self.brand = item.brand
        self.grams = grams
        self.mealRaw = meal.rawValue
        self.date = date
        self.sourceRaw = source.rawValue
        self.per100g = item.per100g
    }

    /// Kopie eines bestehenden Eintrags (z. B. „Gestern wiederholen“).
    init(copying other: FoodEntry, date: Date, meal: MealType? = nil, source: FoodEntrySource) {
        self.item = other.item
        self.name = other.name
        self.brand = other.brand
        self.grams = other.grams
        self.mealRaw = (meal ?? other.meal).rawValue
        self.date = date
        self.sourceRaw = source.rawValue
        self.per100g = other.per100g
    }

    var meal: MealType {
        get { MealType(rawValue: mealRaw) ?? .snack }
        set { mealRaw = newValue.rawValue }
    }

    var source: FoodEntrySource { FoodEntrySource(rawValue: sourceRaw) ?? .manual }

    var per100g: Nutrients {
        get {
            Nutrients(
                kcal: kcalPer100g, proteinGrams: proteinPer100g, carbsGrams: carbsPer100g, fatGrams: fatPer100g,
                fiberGrams: fiberPer100g, alcoholGrams: alcoholPer100g
            )
        }
        set {
            kcalPer100g = newValue.kcal
            proteinPer100g = newValue.proteinGrams
            carbsPer100g = newValue.carbsGrams
            fatPer100g = newValue.fatGrams
            fiberPer100g = newValue.fiberGrams
            alcoholPer100g = newValue.alcoholGrams
        }
    }

    var nutrients: Nutrients { PortionCalculator.nutrients(per100g: per100g, grams: grams) }

    var intakeItem: IntakeItem { IntakeItem(date: date, meal: meal, grams: grams, per100g: per100g) }

    var isAlcoholic: Bool { (alcoholPer100g ?? 0) >= 0.5 }
}

/// Eigene Mahlzeit: Kombination mehrerer Lebensmittel mit festen Mengen.
@Model
final class MealTemplate {
    var id: UUID = UUID()
    var name: String = ""
    var createdAt: Date = Date.now
    var lastUsedAt: Date?
    @Relationship(deleteRule: .cascade, inverse: \MealTemplateItem.template)
    var items: [MealTemplateItem] = []

    init(name: String) {
        self.name = name
    }

    var sortedItems: [MealTemplateItem] { items.sorted { $0.position < $1.position } }

    var nutrients: Nutrients {
        items.reduce(Nutrients.zero) { total, part in
            guard let item = part.item else { return total }
            return total + PortionCalculator.nutrients(per100g: item.per100g, grams: part.grams)
        }
    }
}

@Model
final class MealTemplateItem {
    var template: MealTemplate?
    var item: FoodItem?
    var grams: Double = 0
    var position: Int = 0

    init(item: FoodItem, grams: Double, position: Int) {
        self.item = item
        self.grams = grams
        self.position = position
    }
}

/// Status eines Tages, z. B. „Tag nicht vollständig“.
@Model
final class DayStatus {
    /// `DayKey.description`, z. B. „2026-11-29“.
    var dayKey: String = ""
    var markedIncomplete: Bool = false

    init(day: DayKey, markedIncomplete: Bool) {
        self.dayKey = day.description
        self.markedIncomplete = markedIncomplete
    }
}
