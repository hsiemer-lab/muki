import Foundation

/// Ein einzelner Messwert mit Zeitpunkt (z. B. eine Waagen-Messung).
public struct MeasuredValue: Sendable, Equatable {
    public let date: Date
    public let value: Double

    public init(date: Date, value: Double) {
        self.date = date
        self.value = value
    }
}

/// Ein Tag im Trendverlauf.
public struct TrendPoint: Sendable, Equatable {
    public let day: DayKey
    /// Gemessener Tageswert, `nil` an Tagen ohne Messung.
    public let measured: Double?
    /// Geglätteter Trendwert.
    public let trend: Double

    public init(day: DayKey, measured: Double?, trend: Double) {
        self.day = day
        self.measured = measured
        self.trend = trend
    }
}

/// Trendberechnung für Gewicht, Körperfett, Fett- und Magermasse.
///
/// Verfahren: exponentiell geglätteter Mittelwert (EMA) über Tageswerte.
/// - Pro Tag zählt die **früheste** Messung (morgens, nüchtern – die am besten
///   vergleichbare Bedingung; BIA-Körperfett schwankt stark mit dem Wasserhaushalt).
/// - Fehlende Tage: Trend wird unverändert fortgeschrieben, nicht interpoliert.
/// - Startwert: erste vorhandene Messung.
public enum TrendCalculator {
    public static let defaultAlpha = 0.1

    /// Früheste Messung je Kalendertag.
    public static func firstMeasurementPerDay(_ measurements: [MeasuredValue], calendar: Calendar) -> [DayKey: Double] {
        var earliest: [DayKey: MeasuredValue] = [:]
        for measurement in measurements {
            let key = DayKey(measurement.date, calendar: calendar)
            if let existing = earliest[key], existing.date <= measurement.date { continue }
            earliest[key] = measurement
        }
        return earliest.mapValues(\.value)
    }

    /// EMA-Trend über Tageswerte, lückenlos von der ersten Messung bis `endDay`
    /// (oder bis zur letzten Messung, wenn `endDay` fehlt oder früher liegt).
    public static func exponentialTrend(
        daily: [DayKey: Double],
        alpha: Double = defaultAlpha,
        through endDay: DayKey? = nil,
        calendar: Calendar
    ) -> [TrendPoint] {
        precondition(alpha > 0 && alpha <= 1, "alpha muss in (0, 1] liegen")
        guard let firstDay = daily.keys.min(), let lastMeasured = daily.keys.max() else { return [] }
        let lastDay = max(lastMeasured, endDay ?? lastMeasured)

        var points: [TrendPoint] = []
        var trend = daily[firstDay] ?? 0
        var day = firstDay
        while day <= lastDay {
            let measured = daily[day]
            if let measured {
                trend = day == firstDay ? measured : trend + alpha * (measured - trend)
            }
            points.append(TrendPoint(day: day, measured: measured, trend: trend))
            day = day.adding(days: 1, calendar: calendar)
        }
        return points
    }

    /// Fettmasse je Tag = Gewicht × Körperfettanteil (nur an Tagen mit beiden Werten).
    public static func fatMass(weights: [DayKey: Double], bodyFatFractions: [DayKey: Double]) -> [DayKey: Double] {
        var result: [DayKey: Double] = [:]
        for (day, weight) in weights {
            if let fraction = bodyFatFractions[day] { result[day] = weight * fraction }
        }
        return result
    }

    /// Magermasse je Tag = Gewicht × (1 − Körperfettanteil).
    public static func leanMass(weights: [DayKey: Double], bodyFatFractions: [DayKey: Double]) -> [DayKey: Double] {
        var result: [DayKey: Double] = [:]
        for (day, weight) in weights {
            if let fraction = bodyFatFractions[day] { result[day] = weight * (1 - fraction) }
        }
        return result
    }

    /// Veränderung des Trends über die letzten `days` Tage (letzter Punkt minus Punkt `days` davor).
    public static func change(of points: [TrendPoint], overDays days: Int) -> Double? {
        guard days > 0, points.count > days, let last = points.last else { return nil }
        return last.trend - points[points.count - 1 - days].trend
    }
}
