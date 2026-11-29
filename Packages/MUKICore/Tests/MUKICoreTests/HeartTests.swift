import Foundation
import Testing
@testable import MUKICore

@Suite("Herz & Schlafring")
struct HeartTests {
    let calendar = TestCalendar.utc

    func series(base: Double, recent: Double) -> [DayKey: Double] {
        var result: [DayKey: Double] = [:]
        for offset in -20 ... -3 { result[.at(offset)] = base + Double(offset % 3) }
        for offset in -2...0 { result[.at(offset)] = recent }
        return result
    }

    @Test("Ruhepuls erhöht, niedriger, normal")
    func restingTrend() {
        let today = DayKey.at(0)
        #expect(HeartTrend.resting(series(base: 55, recent: 62), today: today, calendar: calendar) == .restingElevated(by: 62 - averageBase()))
        if case .restingLower = HeartTrend.resting(series(base: 55, recent: 50), today: today, calendar: calendar) {} else { Issue.record("Erwartet: niedriger") }
        #expect(HeartTrend.resting(series(base: 55, recent: 55), today: today, calendar: calendar) == .normal)
        #expect(HeartTrend.resting([today: 60], today: today, calendar: calendar) == .notEnoughData)
    }

    private func averageBase() -> Double {
        let values = (-20 ... -3).map { 55 + Double($0 % 3) }
        return values.reduce(0, +) / Double(values.count)
    }

    @Test("Neueste Werte und Schlafring-Fortschritt")
    func latestAndRing() {
        let summary = HeartSummary(restingByDay: [.at(-1): 58, .at(0): 56], hrvByDay: [.at(-2): 48])
        #expect(summary.latestResting?.bpm == 56)
        #expect(summary.latestHRV?.ms == 48)
        #expect(!summary.isEmpty)
        #expect(HeartSummary().isEmpty)
        #expect(SleepGoal.progress(asleep: 6 * 3600) == 0.75)
    }
}

@Suite("Aktivitätsziel & Pulsspitzen")
struct ActivityGoalTests {
    let calendar = TestCalendar.utc

    @Test("Automatisch: Median der letzten 14 Tage, nicht getragene Tage zählen nicht")
    func automaticGoal() {
        var energy = (1...14).map { DailyEnergy(day: .at(-$0), basalKcal: 1800, activeKcal: 400 + Double($0 % 5) * 20) }
        energy.append(DailyEnergy(day: .at(-2), basalKcal: 1800, activeKcal: 10))
        energy.append(DailyEnergy(day: .at(0), basalKcal: 900, activeKcal: 2000)) // heute zählt nicht
        #expect(ActivityGoal.automatic(energy: energy, today: .at(0), calendar: calendar) == 440)
        #expect(ActivityGoal.goal(manual: 600, energy: energy, today: .at(0), calendar: calendar) == 600)
        #expect(ActivityGoal.automatic(energy: Array(energy.prefix(2)), today: .at(0), calendar: calendar) == nil)
        let low = (1...5).map { DailyEnergy(day: .at(-$0), basalKcal: 1800, activeKcal: 60) }
        #expect(ActivityGoal.automatic(energy: low, today: .at(0), calendar: calendar) == 150)
    }

    @Test("Spitzen: deutlich über dem Tagesschnitt, höchste zuerst")
    func peaks() {
        let base = DayKey.at(0).startDate(in: calendar)
        let hourly = [(70.0, 85.0), (75, 140), (68, 80), (90, 160), (72, 95)].enumerated().map {
            HourlyHeartRate(hour: base.addingTimeInterval(Double($0.offset) * 3600), average: $0.element.0, max: $0.element.1)
        }
        let summary = HeartSummary(todayAverage: 75, todayHourly: hourly)
        #expect(summary.peaks().map(\.max) == [160, 140, 95])
        #expect(summary.peaks(limit: 1).count == 1)
    }
}

@Suite("Trinkmenge")
struct HydrationTests {
    @Test("Summe in Litern, nicht zählende Getränke bleiben außen vor")
    func summary() {
        let result = Hydration.summary(portions: [(250, true), (250, true), (330, true), (200, false), (500, true)])
        #expect(result.totalMilliliters == 1330)
        #expect(result.liters == 1.33)
        #expect(!result.reachedReference)
        #expect(abs(result.progress - 1330.0 / 1500) < 1e-9)
        #expect(Hydration.summary(portions: [(1600, true)]).reachedReference)
    }
}
