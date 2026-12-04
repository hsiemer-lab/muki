import Foundation
import Testing
@testable import MUKICore

@Suite("Zusammenhänge")
struct PatternTests {
    let calendar = TestCalendar.utc

    /// 28 Tage: jeder 3. Tag nach kurzer Nacht mit ~300 kcal mehr; Rauschen ± 60 kcal.
    func days(shortSleepExtra: Double) -> [PatternFinder.DayData] {
        (0..<28).map { index in
            let short = index % 3 == 0
            let noise = Double((index * 37) % 120) - 60
            return PatternFinder.DayData(
                day: DayKey(year: 2026, month: 11, day: 1).adding(days: index, calendar: calendar),
                intakeKcal: 2000 + (short ? shortSleepExtra : 0) + noise,
                proteinGrams: 150 + noise / 10,
                sleepBefore: short ? 5.5 * 3600 : 7.5 * 3600,
                sleepAfter: 7.5 * 3600,
                trained: false, alcoholGrams: 0, steps: nil
            )
        }
    }

    @Test("Deutlicher Unterschied nach kurzen Nächten wird gefunden")
    func finds() throws {
        let patterns = PatternFinder.find(days(shortSleepExtra: 300), includeAlcohol: true, calendar: calendar)
        let pattern = try #require(patterns.first { $0.kind == .shortSleepIntake })
        #expect(abs(pattern.difference - 300) < 40)
        #expect(pattern.countA == 10)
    }

    @Test("Kleiner Unterschied oder zu wenige Tage: kein Muster")
    func ignoresWeak() {
        #expect(PatternFinder.find(days(shortSleepExtra: 80), includeAlcohol: true, calendar: calendar).allSatisfy { $0.kind != .shortSleepIntake })
        #expect(PatternFinder.find(Array(days(shortSleepExtra: 300).prefix(9)), includeAlcohol: true, calendar: calendar).isEmpty)
    }

    @Test("Welch-t: gleiche Gruppen ≈ 0, klar getrennte groß")
    func welch() throws {
        #expect(try #require(PatternFinder.welchT([1, 2, 3, 4], [1, 2, 3, 4])) == 0)
        #expect(try #require(PatternFinder.welchT([10, 11, 12, 11], [1, 2, 1, 2])) > 5)
    }

    @Test("Alkohol nur, wenn gewünscht")
    func alcohol() {
        let data = (0..<20).map { index in
            PatternFinder.DayData(
                day: DayKey(year: 2026, month: 11, day: 1).adding(days: index, calendar: calendar),
                intakeKcal: nil, proteinGrams: nil, sleepBefore: nil,
                sleepAfter: index.isMultiple(of: 2) ? 6 * 3600 + Double(index * 30) : 7.5 * 3600 + Double(index * 30),
                trained: false, alcoholGrams: index.isMultiple(of: 2) ? 20 : 0, steps: nil
            )
        }
        #expect(PatternFinder.find(data, includeAlcohol: true, calendar: calendar).contains { $0.kind == .alcoholSleep })
        #expect(!PatternFinder.find(data, includeAlcohol: false, calendar: calendar).contains { $0.kind == .alcoholSleep })
    }
}
