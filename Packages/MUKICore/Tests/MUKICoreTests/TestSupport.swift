import Foundation
@testable import MUKICore

enum TestCalendar {
    static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
}

extension DayKey {
    static let reference = DayKey(year: 2026, month: 11, day: 1)

    /// Tag `offset` nach dem Referenztag.
    static func at(_ offset: Int) -> DayKey {
        reference.adding(days: offset, calendar: TestCalendar.utc)
    }

    func date(hour: Int, minute: Int = 0) -> Date {
        startDate(in: TestCalendar.utc).addingTimeInterval(TimeInterval(hour * 3600 + minute * 60))
    }
}

extension UserProfile {
    static func sample(
        goals: Set<GoalOption> = [.loseFat, .buildMuscle],
        sex: Sex = .male,
        trainingDays: Int = 3,
        tempo: Tempo = .moderate,
        protein: ProteinSettings? = nil
    ) -> UserProfile {
        let mode = GoalResolver.resolve(goals)
        return UserProfile(
            goals: goals,
            sex: sex,
            heightCm: 180,
            birthYear: 1990,
            tempo: tempo,
            trainingDaysPerWeek: trainingDays,
            protein: protein ?? ProteinTargetCalculator.defaultSettings(for: mode)
        )
    }
}
