import Foundation

/// Herzgesundheit: Einordnung der Werte aus Apple Health nach Studienlage (siehe docs/RESEARCH.md §15).
/// Alles sind Orientierungen, keine Diagnosen.
public enum HeartHealth {
    public enum Rating: Int, Sendable, Comparable {
        /// Ärztlich abklären lassen (nur bei klaren Grenzwerten).
        case checkWithDoctor = 0
        case attention = 1
        case okay = 2
        case good = 3
        public static func < (lhs: Rating, rhs: Rating) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    // MARK: - Aktive Herzminuten (WHO 2020)

    /// WHO 2020: 150–300 Min. moderat oder 75–150 Min. intensiv pro Woche (intensiv zählt doppelt).
    public static let whoWeeklyMinutes = 150.0

    public struct ActiveMinutes: Sendable, Equatable {
        /// 40–59 % der Herzfrequenz-Reserve (moderat, ACSM).
        public let moderate: Double
        /// ≥ 60 % der Herzfrequenz-Reserve (intensiv).
        public let vigorous: Double
        /// WHO-Äquivalent: moderat + 2 × intensiv.
        public var equivalent: Double { moderate + 2 * vigorous }
        public var progress: Double { equivalent / HeartHealth.whoWeeklyMinutes }
    }

    public static func activeMinutes(samples: [MeasuredValue], restingHR: Double, maxHR: Double, maxGapSeconds: Double = 300) -> ActiveMinutes {
        guard maxHR > restingHR else { return ActiveMinutes(moderate: 0, vigorous: 0) }
        let sorted = samples.sorted { $0.date < $1.date }
        var moderate = 0.0
        var vigorous = 0.0
        for (index, sample) in sorted.enumerated() {
            let next = index + 1 < sorted.count ? sorted[index + 1].date : sample.date.addingTimeInterval(60)
            let minutes = min(max(next.timeIntervalSince(sample.date), 0), maxGapSeconds) / 60
            let reserve = (sample.value - restingHR) / (maxHR - restingHR)
            if reserve >= 0.6 { vigorous += minutes } else if reserve >= 0.4 { moderate += minutes }
        }
        return ActiveMinutes(moderate: moderate, vigorous: vigorous)
    }

    // MARK: - Ruhepuls

    /// Klinischer Normbereich 60–100 bpm; innerhalb davon gehen niedrigere Werte mit geringerem Risiko einher
    /// (Zhang et al. 2016: je +10 bpm ca. +9 % Gesamtsterblichkeit). Unter 60 ist bei Trainierten häufig.
    public static func restingRating(_ bpm: Double) -> Rating {
        switch bpm {
        case ..<40: .attention          // sehr niedrig: bei Schwindel/Beschwerden abklären
        case ..<65: .good
        case ..<80: .okay
        case ...100: .attention
        default: .checkWithDoctor        // > 100 in Ruhe
        }
    }

    // MARK: - Persönlicher Trend (HRV, Ruhepuls, Gehpuls)

    public enum PersonalTrend: Sendable, Equatable {
        case higher(percent: Double)
        case lower(percent: Double)
        case stable
        case notEnoughData
    }

    /// Ø der letzten 7 Tage gegenüber den 8–60 Tagen davor (mind. 3 bzw. 10 Werte). ± 5 % gilt als stabil.
    public static func personalTrend(_ byDay: [DayKey: Double], today: DayKey, calendar: Calendar, tolerance: Double = 0.05) -> PersonalTrend {
        let recentStart = today.adding(days: -6, calendar: calendar)
        let baseStart = today.adding(days: -60, calendar: calendar)
        let recent = byDay.filter { $0.key >= recentStart && $0.key <= today }.map(\.value)
        let base = byDay.filter { $0.key >= baseStart && $0.key < recentStart }.map(\.value)
        guard recent.count >= 3, base.count >= 10 else { return .notEnoughData }
        let recentMean = recent.reduce(0, +) / Double(recent.count)
        let baseMean = base.reduce(0, +) / Double(base.count)
        guard baseMean > 0 else { return .notEnoughData }
        let change = (recentMean - baseMean) / baseMean
        if change > tolerance { return .higher(percent: change * 100) }
        if change < -tolerance { return .lower(percent: -change * 100) }
        return .stable
    }

    // MARK: - Cardio-Fitness (VO2max)

    /// 1 MET = 3,5 ml/kg/min. Kodama et al. 2009: je +1 MET ca. 13 % geringere Gesamtsterblichkeit.
    public static func mets(vo2max: Double) -> Double { vo2max / 3.5 }

    /// Perzentile (10/25/50/75/90) der gemessenen VO₂max (ml/kg/min) im Laufband-Test,
    /// FRIEND-Register, Kaminsky et al. 2015, Mayo Clin Proc, Tabelle 3. Altersgruppen 20–29 … 70–79.
    public struct VO2maxPercentiles: Sendable, Equatable {
        public let p10, p25, p50, p75, p90: Double
    }

    static let vo2maxMen: [VO2maxPercentiles] = [
        .init(p10: 32.1, p25: 40.1, p50: 48.0, p75: 55.2, p90: 61.8),
        .init(p10: 30.2, p25: 35.9, p50: 42.4, p75: 49.2, p90: 56.5),
        .init(p10: 26.8, p25: 31.9, p50: 37.8, p75: 45.0, p90: 52.1),
        .init(p10: 22.8, p25: 27.1, p50: 32.6, p75: 39.7, p90: 45.6),
        .init(p10: 19.8, p25: 23.7, p50: 28.2, p75: 34.5, p90: 40.3),
        .init(p10: 17.1, p25: 20.4, p50: 24.4, p75: 30.4, p90: 36.6),
    ]

    static let vo2maxWomen: [VO2maxPercentiles] = [
        .init(p10: 23.9, p25: 30.5, p50: 37.6, p75: 44.7, p90: 51.3),
        .init(p10: 20.9, p25: 25.3, p50: 30.2, p75: 36.1, p90: 41.4),
        .init(p10: 18.8, p25: 22.1, p50: 26.7, p75: 32.4, p90: 38.4),
        .init(p10: 17.3, p25: 19.9, p50: 23.4, p75: 27.6, p90: 32.0),
        .init(p10: 14.6, p25: 17.2, p50: 20.0, p75: 23.8, p90: 27.0),
        .init(p10: 13.6, p25: 15.6, p50: 18.3, p75: 20.8, p90: 23.1),
    ]

    /// Unter 20 gilt die Gruppe 20–29, ab 80 die Gruppe 70–79.
    public static func vo2maxPercentiles(age: Int, sex: Sex) -> VO2maxPercentiles {
        let index = min(max((age - 20) / 10, 0), 5)
        return (sex == .male ? vo2maxMen : vo2maxWomen)[index]
    }

    /// Ungefähres Perzentil (0–100) durch lineare Interpolation zwischen den Tabellenwerten.
    public static func vo2maxPercentile(_ value: Double, age: Int, sex: Sex) -> Double {
        let p = vo2maxPercentiles(age: age, sex: sex)
        let points: [(Double, Double)] = [(p.p10, 10), (p.p25, 25), (p.p50, 50), (p.p75, 75), (p.p90, 90)]
        if value <= points[0].0 { return max(1, 10 * value / points[0].0) }
        if value >= points[4].0 { return min(99, 90 + 10 * (value - points[4].0) / max(points[4].0 - points[3].0, 1)) }
        for i in 0..<4 where value <= points[i + 1].0 {
            let (v0, q0) = points[i], (v1, q1) = points[i + 1]
            return q0 + (value - v0) / (v1 - v0) * (q1 - q0)
        }
        return 50
    }

    /// Eigener üblicher Bereich (10.–90. Perzentil der Tageswerte), z. B. für HRV.
    public static func personalRange(_ values: [Double]) -> (low: Double, median: Double, high: Double)? {
        let sorted = values.sorted()
        guard sorted.count >= 7 else { return nil }
        func quantile(_ q: Double) -> Double {
            let position = q * Double(sorted.count - 1)
            let lower = Int(position.rounded(.down)), upper = Int(position.rounded(.up))
            return sorted[lower] + (sorted[upper] - sorted[lower]) * (position - Double(lower))
        }
        return (quantile(0.1), quantile(0.5), quantile(0.9))
    }

    // MARK: - Herzfrequenz-Erholung

    /// Abfall in der ersten Minute nach Belastung: ≤ 12 bpm galt bei Cole et al. 1999 als auffällig.
    /// Achtung: Uhren messen ohne standardisiertes Auslaufen – nur als Hinweis.
    public static func recoveryRating(dropBpm: Double) -> Rating {
        if dropBpm <= 12 { return .attention }
        if dropBpm < 20 { return .okay }
        return .good
    }

    // MARK: - Blutdruck (ESC 2024)

    public enum BloodPressureCategory: Sendable, Equatable {
        /// < 120/70
        case nonElevated
        /// 120–139 / 70–89
        case elevated
        /// ≥ 140/90
        case hypertension
    }

    public static func bloodPressureCategory(systolic: Double, diastolic: Double) -> BloodPressureCategory {
        if systolic >= 140 || diastolic >= 90 { return .hypertension }
        if systolic >= 120 || diastolic >= 70 { return .elevated }
        return .nonElevated
    }

    /// Mittelwert der Messungen der letzten 7 Tage (Heimmessungen sind laut ESC aussagekräftiger als Einzelwerte).
    public static func averageBloodPressure(_ readings: [(date: Date, systolic: Double, diastolic: Double)], since: Date) -> (systolic: Double, diastolic: Double, count: Int)? {
        let recent = readings.filter { $0.date >= since }
        guard !recent.isEmpty else { return nil }
        let count = Double(recent.count)
        return (recent.map(\.systolic).reduce(0, +) / count, recent.map(\.diastolic).reduce(0, +) / count, recent.count)
    }

    // MARK: - Sauerstoff & Atmung

    /// SpO₂: ≥ 95 % normal, 90–94 % leicht niedrig (Höhe, Schlaf, Messfehler möglich), < 90 % abklären.
    public static func oxygenRating(percent: Double) -> Rating {
        if percent >= 95 { return .good }
        if percent >= 90 { return .okay }
        return .checkWithDoctor
    }

    /// Atemfrequenz in Ruhe/Schlaf: 12–20 Atemzüge pro Minute üblich.
    public static func respiratoryRating(perMinute: Double) -> Rating {
        (12...20).contains(perMinute) ? .good : .attention
    }
}
