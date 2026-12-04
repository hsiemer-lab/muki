import Foundation

/// Wochenrückblick (Mo–So): Erfolge feiern, ohne zu werten.
public struct WeeklyRecap: Sendable, Equatable {
    public enum Highlight: Sendable, Equatable {
        /// Neue Bestleistung (geschätztes 1RM) bei einer Übung.
        case personalBest(exercise: String, oneRepMaxKg: Double)
        case trainings(Int)
        case proteinDays(Int)
        case goodSleep(averageHours: Double)
        case trendOnTrack(changeKg: Double)
        case smokeFreeDays(Int)
        case lessSmoking(percent: Double)
        case activeMinutesGoal
        case loggedEveryDay
    }

    public let weekStart: DayKey
    public let trainings: Int
    public let loggedDays: Int
    public let proteinTargetDays: Int
    public let averageKcal: Double?
    public let averageSleep: TimeInterval?
    public let trendChangeKg: Double?
    public let smokeFreeDays: Int?
    public let fluidLitersPerDay: Double?
    public let personalBests: [PersonalBest]
    public let highlights: [Highlight]

    public struct PersonalBest: Sendable, Equatable {
        public let exercise: String
        public let oneRepMaxKg: Double
        public let previousKg: Double
    }

    /// Ein geschätztes 1RM einer Übung (Übung + Gerät als Schlüssel, Gewichte verschiedener Geräte sind nicht vergleichbar).
    public struct LiftRecord: Sendable, Equatable {
        public let key: String
        public let exercise: String
        public let day: DayKey
        public let oneRepMaxKg: Double

        public init(key: String, exercise: String, day: DayKey, oneRepMaxKg: Double) {
            self.key = key
            self.exercise = exercise
            self.day = day
            self.oneRepMaxKg = oneRepMaxKg
        }
    }

    public struct Input: Sendable {
        public var weekStart: DayKey
        public var mode: GoalMode
        public var intake: [DailyIntakeRecord]
        public var proteinTargetGrams: Double?
        public var trainingDays: [DayKey]
        public var sleepByDay: [DayKey: TimeInterval]
        public var weightTrend: [TrendPoint]
        /// `nil`, wenn der Rauch-Zähler nicht genutzt wird.
        public var smokingByDay: [DayKey: Int]?
        public var smokingPreviousWeek: Int?
        public var fluidMlByDay: [DayKey: Double]
        public var activeMinutesEquivalent: Double?
        public var lifts: [LiftRecord]

        public init(weekStart: DayKey, mode: GoalMode, intake: [DailyIntakeRecord], proteinTargetGrams: Double?, trainingDays: [DayKey], sleepByDay: [DayKey: TimeInterval], weightTrend: [TrendPoint], smokingByDay: [DayKey: Int]?, smokingPreviousWeek: Int?, fluidMlByDay: [DayKey: Double], activeMinutesEquivalent: Double?, lifts: [LiftRecord]) {
            self.weekStart = weekStart
            self.mode = mode
            self.intake = intake
            self.proteinTargetGrams = proteinTargetGrams
            self.trainingDays = trainingDays
            self.sleepByDay = sleepByDay
            self.weightTrend = weightTrend
            self.smokingByDay = smokingByDay
            self.smokingPreviousWeek = smokingPreviousWeek
            self.fluidMlByDay = fluidMlByDay
            self.activeMinutesEquivalent = activeMinutesEquivalent
            self.lifts = lifts
        }
    }

    public static func days(from weekStart: DayKey, calendar: Calendar) -> [DayKey] {
        (0..<7).map { weekStart.adding(days: $0, calendar: calendar) }
    }

    public static func build(_ input: Input, calendar: Calendar) -> WeeklyRecap {
        let days = Set(days(from: input.weekStart, calendar: calendar))
        let weekEnd = input.weekStart.adding(days: 6, calendar: calendar)
        let intake = input.intake.filter { days.contains($0.day) && $0.kcal > 0 }
        let complete = intake.filter(\.isComplete)
        let proteinDays = input.proteinTargetGrams.map { target in intake.filter { $0.proteinGrams >= target * 0.95 }.count } ?? 0
        let trainings = input.trainingDays.filter { days.contains($0) }.count
        let sleeps = input.sleepByDay.filter { days.contains($0.key) && $0.value > 0 }.map(\.value)
        let averageSleep = sleeps.count >= 3 ? sleeps.reduce(0, +) / Double(sleeps.count) : nil
        let averageKcal = complete.isEmpty ? nil : complete.map(\.kcal).reduce(0, +) / Double(complete.count)

        // Trend: letzter Wert der Woche gegen letzten Wert davor.
        let before = input.weightTrend.last { $0.day < input.weekStart }
        let end = input.weightTrend.last { $0.day <= weekEnd && $0.day >= input.weekStart }
        let trendChange = (before != nil && end != nil) ? end!.trend - before!.trend : nil

        let smokeFree = input.smokingByDay.map { byDay in days.filter { (byDay[$0] ?? 0) == 0 }.count }
        let smokingTotal = input.smokingByDay.map { byDay in days.map { byDay[$0] ?? 0 }.reduce(0, +) }
        let fluids = input.fluidMlByDay.filter { days.contains($0.key) && $0.value > 0 }.map(\.value)
        let fluidLiters = fluids.isEmpty ? nil : fluids.reduce(0, +) / Double(fluids.count) / 1000

        // Bestleistungen: bestes 1RM der Woche über allem davor.
        var bests: [PersonalBest] = []
        let byKey = Dictionary(grouping: input.lifts, by: \.key)
        for (_, records) in byKey {
            let previous = records.filter { $0.day < input.weekStart }.map(\.oneRepMaxKg).max()
            guard let previous,
                  let best = records.filter({ days.contains($0.day) }).max(by: { $0.oneRepMaxKg < $1.oneRepMaxKg }),
                  best.oneRepMaxKg > previous + 0.01 else { continue }
            bests.append(PersonalBest(exercise: best.exercise, oneRepMaxKg: best.oneRepMaxKg, previousKg: previous))
        }
        bests.sort { ($0.oneRepMaxKg - $0.previousKg) / $0.previousKg > ($1.oneRepMaxKg - $1.previousKg) / $1.previousKg }

        var highlights: [Highlight] = []
        if let top = bests.first { highlights.append(.personalBest(exercise: top.exercise, oneRepMaxKg: top.oneRepMaxKg)) }
        if trainings > 0 { highlights.append(.trainings(trainings)) }
        if let trendChange, isOnTrack(change: trendChange, mode: input.mode) { highlights.append(.trendOnTrack(changeKg: trendChange)) }
        if proteinDays >= 4 { highlights.append(.proteinDays(proteinDays)) }
        if let averageSleep, averageSleep >= 7 * 3600 { highlights.append(.goodSleep(averageHours: averageSleep / 3600)) }
        if let smokeFree, smokeFree > 0 { highlights.append(.smokeFreeDays(smokeFree)) }
        if let smokingTotal, let previous = input.smokingPreviousWeek, previous > 0, smokingTotal < previous {
            highlights.append(.lessSmoking(percent: Double(previous - smokingTotal) / Double(previous) * 100))
        }
        if let minutes = input.activeMinutesEquivalent, minutes >= HeartHealth.whoWeeklyMinutes { highlights.append(.activeMinutesGoal) }
        if intake.count == 7 { highlights.append(.loggedEveryDay) }

        return WeeklyRecap(
            weekStart: input.weekStart, trainings: trainings, loggedDays: intake.count, proteinTargetDays: proteinDays,
            averageKcal: averageKcal, averageSleep: averageSleep, trendChangeKg: trendChange,
            smokeFreeDays: smokeFree, fluidLitersPerDay: fluidLiters, personalBests: bests, highlights: highlights
        )
    }

    /// Trend in Zielrichtung (bzw. stabil beim Halten).
    public static func isOnTrack(change: Double, mode: GoalMode) -> Bool {
        switch mode {
        case .loseWeight, .recomposition: change < -0.05
        case .buildMuscle: change > 0.05
        case .maintain, .endurance: abs(change) <= 0.3
        case .overview: false
        }
    }

    // MARK: - Wann

    public static let hour = 19

    /// Sonntag ab 19 Uhr bis Montag 12 Uhr: Rückblick auf die Woche (Mo–So), einmal pro Woche.
    /// Gibt den Wochenanfang zurück, wenn der Rückblick fällig ist.
    public static func due(now: Date, lastShownWeek: DayKey?, calendar: Calendar) -> DayKey? {
        let weekday = calendar.component(.weekday, from: now) // 1 = So, 2 = Mo
        let hour = calendar.component(.hour, from: now)
        let today = DayKey(now, calendar: calendar)
        let reviewedWeek: DayKey
        if weekday == 1, hour >= Self.hour {
            reviewedWeek = WeeklyBudget.weekStart(of: today, calendar: calendar)
        } else if weekday == 2, hour < 12 {
            reviewedWeek = WeeklyBudget.weekStart(of: today.adding(days: -1, calendar: calendar), calendar: calendar)
        } else {
            return nil
        }
        return reviewedWeek == lastShownWeek ? nil : reviewedWeek
    }
}
