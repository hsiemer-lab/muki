import Foundation
import Testing
@testable import MUKICore

@Suite("Aufwärmen")
struct WarmUpTests {
    @Test("100 kg: 50 × 8, 70 × 4, 85 × 2; auf Gerätestufe gerundet")
    func heavy() {
        #expect(WarmUp.sets(workingWeightKg: 100, stepKg: 2.5) == [.init(weightKg: 50, reps: 8), .init(weightKg: 70, reps: 4), .init(weightKg: 85, reps: 2)])
        #expect(WarmUp.sets(workingWeightKg: 63, stepKg: 7).map(\.weightKg) == [35, 42, 56])
    }

    @Test("Leicht: nur ein Satz, sehr leicht: keiner")
    func light() {
        #expect(WarmUp.sets(workingWeightKg: 20, stepKg: 2.5) == [.init(weightKg: 10, reps: 8)])
        #expect(WarmUp.sets(workingWeightKg: 8, stepKg: 1).isEmpty)
    }
}

@Suite("Deload")
struct DeloadTests {
    let calendar = TestCalendar.utc
    let current = DayKey(year: 2026, month: 11, day: 30) // Montag

    func weeks(_ counts: [Int]) -> [DayKey: Int] {
        Dictionary(uniqueKeysWithValues: counts.enumerated().map { (current.adding(days: -7 * $0.offset, calendar: calendar), $0.element) })
    }

    @Test("Wochen am Stück: laufende Woche zählt erst ab 2 Einheiten, Lücke oder Deload stoppt")
    func consecutive() {
        #expect(DeloadAdvisor.consecutiveWeeks(sessionsPerWeek: weeks([1, 3, 2, 2, 3, 2, 2, 0, 3]), currentWeek: current, lastDeloadWeek: nil, calendar: calendar) == 6)
        #expect(DeloadAdvisor.consecutiveWeeks(sessionsPerWeek: weeks([2, 3, 2]), currentWeek: current, lastDeloadWeek: nil, calendar: calendar) == 3)
        #expect(DeloadAdvisor.consecutiveWeeks(sessionsPerWeek: weeks([2, 3, 2, 2]), currentWeek: current, lastDeloadWeek: current.adding(days: -14, calendar: calendar), calendar: calendar) == 2)
    }

    @Test("Vorschlag nach 6 Wochen oder bei mehreren Stillständen; Pause respektiert")
    func advise() {
        #expect(DeloadAdvisor.advise(consecutiveWeeks: 6, stalledExercises: 0, trackedExercises: 6, snoozedUntil: nil, today: current) == .longBlock(weeks: 6))
        #expect(DeloadAdvisor.advise(consecutiveWeeks: 3, stalledExercises: 3, trackedExercises: 5, snoozedUntil: nil, today: current) == .stalls(count: 3))
        #expect(DeloadAdvisor.advise(consecutiveWeeks: 3, stalledExercises: 1, trackedExercises: 5, snoozedUntil: nil, today: current) == nil)
        #expect(DeloadAdvisor.advise(consecutiveWeeks: 8, stalledExercises: 0, trackedExercises: 5, snoozedUntil: current.adding(days: 3, calendar: calendar), today: current) == nil)
        #expect(DeloadAdvisor.deloadSets(3) == 2)
        #expect(DeloadAdvisor.deloadSets(1) == 1)
        #expect(DeloadAdvisor.deloadSets(5) == 3)
    }
}
