import Foundation

/// Verbrauch eines Tages laut Wearable (über Apple Health).
public struct DailyEnergy: Sendable, Equatable {
    public let day: DayKey
    public let basalKcal: Double
    public let activeKcal: Double

    public init(day: DayKey, basalKcal: Double, activeKcal: Double) {
        self.day = day
        self.basalKcal = basalKcal
        self.activeKcal = activeKcal
    }

    public var totalKcal: Double { basalKcal + activeKcal }
}

/// Grundumsatz-Formeln.
public enum BMRFormula {
    /// Mifflin-St-Jeor (1990): in der Allgemeinbevölkerung die Formel, die am
    /// häufigsten innerhalb ± 10 % des gemessenen Ruheumsatzes liegt.
    /// Männer: 10·kg + 6,25·cm − 5·Jahre + 5; Frauen: … − 161.
    public static func mifflinStJeor(weightKg: Double, heightCm: Double, ageYears: Int, sex: Sex) -> Double {
        let base = 10 * weightKg + 6.25 * heightCm - 5 * Double(ageYears)
        switch sex {
        case .male: return base + 5
        case .female: return base - 161
        }
    }
}

/// Aktivitätsfaktor (PAL) für den Fallback ohne Wearable-Daten.
public enum ActivityFactor {
    /// Abgeleitet aus den Trainingstagen pro Woche (an FAO/WHO-PAL-Bereiche angelehnt).
    /// 0–1 Tage: 1,4 · 2–3: 1,55 · 4–5: 1,7 · 6–7: 1,85
    public static func forTrainingDays(_ days: Int) -> Double {
        switch days {
        case ...1: return 1.4
        case 2...3: return 1.55
        case 4...5: return 1.7
        default: return 1.85
        }
    }
}

/// Woher der TDEE-Wert stammt.
public enum TDEESource: Sendable, Equatable {
    /// Mittel aus Wearable-Tagen (Anzahl verwendeter Tage).
    case wearable(daysUsed: Int)
    /// Formel: Grundumsatz × Aktivitätsfaktor.
    case formula(bmrKcal: Double, activityFactor: Double)
    /// Wearable-Mittel × Korrekturfaktor aus deinen echten Daten (Zufuhr + Gewichtsverlauf).
    case calibrated(wearableKcal: Double, factor: Double, calibratedDays: Int)
    /// Ohne Wearable: direkt aus Zufuhr und Gewichtsverlauf beobachtet (geglättet).
    case observed(calibratedDays: Int)

    public var isCalibrated: Bool {
        switch self {
        case .calibrated, .observed: true
        case .wearable, .formula: false
        }
    }
}

public struct TDEEEstimate: Sendable, Equatable {
    public let kcal: Double
    public let source: TDEESource
    /// Vollständige Tage, die in die Berechnung eingeflossen sind.
    public let usedDays: [DayKey]
    /// Tage im Fenster, die als unvollständig verworfen wurden (z. B. Gerät nicht getragen).
    public let excludedDays: [DayKey]

    public init(kcal: Double, source: TDEESource, usedDays: [DayKey] = [], excludedDays: [DayKey] = []) {
        self.kcal = kcal
        self.source = source
        self.usedDays = usedDays
        self.excludedDays = excludedDays
    }
}

/// Start-Schätzung des Tagesbedarfs (Phase 1, Tag 0–13).
///
/// - Fenster: die 7 Tage **vor** heute. Heute ist noch nicht vorbei und würde den Mittelwert drücken.
/// - Ein Tag zählt nur, wenn Grundumsatz > 0 und Gesamtverbrauch ≥ 80 % des Formel-Grundumsatzes
///   (sonst wurde das Gerät vermutlich nicht durchgehend getragen).
/// - Mindestens 3 gültige Tage, sonst Fallback auf Formel (Mifflin-St-Jeor × Aktivitätsfaktor).
public enum StartTDEE {
    public static let windowDays = 7
    public static let minimumValidDays = 3
    /// Ohne Formel-Grundumsatz (z. B. noch kein Gewicht) gilt diese Untergrenze für einen vollständigen Tag.
    public static let fallbackMinimumDayKcal = 1000.0
    public static let minimumFractionOfBMR = 0.8

    public struct Formula: Sendable, Equatable {
        public let bmrKcal: Double
        public let activityFactor: Double

        public init(bmrKcal: Double, activityFactor: Double) {
            self.bmrKcal = bmrKcal
            self.activityFactor = activityFactor
        }

        public var tdeeKcal: Double { bmrKcal * activityFactor }
    }

    public static func estimate(
        energy: [DailyEnergy],
        today: DayKey,
        formula: Formula?,
        calendar: Calendar
    ) -> TDEEEstimate? {
        let windowStart = today.adding(days: -windowDays, calendar: calendar)
        let inWindow = energy
            .filter { $0.day >= windowStart && $0.day < today }
            .sorted { $0.day < $1.day }

        let minimumDay = formula.map { $0.bmrKcal * minimumFractionOfBMR } ?? fallbackMinimumDayKcal
        let valid = inWindow.filter { $0.basalKcal > 0 && $0.totalKcal >= minimumDay }
        let excluded = inWindow.filter { day in !valid.contains(day) }.map(\.day)

        if valid.count >= minimumValidDays {
            let mean = valid.map(\.totalKcal).reduce(0, +) / Double(valid.count)
            return TDEEEstimate(
                kcal: mean,
                source: .wearable(daysUsed: valid.count),
                usedDays: valid.map(\.day),
                excludedDays: excluded
            )
        }

        guard let formula else { return nil }
        return TDEEEstimate(
            kcal: formula.tdeeKcal,
            source: .formula(bmrKcal: formula.bmrKcal, activityFactor: formula.activityFactor),
            usedDays: [],
            excludedDays: excluded
        )
    }
}
