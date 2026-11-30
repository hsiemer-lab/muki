import Foundation

/// Proportionen einer schematischen, aber realistischen Körperfigur.
/// Die Figur wird mit dem Körperfett breiter (bei Männern vor allem am Bauch, bei Frauen an Hüfte und
/// Oberschenkeln, vgl. typische Fettverteilung) und mit mehr Magermasse kräftiger an Schultern, Brust und Armen.
/// Alle Werte sind halbe Breiten bei einer Figurhöhe von 200 Einheiten.
public enum BodyFigure {
    public struct Proportions: Sendable, Equatable {
        public var neck: Double
        public var shoulders: Double
        public var chest: Double
        public var waist: Double
        public var hips: Double
        public var thigh: Double
        public var calf: Double
        public var upperArm: Double
        public var forearm: Double

        public static func + (lhs: Proportions, rhs: Proportions) -> Proportions {
            Proportions(
                neck: lhs.neck + rhs.neck, shoulders: lhs.shoulders + rhs.shoulders, chest: lhs.chest + rhs.chest,
                waist: lhs.waist + rhs.waist, hips: lhs.hips + rhs.hips, thigh: lhs.thigh + rhs.thigh,
                calf: lhs.calf + rhs.calf, upperArm: lhs.upperArm + rhs.upperArm, forearm: lhs.forearm + rhs.forearm
            )
        }

        public static func * (lhs: Proportions, factor: Double) -> Proportions {
            Proportions(
                neck: lhs.neck * factor, shoulders: lhs.shoulders * factor, chest: lhs.chest * factor,
                waist: lhs.waist * factor, hips: lhs.hips * factor, thigh: lhs.thigh * factor,
                calf: lhs.calf * factor, upperArm: lhs.upperArm * factor, forearm: lhs.forearm * factor
            )
        }
    }

    /// Körperfett-Bereich, über den die Figur von schlank (0) bis kräftig (1) wächst.
    public static func fatRange(_ sex: Sex) -> ClosedRange<Double> {
        sex == .male ? 0.06...0.40 : 0.14...0.48
    }

    /// 0 = sehr schlank, 1 = deutlich mehr Fett. Ohne Wert: Mitte des üblichen Bereichs.
    public static func fatLevel(bodyFat: Double?, sex: Sex) -> Double {
        let range = fatRange(sex)
        guard let bodyFat else { return 0.4 }
        return min(max((bodyFat - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
    }

    /// Fettfreie-Masse-Index (kg/m²): ♂ typisch ca. 19 (16–24), ♀ ca. 15 (13–19). −1 … +1.
    public static func muscleLevel(leanMassKg: Double?, heightCm: Double, sex: Sex) -> Double {
        guard let leanMassKg, heightCm > 0 else { return 0 }
        let ffmi = leanMassKg / pow(heightCm / 100, 2)
        let (center, span): (Double, Double) = sex == .male ? (19, 4) : (15, 3)
        return min(max((ffmi - center) / span, -1), 1)
    }

    static func lean(_ sex: Sex) -> Proportions {
        sex == .male
            ? Proportions(neck: 7, shoulders: 25, chest: 21, waist: 15, hips: 17, thigh: 9.5, calf: 6, upperArm: 5, forearm: 4)
            : Proportions(neck: 6, shoulders: 20, chest: 17.5, waist: 13, hips: 19.5, thigh: 10, calf: 6, upperArm: 4.3, forearm: 3.5)
    }

    static func fatGain(_ sex: Sex) -> Proportions {
        sex == .male
            ? Proportions(neck: 2.5, shoulders: 3, chest: 7, waist: 17, hips: 8, thigh: 4, calf: 1.5, upperArm: 3, forearm: 1.2)
            : Proportions(neck: 1.5, shoulders: 2.5, chest: 6, waist: 12, hips: 12, thigh: 6, calf: 2, upperArm: 3, forearm: 1.2)
    }

    static let muscleGain = Proportions(neck: 1, shoulders: 2.5, chest: 1.5, waist: 0.5, hips: 0.5, thigh: 1.2, calf: 0.5, upperArm: 1.2, forearm: 0.5)

    /// Außenkontur (mit Fett).
    public static func proportions(bodyFat: Double?, leanMassKg: Double? = nil, heightCm: Double = 175, sex: Sex) -> Proportions {
        lean(sex)
            + fatGain(sex) * fatLevel(bodyFat: bodyFat, sex: sex)
            + muscleGain * muscleLevel(leanMassKg: leanMassKg, heightCm: heightCm, sex: sex)
    }

    /// Innenkontur (Magermasse) – ohne Fettanteil, leicht eingerückt.
    public static func leanProportions(leanMassKg: Double? = nil, heightCm: Double = 175, sex: Sex) -> Proportions {
        (lean(sex) + muscleGain * muscleLevel(leanMassKg: leanMassKg, heightCm: heightCm, sex: sex)) * 0.95
    }
}
