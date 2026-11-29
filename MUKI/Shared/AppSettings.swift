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
        static let defaultRestSeconds = "training.defaultRestSeconds"
        static let showRIR = "training.showRIR"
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
            Key.defaultRestSeconds: 90,
            Key.showRIR: false,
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
    static var defaultRestSeconds: Int { max(15, UserDefaults.standard.integer(forKey: Key.defaultRestSeconds)) }

    private static func safeRange(_ lower: Int, _ upper: Int) -> Range<Int> {
        lower < upper ? lower..<upper : lower..<lower
    }
}
