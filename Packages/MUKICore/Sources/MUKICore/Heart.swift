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
    /// Puls heute je Stunde (Durchschnitt und Spitze), älteste zuerst.
    public var todayHourly: [HourlyHeartRate]
    /// HRV stammt aus Polar Nightly Recharge (RMSSD) statt aus Apple Health (SDNN).
    public var hrvIsRMSSD = false

    public init(
        restingByDay: [DayKey: Double] = [:], hrvByDay: [DayKey: Double] = [:],
        todayMin: Double? = nil, todayAverage: Double? = nil, todayMax: Double? = nil,
        lastWorkoutAverage: Double? = nil,
        todayHourly: [HourlyHeartRate] = []
    ) {
        self.restingByDay = restingByDay
        self.hrvByDay = hrvByDay
        self.todayMin = todayMin
        self.todayAverage = todayAverage
        self.todayMax = todayMax
        self.lastWorkoutAverage = lastWorkoutAverage
        self.todayHourly = todayHourly
    }

    /// Die höchsten Stundenspitzen (für Markierungen im Diagramm), höchste zuerst.
    public func peaks(limit: Int = 3, minimumAboveAverage: Double = 15) -> [HourlyHeartRate] {
        guard let average = todayAverage else { return [] }
        return todayHourly
            .filter { $0.max >= average + minimumAboveAverage }
            .sorted { $0.max > $1.max }
            .prefix(limit)
            .map { $0 }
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

/// Puls einer Stunde.
public struct HourlyHeartRate: Sendable, Equatable {
    public let hour: Date
    public let average: Double
    public let max: Double

    public init(hour: Date, average: Double, max: Double) {
        self.hour = hour
        self.average = average
        self.max = max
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

/// Aktivitätsziel für den zweiten Ring: fest eingestellt oder automatisch dein üblicher Wert.
public enum ActivityGoal {
    public static let minimumKcal = 150.0
    public static let windowDays = 14
    /// Tage mit weniger aktivem Verbrauch gelten als „Gerät nicht getragen“.
    public static let wornThresholdKcal = 50.0

    /// Median der aktiven kcal der letzten 14 Tage vor heute, auf 10 kcal gerundet (mindestens 150).
    public static func automatic(energy: [DailyEnergy], today: DayKey, calendar: Calendar) -> Double? {
        let start = today.adding(days: -windowDays, calendar: calendar)
        let values = energy
            .filter { $0.day >= start && $0.day < today && $0.activeKcal >= wornThresholdKcal }
            .map(\.activeKcal)
        guard values.count >= 3, let median = RobustSlope.median(values) else { return nil }
        return max(minimumKcal, (median / 10).rounded() * 10)
    }

    public static func goal(manual: Double?, energy: [DailyEnergy], today: DayKey, calendar: Calendar) -> Double? {
        if let manual, manual > 0 { return manual }
        return automatic(energy: energy, today: today, calendar: calendar)
    }
}
