import Foundation

/// Bauart eines Trainingsgeräts.
public enum MachineKind: String, Codable, Sendable, CaseIterable, Hashable {
    /// Steckgewicht (Gewichtsblock mit Stift).
    case selectorized
    /// Scheibenbeladen (Plate-loaded).
    case plateLoaded
    /// Kabelzug / Kabelturm.
    case cable
    /// Multipresse (Smith Machine).
    case smith
    case other

    /// Ob eine Übersetzung (Seilrolle) typisch ist.
    public var supportsRatio: Bool { self == .cable }
}

/// Widerstand am Gerät.
///
/// Geräte unterschiedlicher Hersteller sind nicht vergleichbar: Ein Kabelzug mit 2:1-Übersetzung
/// zeigt „40 kg“ auf dem Block, am Griff wirken aber nur rund 20 kg. Bei scheibenbeladenen Geräten
/// kommt ein Grundwiderstand (Schlitten, Hebelarm) hinzu. MUKI protokolliert deshalb immer den
/// **angezeigten** Wert und führt Verlauf und Progression je Übung **und** Gerät getrennt.
/// Der effektive Wert ist eine Näherung (Reibung, Hebelkurven der Hersteller sind unbekannt)
/// und dient nur dem groben Volumenvergleich.
public struct MachineProfile: Sendable, Equatable {
    public let kind: MachineKind
    /// Übersetzung: angezeigtes Gewicht ÷ Kraft am Griff (1 = 1:1, 2 = 2:1, 4 = 4:1).
    public let ratio: Double
    /// Grundwiderstand in kg (z. B. Schlitten der Beinpresse); wird zum Effektivwert addiert.
    public let baseResistanceKg: Double
    /// Kleinste Gewichtsstufe am Gerät in kg (z. B. 5 kg Block, 2,5 kg mit Zusatzgewicht).
    public let stepKg: Double?

    public init(kind: MachineKind, ratio: Double = 1, baseResistanceKg: Double = 0, stepKg: Double? = nil) {
        self.kind = kind
        self.ratio = ratio > 0 ? ratio : 1
        self.baseResistanceKg = max(0, baseResistanceKg)
        self.stepKg = stepKg.flatMap { $0 > 0 ? $0 : nil }
    }

    /// Näherung für die Last am Griff/Schlitten.
    public func effectiveLoadKg(displayedKg: Double) -> Double {
        baseResistanceKg + displayedKg / ratio
    }
}

public enum LoadIncrement {
    /// Steigerungsschritt für eine Übung.
    ///
    /// Reihenfolge: eigener Wert der Übung → kleinste Stufe des Geräts (falls größer als der Standard,
    /// weil feinere Schritte am Gerät nicht einstellbar sind) → Standard nach Körperregion.
    public static func resolve(region: BodyRegion, exerciseOverrideKg: Double?, machineStepKg: Double?) -> Double {
        if let exerciseOverrideKg, exerciseOverrideKg > 0 { return exerciseOverrideKg }
        let standard = region.defaultIncrementKg
        guard let step = machineStepKg, step > 0 else { return standard }
        // Auf ein Vielfaches der Gerätestufe aufrunden (z. B. Standard 2,5 kg, Block 5 kg → 5 kg).
        return (standard / step).rounded(.up) * step
    }

    /// Rundet ein vorgeschlagenes Gewicht auf die nächste einstellbare Stufe.
    public static func round(_ weightKg: Double, toStep step: Double?) -> Double {
        guard let step, step > 0 else { return weightKg }
        return (weightKg / step).rounded() * step
    }
}
