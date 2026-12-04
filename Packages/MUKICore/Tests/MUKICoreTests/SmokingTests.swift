import Foundation
import Testing
@testable import MUKICore

@Suite("Rauch-Zähler")
struct SmokingTests {
    let calendar = TestCalendar.utc

    func events(_ perDay: [Int: (SmokingKind, Int)]) -> [SmokingEvent] {
        perDay.flatMap { offset, value in
            (0..<value.1).map { index in SmokingEvent(date: DayKey.at(offset).date(hour: 9 + index), kind: value.0) }
        }
    }

    @Test("Getrennt gezählt, Vergleich mit dem eigenen 7-Tage-Schnitt")
    func summary() {
        var list = events([-7: (.cigarette, 10), -6: (.cigarette, 8), -5: (.cigarette, 10), -4: (.cigarette, 9), -3: (.cigarette, 7), -2: (.cigarette, 8), -1: (.cigarette, 4)])
        list += events([0: (.cigarette, 3)])
        list += [SmokingEvent(date: DayKey.at(0).date(hour: 12), kind: .vape)]
        let now = DayKey.at(0).date(hour: 20)
        let result = SmokingStats.summary(events: list, trackingSince: .at(-10), now: now, calendar: calendar)
        #expect(result.today == [.cigarette: 3, .vape: 1])
        #expect(result.todayTotal == 4)
        #expect(result.averagePerDay[.cigarette] == 8)
        #expect(result.lessThanAverage == 4)
        #expect(result.freeDaysLastWeek == 0)
        #expect(result.sinceLast == TimeInterval(8 * 3600))
        #expect(result.lastDays.count == 14)
        #expect(result.lastDays.last?.counts[.cigarette] == 3)
    }

    @Test("Ohne Vorlauf kein Vergleich, freie Tage zählen")
    func noBaseline() {
        let list = events([-1: (.heatedTobacco, 2)])
        let now = DayKey.at(0).date(hour: 10)
        let fresh = SmokingStats.summary(events: list, trackingSince: .at(-1), now: now, calendar: calendar)
        #expect(fresh.lessThanAverage == nil)
        let longer = SmokingStats.summary(events: list, trackingSince: .at(-5), now: now, calendar: calendar)
        #expect(longer.freeDaysLastWeek == 4)
        #expect(longer.averagePerDay[.heatedTobacco] == 0.4)
    }
}
