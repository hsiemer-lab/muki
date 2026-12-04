import SwiftData

/// Alle SwiftData-Modelle der App. Neue Modelle hier eintragen (App und Previews nutzen dieselbe Liste).
enum MUKISchema {
    static let models: [any PersistentModel.Type] = [
        ProfileRecord.self,
        FoodItem.self,
        FoodEntry.self,
        MealTemplate.self,
        MealTemplateItem.self,
        DayStatus.self,
        Machine.self,
        MachineSetup.self,
        Exercise.self,
        WorkoutPlan.self,
        PlannedExercise.self,
        WorkoutSession.self,
        SetEntry.self,
        PlannedTreat.self,
        Supplement.self,
        SupplementIntake.self,
        SmokingEntry.self,
        TrackedDrink.self,
        CardioSession.self,
        Recipe.self,
    ]

    static var schema: Schema { Schema(models) }
}
