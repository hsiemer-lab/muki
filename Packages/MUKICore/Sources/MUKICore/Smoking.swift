import Foundation

/// Was geraucht bzw. gedampft wurde – getrennt gezählt, weil die Produkte unterschiedlich sind.
public enum SmokingKind: String, Codable, Sendable, CaseIterable, Hashable {
    case cigarette
    /// Tabakerhitzer-Sticks (z. B. IQOS).
    case heatedTobacco
    /// E-Zigarette: gezählt wird eine Session, nicht jeder Zug.
    case vape
}

/// Ein Eintrag (meist 1 Stück bzw. 1 Session).
public struct SmokingEvent: Sendable, Equatable {
    public let date: Date
    public let kind: SmokingKind
    public let count: Int

    public init(date: Date, kind: SmokingKind, count: Int = 1) {
        self.date = date
        self.kind = kind
        self.count = count
    }
}

/// Auswertung mit positivem Blick: Vergleich mit deinem eigenen Schnitt, keine Wertung.
public enum SmokingStats {
    public static let baselineDays = 7

    public struct Summary: Sendable, Equatable {
        public let today: [SmokingKind: Int]
        /// Ø pro Tag der 7 Tage vor heute (nur Tage, seit denen MUKI zählt).
        public let averagePerDay: [SmokingKind: Double]
        /// Seit wann (Tage) überhaupt gezählt wird – ohne Vorlauf kein Vergleich.
        public let trackedDays: Int
        /// Tage ohne Eintrag in den letzten 7 Tagen (vor heute, nur gezählte Tage).
        public let freeDaysLastWeek: Int
        /// Zeit seit dem letzten Eintrag.
        public let sinceLast: TimeInterval?
        /// Summe je Tag der letzten 14 Tage inkl. heute, älteste zuerst.
        public let lastDays: [(day: DayKey, counts: [SmokingKind: Int])]

        public var todayTotal: Int { today.values.reduce(0, +) }
        public var averageTotal: Double { averagePerDay.values.reduce(0, +) }

        /// Wie viel weniger als im Schnitt (positiv = weniger). `nil` ohne Vergleichsbasis.
        public var lessThanAverage: Double? {
            trackedDays >= 3 ? averageTotal - Double(todayTotal) : nil
        }

        public static func == (lhs: Summary, rhs: Summary) -> Bool {
            lhs.today == rhs.today && lhs.averagePerDay == rhs.averagePerDay && lhs.trackedDays == rhs.trackedDays
                && lhs.freeDaysLastWeek == rhs.freeDaysLastWeek && lhs.sinceLast == rhs.sinceLast
                && lhs.lastDays.map(\.day) == rhs.lastDays.map(\.day) && lhs.lastDays.map(\.counts) == rhs.lastDays.map(\.counts)
        }
    }

    /// - Parameter trackingSince: erster Tag, an dem gezählt wurde (Einschalten des Zählers oder erster Eintrag).
    public static func summary(events: [SmokingEvent], trackingSince: DayKey?, now: Date, calendar: Calendar) -> Summary {
        let today = DayKey(now, calendar: calendar)
        var byDay: [DayKey: [SmokingKind: Int]] = [:]
        for event in events where event.date <= now {
            byDay[DayKey(event.date, calendar: calendar), default: [:]][event.kind, default: 0] += max(event.count, 0)
        }
        let firstDay = trackingSince ?? byDay.keys.min() ?? today
        let trackedDays = max(0, firstDay.days(until: today, calendar: calendar))

        let windowStart = max(today.adding(days: -baselineDays, calendar: calendar), firstDay)
        var window: [DayKey] = []
        var day = windowStart
        while day < today {
            window.append(day)
            day = day.adding(days: 1, calendar: calendar)
        }
        var average: [SmokingKind: Double] = [:]
        if !window.isEmpty {
            for kind in SmokingKind.allCases {
                let sum = window.reduce(0) { $0 + (byDay[$1]?[kind] ?? 0) }
                if sum > 0 { average[kind] = Double(sum) / Double(window.count) }
            }
        }
        let freeDays = window.filter { (byDay[$0]?.values.reduce(0, +) ?? 0) == 0 }.count
        let last = events.filter { $0.date <= now && $0.count > 0 }.map(\.date).max()
        let lastDays = (0..<14).reversed().map { offset -> (day: DayKey, counts: [SmokingKind: Int]) in
            let day = today.adding(days: -offset, calendar: calendar)
            return (day, byDay[day] ?? [:])
        }

        return Summary(
            today: byDay[today] ?? [:],
            averagePerDay: average,
            trackedDays: trackedDays,
            freeDaysLastWeek: freeDays,
            sinceLast: last.map { now.timeIntervalSince($0) },
            lastDays: lastDays
        )
    }
}
