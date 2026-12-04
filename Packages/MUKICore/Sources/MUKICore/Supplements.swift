import Foundation

/// Wann ein Supplement eingenommen werden soll.
public enum SupplementSchedule: Sendable, Equatable, Codable, Hashable {
    case daily
    /// Nur an Tagen mit Training.
    case trainingDays
    /// Bestimmte Wochentage (1 = Montag … 7 = Sonntag).
    case weekdays(Set<Int>)
    /// Ohne festen Plan – nur bei Bedarf abhaken.
    case asNeeded

    /// Ob das Supplement an diesem Tag fällig ist.
    public func isDue(on day: DayKey, hasTraining: Bool, calendar: Calendar) -> Bool {
        switch self {
        case .daily: return true
        case .trainingDays: return hasTraining
        case .weekdays(let days): return days.contains(Self.isoWeekday(of: day, calendar: calendar))
        case .asNeeded: return false
        }
    }

    /// 1 = Montag … 7 = Sonntag, unabhängig von der Kalender-Einstellung.
    public static func isoWeekday(of day: DayKey, calendar: Calendar) -> Int {
        let weekday = calendar.component(.weekday, from: day.startDate(in: calendar)) // 1 = So
        return (weekday + 5) % 7 + 1
    }
}

/// Wie viel von einem Supplement am Tag genommen wurde, im Verhältnis zum Plan.
public enum SupplementProgress {
    /// Anteil der fälligen Supplements, die abgehakt sind (0…1); `nil`, wenn heute nichts fällig ist.
    public static func fractionTaken(due: Int, taken: Int) -> Double? {
        guard due > 0 else { return nil }
        return min(Double(taken) / Double(due), 1)
    }

    /// Tage in Folge (bis gestern bzw. heute, wenn heute erledigt), an denen alles Fällige genommen wurde.
    public static func streak(days: [(day: DayKey, due: Int, taken: Int)]) -> Int {
        var count = 0
        for entry in days.sorted(by: { $0.day > $1.day }) {
            if entry.due == 0 { continue }
            guard entry.taken >= entry.due else { break }
            count += 1
        }
        return count
    }
}
