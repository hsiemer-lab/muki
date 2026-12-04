import Foundation

/// Cardio Load nach dem TRIMP-Verfahren (Banister): Herz-Kreislauf-Belastung aus Pulsdaten.
///
/// `Last = Σ Minuten × HRR × a · e^(b · HRR)` mit HRR = (Puls − Ruhepuls) ÷ (Maximalpuls − Ruhepuls).
/// Männer a = 0,64, b = 1,92 · Frauen a = 0,86, b = 1,67 (Banister/Morton).
/// Ohne Mindestschwelle: Jede Minute über dem Ruhepuls zählt (je höher, desto stärker gewichtet).
/// Maximalpuls ohne Messung: Tanaka et al. 2001 (208 − 0,7 × Alter).
public enum CardioLoad {
    /// Keine Mindestschwelle mehr (auf Wunsch): alles über dem Ruhepuls zählt.
    public static let minimumReserveFraction = 0.0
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
            guard reserve > minimumReserveFraction else { continue }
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

/// Pulsverlauf über den Tag, so wie er ist: Minutenwerte zu kurzen Abschnitten zusammengefasst (Standard 5 Min.).
public enum PulseCurve {
    /// Mittelwerte je Abschnitt, zeitlich sortiert.
    public static func bins(_ samples: [MeasuredValue], minutes: Int = 5) -> [MeasuredValue] {
        let width = TimeInterval(max(minutes, 1) * 60)
        var groups: [TimeInterval: [Double]] = [:]
        for sample in samples {
            let start = (sample.date.timeIntervalSinceReferenceDate / width).rounded(.down) * width
            groups[start, default: []].append(sample.value)
        }
        return groups.keys.sorted().map { start in
            let values = groups[start] ?? []
            return MeasuredValue(date: Date(timeIntervalSinceReferenceDate: start), value: values.reduce(0, +) / Double(values.count))
        }
    }

    /// Bis zu `limit` Spitzen: höchste Werte, mindestens `minimumAboveAverage` über dem Tagesschnitt
    /// und mindestens `separation` Sekunden auseinander (sonst wäre eine Spitze mehrfach markiert).
    public static func peaks(_ curve: [MeasuredValue], average: Double, limit: Int = 3, minimumAboveAverage: Double = 15, separation: TimeInterval = 3600) -> [MeasuredValue] {
        var result: [MeasuredValue] = []
        for point in curve.sorted(by: { $0.value > $1.value }) where point.value >= average + minimumAboveAverage {
            guard result.allSatisfy({ abs($0.date.timeIntervalSince(point.date)) >= separation }) else { continue }
            result.append(point)
            if result.count == limit { break }
        }
        return result.sorted { $0.date < $1.date }
    }
}
