import Foundation
import Testing
@testable import MUKICore

@Suite("Start-TDEE & Grundumsatz")
struct EnergyTests {
    let calendar = TestCalendar.utc
    let today = DayKey.at(10)
    let formula = StartTDEE.Formula(bmrKcal: 1800, activityFactor: 1.55)

    private func energy(_ offset: Int, basal: Double = 1800, active: Double = 700) -> DailyEnergy {
        DailyEnergy(day: today.adding(days: offset, calendar: calendar), basalKcal: basal, activeKcal: active)
    }

    @Test("Mifflin-St-Jeor: bekannte Referenzwerte")
    func mifflin() {
        #expect(BMRFormula.mifflinStJeor(weightKg: 80, heightCm: 180, ageYears: 30, sex: .male) == 1780)
        #expect(BMRFormula.mifflinStJeor(weightKg: 65, heightCm: 168, ageYears: 40, sex: .female) == 1339)
    }

    @Test("Aktivitätsfaktor aus Trainingstagen", arguments: [(0, 1.4), (1, 1.4), (3, 1.55), (5, 1.7), (7, 1.85)])
    func activityFactor(days: Int, expected: Double) {
        #expect(ActivityFactor.forTrainingDays(days) == expected)
    }

    @Test("7-Tage-Mittel vor heute; heute zählt nicht mit")
    func wearableMeanExcludesToday() {
        let days = (-7 ... -1).map { energy($0, active: 600 + Double($0 + 7) * 50) } + [energy(0, basal: 900, active: 100)]
        let estimate = StartTDEE.estimate(energy: days, today: today, formula: formula, calendar: calendar)!
        // aktiv: 600, 650, …, 900 → Mittel 750; + 1800 basal
        #expect(estimate.kcal == 2550)
        #expect(estimate.source == .wearable(daysUsed: 7))
        #expect(!estimate.usedDays.contains(today))
    }

    @Test("Tage älter als 7 Tage werden ignoriert")
    func olderDaysIgnored() {
        let days = [energy(-8, active: 5000)] + (-7 ... -1).map { energy($0) }
        let estimate = StartTDEE.estimate(energy: days, today: today, formula: formula, calendar: calendar)!
        #expect(estimate.kcal == 2500)
    }

    @Test("Unvollständige Tage (Gerät nicht getragen) werden verworfen")
    func incompleteDaysExcluded() {
        let days = [
            energy(-4), energy(-3), energy(-2),
            energy(-1, basal: 600, active: 100),   // 700 < 80 % von 1800
            energy(-5, basal: 0, active: 300),     // kein Grundumsatz
        ]
        let estimate = StartTDEE.estimate(energy: days, today: today, formula: formula, calendar: calendar)!
        #expect(estimate.kcal == 2500)
        #expect(estimate.source == .wearable(daysUsed: 3))
        #expect(Set(estimate.excludedDays) == [today.adding(days: -1, calendar: calendar), today.adding(days: -5, calendar: calendar)])
    }

    @Test("Weniger als 3 gültige Tage → Formel")
    func fallsBackToFormula() {
        let days = [energy(-2), energy(-1)]
        let estimate = StartTDEE.estimate(energy: days, today: today, formula: formula, calendar: calendar)!
        #expect(estimate.source == .formula(bmrKcal: 1800, activityFactor: 1.55))
        #expect(abs(estimate.kcal - 2790) < 1e-9)
    }

    @Test("Ohne Daten und ohne Formel gibt es keine Schätzung")
    func noDataNoFormula() {
        #expect(StartTDEE.estimate(energy: [], today: today, formula: nil, calendar: calendar) == nil)
    }

    @Test("Ohne Formel gilt eine feste Untergrenze für vollständige Tage")
    func fixedMinimumWithoutFormula() {
        let days = [energy(-3), energy(-2), energy(-1), energy(-4, basal: 500, active: 200)]
        let estimate = StartTDEE.estimate(energy: days, today: today, formula: nil, calendar: calendar)!
        #expect(estimate.source == .wearable(daysUsed: 3))
    }
}
