import Foundation
import Testing
@testable import MUKICore

@Suite("Nährwerte & Portionen")
struct NutritionTests {
    let quark = Nutrients(kcal: 67, proteinGrams: 12, carbsGrams: 4, fatGrams: 0.2)

    @Test("Portion skaliert Werte pro 100 g linear")
    func portion() {
        let portion = PortionCalculator.nutrients(per100g: quark, grams: 250)
        #expect(abs(portion.kcal - 167.5) < 0.001)
        #expect(abs(portion.proteinGrams - 30) < 0.001)
        #expect(abs(portion.fatGrams - 0.5) < 0.001)
        #expect(portion.fiberGrams == nil)
    }

    @Test("Negative Grammzahl ergibt null")
    func negativeGrams() {
        #expect(PortionCalculator.nutrients(per100g: quark, grams: -10) == .zero)
    }

    @Test("Summe übernimmt Ballaststoffe nur, wenn einer sie kennt")
    func sumFiber() {
        let banana = Nutrients(kcal: 93, proteinGrams: 1.1, carbsGrams: 20, fatGrams: 0.2, fiberGrams: 2)
        #expect((quark + quark).fiberGrams == nil)
        #expect((quark + banana).fiberGrams == 2)
    }

    @Test("Tagessumme nach Mahlzeiten, andere Tage ignoriert")
    func daySummary() {
        let cal = TestCalendar.utc
        let day = DayKey.at(0)
        let items = [
            IntakeItem(date: day.date(hour: 7), meal: .breakfast, grams: 200, per100g: quark),
            IntakeItem(date: day.date(hour: 12), meal: .lunch, grams: 100, per100g: quark),
            IntakeItem(date: day.date(hour: 13), meal: .lunch, grams: 100, per100g: quark),
            IntakeItem(date: DayKey.at(1).date(hour: 7), meal: .breakfast, grams: 500, per100g: quark),
        ]
        let summary = IntakeSummary.day(day, items: items, calendar: cal)
        #expect(summary.entryCount == 3)
        #expect(abs(summary.total.kcal - 268) < 0.001)
        #expect(abs((summary.byMeal[.lunch]?.proteinGrams ?? 0) - 24) < 0.001)
        #expect(summary.byMeal[.dinner] == nil)
        #expect(summary.completeness == .belowMinimum)
    }
}

@Suite("Tag vollständig")
struct DayCompletenessTests {
    @Test("Unter 800 kcal oder markiert → unvollständig")
    func rules() {
        #expect(DayCompleteness.status(totalKcal: 2100, markedIncomplete: false) == .complete)
        #expect(DayCompleteness.status(totalKcal: 799, markedIncomplete: false) == .belowMinimum)
        #expect(DayCompleteness.status(totalKcal: 800, markedIncomplete: false) == .complete)
        #expect(DayCompleteness.status(totalKcal: 2500, markedIncomplete: true) == .markedIncomplete)
        #expect(!DayCompleteness.isComplete(totalKcal: 2500, markedIncomplete: true))
    }
}

@Suite("Mahlzeiten-Zeitfenster")
struct MealTimeWindowTests {
    let windows = MealTimeWindows.standard

    @Test("Standardfenster", arguments: [
        (7 * 60, MealType.breakfast),
        (10 * 60 + 29, .breakfast),
        (10 * 60 + 30, .lunch),
        (14 * 60 + 29, .lunch),
        (15 * 60, .snack),
        (19 * 60, .dinner),
        (22 * 60, .snack),
        (2 * 60, .snack),
    ])
    func assignment(minute: Int, expected: MealType) {
        #expect(windows.meal(atMinute: minute) == expected)
    }

    @Test("Aus Datum mit Kalender")
    func fromDate() {
        #expect(windows.meal(at: DayKey.at(0).date(hour: 18, minute: 45), calendar: TestCalendar.utc) == .dinner)
    }

    @Test("Gültigkeit")
    func validity() {
        #expect(windows.isValid)
        let overlapping = MealTimeWindows(breakfast: 300..<700, lunch: 600..<800, dinner: 1000..<1200)
        #expect(!overlapping.isValid)
    }

    @Test("Typische Uhrzeit liegt im Fenster")
    func typical() {
        for meal in [MealType.breakfast, .lunch, .dinner] {
            #expect(windows.meal(atMinute: windows.typicalMinute(for: meal)) == meal)
        }
        #expect(windows.meal(atMinute: windows.typicalMinute(for: .snack)) == .snack)
    }
}

@Suite("Plausibilität (Atwater)")
struct PlausibilityTests {
    @Test("Stimmige Angaben sind plausibel")
    func plausible() {
        // Haferflocken: 372 kcal, 13,5 P, 58,7 K, 7 F, 10 Bst. → 4·13,5 + 4·58,7 + 9·7 + 2·10 = 371,8
        let oats = Nutrients(kcal: 372, proteinGrams: 13.5, carbsGrams: 58.7, fatGrams: 7, fiberGrams: 10)
        let result = NutritionPlausibility.check(per100g: oats)
        #expect(result.isPlausible)
        #expect(abs(result.expectedKcal - 371.8) < 0.01)
    }

    @Test("Mehr als 15 % Abweichung wird markiert")
    func mismatch() {
        // kcal vermutlich als kJ eingetragen
        let wrong = Nutrients(kcal: 1556, proteinGrams: 13.5, carbsGrams: 58.7, fatGrams: 7)
        let result = NutritionPlausibility.check(per100g: wrong)
        #expect(!result.isPlausible)
        #expect(result.issues.contains { if case .energyMismatch = $0 { true } else { false } })
    }

    @Test("Energiearme Lebensmittel: kleine absolute Abweichung ist ok")
    func lowEnergy() {
        let cucumber = Nutrients(kcal: 12, proteinGrams: 0.6, carbsGrams: 1.8, fatGrams: 0.1)
        #expect(NutritionPlausibility.check(per100g: cucumber).isPlausible)
    }

    @Test("Makros über 100 g und negative Werte")
    func impossible() {
        let tooMuch = Nutrients(kcal: 900, proteinGrams: 50, carbsGrams: 50, fatGrams: 50)
        #expect(NutritionPlausibility.check(per100g: tooMuch).issues.contains(.macrosExceedWeight(totalGrams: 150)))
        let negative = Nutrients(kcal: 10, proteinGrams: -1, carbsGrams: 3, fatGrams: 0)
        #expect(NutritionPlausibility.check(per100g: negative).issues.contains(.negativeValue))
    }
}

@Suite("Wiederholen & Zuletzt gegessen")
struct RepeatTests {
    let cal = TestCalendar.utc

    @Test("Uhrzeit bleibt beim Verschieben erhalten")
    func move() {
        let yesterday = DayKey.at(-1).date(hour: 7, minute: 42)
        let moved = MealRepeat.move(yesterday, to: .at(0), calendar: cal)
        #expect(moved == DayKey.at(0).date(hour: 7, minute: 42))
    }

    @Test("Kopie liegt nie in der Zukunft")
    func notInFuture() {
        let now = DayKey.at(0).date(hour: 9)
        let dinnerYesterday = DayKey.at(-1).date(hour: 19)
        #expect(MealRepeat.copiedDate(dinnerYesterday, to: .at(0), now: now, calendar: cal) == now)
        let breakfast = DayKey.at(-1).date(hour: 7)
        #expect(MealRepeat.copiedDate(breakfast, to: .at(0), now: now, calendar: cal) == DayKey.at(0).date(hour: 7))
    }

    @Test("Zuletzt gegessen: eindeutig, neueste zuerst")
    func recent() {
        let base = DayKey.at(0).date(hour: 8)
        let uses: [(id: String, date: Date)] = [
            ("quark", base),
            ("banane", base.addingTimeInterval(60)),
            ("quark", base.addingTimeInterval(120)),
            ("brot", base.addingTimeInterval(-60)),
        ]
        #expect(RecentFoods.rank(uses, limit: 2) == ["quark", "banane"])
        #expect(RecentFoods.rank(uses, limit: 10) == ["quark", "banane", "brot"])
    }
}
