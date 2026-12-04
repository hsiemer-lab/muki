import Foundation
import MUKICore
import SwiftData

/// Tageszufuhr aus dem Essen-Tagebuch – Grundlage für adaptiven TDEE, Wochenbudget und Rückblick.
@MainActor
enum IntakeHistory {
    /// Ein Eintrag je Tag mit Essen oder Status im Zeitraum [from, through].
    static func records(from start: DayKey, through end: DayKey, context: ModelContext, calendar: Calendar = .current) -> [DailyIntakeRecord] {
        let startDate = start.startDate(in: calendar)
        let endDate = end.endDate(in: calendar)
        let descriptor = FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.date >= startDate && $0.date < endDate })
        let entries = (try? context.fetch(descriptor)) ?? []

        var totals: [DayKey: Nutrients] = [:]
        for entry in entries {
            let day = DayKey(entry.date, calendar: calendar)
            totals[day, default: .zero] = totals[day, default: .zero] + entry.nutrients
        }
        let statuses = (try? context.fetch(FetchDescriptor<DayStatus>())) ?? []
        var incomplete: Set<DayKey> = []
        for status in statuses where status.markedIncomplete {
            if let day = DayKey(string: status.dayKey), day >= start, day <= end { incomplete.insert(day) }
        }

        let days = Set(totals.keys).union(incomplete)
        return days.sorted().map { day in
            let total = totals[day] ?? .zero
            let marked = incomplete.contains(day)
            return DailyIntakeRecord(
                day: day,
                kcal: total.kcal,
                proteinGrams: total.proteinGrams,
                isComplete: DayCompleteness.isComplete(totalKcal: total.kcal, markedIncomplete: marked)
            )
        }
    }

    /// Geplante Genuss-Extras ab `from`.
    static func plannedExtras(from start: DayKey, context: ModelContext) -> [DayKey: Double] {
        let treats = (try? context.fetch(FetchDescriptor<PlannedTreat>())) ?? []
        var result: [DayKey: Double] = [:]
        for treat in treats {
            guard let day = treat.day, day >= start else { continue }
            result[day, default: 0] += max(treat.extraKcal, 0)
        }
        return result
    }
}
