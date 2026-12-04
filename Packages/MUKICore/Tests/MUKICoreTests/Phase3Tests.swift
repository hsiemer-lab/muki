import Foundation
import Testing
@testable import MUKICore

@Suite("Wochenbudget")
struct WeeklyBudgetTests {
    let calendar = TestCalendar.utc
    // 2026-11-02 ist ein Montag.
    let monday = DayKey(year: 2026, month: 11, day: 2)
    func day(_ offset: Int) -> DayKey { monday.adding(days: offset, calendar: calendar) }
    func eaten(_ kcal: Double, _ offset: Int, complete: Bool = true) -> (DayKey, DailyIntakeRecord) {
        (day(offset), DailyIntakeRecord(day: day(offset), kcal: kcal, isComplete: complete))
    }

    @Test("Woche beginnt am Montag")
    func weekStart() {
        #expect(WeeklyBudget.weekStart(of: day(0), calendar: calendar) == monday)
        #expect(WeeklyBudget.weekStart(of: day(6), calendar: calendar) == monday)
        #expect(WeeklyBudget.weekStart(of: day(7), calendar: calendar) == day(7))
    }

    @Test("Ohne Abweichung: jeden Tag das Grundziel")
    func neutral() {
        let plan = WeeklyBudget.plan(today: day(0), baseTargetKcal: 2000, minimumKcal: 1500, eaten: [:], plannedExtras: [:], calendar: calendar)
        #expect(plan.todayTargetKcal == 2000)
        #expect(plan.weeklyBudgetKcal == 14_000)
        #expect(plan.unabsorbedKcal == 0)
    }

    @Test("Genuss am Samstag verteilt sich sanft auf die anderen Tage")
    func plannedTreat() {
        let plan = WeeklyBudget.plan(today: day(0), baseTargetKcal: 2000, minimumKcal: 1500, eaten: [:], plannedExtras: [day(5): 900], calendar: calendar)
        #expect(plan.todayTargetKcal == 1850) // 900 / 6
        #expect(plan.days[5].targetKcal == 2900)
        #expect(abs(plan.days.map(\.targetKcal).reduce(0, +) - 14_000) < 0.01)
    }

    @Test("Glühwein-Abend am Dienstag: Rest der Woche höchstens 200 kcal weniger, Rest fließt in den Trend")
    func overspentIsCapped() {
        let eatenDays = Dictionary(uniqueKeysWithValues: [eaten(2000, 0), eaten(3800, 1)])
        let plan = WeeklyBudget.plan(today: day(2), baseTargetKcal: 2000, minimumKcal: 1500, eaten: eatenDays, plannedExtras: [:], calendar: calendar)
        #expect(plan.pastDeviationKcal == 1800)
        // 1800 / 5 = 360 → begrenzt auf 200
        #expect(plan.todayTargetKcal == 1800)
        #expect(abs(plan.unabsorbedKcal - 800) < 0.01)
    }

    @Test("Wenig gegessen: bis zu 200 kcal mehr an den Folgetagen")
    func underspent() {
        let eatenDays = Dictionary(uniqueKeysWithValues: [eaten(1700, 0), eaten(1800, 1), eaten(1900, 2)])
        let plan = WeeklyBudget.plan(today: day(3), baseTargetKcal: 2000, minimumKcal: 1500, eaten: eatenDays, plannedExtras: [:], calendar: calendar)
        #expect(plan.todayTargetKcal == 2150) // 600 / 4
    }

    @Test("Unvollständige Tage zählen wie geplant, nie unter Mindestzufuhr")
    func incompleteAndMinimum() {
        let eatenDays = Dictionary(uniqueKeysWithValues: [eaten(500, 0, complete: false), eaten(5000, 1)])
        let plan = WeeklyBudget.plan(today: day(2), baseTargetKcal: 1600, minimumKcal: 1500, eaten: eatenDays, plannedExtras: [:], calendar: calendar)
        #expect(plan.days[0].countedAsPlanned)
        #expect(plan.todayTargetKcal == 1500)
    }

    @Test("Heute zählt nicht als vergangen (Ziel springt nicht beim Essen)")
    func todayNotCounted() {
        let a = WeeklyBudget.plan(today: day(2), baseTargetKcal: 2000, minimumKcal: 1500, eaten: [:], plannedExtras: [:], calendar: calendar)
        let b = WeeklyBudget.plan(today: day(2), baseTargetKcal: 2000, minimumKcal: 1500, eaten: Dictionary(uniqueKeysWithValues: [eaten(2500, 2)]), plannedExtras: [:], calendar: calendar)
        #expect(a.todayTargetKcal == b.todayTargetKcal)
    }

    @Test("Tagesbilanz nutzt das Wochenziel")
    func balanceUsesWeek() {
        let energy = (0..<7).map { DailyEnergy(day: day(-7 + $0), basalKcal: 1800, activeKcal: 700) }
        let trend = [TrendPoint(day: day(0), measured: 85, trend: 85)]
        let balance = DailyBalanceCalculator.compute(
            DailyBalanceInput(
                profile: .sample(), today: day(0), energy: energy, weightTrend: trend, eatenKcal: 500,
                weekIntake: [:], plannedExtras: [day(5): 600]
            ),
            calendar: calendar
        )
        // TDEE 2500 − 400 = 2100, minus 600 / 6 = 2000
        #expect(balance.calorieTarget?.targetKcal == 2100)
        #expect(balance.todayTargetKcal == 2000)
        #expect(balance.remainingKcal == 1500)
    }
}

@Suite("Prognose & Hinweise")
struct ForecastTests {
    let calendar = TestCalendar.utc

    func trend(start: Double, perDay: Double, days: Int) -> [TrendPoint] {
        (0..<days).map { TrendPoint(day: .at($0), measured: nil, trend: start + perDay * Double($0)) }
    }

    @Test("Zieldatum aus der Steigung der letzten 28 Tage")
    func expectedDate() {
        let points = trend(start: 90, perDay: -0.1, days: 28) // letzter Trend 87,3
        guard case let .expected(day, daysFromNow, perWeek) = Forecast.toTarget(trend: points, target: 85, calendar: calendar) else {
            Issue.record("Erwartete Prognose")
            return
        }
        #expect(daysFromNow == 23)
        #expect(day == DayKey.at(27 + 23))
        #expect(abs(perWeek + 0.7) < 1e-9)
    }

    @Test("Keine Prognose gegen die Zielrichtung oder bei zu wenig Daten")
    func noForecast() {
        let rising = trend(start: 85, perDay: 0.05, days: 28)
        if case .notHeadingThere = Forecast.toTarget(trend: rising, target: 80, calendar: calendar) {} else { Issue.record("Erwartet: notHeadingThere") }
        #expect(Forecast.toTarget(trend: trend(start: 85, perDay: -0.1, days: 10), target: 80, calendar: calendar) == .notEnoughData)
        #expect(Forecast.toTarget(trend: trend(start: 80.1, perDay: 0, days: 20), target: 80, calendar: calendar) == .reached)
    }

    @Test("Zu schnelles Abnehmen wird als freundlicher Tipp gemeldet")
    func losingFast() {
        // 1,4 kg/Woche bei 90 kg = 1,6 %/Woche
        let input = InsightCalculator.Input(mode: .recomposition, weightTrend: trend(start: 90, perDay: -0.2, days: 28), recentIntake: [], proteinTargetGrams: nil, trainingsThisWeek: 3)
        let insights = InsightCalculator.insights(input)
        #expect(insights.contains { if case .losingFast = $0 { true } else { false } })
        // Erfolge zuerst
        #expect(insights.first.map { if case .trendOnTrack = $0 { true } else { false } } == true)
        #expect(insights.contains(.trainingsThisWeek(count: 3)))
    }

    @Test("Eiweiß 3 Tage in Folge unter Ziel (nur Rekomposition)")
    func proteinStreak() {
        let low = (0..<3).map { DailyIntakeRecord(day: .at($0), kcal: 2000, proteinGrams: 100, isComplete: true) }
        let recomp = InsightCalculator.Input(mode: .recomposition, weightTrend: [], recentIntake: low, proteinTargetGrams: 160, trainingsThisWeek: 0)
        #expect(InsightCalculator.insights(recomp).contains(.proteinLowStreak(days: 3)))
        let lose = InsightCalculator.Input(mode: .loseWeight, weightTrend: [], recentIntake: low, proteinTargetGrams: 160, trainingsThisWeek: 0)
        #expect(!InsightCalculator.insights(lose).contains(.proteinLowStreak(days: 3)))
    }
}

@Suite("Nährwerttabelle per Foto (Texterkennung)")
struct NutritionLabelTests {
    @Test("Deutsches Etikett mit „davon“-Zeilen")
    func germanLabel() throws {
        let text = """
        Nährwerte pro 100 g
        Brennwert 1046 kJ / 250 kcal
        Fett 12 g
        davon gesättigte Fettsäuren 3,1 g
        Kohlenhydrate 28,5 g
        davon Zucker 9 g
        Ballaststoffe 2,4 g
        Eiweiß 6,2 g
        Salz 0,8 g
        """
        let result = NutritionLabelParser.parse(text)
        let nutrients = try #require(result.nutrients)
        #expect(nutrients.kcal == 250)
        #expect(nutrients.fatGrams == 12)
        #expect(nutrients.carbsGrams == 28.5)
        #expect(nutrients.proteinGrams == 6.2)
        #expect(nutrients.fiberGrams == 2.4)
        #expect(!result.energyFromKJ)
    }

    @Test("Werte in der nächsten Zeile, nur kJ, Englisch")
    func splitColumns() {
        let text = """
        Energy
        840 kJ
        Fat
        < 0.5 g
        Carbohydrate 40 g
        Protein
        3 g
        """
        let result = NutritionLabelParser.parse(text)
        #expect(result.energyFromKJ)
        #expect(abs((result.kcal ?? 0) - 200.76) < 0.1)
        #expect(result.fatGrams == 0.5)
        #expect(result.carbsGrams == 40)
        #expect(result.proteinGrams == 3)
        #expect(result.foundCount == 4)
    }
}

@Suite("Basisliste & Getränke")
struct FoodCatalogTests {
    @Test("„Mandarine“ findet sofort Werte")
    func mandarin() throws {
        let first = try #require(FoodCatalog.search("Mandarine").first)
        #expect(first.de == "Mandarine")
        #expect(first.per100g.kcal == 53)
        #expect(first.portion?.grams == 75)
    }

    @Test("Synonyme, Umlaute und Englisch")
    func synonyms() {
        #expect(FoodCatalog.search("möhre").first?.de == "Karotte")
        #expect(FoodCatalog.search("brotchen").first?.de == "Brötchen")
        #expect(FoodCatalog.search("chicken").first?.de.hasPrefix("Hähnchenbrust") == true)
        #expect(FoodCatalog.search("x").isEmpty)
    }

    @Test("Alle Einträge sind plausibel (Atwater inkl. Alkohol)")
    func allPlausible() {
        for food in FoodCatalog.all {
            let check = NutritionPlausibility.check(per100g: food.per100g)
            #expect(check.isPlausible, "\(food.de): erwartet \(check.expectedKcal), angegeben \(food.per100g.kcal)")
        }
    }

    @Test("Glühwein: 0,2 l ≈ 190 kcal, als alkoholisch erkannt")
    func mulledWine() throws {
        let wine = try #require(FoodCatalog.drinks.first { $0.de == "Glühwein" })
        #expect(wine.isAlcoholic)
        let cup = PortionCalculator.nutrients(per100g: wine.per100g, grams: wine.portion?.grams ?? 0)
        #expect(cup.kcal == 190)
        #expect(FoodCatalog.drinks.first { $0.de == "Cola" }?.isAlcoholic == false)
    }

    @Test("IDs sind eindeutig")
    func uniqueIDs() {
        #expect(Set(FoodCatalog.all.map(\.id)).count == FoodCatalog.all.count)
    }
}

@Suite("KI-Vorschläge prüfen")
struct SuggestionReviewTests {
    @Test("Pro 100 g aus Portion, Energie bei Widerspruch neu berechnet")
    func sanitize() {
        let per100 = SuggestionReview.per100g(portion: Nutrients(kcal: 300, proteinGrams: 20, carbsGrams: 30, fatGrams: 10), grams: 200)
        #expect(per100.kcal == 150)
        #expect(per100.proteinGrams == 10)
        let (fixed, flag) = SuggestionReview.sanitize(per100g: Nutrients(kcal: 900, proteinGrams: 10, carbsGrams: 15, fatGrams: 5))
        #expect(fixed.kcal == 145)
        #expect(flag == .energyRecalculated(originalKcal: 900))
        let (kept, none) = SuggestionReview.sanitize(per100g: Nutrients(kcal: 150, proteinGrams: 10, carbsGrams: 15, fatGrams: 5))
        #expect(kept.kcal == 150 && none == nil)
    }

    @Test("Gelb bei Konfidenz < 0,6, Hinweis bei großen Portionen")
    func flags() {
        let unsure = MealComponentSuggestion(name: "Soße", grams: 450, per100g: .zero, confidence: 0.4, valueSource: .aiEstimate)
        #expect(SuggestionReview.flags(for: unsure) == [.lowConfidence, .largePortion])
        let catalog = MealComponentSuggestion(name: "Banane", grams: 120, per100g: .zero, confidence: 0.4, valueSource: .catalog(id: "Banane"))
        #expect(SuggestionReview.flags(for: catalog).isEmpty)
        #expect(SuggestionReview.clampGrams(-5) == 1)
        #expect(SuggestionReview.clampGrams(.nan) == 100)
    }
}

@Suite("Supplements")
struct SupplementTests {
    let calendar = TestCalendar.utc
    let monday = DayKey(year: 2026, month: 11, day: 2)

    @Test("Fälligkeit nach Plan")
    func due() {
        #expect(SupplementSchedule.isoWeekday(of: monday, calendar: calendar) == 1)
        #expect(SupplementSchedule.daily.isDue(on: monday, hasTraining: false, calendar: calendar))
        #expect(!SupplementSchedule.trainingDays.isDue(on: monday, hasTraining: false, calendar: calendar))
        #expect(SupplementSchedule.trainingDays.isDue(on: monday, hasTraining: true, calendar: calendar))
        #expect(SupplementSchedule.weekdays([1, 3]).isDue(on: monday, hasTraining: false, calendar: calendar))
        #expect(!SupplementSchedule.asNeeded.isDue(on: monday, hasTraining: true, calendar: calendar))
    }

    @Test("Serie zählt Tage mit allem Fälligen, freie Tage unterbrechen nicht")
    func streak() {
        let days = [
            (day: DayKey.at(0), due: 2, taken: 1),
            (day: DayKey.at(1), due: 2, taken: 2),
            (day: DayKey.at(2), due: 0, taken: 0),
            (day: DayKey.at(3), due: 2, taken: 2),
        ]
        #expect(SupplementProgress.streak(days: days) == 2)
        #expect(SupplementProgress.fractionTaken(due: 0, taken: 0) == nil)
        #expect(SupplementProgress.fractionTaken(due: 4, taken: 1) == 0.25)
    }
}

@Suite("Open-Food-Facts-Suche")
struct OpenFoodFactsSearchTests {
    @Test("Treffer ohne Nährwerte werden aussortiert")
    func parseSearch() throws {
        let json = """
        {"count": 2, "products": [
          {"code": "4001234567890", "product_name_de": "Mandarinen in Saft", "brands": "Beispiel",
           "nutriments": {"energy-kcal_100g": 60, "proteins_100g": 0.5, "carbohydrates_100g": 14, "fat_100g": 0.1}},
          {"code": "4009876543210", "product_name": "Ohne Werte", "nutriments": {}}
        ]}
        """
        let products = try OpenFoodFactsParser.parseSearch(Data(json.utf8))
        #expect(products.count == 1)
        #expect(products.first?.name == "Mandarinen in Saft")
        #expect(products.first?.barcode == "4001234567890")
        #expect(OpenFoodFactsParser.searchURL(query: " Mandarine ")?.absoluteString.contains("search_terms=Mandarine") == true)
        #expect(OpenFoodFactsParser.searchURL(query: "a") == nil)
    }
}

@Suite("Trainingstag-Logik")
struct TrainingDayTests {
    let calendar = TestCalendar.utc
    let monday = DayKey(year: 2026, month: 11, day: 2)
    func day(_ offset: Int) -> DayKey { monday.adding(days: offset, calendar: calendar) }

    @Test("Mo/Mi/Fr: +150 an Trainingstagen, Ruhetage gleichen aus, Wochensumme 0")
    func adjustment() {
        let weekdays: Set<Int> = [1, 3, 5]
        let values = (0..<7).map { TrainingDayAdjustment.adjustment(for: day($0), trainingWeekdays: weekdays, calendar: calendar) }
        #expect(values[0] == 150)
        #expect(values[1] == -112.5)
        #expect(abs(values.reduce(0, +)) < 1e-9)
        #expect(TrainingDayAdjustment.adjustment(for: monday, trainingWeekdays: [], calendar: calendar) == 0)
        #expect(TrainingDayAdjustment.adjustment(for: monday, trainingWeekdays: Set(1...7), calendar: calendar) == 0)
    }

    @Test("Wochenbudget mit Trainingstagen: Profil bleibt, Summe gleich")
    func weekWithTraining() {
        let plan = WeeklyBudget.plan(
            today: monday, baseTargetKcal: 2000, minimumKcal: 1500, eaten: [:], plannedExtras: [:],
            dayAdjustment: { TrainingDayAdjustment.adjustment(for: $0, trainingWeekdays: [1, 3, 5], calendar: self.calendar) },
            calendar: calendar
        )
        #expect(plan.days[0].targetKcal == 2150)
        #expect(plan.days[1].targetKcal == 1887.5)
        #expect(abs(plan.days.map(\.targetKcal).reduce(0, +) - 14_000) < 0.01)
    }

    @Test("Ohne Wochenbudget: Tagesziel + Anpassung")
    func withoutWeek() {
        let energy = (0..<7).map { DailyEnergy(day: day(-7 + $0), basalKcal: 1800, activeKcal: 700) }
        let trend = [TrendPoint(day: monday, measured: 85, trend: 85)]
        let balance = DailyBalanceCalculator.compute(
            DailyBalanceInput(profile: .sample(), today: monday, energy: energy, weightTrend: trend, trainingWeekdays: [1, 3, 5]),
            calendar: calendar
        )
        #expect(balance.calorieTarget?.targetKcal == 2100)
        #expect(balance.todayTargetKcal == 2250)
        #expect(balance.trainingDayAdjustmentKcal == 150)
    }
}

@Suite("Getränkesuche")
struct DrinkSearchTests {
    @Test("Getränke zuerst, Synonyme wie Coke Zero")
    func search() {
        #expect(FoodCatalog.drinkSearch("Coke Zero").first?.de == "Cola Zero")
        #expect(FoodCatalog.drinkSearch("Wasser").first?.de == "Wasser")
        #expect(FoodCatalog.drinkSearch("Kaffee").first?.de == "Kaffee (schwarz)")
        #expect(FoodCatalog.drinkSearch("Milch").allSatisfy { !$0.de.isEmpty })
        #expect(FoodCatalog.drinkSearch("Latte").first?.de == "Latte Macchiato")
    }
}
