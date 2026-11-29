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
