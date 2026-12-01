import Foundation
import Testing
@testable import MUKICore

@Suite("Homescreen-Widgets")
struct HomeWidgetTests {
    let calendar = TestCalendar.utc

    func snapshot() -> HomeWidgetSnapshot {
        HomeWidgetSnapshot(
            day: .at(0), sleepDay: .at(0), sleepAsleep: 6 * 3600,
            drinks: [
                .init(id: "w", name: "Wasser", symbol: "drop.fill", servingMl: 250, countsAsFluid: true, countToday: 4),
                .init(id: "c", name: "Kaffee", symbol: "cup.and.saucer.fill", servingMl: 200, countsAsFluid: false, countToday: 2),
            ],
            otherFluidMl: 500, tipText: "Tipp", updatedAt: DayKey.at(0).date(hour: 9)
        )
    }

    @Test("Trinkmenge zählt nur Getränke, die zur Trinkmenge zählen, plus Basisliste")
    func fluid() {
        #expect(snapshot().fluidLiters == 1.5)
        #expect(snapshot().sleepProgress == 0.75)
    }

    @Test("Neuer Tag: Zähler 0, Tipp weg, Schlaf von gestern weg")
    func newDay() {
        let tomorrow = snapshot().display(at: DayKey.at(1).date(hour: 7), calendar: calendar)
        #expect(tomorrow.drinks.allSatisfy { $0.countToday == 0 })
        #expect(tomorrow.tipText == nil)
        #expect(tomorrow.sleepAsleep == nil)
        #expect(tomorrow.fluidLiters == 0)
        #expect(snapshot().display(at: DayKey.at(0).date(hour: 20), calendar: calendar) == snapshot())
    }

    @Test("Tipp im Widget zählt sofort hoch; Speichern und Laden")
    func incrementAndRoundTrip() throws {
        var value = snapshot()
        value.increment(drinkID: "w")
        #expect(value.drinks[0].countToday == 5)
        let defaults = try #require(UserDefaults(suiteName: "muki.tests.home"))
        value.save(to: defaults)
        #expect(HomeWidgetSnapshot.load(from: defaults) == value)
    }
}

@Suite("Sprachansage")
struct DistanceAnnouncementTests {
    @Test("Jeder Kilometer beim Laufen, alle 5 km beim Rad")
    func marks() {
        #expect(DistanceAnnouncement.crossedMark(previous: 980, current: 1005, every: 1000) == 1)
        #expect(DistanceAnnouncement.crossedMark(previous: 1005, current: 1400, every: 1000) == nil)
        #expect(DistanceAnnouncement.crossedMark(previous: 0, current: 20, every: 1000) == nil)
        #expect(DistanceAnnouncement.crossedMark(previous: 4990, current: 5010, every: DistanceAnnouncement.interval(for: .cycling)) == 5)
        #expect(DistanceAnnouncement.interval(for: .running) == 1000)
    }
}
