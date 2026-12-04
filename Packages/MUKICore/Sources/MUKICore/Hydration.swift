import Foundation

/// Trinkmenge des Tages.
///
/// Orientierung: Die DGE nennt für Erwachsene rund 1,5 Liter Trinkmenge pro Tag
/// (bei Hitze und Sport mehr). Das ist ein Richtwert, kein Ziel, das „verfehlt“ werden kann.
public enum Hydration {
    public static let referenceMilliliters = 1500.0

    public struct Summary: Sendable, Equatable {
        public let totalMilliliters: Double
        public let referenceMilliliters: Double

        public var liters: Double { totalMilliliters / 1000 }
        public var progress: Double { referenceMilliliters > 0 ? totalMilliliters / referenceMilliliters : 0 }
        public var reachedReference: Bool { totalMilliliters >= referenceMilliliters }
    }

    /// - Parameter portions: Menge je Portion in ml und ob sie zur Trinkmenge zählt
    ///   (alkoholische Getränke z. B. nicht).
    public static func summary(portions: [(milliliters: Double, countsAsFluid: Bool)], reference: Double = referenceMilliliters) -> Summary {
        let total = portions.filter(\.countsAsFluid).reduce(0) { $0 + max($1.milliliters, 0) }
        return Summary(totalMilliliters: total, referenceMilliliters: reference)
    }
}
