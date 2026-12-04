import Foundation
import MUKICore
import SwiftData

extension UserProfile {
    /// Beispielprofil für Previews: Rekomposition.
    static let preview = UserProfile(
        goals: [.loseFat, .buildMuscle],
        sex: .male,
        heightCm: 180,
        birthYear: 1988,
        targetBodyFatFraction: 0.16,
        tempo: .moderate,
        trainingDaysPerWeek: 3,
        protein: ProteinSettings(basis: .bodyMass, gramsPerKg: 2.0)
    )
}

@MainActor
enum PreviewData {
    /// In-Memory-Datenbank mit Beispielprofil, Lebensmitteln, Einträgen von heute/gestern,
    /// Übungsbibliothek, Plänen, einem Gerät und zwei vergangenen Trainings.
    static let container: ModelContainer = {
        do {
            let container = try ModelContainer(
                for: MUKISchema.schema,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true)
            )
            let context = container.mainContext
            context.insert(ProfileRecord(profile: .preview))
            insertFood(into: context)
            ExerciseLibrary.seedIfNeeded(in: context)
            insertTraining(into: context)
            insertLifestyle(into: context)
            try context.save()
            return container
        } catch {
            fatalError("Preview-Datenbank: \(error)")
        }
    }()

    private static func insertFood(into context: ModelContext) {
        let calendar = Calendar.current
        let quark = FoodItem(name: "Magerquark", brand: "Milsani", barcode: "4000417025005",
                             per100g: Nutrients(kcal: 67, proteinGrams: 12, carbsGrams: 4, fatGrams: 0.2), source: .openFoodFacts)
        quark.isFavorite = true
        quark.servingGrams = 250
        quark.servingLabel = "1 Becher (250 g)"
        let oats = FoodItem(name: "Haferflocken", per100g: Nutrients(kcal: 372, proteinGrams: 13.5, carbsGrams: 58.7, fatGrams: 7, fiberGrams: 10), source: .manual)
        let banana = FoodItem(name: "Banane", per100g: Nutrients(kcal: 93, proteinGrams: 1.1, carbsGrams: 20, fatGrams: 0.2, fiberGrams: 2), source: .manual)
        banana.isFavorite = true
        banana.servingGrams = 120
        let chicken = FoodItem(name: "Hähnchenbrust", per100g: Nutrients(kcal: 110, proteinGrams: 23, carbsGrams: 0, fatGrams: 1.5), source: .manual)
        let rice = FoodItem(name: "Reis gekocht", per100g: Nutrients(kcal: 130, proteinGrams: 2.7, carbsGrams: 28, fatGrams: 0.3), source: .manual)
        for item in [quark, oats, banana, chicken, rice] { context.insert(item) }

        let today = calendar.startOfDay(for: .now)
        for dayOffset in [-1, 0] {
            let base = calendar.date(byAdding: .day, value: dayOffset, to: today) ?? today
            let entries = [
                FoodEntry(item: oats, grams: 60, meal: .breakfast, date: base.addingTimeInterval(7.5 * 3600), source: .list),
                FoodEntry(item: quark, grams: 250, meal: .breakfast, date: base.addingTimeInterval(7.5 * 3600), source: .barcode),
                FoodEntry(item: banana, grams: 120, meal: .breakfast, date: base.addingTimeInterval(7.5 * 3600), source: .list),
                FoodEntry(item: chicken, grams: 180, meal: .lunch, date: base.addingTimeInterval(12.5 * 3600), source: .manual),
                FoodEntry(item: rice, grams: 200, meal: .lunch, date: base.addingTimeInterval(12.5 * 3600), source: .manual),
            ]
            for entry in entries {
                entry.healthSyncPending = false
                context.insert(entry)
            }
        }
    }

    private static func insertLifestyle(into context: ModelContext) {
        let vitaminD = Supplement(name: "Vitamin D3 + K2", brand: "Fromed", form: .drops)
        vitaminD.servingAmount = 2
        vitaminD.servingUnit = "Tropfen"
        vitaminD.ingredients = "Vitamin D3 2000 IE, Vitamin K2 100 µg"
        vitaminD.stockServings = 5
        let whey = Supplement(name: "Whey Protein", brand: "Fromed", form: .powder)
        whey.servingAmount = 30
        whey.scheduleKind = .trainingDays
        whey.time = .afterTraining
        whey.countsAsFood = true
        whey.servingGrams = 30
        whey.kcalPerServing = 118
        whey.proteinPerServing = 24
        whey.carbsPerServing = 2
        whey.fatPerServing = 1.5
        whey.position = 1
        context.insert(vitaminD)
        context.insert(whey)

        let calendar = Calendar.current
        let today = DayKey(.now, calendar: calendar)
        let saturday = WeeklyBudget.weekStart(of: today, calendar: calendar).adding(days: 5, calendar: calendar)
        if saturday >= today {
            context.insert(PlannedTreat(day: saturday, extraKcal: 800, note: "Weihnachtsmarkt"))
        }
    }

    private static func insertTraining(into context: ModelContext) {
        let machine = Machine(manufacturer: .matrix, name: "Kabelturm links", kind: .cable)
        machine.ratio = 2
        machine.stepKg = 5
        context.insert(machine)

        guard let plan = try? context.fetch(FetchDescriptor<WorkoutPlan>(sortBy: [SortDescriptor(\.position)])).first else { return }
        for (offset, weight) in [(-7, 40.0), (-3, 42.5)] {
            let start = Calendar.current.date(byAdding: .day, value: offset, to: .now)!.addingTimeInterval(-3600)
            let session = WorkoutSession(plan: plan, startedAt: start)
            session.endedAt = start.addingTimeInterval(55 * 60)
            session.linkedKcal = 310
            session.linkedAverageHeartRate = 112
            session.linkedSourceName = "Polar Flow"
            context.insert(session)
            for planned in plan.sortedExercises {
                guard let exercise = planned.exercise else { continue }
                for index in 0..<planned.targetSets {
                    let set = SetEntry(exercise: exercise, machine: planned.machine, exerciseOrder: planned.position, setIndex: index, weightKg: weight, reps: 10)
                    set.isCompleted = true
                    set.completedAt = start.addingTimeInterval(Double(planned.position * 8 + index * 2) * 60)
                    set.session = session
                    context.insert(set)
                }
            }
        }
    }
}
