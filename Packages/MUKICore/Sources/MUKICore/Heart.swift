import Foundation

/// Herz-Werte aus Apple Health. Viele Tracker (z. B. Polar) liefern nicht alles –
/// jede Angabe ist optional.
public struct HeartSummary: Sendable, Equatable {
    /// Ruhepuls je Tag (bpm), älteste zuerst.
    public var restingByDay: [DayKey: Double]
    /// Herzfrequenzvariabilität (SDNN, ms) je Tag.
    public var hrvByDay: [DayKey: Double]
    /// Puls heute: niedrigster, Durchschnitt, höchster (aus allen Messungen des Tages).
    public var todayMin: Double?
    public var todayAverage: Double?
    public var todayMax: Double?
    /// Ø-Puls des letzten Trainings mit Pulsdaten.
    public var lastWorkoutAverage: Double?

    public init(
        restingByDay: [DayKey: Double] = [:], hrvByDay: [DayKey: Double] = [:],
        todayMin: Double? = nil, todayAverage: Double? = nil, todayMax: Double? = nil,
        lastWorkoutAverage: Double? = nil
    ) {
        self.restingByDay = restingByDay
        self.hrvByDay = hrvByDay
        self.todayMin = todayMin
        self.todayAverage = todayAverage
        self.todayMax = todayMax
        self.lastWorkoutAverage = lastWorkoutAverage
    }

    public var isEmpty: Bool {
        restingByDay.isEmpty && hrvByDay.isEmpty && todayAverage == nil && lastWorkoutAverage == nil
    }

    public var latestResting: (day: DayKey, bpm: Double)? {
        restingByDay.max { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    public var latestHRV: (day: DayKey, ms: Double)? {
        hrvByDay.max { $0.key < $1.key }.map { ($0.key, $0.value) }
    }
}

/// Einordnung des Ruhepulses gegenüber deinem eigenen Normalwert – kein medizinischer Befund.
public enum HeartTrend {
    public enum State: Sendable, Equatable {
        /// Ø der letzten 3 Tage liegt ≥ 5 bpm über deinem 30-Tage-Mittel.
        case restingElevated(by: Double)
        /// Ø der letzten 3 Tage liegt ≥ 3 bpm darunter (oft: gute Erholung, mehr Ausdauer).
        case restingLower(by: Double)
        case normal
        case notEnoughData
    }

    public static let elevatedThreshold = 5.0
    public static let lowerThreshold = 3.0

    /// Vergleicht die letzten 3 Tage mit den 30 Tagen davor (mind. 7 Werte als Basis).
    public static func resting(_ byDay: [DayKey: Double], today: DayKey, calendar: Calendar) -> State {
        let recentStart = today.adding(days: -2, calendar: calendar)
        let baseStart = today.adding(days: -32, calendar: calendar)
        let recent = byDay.filter { $0.key >= recentStart && $0.key <= today }.map(\.value)
        let base = byDay.filter { $0.key >= baseStart && $0.key < recentStart }.map(\.value)
        guard !recent.isEmpty, base.count >= 7 else { return .notEnoughData }
        let difference = recent.reduce(0, +) / Double(recent.count) - base.reduce(0, +) / Double(base.count)
        if difference >= elevatedThreshold { return .restingElevated(by: difference) }
        if difference <= -lowerThreshold { return .restingLower(by: -difference) }
        return .normal
    }
}

/// Schlafziel für den Ring.
public enum SleepGoal {
    /// Mitte des empfohlenen Bereichs (7–9 h).
    public static let defaultHours = 8.0

    public static func progress(asleep: TimeInterval, goalHours: Double = defaultHours) -> Double {
        guard goalHours > 0 else { return 0 }
        return max(0, asleep / (goalHours * 3600))
    }
}
