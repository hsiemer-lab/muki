import Foundation

/// Wie viele kcal einer Gewichtsänderung von 1 kg entsprechen.
///
/// Die starre 7700-kcal/kg-Regel stimmt nur bei viel Körperfett (Hall 2008: ab etwa 30 kg Fettmasse)
/// und überschätzt sonst das nötige Defizit. MUKI rechnet deshalb nach dem Modell von Forbes,
/// erweitert von Hall (2007/2008):
///
/// - Anteil Magermasse an der Gewichtsänderung: `p = 10,4 / (10,4 + Fettmasse_kg)` (Forbes-Konstante 10,4 kg)
/// - Energiedichte: `ρ = p · 1816 + (1 − p) · 9440` kcal/kg
///   (Magermasse 7,6 MJ/kg, Fett 39,5 MJ/kg)
///
/// Beispiel: 20 kg Fett → p ≈ 0,34 → ρ ≈ 6830 kcal/kg. 30 kg Fett → ≈ 7480 kcal/kg.
/// Die Fettmasse kommt aus dem Trend der Waage (Level, nicht Tagesänderung – BIA-Änderungen
/// über wenige Wochen sind zu verrauscht), ohne Waagen-Körperfett aus einer BMI-Schätzung.
public enum EnergyDensity {
    /// 39,5 MJ/kg ÷ 4,184
    public static let fatKcalPerKg = 9440.0
    /// 7,6 MJ/kg ÷ 4,184
    public static let leanKcalPerKg = 1816.0
    public static let forbesConstantKg = 10.4
    /// Klassische Faustregel, nur noch als Vergleich in Erklärungen.
    public static let ruleOfThumbKcalPerKg = 7700.0

    /// Anteil der Gewichtsänderung, der auf Magermasse entfällt (0…1).
    public static func leanFraction(fatMassKg: Double) -> Double {
        let fat = max(fatMassKg, 1)
        return forbesConstantKg / (forbesConstantKg + fat)
    }

    public static func kcalPerKg(fatMassKg: Double) -> Double {
        let p = leanFraction(fatMassKg: fatMassKg)
        return p * leanKcalPerKg + (1 - p) * fatKcalPerKg
    }

    /// Körperfettanteil aus BMI, Alter und Geschlecht (Deurenberg et al. 1991), nur als Fallback.
    /// `KF % = 1,2 · BMI + 0,23 · Alter − 10,8 · (Mann = 1) − 5,4`, begrenzt auf 5–60 %.
    public static func estimatedBodyFatFraction(weightKg: Double, heightCm: Double, ageYears: Int, sex: Sex) -> Double {
        let heightM = heightCm / 100
        guard heightM > 0 else { return 0.25 }
        let bmi = weightKg / (heightM * heightM)
        let male: Double = sex == .male ? 1 : 0
        let percent = 1.2 * bmi + 0.23 * Double(ageYears) - 10.8 * male - 5.4
        return (percent / 100).clamped(to: 0.05...0.6)
    }

    public enum FatMassSource: Sendable, Equatable {
        /// Aus dem Körperfett-Trend der Waage.
        case scale
        /// Geschätzt aus BMI, Alter und Geschlecht.
        case bmiEstimate
    }

    public struct Estimate: Sendable, Equatable {
        public let kcalPerKg: Double
        public let fatMassKg: Double
        public let leanFraction: Double
        public let source: FatMassSource
    }

    /// Energiedichte für die aktuelle Person.
    public static func estimate(
        weightKg: Double,
        bodyFatFraction: Double?,
        heightCm: Double,
        ageYears: Int,
        sex: Sex
    ) -> Estimate {
        let source: FatMassSource
        let fraction: Double
        if let bodyFatFraction, bodyFatFraction > 0.02, bodyFatFraction < 0.7 {
            fraction = bodyFatFraction
            source = .scale
        } else {
            fraction = estimatedBodyFatFraction(weightKg: weightKg, heightCm: heightCm, ageYears: ageYears, sex: sex)
            source = .bmiEstimate
        }
        let fat = weightKg * fraction
        return Estimate(
            kcalPerKg: kcalPerKg(fatMassKg: fat),
            fatMassKg: fat,
            leanFraction: leanFraction(fatMassKg: fat),
            source: source
        )
    }
}
