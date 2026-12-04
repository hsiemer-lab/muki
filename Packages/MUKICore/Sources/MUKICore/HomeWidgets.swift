import Foundation

/// Daten für die Homescreen-Widgets (Schlaf, Getränke, Tipp, Woche). Die App legt sie in der App Group ab.
public struct HomeWidgetSnapshot: Codable, Equatable, Sendable {
    public struct Drink: Codable, Equatable, Sendable, Identifiable {
        public let id: String
        public let name: String
        /// SF-Symbol.
        public let symbol: String
        public let servingMl: Double
        public let countsAsFluid: Bool
        public var countToday: Int

        public init(id: String, name: String, symbol: String, servingMl: Double, countsAsFluid: Bool, countToday: Int) {
            self.id = id
            self.name = name
            self.symbol = symbol
            self.servingMl = servingMl
            self.countsAsFluid = countsAsFluid
            self.countToday = countToday
        }
    }

    public struct WeekDay: Codable, Equatable, Sendable {
        public let day: DayKey
        public let targetKcal: Double?
        public let eatenKcal: Double?

        public init(day: DayKey, targetKcal: Double?, eatenKcal: Double?) {
            self.day = day
            self.targetKcal = targetKcal
            self.eatenKcal = eatenKcal
        }
    }

    public static let defaultsKey = "homeWidgets"

    public var day: DayKey
    /// Nacht, die an `sleepDay` endete.
    public var sleepDay: DayKey?
    public var sleepAsleep: TimeInterval?
    public var sleepStart: Date?
    public var sleepEnd: Date?
    public var drinks: [Drink]
    /// Trinkmenge heute ohne die Zähler-Getränke (z. B. Getränke aus der Basisliste).
    public var otherFluidMl: Double
    public var tipText: String?
    public var tipSource: String?
    public var week: [WeekDay]
    public var updatedAt: Date

    public init(day: DayKey, sleepDay: DayKey? = nil, sleepAsleep: TimeInterval? = nil, sleepStart: Date? = nil, sleepEnd: Date? = nil, drinks: [Drink] = [], otherFluidMl: Double = 0, tipText: String? = nil, tipSource: String? = nil, week: [WeekDay] = [], updatedAt: Date) {
        self.day = day
        self.sleepDay = sleepDay
        self.sleepAsleep = sleepAsleep
        self.sleepStart = sleepStart
        self.sleepEnd = sleepEnd
        self.drinks = drinks
        self.otherFluidMl = otherFluidMl
        self.tipText = tipText
        self.tipSource = tipSource
        self.week = week
        self.updatedAt = updatedAt
    }

    /// Anzeige zum Zeitpunkt `date`: an einem neuen Tag beginnen die Zähler bei 0 und der Tipp verschwindet.
    public func display(at date: Date, calendar: Calendar) -> HomeWidgetSnapshot {
        let today = DayKey(date, calendar: calendar)
        guard today != day else { return self }
        var copy = self
        copy.day = today
        copy.drinks = drinks.map { var drink = $0; drink.countToday = 0; return drink }
        copy.otherFluidMl = 0
        copy.tipText = nil
        copy.tipSource = nil
        if sleepDay != today {
            copy.sleepDay = nil
            copy.sleepAsleep = nil
            copy.sleepStart = nil
            copy.sleepEnd = nil
        }
        return copy
    }

    /// Getrunken heute in Litern (nur Getränke, die zur Trinkmenge zählen).
    public var fluidLiters: Double {
        (drinks.filter(\.countsAsFluid).reduce(0) { $0 + Double($1.countToday) * $1.servingMl } + otherFluidMl) / 1000
    }

    /// Schlaf gegen 8 h (Mitte der Empfehlung 7–9 h).
    public var sleepProgress: Double? {
        sleepAsleep.map { min($0 / (8 * 3600), 1) }
    }

    /// Nach einem Tipp im Widget sofort hochzählen (die App trägt den Eintrag selbst ein).
    public mutating func increment(drinkID: String) {
        guard let index = drinks.firstIndex(where: { $0.id == drinkID }) else { return }
        drinks[index].countToday += 1
    }

    public func save(to defaults: UserDefaults?) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let defaults, let data = try? encoder.encode(self) else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }

    public static func load(from defaults: UserDefaults?) -> HomeWidgetSnapshot? {
        guard let data = defaults?.data(forKey: defaultsKey) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(HomeWidgetSnapshot.self, from: data)
    }
}

/// Sprachansage beim Laufen/Radfahren.
public enum DistanceAnnouncement {
    /// Ansage-Abstand: Rad alle 5 km, sonst jeden Kilometer.
    public static func interval(for activity: CardioActivity) -> Double {
        activity == .cycling ? 5000 : 1000
    }

    /// Wurde zwischen `previous` und `current` (Meter) eine neue Marke überschritten? Liefert die Marke in km.
    public static func crossedMark(previous: Double, current: Double, every interval: Double) -> Int? {
        guard interval > 0, current > previous else { return nil }
        let before = Int(previous / interval)
        let after = Int(current / interval)
        guard after > before, after > 0 else { return nil }
        return Int((Double(after) * interval / 1000).rounded())
    }
}

#if canImport(ActivityKit) && os(iOS)
import ActivityKit

/// Live Activity für Laufen, Radfahren & Co. (Sperrbildschirm & Dynamic Island).
/// Die Zeit läuft im System (`Text(timerInterval:)`), Strecke und Pace kommen alle paar Sekunden von der App.
public struct CardioActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        /// Startzeit so verschoben, dass `jetzt − timerStart` die Bewegungszeit ist.
        public var timerStart: Date
        /// Bei Pause: feste Bewegungszeit statt laufender Uhr.
        public var pausedMovingSeconds: Double?
        public var distanceMeters: Double
        public var paceSecondsPerKm: Double?
        public var speedKmh: Double?

        public init(timerStart: Date, pausedMovingSeconds: Double?, distanceMeters: Double, paceSecondsPerKm: Double?, speedKmh: Double?) {
            self.timerStart = timerStart
            self.pausedMovingSeconds = pausedMovingSeconds
            self.distanceMeters = distanceMeters
            self.paceSecondsPerKm = paceSecondsPerKm
            self.speedKmh = speedKmh
        }

        public var isPaused: Bool { pausedMovingSeconds != nil }
    }

    public var title: String
    public var systemImage: String
    public var usesRoute: Bool
    public var showsSpeed: Bool

    public init(title: String, systemImage: String, usesRoute: Bool, showsSpeed: Bool) {
        self.title = title
        self.systemImage = systemImage
        self.usesRoute = usesRoute
        self.showsSpeed = showsSpeed
    }
}
#endif
