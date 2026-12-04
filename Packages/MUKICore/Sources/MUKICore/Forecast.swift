import Foundation

/// Prognose zum Zielgewicht (Spezifikation 5.4): aus der Trend-Steigung der letzten 28 Tage,
/// nur wenn der Trend in Zielrichtung zeigt.
public enum Forecast {
    public static let windowDays = 28
    /// Mindestens so viele Trendtage, sonst keine Prognose.
    public static let minimumDays = 14
    /// Langsamer als das gilt als „gerade stabil“ (0,05 kg/Woche).
    public static let minimumSlopeKgPerDay = 0.05 / 7
    /// Prognosen über 2 Jahre sind zu unsicher.
    public static let maximumDays = 730

    public enum Result: Sendable, Equatable {
        /// Ziel schon erreicht (± 0,3 kg).
        case reached
        /// Voraussichtliches Datum.
        case expected(day: DayKey, daysFromNow: Int, slopeKgPerWeek: Double)
        /// Trend zeigt gerade nicht Richtung Ziel oder ist sehr flach.
        case notHeadingThere(slopeKgPerWeek: Double)
        case notEnoughData
    }

    /// Steigung (Einheit pro Tag) des Trends über die letzten `windowDays` Tage.
    public static func slopePerDay(_ trend: [TrendPoint], windowDays: Int = windowDays) -> Double? {
        let recent = Array(trend.suffix(windowDays))
        guard recent.count >= minimumDays else { return nil }
        let points = recent.enumerated().map { (x: Double($0.offset), y: $0.element.trend) }
        return RobustSlope.leastSquares(points)
    }

    public static func toTarget(
        trend: [TrendPoint], target: Double, tolerance: Double = 0.3, calendar: Calendar
    ) -> Result {
        guard let current = trend.last else { return .notEnoughData }
        if abs(current.trend - target) <= tolerance { return .reached }
        guard let slope = slopePerDay(trend) else { return .notEnoughData }
        let needed = target - current.trend
        let perWeek = slope * 7
        guard abs(slope) >= minimumSlopeKgPerDay, needed.sign == slope.sign else {
            return .notHeadingThere(slopeKgPerWeek: perWeek)
        }
        let days = Int((needed / slope).rounded(.up))
        guard days <= maximumDays else { return .notHeadingThere(slopeKgPerWeek: perWeek) }
        return .expected(day: current.day.adding(days: days, calendar: calendar), daysFromNow: days, slopeKgPerWeek: perWeek)
    }
}

/// Freundliche Hinweise und Erfolge – Trends statt Tagesurteile.
/// Liefert nur Fakten; die Formulierung macht die App.
public enum Insight: Sendable, Equatable {
    // Erfolge
    /// Trend geht seit `weeks` Wochen in Zielrichtung.
    case trendOnTrack(weeks: Int, changeKg: Double)
    /// Trainings in dieser Woche.
    case trainingsThisWeek(count: Int)
    /// Eiweißziel an `days` der letzten 7 Tage erreicht.
    case proteinStreak(days: Int)

    // Tipps (keine Warnungen im roten Sinn)
    /// Abnahme schneller als empfohlen (Anteil Körpergewicht pro Woche, z. B. 0,012).
    case losingFast(fractionPerWeek: Double, threshold: Double)
    /// Zunahme schneller als empfohlen beim Muskelaufbau.
    case gainingFast(fractionPerWeek: Double, threshold: Double)
    /// Gewicht halten: Trend hat sich um mehr als 1 kg bewegt.
    case maintainDrift(changeKg: Double)
    /// Eiweiß an 3 Tagen in Folge unter Ziel (Rekomposition).
    case proteinLowStreak(days: Int)
}

public enum InsightCalculator {
    public struct Input: Sendable {
        public var mode: GoalMode
        public var weightTrend: [TrendPoint]
        /// Vergangene Tage, neueste zuletzt (ohne heute).
        public var recentIntake: [DailyIntakeRecord]
        public var proteinTargetGrams: Double?
        public var trainingsThisWeek: Int

        public init(mode: GoalMode, weightTrend: [TrendPoint], recentIntake: [DailyIntakeRecord], proteinTargetGrams: Double?, trainingsThisWeek: Int) {
            self.mode = mode
            self.weightTrend = weightTrend
            self.recentIntake = recentIntake
            self.proteinTargetGrams = proteinTargetGrams
            self.trainingsThisWeek = trainingsThisWeek
        }
    }

    /// Schwelle für „zu schnell“ je Modus (Anteil Körpergewicht pro Woche).
    public static func lossThreshold(for mode: GoalMode) -> Double? {
        switch mode {
        case .loseWeight: 0.01
        case .recomposition: 0.0075
        default: nil
        }
    }

    public static let gainThresholdBuildMuscle = 0.005

    public static func insights(_ input: Input) -> [Insight] {
        var tips: [Insight] = []
        var wins: [Insight] = []
        let slope = Forecast.slopePerDay(input.weightTrend, windowDays: 21)
        let weight = input.weightTrend.last?.trend

        if let slope, let weight, weight > 0 {
            let fractionPerWeek = slope * 7 / weight
            if let threshold = lossThreshold(for: input.mode), -fractionPerWeek > threshold {
                tips.append(.losingFast(fractionPerWeek: -fractionPerWeek, threshold: threshold))
            }
            if input.mode == .buildMuscle, fractionPerWeek > gainThresholdBuildMuscle {
                tips.append(.gainingFast(fractionPerWeek: fractionPerWeek, threshold: gainThresholdBuildMuscle))
            }
        }
        if input.mode == .maintain, let change = TrendCalculator.change(of: input.weightTrend, overDays: 28), abs(change) > 1 {
            tips.append(.maintainDrift(changeKg: change))
        }

        if let target = input.proteinTargetGrams, target > 0 {
            let complete = input.recentIntake.filter(\.isComplete)
            let lastThree = Array(input.recentIntake.suffix(3))
            if input.mode == .recomposition, lastThree.count == 3,
               lastThree.allSatisfy({ $0.isComplete && $0.proteinGrams < target * 0.95 }) {
                tips.append(.proteinLowStreak(days: 3))
            }
            let hit = complete.suffix(7).filter { $0.proteinGrams >= target * 0.95 }.count
            if hit >= 4 { wins.append(.proteinStreak(days: hit)) }
        }

        if let direction = desiredDirection(input.mode) {
            let weeks = weeksOnTrack(input.weightTrend, direction: direction)
            if weeks >= 2, let change = TrendCalculator.change(of: input.weightTrend, overDays: weeks * 7) {
                wins.append(.trendOnTrack(weeks: weeks, changeKg: change))
            }
        }
        if input.trainingsThisWeek >= 1 { wins.append(.trainingsThisWeek(count: input.trainingsThisWeek)) }

        // Erfolge zuerst.
        return wins + tips
    }

    /// −1 = abnehmen, +1 = zunehmen, nil = keine Richtung.
    static func desiredDirection(_ mode: GoalMode) -> Double? {
        switch mode {
        case .loseWeight, .recomposition: -1
        case .buildMuscle: 1
        default: nil
        }
    }

    /// Wie viele zusammenhängende Wochen (bis heute) der Trend in Zielrichtung lief (max. 12).
    static func weeksOnTrack(_ trend: [TrendPoint], direction: Double) -> Int {
        var weeks = 0
        while weeks < 12 {
            let endIndex = trend.count - 1 - weeks * 7
            let startIndex = endIndex - 7
            guard startIndex >= 0 else { break }
            let change = trend[endIndex].trend - trend[startIndex].trend
            guard change * direction > 0.05 else { break }
            weeks += 1
        }
        return weeks
    }
}
