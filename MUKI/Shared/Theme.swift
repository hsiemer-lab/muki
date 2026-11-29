import SwiftUI

/// Design-System-Grundlagen.
///
/// Akzentfarbe Grün (Assets: „AccentColor“, hell #0B7F45 / dunkel #3DD68C).
/// Begründung und Quellen: docs/RESEARCH.md. Grün hat in Studien die konsistentesten
/// Befunde für Stimmung und wahrgenommene Anstrengung; Kontrast ≥ 4,5 : 1 im hellen Modus.
/// Zustände werden nie nur über Farbe vermittelt (Rot-Grün-Sehschwäche), immer zusätzlich Text/Symbol.
enum Theme {
    static let accent = Color.accentColor
    /// Über dem Ziel: Orange statt Rot (weniger wertend, unterscheidbar von Grün bei Deuteranopie).
    static let over = Color.orange
    static let protein = Color.accentColor
    /// Aktivitätsring (aktive Kalorien) – bewusst nicht Rot/Orange, um nicht wertend zu wirken.
    static let activity = Color.cyan
    static let carbs = Color.blue
    static let fat = Color.yellow
    static let secondaryText = Color.secondary
    static let neutralEstimate = Color.gray

    static let cardCornerRadius: CGFloat = 20
    static let spacing: CGFloat = 16
}

/// Einheitliche Zahlenformate in der Sprache und Region des iPhones.
enum Fmt {
    static var locale: Locale { .autoupdatingCurrent }

    static func kcal(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0)).locale(locale))) kcal"
    }

    static func number(_ value: Double, decimals: Int = 0) -> String {
        value.formatted(.number.precision(.fractionLength(decimals)).locale(locale))
    }

    static func kg(_ value: Double, decimals: Int = 1) -> String {
        "\(number(value, decimals: decimals)) kg"
    }

    static func signedKg(_ value: Double, decimals: Int = 1) -> String {
        let sign = value > 0 ? "+" : (value < 0 ? "−" : "±")
        return "\(sign)\(number(abs(value), decimals: decimals)) kg"
    }

    static func signedKcal(_ value: Double) -> String {
        let sign = value > 0 ? "+" : (value < 0 ? "−" : "±")
        return "\(sign)\(number(abs(value))) kcal"
    }

    static func grams(_ value: Double) -> String {
        "\(number(value)) g"
    }

    static func percent(fraction: Double, decimals: Int = 1) -> String {
        "\(number(fraction * 100, decimals: decimals)) %"
    }

    static func date(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).locale(locale))
    }

    /// „52 Min.“ bzw. „1 Std. 5 Min.“
    static func duration(_ interval: TimeInterval) -> String {
        let minutes = max(0, Int((interval / 60).rounded()))
        if minutes < 60 { return "\(minutes) Min." }
        let rest = minutes % 60
        return rest == 0 ? "\(minutes / 60) Std." : "\(minutes / 60) Std. \(rest) Min."
    }

    /// „1:30“ für Timer.
    static func clock(_ interval: TimeInterval) -> String {
        let seconds = max(0, Int(interval.rounded(.up)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    /// Gewicht ohne überflüssige Nachkommastellen: „40 kg“, „42,5 kg“.
    static func weight(_ kg: Double) -> String {
        let decimals = kg.rounded() == kg ? 0 : (kg * 2).rounded() == kg * 2 ? 1 : 2
        return "\(number(kg, decimals: decimals)) kg"
    }

    static func weekday(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(locale))
    }

    static func time(_ date: Date) -> String {
        date.formatted(.dateTime.hour().minute().locale(locale))
    }
}
