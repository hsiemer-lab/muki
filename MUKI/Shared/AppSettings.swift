import Foundation
import MUKICore

/// Einfache Einstellungen in `UserDefaults` (über `@AppStorage` in Views nutzbar).
enum AppSettings {
    enum Key {
        static let breakfastStart = "meal.breakfast.start"
        static let breakfastEnd = "meal.breakfast.end"
        static let lunchStart = "meal.lunch.start"
        static let lunchEnd = "meal.lunch.end"
        static let dinnerStart = "meal.dinner.start"
        static let dinnerEnd = "meal.dinner.end"
        static let writeNutritionToHealth = "health.writeNutrition"
        static let writeStrengthWorkouts = "health.writeStrengthWorkouts"
        /// Ausdauer-Einheiten (mit Strecke) nach Apple Health, wenn kein Tracker-Workout existiert.
        static let writeCardioWorkouts = "health.writeCardioWorkouts"
        static let defaultRestSeconds = "training.defaultRestSeconds"
        static let showRIR = "training.showRIR"
        static let tracker = "device.tracker"
        /// Wochenbudget statt starrem Tagesziel.
        static let weeklyBudget = "budget.weekly"
        /// Mitteilung um 11 Uhr, wenn noch keine Waagen-Messung da ist.
        static let scaleReminder = "reminder.scale"
        /// Trainings-Wochentage für die Trainingstag-Logik (1 = Mo … 7 = So), leer = aus.
        static let trainingWeekdays = "budget.trainingWeekdays"
        /// Aktivitätsziel in kcal (0 = automatisch aus den letzten 14 Tagen).
        static let activityGoal = "activity.goal"
    }

    static func register(in defaults: UserDefaults = .standard) {
        let standard = MealTimeWindows.standard
        defaults.register(defaults: [
            Key.breakfastStart: standard.breakfast.lowerBound,
            Key.breakfastEnd: standard.breakfast.upperBound,
            Key.lunchStart: standard.lunch.lowerBound,
            Key.lunchEnd: standard.lunch.upperBound,
            Key.dinnerStart: standard.dinner.lowerBound,
            Key.dinnerEnd: standard.dinner.upperBound,
            Key.writeNutritionToHealth: true,
            Key.writeStrengthWorkouts: false,
            Key.writeCardioWorkouts: true,
            Key.defaultRestSeconds: 90,
            Key.showRIR: false,
            Key.tracker: FitnessTracker.polar.rawValue,
            Key.weeklyBudget: true,
            Key.scaleReminder: false,
            // Nur an, wenn in „Dein Alltag“ eine Rauch-Art gewählt ist.
            SmokingSettings.enabledKey: false,
        ])
    }

    /// Aktuelle Zeitfenster; bei ungültigen Werten der Standard.
    static func mealWindows(_ defaults: UserDefaults = .standard) -> MealTimeWindows {
        let windows = MealTimeWindows(
            breakfast: safeRange(defaults.integer(forKey: Key.breakfastStart), defaults.integer(forKey: Key.breakfastEnd)),
            lunch: safeRange(defaults.integer(forKey: Key.lunchStart), defaults.integer(forKey: Key.lunchEnd)),
            dinner: safeRange(defaults.integer(forKey: Key.dinnerStart), defaults.integer(forKey: Key.dinnerEnd))
        )
        return windows.isValid ? windows : .standard
    }

    static func setMealWindows(_ windows: MealTimeWindows, _ defaults: UserDefaults = .standard) {
        defaults.set(windows.breakfast.lowerBound, forKey: Key.breakfastStart)
        defaults.set(windows.breakfast.upperBound, forKey: Key.breakfastEnd)
        defaults.set(windows.lunch.lowerBound, forKey: Key.lunchStart)
        defaults.set(windows.lunch.upperBound, forKey: Key.lunchEnd)
        defaults.set(windows.dinner.lowerBound, forKey: Key.dinnerStart)
        defaults.set(windows.dinner.upperBound, forKey: Key.dinnerEnd)
    }

    static var writeNutritionToHealth: Bool { UserDefaults.standard.bool(forKey: Key.writeNutritionToHealth) }
    static var writeStrengthWorkouts: Bool { UserDefaults.standard.bool(forKey: Key.writeStrengthWorkouts) }
    static var writeCardioWorkouts: Bool { UserDefaults.standard.bool(forKey: Key.writeCardioWorkouts) }
    static var tracker: FitnessTracker {
        FitnessTracker(rawValue: UserDefaults.standard.string(forKey: Key.tracker) ?? "") ?? .other
    }
    static var trainingWeekdays: Set<Int> {
        get { Set((UserDefaults.standard.array(forKey: Key.trainingWeekdays) as? [Int]) ?? []) }
        set { UserDefaults.standard.set(newValue.sorted(), forKey: Key.trainingWeekdays) }
    }

    /// Fest eingestelltes Aktivitätsziel oder `nil` (automatisch).
    static var manualActivityGoal: Double? {
        let value = UserDefaults.standard.double(forKey: Key.activityGoal)
        return value > 0 ? value : nil
    }

    static var defaultRestSeconds: Int { max(15, UserDefaults.standard.integer(forKey: Key.defaultRestSeconds)) }

    private static func safeRange(_ lower: Int, _ upper: Int) -> Range<Int> {
        lower < upper ? lower..<upper : lower..<lower
    }
}

/// Der Fitness-Tracker, den du trägst. Daten kommen immer über Apple Health –
/// jedes Gerät, das Verbrauch und Workouts dorthin schreibt, funktioniert.
/// Die Auswahl bestimmt nur Texte und welche Quelle bei doppelt aufgezeichneten Trainings bevorzugt wird.
enum FitnessTracker: String, CaseIterable, Identifiable {
    case polar
    case whoop
    case appleWatch
    case garmin
    case fitbit
    case oura
    case samsung
    case withings
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .polar: "Polar"
        case .whoop: "WHOOP"
        case .appleWatch: "Apple Watch"
        case .garmin: "Garmin"
        case .fitbit: "Fitbit"
        case .oura: "Oura"
        case .samsung: "Samsung"
        case .withings: String(localized: "Withings-Uhr")
        case .other: String(localized: "Fitness-Tracker")
        }
    }

    /// Wie viel Puls das Gerät an Apple Health weitergibt (Stand der Hersteller-Apps, siehe RESEARCH.md).
    enum PulseSharing {
        /// Puls über den ganzen Tag (Apple Watch, Garmin, Withings).
        case continuous
        /// Nur Puls aus Trainings (Polar) bzw. Trainings und Schlaf (WHOOP).
        case workoutsOnly
        /// Teilweise, meist nachts (Oura).
        case partial
        /// Gar nicht direkt (Fitbit, Samsung).
        case none
        /// Unbekanntes Gerät.
        case unknown
    }

    var pulseSharing: PulseSharing {
        switch self {
        case .appleWatch, .garmin, .withings: .continuous
        case .polar, .whoop: .workoutsOnly
        case .oura: .partial
        case .fitbit, .samsung: .none
        case .other: .unknown
        }
    }

    /// App, über die das Gerät mit Apple Health synchronisiert.
    var companionApp: String {
        switch self {
        case .polar: "Polar Flow"
        case .whoop: String(localized: "WHOOP-App")
        case .appleWatch: String(localized: "Apple Watch (automatisch)")
        case .garmin: "Garmin Connect"
        case .fitbit: String(localized: "Fitbit-App")
        case .oura: String(localized: "Oura-App")
        case .samsung: "Samsung Health"
        case .withings: String(localized: "Withings-App")
        case .other: String(localized: "App deines Trackers")
        }
    }

    /// Teil des Quellennamens in Apple Health, um Workouts dieses Geräts zu bevorzugen.
    var sourceKeyword: String? {
        switch self {
        case .polar: "polar"
        case .whoop: "whoop"
        case .appleWatch: "watch"
        case .garmin: "garmin"
        case .fitbit: "fitbit"
        case .oura: "oura"
        case .samsung: "samsung"
        case .withings: "withings"
        case .other: nil
        }
    }
}
