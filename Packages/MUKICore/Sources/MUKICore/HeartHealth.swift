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
