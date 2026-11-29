import Foundation

/// Ein Abschnitt aus Apple Health (`sleepAnalysis`), z. B. von Polar.
public struct SleepSegment: Sendable, Equatable {
    public enum Stage: String, Sendable, Codable, CaseIterable {
        case inBed, asleep, core, deep, rem, awake

        public var isAsleep: Bool {
            switch self {
            case .asleep, .core, .deep, .rem: true
            case .inBed, .awake: false
            }
        }
    }

    public let start: Date
    public let end: Date
    public let stage: Stage

    public init(start: Date, end: Date, stage: Stage) {
        self.start = start
        self.end = end
        self.stage = stage
    }

    public var duration: TimeInterval { max(0, end.timeIntervalSince(start)) }
}

/// Eine Nacht, zugeordnet dem Tag des Aufwachens („Nacht auf Dienstag“ = Dienstag).
public struct SleepNight: Sendable, Equatable {
    public let day: DayKey
    /// Erster Beginn (Bett oder Schlaf).
    public let start: Date
    /// Letztes Ende.
    public let end: Date
    /// Geschlafen (ohne Wachphasen), Überschneidungen mehrerer Quellen nur einmal gezählt.
    public let asleep: TimeInterval
    /// Im Bett (Bett-Abschnitte oder, falls keine, von erstem Einschlafen bis letztem Aufwachen).
    public let inBed: TimeInterval
    /// Minuten je Schlafphase (falls das Gerät Phasen liefert).
    public let stages: [SleepSegment.Stage: TimeInterval]

    /// Anteil geschlafen an der Zeit im Bett (0…1).
    public var efficiency: Double? { inBed > 0 ? min(asleep / inBed, 1) : nil }
    public var hasStages: Bool { [.core, .deep, .rem].contains { (stages[$0] ?? 0) > 0 } }
    public var midpoint: Date { start.addingTimeInterval(end.timeIntervalSince(start) / 2) }
}

/// Bewertung – Richtwerte, keine Diagnose.
///
/// - Dauer: Erwachsene ≥ 7 h (AASM/SRS, Watson et al. 2015), empfohlen 7–9 h (NSF, Hirshkowitz et al. 2015),
///   ab 65 Jahren 7–8 h.
/// - Effizienz: ≥ 85 % gilt üblicherweise als gut.
/// - Regelmäßigkeit: Sleep Regularity Index (SRI, Phillips et al. 2017) – Wahrscheinlichkeit, 24 h später
///   im gleichen Zustand (Schlaf/Wach) zu sein, skaliert auf 0–100. In der UK Biobank sagte er die Sterblichkeit
///   stärker voraus als die Dauer (Windred et al. 2024).
public enum SleepAnalysis {
    public enum Rating: Int, Sendable, Comparable {
        case low = 0, okay = 1, good = 2
        public static func < (lhs: Rating, rhs: Rating) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    public struct Evaluation: Sendable, Equatable {
        public let duration: Rating
        public let efficiency: Rating?
        public let regularity: Rating?
        public let sleepRegularityIndex: Double?
        /// Ø Schlafdauer der letzten 7 Nächte.
        public let averageAsleep: TimeInterval?

        /// Gesamt: die schwächste der vorhandenen Bewertungen, Dauer zählt immer.
        public var overall: Rating {
            [duration, efficiency, regularity].compactMap { $0 }.min() ?? duration
        }
    }

    // MARK: Nächte bilden

    /// Gruppiert Abschnitte zu Nächten. Eine Nacht gehört zu dem Tag, an dem sie endet:
    /// Abschnitte, die vor 12 Uhr enden, zählen zur Nacht dieses Tages, spätere zur kommenden Nacht.
    /// Mittagsschlaf (beginnt ab 10 Uhr und endet vor 19 Uhr am selben Tag) wird nicht mitgezählt.
    public static func nights(from segments: [SleepSegment], calendar: Calendar) -> [SleepNight] {
        var byDay: [DayKey: [SleepSegment]] = [:]
        for segment in segments where segment.duration > 0 {
            let startHour = calendar.component(.hour, from: segment.start)
            let hour = calendar.component(.hour, from: segment.end)
            if calendar.isDate(segment.start, inSameDayAs: segment.end), startHour >= 10, hour < 19 { continue }
            var day = DayKey(segment.end, calendar: calendar)
            if hour >= 12 { day = day.adding(days: 1, calendar: calendar) }
            byDay[day, default: []].append(segment)
        }
        return byDay.keys.sorted().compactMap { day in
            guard let parts = byDay[day] else { return nil }
            let asleepParts = parts.filter { $0.stage.isAsleep }
            guard !asleepParts.isEmpty else { return nil }
            let asleepIntervals = union(asleepParts.map { ($0.start, $0.end) })
            let awakeIntervals = union(parts.filter { $0.stage == .awake }.map { ($0.start, $0.end) })
            let asleep = max(0, total(asleepIntervals) - overlap(asleepIntervals, awakeIntervals))
            let start = parts.map(\.start).min() ?? asleepParts[0].start
            let end = parts.map(\.end).max() ?? asleepParts[0].end
            let bedIntervals = union(parts.filter { $0.stage == .inBed }.map { ($0.start, $0.end) })
            let inBed = bedIntervals.isEmpty ? end.timeIntervalSince(start) : max(total(bedIntervals), asleep)
            var stages: [SleepSegment.Stage: TimeInterval] = [:]
            for stage in [SleepSegment.Stage.core, .deep, .rem, .awake] {
                let value = total(union(parts.filter { $0.stage == stage }.map { ($0.start, $0.end) }))
                if value > 0 { stages[stage] = value }
            }
            return SleepNight(day: day, start: start, end: end, asleep: asleep, inBed: inBed, stages: stages)
        }
    }

    // MARK: Bewertung

    public static func durationRating(_ asleep: TimeInterval, ageYears: Int) -> Rating {
        let hours = asleep / 3600
        let upper: Double = ageYears >= 65 ? 8 : 9
        if hours >= 7 && hours <= upper + 1 { return .good }
        if hours >= 6 { return .okay }
        return .low
    }

    public static func efficiencyRating(_ efficiency: Double) -> Rating {
        if efficiency >= 0.85 { return .good }
        if efficiency >= 0.75 { return .okay }
        return .low
    }

    /// Orientierung (keine klinischen Grenzwerte): ≥ 80 regelmäßig, 70–80 mittel, darunter unregelmäßig.
    public static func regularityRating(_ sri: Double) -> Rating {
        if sri >= 80 { return .good }
        if sri >= 70 { return .okay }
        return .low
    }

    /// Bewertung der letzten Nacht im Kontext der letzten 7 Nächte.
    public static func evaluate(nights: [SleepNight], ageYears: Int, segments: [SleepSegment], calendar: Calendar) -> Evaluation? {
        guard let last = nights.last else { return nil }
        let recent = Array(nights.suffix(7))
        let average = recent.map(\.asleep).reduce(0, +) / Double(recent.count)
        let sri = sleepRegularityIndex(segments: segments, nights: recent, calendar: calendar)
        return Evaluation(
            duration: durationRating(last.asleep, ageYears: ageYears),
            efficiency: last.efficiency.map(efficiencyRating),
            regularity: sri.map(regularityRating),
            sleepRegularityIndex: sri,
            averageAsleep: average
        )
    }

    /// SRI über 5-Minuten-Abschnitte: für jeden Zeitpunkt t mit Daten an t und t + 24 h zählt,
    /// ob der Zustand (Schlaf/Wach) gleich ist. SRI = −100 + 200 · Anteil gleich.
    /// Braucht mindestens 3 aufeinanderfolgende Nächte.
    public static func sleepRegularityIndex(segments: [SleepSegment], nights: [SleepNight], calendar: Calendar, epochMinutes: Int = 5) -> Double? {
        let consecutive = longestConsecutiveRun(nights.map(\.day), calendar: calendar)
        guard consecutive.count >= 3, let first = consecutive.first, let lastDay = consecutive.last else { return nil }
        // Fenster: 12 Uhr vor der ersten Nacht bis 12 Uhr am Tag der letzten Nacht.
        let windowStart = first.adding(days: -1, calendar: calendar).startDate(in: calendar).addingTimeInterval(12 * 3600)
        let windowEnd = lastDay.startDate(in: calendar).addingTimeInterval(12 * 3600)
        let asleep = union(segments.filter { $0.stage.isAsleep }.map { ($0.start, $0.end) })
        let awake = union(segments.filter { $0.stage == .awake }.map { ($0.start, $0.end) })
        let step = TimeInterval(epochMinutes * 60)

        func isAsleep(_ time: Date) -> Bool {
            asleep.contains { $0.0 <= time && time < $0.1 } && !awake.contains { $0.0 <= time && time < $0.1 }
        }

        var same = 0
        var total = 0
        var time = windowStart
        while time.addingTimeInterval(86_400) < windowEnd {
            total += 1
            if isAsleep(time) == isAsleep(time.addingTimeInterval(86_400)) { same += 1 }
            time = time.addingTimeInterval(step)
        }
        guard total > 0 else { return nil }
        return -100 + 200 * Double(same) / Double(total)
    }

    // MARK: Intervall-Hilfen

    typealias Interval = (Date, Date)

    static func union(_ intervals: [Interval]) -> [Interval] {
        let sorted = intervals.filter { $0.1 > $0.0 }.sorted { $0.0 < $1.0 }
        var result: [Interval] = []
        for interval in sorted {
            if let last = result.last, interval.0 <= last.1 {
                result[result.count - 1].1 = max(last.1, interval.1)
            } else {
                result.append(interval)
            }
        }
        return result
    }

    static func total(_ intervals: [Interval]) -> TimeInterval {
        intervals.reduce(0) { $0 + $1.1.timeIntervalSince($1.0) }
    }

    static func overlap(_ a: [Interval], _ b: [Interval]) -> TimeInterval {
        var sum: TimeInterval = 0
        for x in a {
            for y in b {
                let start = max(x.0, y.0)
                let end = min(x.1, y.1)
                if end > start { sum += end.timeIntervalSince(start) }
            }
        }
        return sum
    }

    static func longestConsecutiveRun(_ days: [DayKey], calendar: Calendar) -> [DayKey] {
        let sorted = Array(Set(days)).sorted()
        var best: [DayKey] = []
        var current: [DayKey] = []
        for day in sorted {
            if let last = current.last, last.adding(days: 1, calendar: calendar) == day {
                current.append(day)
            } else {
                current = [day]
            }
            if current.count >= best.count { best = current }
        }
        return best
    }
}
