import Foundation
import Testing
@testable import MUKICore

@Suite("Schlaf")
struct SleepTests {
    let calendar = TestCalendar.utc

    /// Nacht: Einschlafen am Vortag um `bed` Uhr, Aufwachen am Tag `day` um `wake` Uhr.
    func night(_ day: Int, bed: Double = 23, wake: Double = 7, stage: SleepSegment.Stage = .asleep) -> SleepSegment {
        let start = DayKey.at(day - 1).startDate(in: calendar).addingTimeInterval(bed * 3600)
        let end = DayKey.at(day).startDate(in: calendar).addingTimeInterval(wake * 3600)
        return SleepSegment(start: start, end: end, stage: stage)
    }

    @Test("Nacht gehört zum Tag des Aufwachens, doppelte Quellen zählen einmal")
    func grouping() throws {
        let polar = night(1)
        let phone = night(1, bed: 23.5, wake: 6.5)
        let nights = SleepAnalysis.nights(from: [polar, phone], calendar: calendar)
        #expect(nights.count == 1)
        let first = try #require(nights.first)
        #expect(first.day == .at(1))
        #expect(first.asleep == 8 * 3600)
    }

    @Test("Wachphasen werden abgezogen, Effizienz aus Bettzeit")
    func awakeAndEfficiency() throws {
        let bed = night(1, bed: 22.5, wake: 7, stage: .inBed)
        let sleep = night(1, bed: 23, wake: 7)
        let wake = SleepSegment(
            start: DayKey.at(1).startDate(in: calendar).addingTimeInterval(3 * 3600),
            end: DayKey.at(1).startDate(in: calendar).addingTimeInterval(3.5 * 3600), stage: .awake
        )
        let result = try #require(SleepAnalysis.nights(from: [bed, sleep, wake], calendar: calendar).first)
        #expect(result.asleep == 7.5 * 3600)
        #expect(result.inBed == 8.5 * 3600)
        #expect(abs((result.efficiency ?? 0) - 7.5 / 8.5) < 1e-9)
        #expect(result.stages[.awake] == 1800)
    }

    @Test("Phasen und Mittagsschlaf")
    func stagesAndNap() throws {
        let core = night(1, bed: 23, wake: 3, stage: .core)
        let deep = SleepSegment(start: DayKey.at(1).startDate(in: calendar).addingTimeInterval(3 * 3600), end: DayKey.at(1).startDate(in: calendar).addingTimeInterval(4 * 3600), stage: .deep)
        let rem = SleepSegment(start: DayKey.at(1).startDate(in: calendar).addingTimeInterval(4 * 3600), end: DayKey.at(1).startDate(in: calendar).addingTimeInterval(7 * 3600), stage: .rem)
        let nap = SleepSegment(start: DayKey.at(1).startDate(in: calendar).addingTimeInterval(14 * 3600), end: DayKey.at(1).startDate(in: calendar).addingTimeInterval(14.5 * 3600), stage: .asleep)
        let nights = SleepAnalysis.nights(from: [core, deep, rem, nap], calendar: calendar)
        #expect(nights.count == 1)
        let result = try #require(nights.first)
        #expect(result.hasStages)
        #expect(result.asleep == 8 * 3600)
        #expect(result.stages[.deep] == 3600)
    }

    @Test("Dauer-Bewertung nach Richtwerten (7–9 h, ab 65: 7–8 h)")
    func durationRatings() {
        #expect(SleepAnalysis.durationRating(7.5 * 3600, ageYears: 40) == .good)
        #expect(SleepAnalysis.durationRating(6.5 * 3600, ageYears: 40) == .okay)
        #expect(SleepAnalysis.durationRating(5 * 3600, ageYears: 40) == .low)
        #expect(SleepAnalysis.efficiencyRating(0.9) == .good)
        #expect(SleepAnalysis.efficiencyRating(0.7) == .low)
    }

    @Test("Regelmäßigkeit: gleiche Zeiten ≈ 100, wechselnde deutlich weniger")
    func regularity() throws {
        let regular = (1...7).map { night($0) }
        let regularNights = SleepAnalysis.nights(from: regular, calendar: calendar)
        let sri = try #require(SleepAnalysis.sleepRegularityIndex(segments: regular, nights: regularNights, calendar: calendar))
        #expect(sri > 99)
        let shifted = (1...7).map { night($0, bed: $0.isMultiple(of: 2) ? 21 : 26, wake: $0.isMultiple(of: 2) ? 5 : 10) }
        let shiftedNights = SleepAnalysis.nights(from: shifted, calendar: calendar)
        let irregular = try #require(SleepAnalysis.sleepRegularityIndex(segments: shifted, nights: shiftedNights, calendar: calendar))
        #expect(irregular < 60)
        #expect(SleepAnalysis.sleepRegularityIndex(segments: Array(regular.prefix(2)), nights: Array(regularNights.prefix(2)), calendar: calendar) == nil)
    }

    @Test("Gesamtbewertung = schwächster Teil")
    func overall() throws {
        let segments = (1...7).map { night($0, bed: 25, wake: 6.5) } // 1:00 bis 6:30
        let nights = SleepAnalysis.nights(from: segments, calendar: calendar)
        let evaluation = try #require(SleepAnalysis.evaluate(nights: nights, ageYears: 40, segments: segments, calendar: calendar))
        #expect(evaluation.duration == .low)
        #expect(evaluation.overall == .low)
        #expect(abs((evaluation.averageAsleep ?? 0) - 5.5 * 3600) < 1)
    }
}
