import Foundation

/// Wochenbudget statt starrem Tageslimit („Genuss ohne Zeigefinger“).
///
/// Die Woche läuft von Montag bis Sonntag. Ihr Budget ist 7 × Grund-Tagesziel.
/// - Was an vergangenen Tagen mehr oder weniger gegessen wurde, verteilt sich **sanft** auf die restlichen
///   Tage (höchstens ± `maxDailyShiftKcal` pro Tag, nie unter die Mindestzufuhr).
/// - Geplante Genuss-Tage (z. B. Weihnachtsmarkt) bekommen ihr Extra; die übrigen Tage gleichen still aus.
/// - Was sich so nicht ausgleichen lässt, wird nicht „bestraft“: Es fließt einfach in den Trend
///   (`unabsorbedKcal`), und die neue Woche beginnt frisch.
/// - Heute zählt nicht als vergangen – das Tagesziel springt also nicht, während du isst.
public enum WeeklyBudget {
    public static let maxDailyShiftKcal = 200.0

    public struct DayPlan: Sendable, Equatable {
        public let day: DayKey
        public let targetKcal: Double
        /// Gegessen (nur vergangene Tage und heute).
        public let eatenKcal: Double?
        /// Geplantes Extra für einen Genuss-Tag.
        public let plannedExtraKcal: Double
        public let isPast: Bool
        public let isToday: Bool
        /// Vergangener Tag ohne vollständige Erfassung – zählt wie „im Plan“.
        public let countedAsPlanned: Bool
    }

    public struct Plan: Sendable, Equatable {
        public let weekStart: DayKey
        public let baseTargetKcal: Double
        public let weeklyBudgetKcal: Double
        public let days: [DayPlan]
        /// Verbrauchtes Budget an vergangenen Tagen (unvollständige Tage mit Grundziel gezählt).
        public let usedBeforeTodayKcal: Double
        /// Abweichung vergangener Tage vom Grundziel (positiv = mehr gegessen).
        public let pastDeviationKcal: Double
        /// Was sich in dieser Woche nicht mehr sanft ausgleichen lässt (positiv = darüber).
        public let unabsorbedKcal: Double

        public var today: DayPlan? { days.first(where: \.isToday) }
        public var todayTargetKcal: Double? { today?.targetKcal }
        /// Veränderung des heutigen Ziels gegenüber dem Grundziel (inkl. Genuss-Extra).
        public var todayShiftKcal: Double? { today.map { $0.targetKcal - baseTargetKcal } }
    }

    /// Montag der Woche, in der `day` liegt.
    public static func weekStart(of day: DayKey, calendar: Calendar) -> DayKey {
        let weekday = calendar.component(.weekday, from: day.startDate(in: calendar)) // 1 = So … 7 = Sa
        let daysSinceMonday = (weekday + 5) % 7
        return day.adding(days: -daysSinceMonday, calendar: calendar)
    }

    /// - Parameters:
    ///   - eaten: Zufuhr je Tag dieser Woche (vergangene Tage + heute).
    ///   - plannedExtras: geplante Extras in kcal je Tag (≥ 0).
    public static func plan(
        today: DayKey,
        baseTargetKcal: Double,
        minimumKcal: Double,
        eaten: [DayKey: DailyIntakeRecord],
        plannedExtras: [DayKey: Double],
        calendar: Calendar
    ) -> Plan {
        let start = weekStart(of: today, calendar: calendar)
        let week = (0..<7).map { start.adding(days: $0, calendar: calendar) }
        let budget = 7 * baseTargetKcal

        var used = 0.0
        var deviation = 0.0
        for day in week where day < today {
            let extra = max(plannedExtras[day] ?? 0, 0)
            if let record = eaten[day], record.isComplete {
                used += record.kcal
                deviation += record.kcal - baseTargetKcal
            } else {
                used += baseTargetKcal + extra
                deviation += extra
            }
        }

        let remaining = week.filter { $0 >= today }
        let extraDays = remaining.filter { (plannedExtras[$0] ?? 0) > 0 }
        let normalDays = remaining.filter { (plannedExtras[$0] ?? 0) <= 0 }
        let extraTotal = extraDays.reduce(0) { $0 + baseTargetKcal + max(plannedExtras[$1] ?? 0, 0) }
        let available = budget - used - extraTotal

        var normalTarget = baseTargetKcal
        if !normalDays.isEmpty {
            let share = available / Double(normalDays.count)
            normalTarget = share.clamped(to: (baseTargetKcal - maxDailyShiftKcal)...(baseTargetKcal + maxDailyShiftKcal))
            normalTarget = max(normalTarget, minimumKcal)
        }
        let assigned = Double(normalDays.count) * normalTarget
        let unabsorbed = normalDays.isEmpty ? -available : assigned - available

        let days = week.map { day -> DayPlan in
            let extra = max(plannedExtras[day] ?? 0, 0)
            let record = eaten[day]
            let isPast = day < today
            let target: Double
            if isPast {
                target = baseTargetKcal + extra
            } else {
                target = extra > 0 ? baseTargetKcal + extra : normalTarget
            }
            return DayPlan(
                day: day,
                targetKcal: target,
                eatenKcal: day <= today ? record?.kcal : nil,
                plannedExtraKcal: extra,
                isPast: isPast,
                isToday: day == today,
                countedAsPlanned: isPast && !(record?.isComplete ?? false)
            )
        }

        return Plan(
            weekStart: start,
            baseTargetKcal: baseTargetKcal,
            weeklyBudgetKcal: budget,
            days: days,
            usedBeforeTodayKcal: used,
            pastDeviationKcal: deviation,
            unabsorbedKcal: unabsorbed
        )
    }
}
