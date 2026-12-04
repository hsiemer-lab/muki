import Foundation

// MARK: - Kalorienziel

public struct CalorieTargetBreakdown: Sendable, Equatable {
    public let tdeeKcal: Double
    public let goalAdjustmentKcal: Double
    /// Untergrenze der Zielzufuhr.
    public let minimumKcal: Double
    public let targetKcal: Double
    /// `true`, wenn das Ziel auf die Untergrenze angehoben wurde.
    public let raisedToMinimum: Bool
}

/// Kalorienziel heute = TDEE (geglättet) + Zielanpassung.
///
/// Das Ziel basiert bewusst **nicht** auf dem Live-Verbrauch des Tages,
/// damit es tagsüber nicht springt.
public enum CalorieTargetCalculator {
    /// Zielanpassung in kcal/Tag je Modus und Tempo. `nil` = kein Kalorienziel („Nur Überblick“).
    public static func goalAdjustment(mode: GoalMode, tempo: Tempo) -> Double? {
        switch mode {
        case .loseWeight:
            switch tempo {
            case .gentle: return -300
            case .moderate: return -500
            case .fast: return -700
            }
        case .recomposition:
            switch tempo {
            case .gentle: return -300
            case .moderate: return -400
            case .fast: return -500
            }
        case .buildMuscle:
            switch tempo {
            case .gentle: return 200
            case .moderate: return 250
            case .fast: return 300
            }
        case .maintain, .endurance:
            return 0
        case .overview:
            return nil
        }
    }

    /// Untergrenze, unter die MUKI kein Tagesziel setzt (übliche Praxisgrenze, keine Diätempfehlung).
    public static func minimumIntake(for sex: Sex) -> Double {
        switch sex {
        case .male: return 1500
        case .female: return 1200
        }
    }

    public static func target(tdeeKcal: Double, mode: GoalMode, tempo: Tempo, sex: Sex) -> CalorieTargetBreakdown? {
        guard let adjustment = goalAdjustment(mode: mode, tempo: tempo) else { return nil }
        let minimum = minimumIntake(for: sex)
        let raw = tdeeKcal + adjustment
        return CalorieTargetBreakdown(
            tdeeKcal: tdeeKcal,
            goalAdjustmentKcal: adjustment,
            minimumKcal: minimum,
            targetKcal: max(raw, minimum),
            raisedToMinimum: raw < minimum
        )
    }
}

// MARK: - Eiweißziel

public struct ProteinTargetBreakdown: Sendable, Equatable {
    public let grams: Double
    public let basis: ProteinSettings.Basis
    /// Bezugsgröße in kg (Trendgewicht oder Magermasse).
    public let referenceKg: Double
    public let gramsPerKg: Double
    /// `true`, wenn Magermasse gewünscht war, aber nicht vorhanden ist.
    public let fellBackToBodyMass: Bool
}

/// Eiweißziel.
///
/// Evidenz (siehe docs/RESEARCH.md): Im Kaloriendefizit mit Krafttraining zeigt sich ein
/// Dosis-Wirkungs-Zusammenhang für den Erhalt der Magermasse; bezogen auf die Magermasse
/// ist er am deutlichsten. Daher im Defizit höhere Standardwerte.
public enum ProteinTargetCalculator {
    public static let bodyMassRange: ClosedRange<Double> = 1.6...2.4
    public static let leanMassRange: ClosedRange<Double> = 2.2...3.1
    public static let defaultLeanMassFactor = 2.6

    /// Standardfaktor (g/kg Körpergewicht) je Modus.
    public static func defaultBodyMassFactor(for mode: GoalMode) -> Double {
        switch mode {
        case .loseWeight, .recomposition: return 2.0
        case .buildMuscle, .maintain, .endurance, .overview: return 1.8
        }
    }

    public static func defaultSettings(for mode: GoalMode) -> ProteinSettings {
        ProteinSettings(basis: .bodyMass, gramsPerKg: defaultBodyMassFactor(for: mode))
    }

    public static func target(
        settings: ProteinSettings,
        bodyMassKg: Double,
        leanMassKg: Double?,
        mode: GoalMode
    ) -> ProteinTargetBreakdown {
        switch settings.basis {
        case .leanMass:
            if let leanMassKg, leanMassKg > 0 {
                let factor = settings.gramsPerKg.clamped(to: leanMassRange)
                return ProteinTargetBreakdown(
                    grams: leanMassKg * factor, basis: .leanMass, referenceKg: leanMassKg,
                    gramsPerKg: factor, fellBackToBodyMass: false
                )
            }
            let factor = defaultBodyMassFactor(for: mode)
            return ProteinTargetBreakdown(
                grams: bodyMassKg * factor, basis: .bodyMass, referenceKg: bodyMassKg,
                gramsPerKg: factor, fellBackToBodyMass: true
            )
        case .bodyMass:
            let factor = settings.gramsPerKg.clamped(to: bodyMassRange)
            return ProteinTargetBreakdown(
                grams: bodyMassKg * factor, basis: .bodyMass, referenceKg: bodyMassKg,
                gramsPerKg: factor, fellBackToBodyMass: false
            )
        }
    }
}

extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}

// MARK: - Trainingstag-Logik

/// Trainingstage +150 kcal (aus Kohlenhydraten), Ruhetage entsprechend weniger –
/// der Wochenschnitt bleibt gleich (Spezifikation §4).
public enum TrainingDayAdjustment {
    public static let trainingDayExtraKcal = 150.0

    /// Anpassung für einen Tag. `trainingWeekdays`: 1 = Montag … 7 = Sonntag.
    /// Ohne gewählte Tage (oder alle 7) gibt es keine Anpassung.
    public static func adjustment(for day: DayKey, trainingWeekdays: Set<Int>, calendar: Calendar) -> Double {
        let days = trainingWeekdays.filter { (1...7).contains($0) }
        guard !days.isEmpty, days.count < 7 else { return 0 }
        let weekday = SupplementSchedule.isoWeekday(of: day, calendar: calendar)
        if days.contains(weekday) { return trainingDayExtraKcal }
        return -trainingDayExtraKcal * Double(days.count) / Double(7 - days.count)
    }
}
