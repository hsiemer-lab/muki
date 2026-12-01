import Foundation
import Testing
@testable import MUKICore

@Suite("Rezepte")
struct RecipeTests {
    let rice = RecipeCalculator.Ingredient(name: "Reis roh", grams: 300, per100g: Nutrients(kcal: 350, proteinGrams: 7, carbsGrams: 78, fatGrams: 1))
    let chicken = RecipeCalculator.Ingredient(name: "Hähnchen", grams: 500, per100g: Nutrients(kcal: 110, proteinGrams: 23, carbsGrams: 0, fatGrams: 1.5))

    @Test("Summe, pro Portion und pro 100 g gekocht")
    func calculate() throws {
        let result = try #require(RecipeCalculator.calculate([rice, chicken], portions: 4, cookedWeight: 1500))
        #expect(result.total.kcal == 1600)
        #expect(result.perPortion.kcal == 400)
        #expect(abs(result.perPortion.proteinGrams - 34) < 0.001)
        #expect(result.portionGrams == 375)
        #expect(abs(result.per100g.kcal - 106.667) < 0.01)
    }

    @Test("Ohne gekochtes Gewicht zählt die Summe der Zutaten; leere Rezepte gehen nicht")
    func fallback() throws {
        let result = try #require(RecipeCalculator.calculate([rice, chicken], portions: 2, cookedWeight: nil))
        #expect(result.finishedGrams == 800)
        #expect(result.per100g.kcal == 200)
        #expect(RecipeCalculator.calculate([], portions: 2, cookedWeight: nil) == nil)
        #expect(RecipeCalculator.calculate([rice], portions: 0, cookedWeight: nil) == nil)
    }
}

@Suite("Was passt heute noch?")
struct FitSuggestionTests {
    let skyr = FitSuggestions.Candidate(id: "skyr", name: "Skyr", portionGrams: 250, per100g: Nutrients(kcal: 63, proteinGrams: 11, carbsGrams: 4, fatGrams: 0.2), timesEaten: 5)
    let pizza = FitSuggestions.Candidate(id: "pizza", name: "Pizza", portionGrams: 400, per100g: Nutrients(kcal: 250, proteinGrams: 10, carbsGrams: 30, fatGrams: 10), timesEaten: 1)
    let chocolate = FitSuggestions.Candidate(id: "choc", name: "Schokolade", portionGrams: 25, per100g: Nutrients(kcal: 540, proteinGrams: 7, carbsGrams: 55, fatGrams: 31), timesEaten: 2)
    let pasta = FitSuggestions.Candidate(id: "pasta", name: "Nudeln mit Hähnchen", portionGrams: 400, per100g: Nutrients(kcal: 140, proteinGrams: 10, carbsGrams: 18, fatGrams: 3), timesEaten: 0)

    @Test("Große Eiweißlücke: eiweißreich vorn; zu große Portionen fallen raus")
    func proteinGap() {
        let result = FitSuggestions.rank([pizza, chocolate, skyr, pasta], remainingKcal: 600, proteinGapGrams: 40)
        #expect(result.first?.id == "skyr")
        #expect(!result.contains { $0.id == "pizza" }) // 1000 kcal > Rest
        #expect(result.first?.reasons.contains(.proteinRich) == true)
    }

    @Test("Kaum Rest: keine Vorschläge; doppelte Namen nur einmal")
    func edgeCases() {
        #expect(FitSuggestions.rank([skyr], remainingKcal: 40, proteinGapGrams: 20).isEmpty)
        let duplicate = FitSuggestions.Candidate(id: "skyr2", name: "skyr", portionGrams: 150, per100g: skyr.per100g, timesEaten: 0)
        #expect(FitSuggestions.rank([skyr, duplicate], remainingKcal: 500, proteinGapGrams: 0).count == 1)
    }
}
