import Foundation

/// Was die App für Widgets ablegt (App Group, UserDefaults). Klein und versionsstabil.
public struct WidgetSnapshot: Codable, Sendable, Equatable {
    /// `DayKey.description` des Tages, für den die Werte gelten.
    public var day: String
    public var targetKcal: Double?
    public var eatenKcal: Double
    public var proteinGrams: Double
    public var proteinTargetGrams: Double?
    public var isCalibrated: Bool
    public var updatedAt: Date

    public init(day: DayKey, targetKcal: Double?, eatenKcal: Double, proteinGrams: Double, proteinTargetGrams: Double?, isCalibrated: Bool, updatedAt: Date) {
        self.day = day.description
        self.targetKcal = targetKcal
        self.eatenKcal = eatenKcal
        self.proteinGrams = proteinGrams
        self.proteinTargetGrams = proteinTargetGrams
        self.isCalibrated = isCalibrated
        self.updatedAt = updatedAt
    }

    /// Anzeige für einen Zeitpunkt. Ist der gespeicherte Tag vorbei, beginnt der neue Tag bei 0 gegessen;
    /// das Ziel von gestern dient als Näherung, bis die App einmal geöffnet wurde.
    public struct Display: Sendable, Equatable {
        public let remainingKcal: Double?
        public let targetKcal: Double?
        public let eatenKcal: Double
        public let proteinGrams: Double
        public let proteinTargetGrams: Double?
        /// `true`, wenn die Werte von einem früheren Tag stammen.
        public let isFromEarlierDay: Bool

        public init(
            remainingKcal: Double?, targetKcal: Double?, eatenKcal: Double,
            proteinGrams: Double, proteinTargetGrams: Double?, isFromEarlierDay: Bool
        ) {
            self.remainingKcal = remainingKcal
            self.targetKcal = targetKcal
            self.eatenKcal = eatenKcal
            self.proteinGrams = proteinGrams
            self.proteinTargetGrams = proteinTargetGrams
            self.isFromEarlierDay = isFromEarlierDay
        }

        public var proteinProgress: Double? {
            guard let proteinTargetGrams, proteinTargetGrams > 0 else { return nil }
            return min(proteinGrams / proteinTargetGrams, 1)
        }

        public var kcalProgress: Double? {
            guard let targetKcal, targetKcal > 0 else { return nil }
            return min(eatenKcal / targetKcal, 1)
        }
    }

    public func display(at now: Date, calendar: Calendar) -> Display {
        let today = DayKey(now, calendar: calendar).description
        if today == day {
            return Display(
                remainingKcal: targetKcal.map { $0 - eatenKcal }, targetKcal: targetKcal, eatenKcal: eatenKcal,
                proteinGrams: proteinGrams, proteinTargetGrams: proteinTargetGrams, isFromEarlierDay: false
            )
        }
        return Display(
            remainingKcal: targetKcal, targetKcal: targetKcal, eatenKcal: 0,
            proteinGrams: 0, proteinTargetGrams: proteinTargetGrams, isFromEarlierDay: true
        )
    }

    // MARK: - Ablage

    public static let appGroup = "group.de.muki.app"
    public static let defaultsKey = "widget.snapshot"

    public static func load(from defaults: UserDefaults?) -> WidgetSnapshot? {
        guard let data = defaults?.data(forKey: defaultsKey) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }

    public func save(to defaults: UserDefaults?) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let defaults, let data = try? encoder.encode(self) else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }
}

#if canImport(ActivityKit) && os(iOS)
import ActivityKit

/// Live Activity für den Pausen-Timer (Sperrbildschirm & Dynamic Island).
/// Der Countdown läuft im System selbst (`Text(timerInterval:)`) – kein Hintergrund-Update nötig.
public struct RestTimerAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var endsAt: Date
        public var startedAt: Date
        /// Nächster Satz, z. B. „Beinpresse – Satz 3“.
        public var nextUp: String

        public init(endsAt: Date, startedAt: Date, nextUp: String) {
            self.endsAt = endsAt
            self.startedAt = startedAt
            self.nextUp = nextUp
        }
    }

    public var workoutName: String

    public init(workoutName: String) {
        self.workoutName = workoutName
    }
}
#endif
