import Foundation

/// Ein Kalendertag unabhängig von Uhrzeit und Zeitzone.
///
/// Alle Tageswerte (Gewicht, Verbrauch, Zufuhr) werden über `DayKey` zugeordnet,
/// damit Berechnungen nicht von Uhrzeiten oder Sommerzeit-Sprüngen abhängen.
public struct DayKey: Hashable, Comparable, Sendable, Codable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    public init(_ date: Date, calendar: Calendar) {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: components.year ?? 0, month: components.month ?? 0, day: components.day ?? 0)
    }

    /// Beginn des Tages (00:00) im angegebenen Kalender.
    public func startDate(in calendar: Calendar) -> Date {
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) else {
            preconditionFailure("Ungültiger Tag: \(self)")
        }
        return date
    }

    /// Beginn des Folgetages – praktisch als exklusives Ende eines Tagesintervalls.
    public func endDate(in calendar: Calendar) -> Date {
        adding(days: 1, calendar: calendar).startDate(in: calendar)
    }

    public func adding(days: Int, calendar: Calendar) -> DayKey {
        guard let date = calendar.date(byAdding: .day, value: days, to: startDate(in: calendar)) else {
            preconditionFailure("Datumsberechnung fehlgeschlagen")
        }
        return DayKey(date, calendar: calendar)
    }

    /// Anzahl Tage von `self` bis `other` (positiv, wenn `other` später liegt).
    public func days(until other: DayKey, calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: startDate(in: calendar), to: other.startDate(in: calendar)).day ?? 0
    }

    public static func < (lhs: DayKey, rhs: DayKey) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }

    /// Aus „2026-12-05“ (Gegenstück zu `description`); `nil` bei ungültigem Text.
    public init?(string: String) {
        let parts = string.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (1...12).contains(month), (1...31).contains(day) else { return nil }
        self.init(year: year, month: month, day: day)
    }

    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }
}
