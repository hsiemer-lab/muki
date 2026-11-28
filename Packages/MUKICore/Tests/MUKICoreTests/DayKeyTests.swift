import Foundation
import Testing
@testable import MUKICore

@Suite("DayKey")
struct DayKeyTests {
    let calendar = TestCalendar.utc

    @Test func addingDaysCrossesMonthAndYear() {
        let day = DayKey(year: 2026, month: 12, day: 31)
        #expect(day.adding(days: 1, calendar: calendar) == DayKey(year: 2027, month: 1, day: 1))
        #expect(day.adding(days: -31, calendar: calendar) == DayKey(year: 2026, month: 11, day: 30))
    }

    @Test func daysUntil() {
        #expect(DayKey.at(0).days(until: .at(10), calendar: calendar) == 10)
        #expect(DayKey.at(10).days(until: .at(0), calendar: calendar) == -10)
    }

    @Test func ordering() {
        #expect(DayKey(year: 2026, month: 1, day: 31) < DayKey(year: 2026, month: 2, day: 1))
        #expect(DayKey(year: 2025, month: 12, day: 31) < DayKey(year: 2026, month: 1, day: 1))
    }

    @Test func roundTripThroughDate() {
        let day = DayKey(year: 2026, month: 3, day: 29)
        #expect(DayKey(day.date(hour: 23, minute: 59), calendar: calendar) == day)
        #expect(day.endDate(in: calendar) == DayKey(year: 2026, month: 3, day: 30).startDate(in: calendar))
    }
}
