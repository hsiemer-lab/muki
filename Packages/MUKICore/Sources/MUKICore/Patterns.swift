import Foundation

/// Persönliche Zusammenhänge aus den eigenen Daten – nur, wenn sie deutlich und statistisch belastbar sind.
/// Vergleich zweier Gruppen von Tagen (Welch-t-Test, |t| ≥ 2 ≈ p < 0,05 bei ausreichend Tagen),
/// mindestens 5 Tage je Gruppe und ein spürbarer Unterschied.
public enum PatternFinder {
    public struct DayData: Sendable, Equatable {
        public let day: DayKey
        /// Nur vollständig erfasste Tage.
        public let intakeKcal: Double?
        public let proteinGrams: Double?
        /// Schlaf in der Nacht **vor** diesem Tag.
        public let sleepBefore: TimeInterval?
        /// Schlaf in der Nacht **nach** diesem Tag.
        public let sleepAfter: TimeInterval?
        public let trained: Bool
        public let alcoholGrams: Double
        public let steps: Double?

        public init(day: DayKey, intakeKcal: Double?, proteinGrams: Double?, sleepBefore: TimeInterval?, sleepAfter: TimeInterval?, trained: Bool, alcoholGrams: Double, steps: Double?) {
            self.day = day
            self.intakeKcal = intakeKcal
            self.proteinGrams = proteinGrams
            self.sleepBefore = sleepBefore
            self.sleepAfter = sleepAfter
            self.trained = trained
            self.alcoholGrams = alcoholGrams
            self.steps = steps
        }
    }

    public enum Kind: String, Sendable, CaseIterable {
        /// Kurze Nacht (< 6,5 h) vs. normale Nacht (≥ 7 h) → kcal am Tag danach.
        case shortSleepIntake
        /// Trainingstage vs. Ruhetage → Eiweiß.
        case trainingProtein
        /// Trainingstage vs. Ruhetage → kcal.
        case trainingIntake
        /// Wochenende vs. Werktage → kcal.
        case weekendIntake
        /// Tage mit Alkohol (≥ 10 g) vs. ohne → Schlaf in der Nacht danach.
        case alcoholSleep
        /// Viele Schritte (≥ 8000) vs. wenige (< 5000) → Schlaf in der Nacht danach.
        case stepsSleep
    }

    public struct Pattern: Sendable, Equatable, Identifiable {
        public let kind: Kind
        /// Mittel der „besonderen“ Gruppe (kurze Nacht, Training, Wochenende, Alkohol, viele Schritte).
        public let meanA: Double
        /// Mittel der Vergleichsgruppe.
        public let meanB: Double
        public let countA: Int
        public let countB: Int
        public let t: Double
        public var difference: Double { meanA - meanB }
        public var id: Kind { kind }
    }

    public static let minimumDays = 5
    public static let minimumT = 2.0

    static func threshold(_ kind: Kind) -> Double {
        switch kind {
        case .shortSleepIntake, .trainingIntake, .weekendIntake: 150
        case .trainingProtein: 10
        case .alcoholSleep, .stepsSleep: 20 * 60
        }
    }

    public static func welchT(_ a: [Double], _ b: [Double]) -> Double? {
        guard a.count >= 2, b.count >= 2 else { return nil }
        func meanVar(_ x: [Double]) -> (Double, Double) {
            let mean = x.reduce(0, +) / Double(x.count)
            let variance = x.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(x.count - 1)
            return (mean, variance)
        }
        let (ma, va) = meanVar(a), (mb, vb) = meanVar(b)
        let se = sqrt(va / Double(a.count) + vb / Double(b.count))
        guard se > 0 else { return ma == mb ? 0 : .infinity * (ma > mb ? 1 : -1) }
        return (ma - mb) / se
    }

    static func compare(_ kind: Kind, _ a: [Double], _ b: [Double]) -> Pattern? {
        guard a.count >= minimumDays, b.count >= minimumDays, let t = welchT(a, b) else { return nil }
        let meanA = a.reduce(0, +) / Double(a.count), meanB = b.reduce(0, +) / Double(b.count)
        guard abs(meanA - meanB) >= threshold(kind), abs(t) >= minimumT else { return nil }
        return Pattern(kind: kind, meanA: meanA, meanB: meanB, countA: a.count, countB: b.count, t: t)
    }

    /// Alle belastbaren Muster, das deutlichste zuerst. `includeAlcohol` = false blendet Alkohol aus.
    public static func find(_ days: [DayData], includeAlcohol: Bool, calendar: Calendar) -> [Pattern] {
        var result: [Pattern] = []
        let eaten = days.filter { $0.intakeKcal != nil }

        let short = eaten.filter { ($0.sleepBefore ?? .infinity) < 6.5 * 3600 }.compactMap(\.intakeKcal)
        let normal = eaten.filter { ($0.sleepBefore ?? 0) >= 7 * 3600 }.compactMap(\.intakeKcal)
        if let pattern = compare(.shortSleepIntake, short, normal) { result.append(pattern) }

        let trainingProtein = eaten.filter(\.trained).compactMap(\.proteinGrams)
        let restProtein = eaten.filter { !$0.trained }.compactMap(\.proteinGrams)
        if let pattern = compare(.trainingProtein, trainingProtein, restProtein) { result.append(pattern) }

        let trainingKcal = eaten.filter(\.trained).compactMap(\.intakeKcal)
        let restKcal = eaten.filter { !$0.trained }.compactMap(\.intakeKcal)
        if let pattern = compare(.trainingIntake, trainingKcal, restKcal) { result.append(pattern) }

        func isWeekend(_ day: DayKey) -> Bool {
            let weekday = calendar.component(.weekday, from: day.startDate(in: calendar))
            return weekday == 1 || weekday == 7
        }
        let weekend = eaten.filter { isWeekend($0.day) }.compactMap(\.intakeKcal)
        let weekdays = eaten.filter { !isWeekend($0.day) }.compactMap(\.intakeKcal)
        if let pattern = compare(.weekendIntake, weekend, weekdays) { result.append(pattern) }

        if includeAlcohol {
            let withAlcohol = days.filter { $0.alcoholGrams >= 10 }.compactMap(\.sleepAfter)
            let without = days.filter { $0.alcoholGrams < 1 }.compactMap(\.sleepAfter)
            if let pattern = compare(.alcoholSleep, withAlcohol, without) { result.append(pattern) }
        }

        let active = days.filter { ($0.steps ?? 0) >= 8000 }.compactMap(\.sleepAfter)
        let quiet = days.filter { ($0.steps ?? .infinity) < 5000 }.compactMap(\.sleepAfter)
        if let pattern = compare(.stepsSleep, active, quiet) { result.append(pattern) }

        return result.sorted { abs($0.t) > abs($1.t) }
    }
}
