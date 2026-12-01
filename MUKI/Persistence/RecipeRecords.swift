import Foundation
import MUKICore
import SwiftData

/// Eigenes Rezept: Zutaten (roh), Portionen, optional Gewicht nach dem Kochen.
/// Das Ergebnis ist ein normales Lebensmittel (`foodItem`, Quelle „Rezept“) – erfassen wie alles andere.
@Model
final class Recipe {
    var id: UUID = UUID()
    var name: String = ""
    var portions: Int = 2
    /// Gewicht des fertigen Gerichts in g (0 = Summe der Zutaten).
    var cookedWeightGrams: Double = 0
    var ingredientsData: Data?
    var createdAt: Date = Date.now
    @Relationship(deleteRule: .nullify) var foodItem: FoodItem?

    init(name: String) {
        self.name = name
    }

    var ingredients: [RecipeCalculator.Ingredient] {
        get { ingredientsData.flatMap { try? JSONDecoder().decode([RecipeCalculator.Ingredient].self, from: $0) } ?? [] }
        set { ingredientsData = try? JSONEncoder().encode(newValue) }
    }

    var result: RecipeCalculator.Result? {
        RecipeCalculator.calculate(ingredients, portions: portions, cookedWeight: cookedWeightGrams > 0 ? cookedWeightGrams : nil)
    }

    /// Lebensmittel anlegen bzw. aktualisieren (pro 100 g fertiges Gericht, 1 Portion als Vorschlag).
    func syncFoodItem(in context: ModelContext) {
        guard let result else { return }
        let item = foodItem ?? {
            let new = FoodItem(name: name, per100g: result.per100g, source: .recipe)
            context.insert(new)
            foodItem = new
            return new
        }()
        item.name = name
        item.per100g = result.per100g
        item.servingGrams = result.portionGrams
        item.servingLabel = String(localized: "1 Portion (\(Fmt.number(result.portionGrams)) g)")
    }
}
