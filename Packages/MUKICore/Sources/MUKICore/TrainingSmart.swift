import Foundation

/// Aufwärmsätze vor der ersten schweren Übung: 50 % × 8, 70 % × 4, 85 % × 2 des Arbeitsgewichts,
/// gerundet auf die Gewichtsstufe des Geräts. Bei leichten Gewichten reicht ein Satz.
public enum WarmUp {
    public struct Step: Sendable, Equatable {
        public let weightKg: Double
        public let reps: Int
    }

    public static let scheme: [(fraction: Double, reps: Int)] = [(0.5, 8), (0.7, 4), (0.85, 2)]

    public static func sets(workingWeightKg: Double, stepKg: Double?) -> [Step] {
        guard workingWeightKg >= 10 else { return [] }
        let step = (stepKg ?? 0) > 0 ? stepKg! : 2.5
        let scheme = workingWeightKg < 30 ? [Self.scheme[0]] : Self.scheme
        var result: [Step] = []
        for part in scheme {
            let weight = (workingWeightKg * part.fraction / step).rounded() * step
            guard weight > 0, (weight < workingWeightKg), (weight > (result.last?.weightKg ?? 0)) else { continue }
            result.append(Step(weightKg: weight, reps: part.reps))
        }
        return result
    }
}

/// Wann eine leichtere Woche (Deload) sinnvoll ist.
/// Orientierung: Delphi-Konsens zum Deloading (Bell et al. 2023) – typisch alle 4–8 Wochen,
/// Umfang etwa 30–50 % weniger bei ähnlichen Gewichten; oder wenn Fortschritt mehrfach stockt.
public enum DeloadAdvisor {
    public static let blockWeeks = 6
    public static let volumeFactor = 0.6

    public enum Reason: Sendable, Equatable {
        /// So viele Wochen am Stück mit mindestens 2 Trainings.
        case longBlock(weeks: Int)
        /// So viele Übungen stagnieren.
        case stalls(count: Int)
    }

    /// Aufeinanderfolgende Trainingswochen (≥ 2 Einheiten) bis einschließlich `currentWeek`.
    /// Die laufende Woche zählt nur, wenn sie schon 2 Einheiten hat. Stopp an `lastDeloadWeek`.
    public static func consecutiveWeeks(sessionsPerWeek: [DayKey: Int], currentWeek: DayKey, lastDeloadWeek: DayKey?, calendar: Calendar) -> Int {
        var count = 0
        var week = currentWeek
        if (sessionsPerWeek[week] ?? 0) < 2 { week = week.adding(days: -7, calendar: calendar) }
        while (sessionsPerWeek[week] ?? 0) >= 2 {
            if let lastDeloadWeek, week <= lastDeloadWeek { break }
            count += 1
            week = week.adding(days: -7, calendar: calendar)
        }
        return count
    }

    public static func advise(consecutiveWeeks: Int, stalledExercises: Int, trackedExercises: Int, snoozedUntil: DayKey?, today: DayKey) -> Reason? {
        if let snoozedUntil, today < snoozedUntil { return nil }
        if stalledExercises >= 2, Double(stalledExercises) >= Double(max(trackedExercises, 1)) * 0.5 {
            return .stalls(count: stalledExercises)
        }
        if consecutiveWeeks >= blockWeeks { return .longBlock(weeks: consecutiveWeeks) }
        return nil
    }

    /// Sätze in der leichteren Woche (gleiche Gewichte, etwa 40 % weniger Sätze).
    public static func deloadSets(_ sets: Int) -> Int {
        max(1, Int((Double(sets) * volumeFactor).rounded()))
    }
}
