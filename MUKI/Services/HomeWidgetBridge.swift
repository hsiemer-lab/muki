import Foundation
import MUKICore
import SwiftData
import WidgetKit

/// Schreibt die Daten für die Homescreen-Widgets (Schlaf, Getränke, Tipp, Woche) in die App Group.
@MainActor
enum HomeWidgetBridge {
    static let kinds = ["muki.sleep", "muki.drinks", "muki.tip", "muki.week"]
    private static var lastSaved: HomeWidgetSnapshot?

    private static var defaults: UserDefaults? { UserDefaults(suiteName: WidgetSnapshot.appGroup) }

    /// Aus „Heute“ heraus (nach dem Laden und nach jeder Änderung beim Essen/Trinken).
    static func update(snapshot: TodaySnapshot, eatenToday: Double, tip: DailyTips.Tip?, context: ModelContext, day: DayKey, now: Date = .now) {
        let calendar = Calendar.current
        let night = snapshot.sleepNights.last { $0.day == day }
        var value = HomeWidgetSnapshot(
            day: day,
            sleepDay: night?.day,
            sleepAsleep: night?.asleep,
            sleepStart: night?.start,
            sleepEnd: night?.end,
            drinks: drinks(context: context, day: day),
            otherFluidMl: 0,
            tipText: tip.map { TipTexts.text($0.id) },
            tipSource: tip?.source,
            week: snapshot.balance.weekPlan?.days.map { plan in
                HomeWidgetSnapshot.WeekDay(day: plan.day, targetKcal: plan.targetKcal, eatenKcal: plan.isToday ? eatenToday : plan.eatenKcal)
            } ?? [],
            updatedAt: now
        )
        let total = HydrationHistory.millilitersByDay(from: day, through: day, context: context, calendar: calendar)[day] ?? 0
        let fromDrinks = value.drinks.filter(\.countsAsFluid).reduce(0) { $0 + Double($1.countToday) * $1.servingMl }
        value.otherFluidMl = max(0, total - fromDrinks)
        save(value)
    }

    /// Nach einem Tipp im Widget: nur die Getränke neu zählen.
    static func refreshDrinks(context: ModelContext, now: Date = .now) {
        let day = DayKey(now, calendar: .current)
        guard var value = HomeWidgetSnapshot.load(from: defaults)?.display(at: now, calendar: .current) else { return }
        value.drinks = drinks(context: context, day: day)
        value.updatedAt = now
        save(value)
    }

    private static func drinks(context: ModelContext, day: DayKey) -> [HomeWidgetSnapshot.Drink] {
        let tracked = (try? context.fetch(FetchDescriptor<TrackedDrink>(sortBy: [SortDescriptor(\.position)]))) ?? []
        let start = day.startDate(in: .current), end = day.endDate(in: .current)
        let entries = (try? context.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.date >= start && $0.date < end }))) ?? []
        return tracked.prefix(3).map { drink in
            let itemID = drink.foodItem?.id
            return HomeWidgetSnapshot.Drink(
                id: drink.id.uuidString, name: drink.name, symbol: drink.symbol.systemImage,
                servingMl: drink.servingMl, countsAsFluid: drink.countsAsFluid,
                countToday: itemID.map { id in entries.filter { $0.item?.id == id }.count } ?? 0
            )
        }
    }

    private static func save(_ value: HomeWidgetSnapshot) {
        var comparable = value
        comparable.updatedAt = lastSaved?.updatedAt ?? value.updatedAt
        guard comparable != lastSaved else { return }
        value.save(to: defaults)
        lastSaved = value
        for kind in kinds { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
        WatchBridge.shared.refresh()
    }
}

/// Wird beim App-Start gesetzt: Knöpfe in Widgets und Live Activity landen hier (im App-Prozess).
@MainActor
enum SharedIntentSetup {
    /// Für Siri & Kurzbefehle (laufen im App-Prozess).
    private(set) static var container: ModelContainer?
    private(set) static var health: (any HealthService)?

    static func register(container: ModelContainer, health: any HealthService) {
        self.container = container
        self.health = health
        SharedIntentHandlers.addDrink = { id in
            let context = container.mainContext
            guard let uuid = UUID(uuidString: id),
                  let drink = try? context.fetch(FetchDescriptor<TrackedDrink>(predicate: #Predicate { $0.id == uuid })).first
            else { return }
            DrinkCounter(context: context, health: health).add(drink)
            HomeWidgetBridge.refreshDrinks(context: context)
        }
        SharedIntentHandlers.toggleCardioPause = {
            let recorder = CardioRecorder.shared
            guard recorder.isRecording else { return }
            if recorder.isPaused { recorder.resume() } else { recorder.pause() }
        }
    }
}
