import Foundation

/// Cardio Load nach dem TRIMP-Verfahren (Banister): Herz-Kreislauf-Belastung aus Pulsdaten.
///
/// `Last = Σ Minuten × HRR × a · e^(b · HRR)` mit HRR = (Puls − Ruhepuls) ÷ (Maximalpuls − Ruhepuls).
/// Männer a = 0,64, b = 1,92 · Frauen a = 0,86, b = 1,67 (Banister/Morton).
/// Wie bei Polar zählt nur Puls ab 30 % HRR, damit Alltagsbewegung nicht künstlich Last erzeugt.
/// Maximalpuls ohne Messung: Tanaka et al. 2001 (208 − 0,7 × Alter).
public enum CardioLoad {
    public static let minimumReserveFraction = 0.3
    /// Größere Lücken zwischen zwei Messungen werden auf so viele Sekunden begrenzt
    /// (sonst würde z. B. eine Pause ohne Messung als Belastung zählen).
    public static let maxGapSeconds = 300.0

    public static func maxHeartRate(ageYears: Int) -> Double {
        208 - 0.7 * Double(ageYears)
    }

    static func coefficients(_ sex: Sex) -> (a: Double, b: Double) {
        switch sex {
        case .male: (0.64, 1.92)
        case .female: (0.86, 1.67)
        }
    }

    /// Last aus zeitlich sortierten Pulsmessungen. Jede Messung gilt bis zur nächsten (höchstens 5 Minuten).
    public static func trimp(samples: [MeasuredValue], restingHR: Double, maxHR: Double, sex: Sex) -> Double {
        guard maxHR > restingHR else { return 0 }
        let (a, b) = coefficients(sex)
        let sorted = samples.sorted { $0.date < $1.date }
        var load = 0.0
        for (index, sample) in sorted.enumerated() {
            let next = index + 1 < sorted.count ? sorted[index + 1].date : sample.date.addingTimeInterval(60)
            let seconds = min(max(next.timeIntervalSince(sample.date), 0), maxGapSeconds)
            let reserve = ((sample.value - restingHR) / (maxHR - restingHR)).clamped(to: 0...1)
            guard reserve >= minimumReserveFraction else { continue }
            load += seconds / 60 * reserve * a * exp(b * reserve)
        }
        return load
    }

    /// Belastung heute im Vergleich zu deinem Schnitt der letzten 7 Tage.
    public enum Level: Sendable, Equatable {
        case rest       // < 25 % des Schnitts
        case light      // < 75 %
        case usual      // 75–125 %
        case high       // > 125 %
        case noBaseline
    }

    public static func level(today: Double, sevenDayAverage: Double?) -> Level {
        guard let average = sevenDayAverage, average >= 5 else { return .noBaseline }
        let ratio = today / average
        if ratio < 0.25 { return .rest }
        if ratio < 0.75 { return .light }
        if ratio <= 1.25 { return .usual }
        return .high
    }
}
