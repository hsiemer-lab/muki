import Foundation
import Testing
@testable import MUKICore

@Suite("Tagesbilanz")
struct DailyBalanceTests {
    let calendar = TestCalendar.utc
    let today = DayKey.at(20)

    private func trend(weight: Double) -> [TrendPoint] {
        [TrendPoint(day: today, measured: weight, trend: weight)]
    }

    @Test("Rekomposition mit Polar-Daten")
    func recompositionWithWearable() {
        let energy = (-7 ... -1).map {
            DailyEnergy(day: today.adding(days: $0, calendar: calendar), basalKcal: 1850, activeKcal: 750)
        } + [DailyEnergy(day: today, basalKcal: 1000, activeKcal: 300)]

        let input = DailyBalanceInput(
            profile: .sample(), today: today, energy: energy, weightTrend: trend(weight: 85),
            eatenKcal: 800, eatenProteinGrams: 60
        )
        let balance = DailyBalanceCalculator.compute(input, calendar: calendar)

        #expect(balance.mode == .recomposition)
        #expect(balance.tdee?.kcal == 2600)
        #expect(balance.calorieTarget?.targetKcal == 2200)
        #expect(balance.remainingKcal == 1400)
        #expect(balance.protein?.grams == 170)
        #expect(balance.energyToday?.totalKcal == 1300)
        #expect(balance.energyTodayCorrectedKcal == 1300)
    }

    @Test("Ohne Polar-Daten: Mifflin-St-Jeor × Aktivitätsfaktor")
    func formulaFallback() {
        let input = DailyBalanceInput(profile: .sample(trainingDays: 3), today: today, energy: [], weightTrend: trend(weight: 80))
        let balance = DailyBalanceCalculator.compute(input, calendar: calendar)
        // Alter 2026 − 1990 = 36 → 800 + 1125 − 180 + 5 = 1750; × 1,55 = 2712,5
        #expect(balance.formula?.bmrKcal == 1750)
        #expect(abs((balance.tdee?.kcal ?? 0) - 2712.5) < 1e-9)
        #expect(abs((balance.calorieTarget?.targetKcal ?? 0) - 2312.5) < 1e-9)
    }

    @Test("Ohne Gewicht und ohne Polar: keine Schätzung, kein Eiweißziel")
    func nothingAvailable() {
        let input = DailyBalanceInput(profile: .sample(), today: today, energy: [], weightTrend: [])
        let balance = DailyBalanceCalculator.compute(input, calendar: calendar)
        #expect(balance.tdee == nil)
        #expect(balance.calorieTarget == nil)
        #expect(balance.remainingKcal == nil)
        #expect(balance.protein == nil)
    }

    @Test("Korrekturfaktor wirkt nur auf den Live-Verbrauch, nicht auf das Ziel")
    func correctionFactorOnlyAffectsLiveEnergy() {
        let energy = (-7...0).map {
            DailyEnergy(day: today.adding(days: $0, calendar: calendar), basalKcal: 1800, activeKcal: 700)
        }
        let input = DailyBalanceInput(
            profile: .sample(), today: today, energy: energy, weightTrend: trend(weight: 80),
            wearableCorrectionFactor: 0.9
        )
        let balance = DailyBalanceCalculator.compute(input, calendar: calendar)
        #expect(balance.energyTodayCorrectedKcal == 2250)
        #expect(balance.calorieTarget?.targetKcal == 2100)
    }
}
