import Foundation

/// Monatsübersicht: je Tag Zufuhr gegen Ziel, Training, plus Monatswerte.
public struct MonthSummary: Sendable, Equatable {
    public struct Day: Sendable, Equatable, Identifiable {
        public let day: DayKey
        public let kcal: Double?
        public let proteinGrams: Double?
        public let isComplete: Bool
        /// Zufuhr ÷ Ziel (nur bei vollständigen Tagen mit Ziel).
        public let progress: Double?
        public let trained: Bool
        public let isFuture: Bool
        public var id: DayKey { day }
    }

    public let month: DayKey
    public let days: [Day]
    /// Leere Felder vor dem 1. (Woche beginnt Montag).
    public let leadingBlanks: Int
    public let averageKcal: Double?
    public let averageProtein: Double?
    public let loggedDays: Int
    public let trainingDays: Int
    public let averageSleep: TimeInterval?
    public let trendChangeKg: Double?

    /// Erster Tag des Monats.
    public static func monthStart(of day: DayKey) -> DayKey {
        DayKey(year: day.year, month: day.month, day: 1)
    }

    public static func adding(months: Int, to month: DayKey, calendar: Calendar) -> DayKey {
        let date = calendar.date(byAdding: .month, value: months, to: monthStart(of: month).startDate(in: calendar)) ?? month.startDate(in: calendar)
        return monthStart(of: DayKey(date, calendar: calendar))
    }

    public static func days(in month: DayKey, calendar: Calendar) -> [DayKey] {
        let start = monthStart(of: month)
        let count = calendar.range(of: .day, in: .month, for: start.startDate(in: calendar))?.count ?? 30
        return (0..<count).map { start.adding(days: $0, calendar: calendar) }
    }

    /// Montag = 0 … Sonntag = 6.
    public static func mondayIndex(of day: DayKey, calendar: Calendar) -> Int {
        (calendar.component(.weekday, from: day.startDate(in: calendar)) + 5) % 7
    }

    public static func build(
        month: DayKey,
        today: DayKey,
        intake: [DailyIntakeRecord],
        targetKcal: Double?,
        trainingDays: Set<DayKey>,
        sleepByDay: [DayKey: TimeInterval],
        weightTrend: [TrendPoint],
        calendar: Calendar
    ) -> MonthSummary {
        let start = monthStart(of: month)
        let dayList = days(in: start, calendar: calendar)
        let byDay = Dictionary(intake.map { ($0.day, $0) }, uniquingKeysWith: { first, _ in first })
        let entries = dayList.map { day -> Day in
            let record = byDay[day]
            let hasFood = (record?.kcal ?? 0) > 0
            let complete = record?.isComplete ?? false
            let progress: Double? = if complete, let targetKcal, targetKcal > 0, let kcal = record?.kcal { kcal / targetKcal } else { nil }
            return Day(
                day: day, kcal: hasFood ? record?.kcal : nil, proteinGrams: hasFood ? record?.proteinGrams : nil,
                isComplete: complete, progress: progress, trained: trainingDays.contains(day), isFuture: day > today
            )
        }
        let complete = entries.filter { $0.isComplete && !$0.isFuture && $0.day != today }
        let averageKcal = complete.isEmpty ? nil : complete.compactMap(\.kcal).reduce(0, +) / Double(complete.count)
        let averageProtein = complete.isEmpty ? nil : complete.compactMap(\.proteinGrams).reduce(0, +) / Double(complete.count)
        let monthEnd = dayList.last ?? start
        let sleeps = sleepByDay.filter { $0.key >= start && $0.key <= monthEnd && $0.value > 0 }.map(\.value)
        let before = weightTrend.last { $0.day < start }
        let firstInMonth = weightTrend.first { $0.day >= start && $0.day <= monthEnd }
        let end = weightTrend.last { $0.day >= start && $0.day <= monthEnd }
        let reference = before ?? firstInMonth
        let trendChange: Double? = if let reference, let end, end.day != reference.day { end.trend - reference.trend } else { nil }
        return MonthSummary(
            month: start,
            days: entries,
            leadingBlanks: mondayIndex(of: start, calendar: calendar),
            averageKcal: averageKcal,
            averageProtein: averageProtein,
            loggedDays: entries.filter { $0.kcal != nil }.count,
            trainingDays: entries.filter(\.trained).count,
            averageSleep: sleeps.count >= 3 ? sleeps.reduce(0, +) / Double(sleeps.count) : nil,
            trendChangeKg: trendChange
        )
    }
}
