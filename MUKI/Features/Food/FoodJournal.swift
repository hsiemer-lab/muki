import Foundation
import MUKICore
import SwiftData

/// Alle Änderungen am Essen-Tagebuch laufen hier durch: lokal sofort speichern,
/// danach im Hintergrund mit Apple Health abgleichen.
@MainActor
struct FoodJournal {
    let context: ModelContext
    let health: any HealthService
    var calendar: Calendar = .current

    // MARK: - Erfassen

    @discardableResult
    func log(item: FoodItem, grams: Double, meal: MealType, date: Date, source: FoodEntrySource) -> FoodEntry {
        let entry = FoodEntry(item: item, grams: grams, meal: meal, date: date, source: source)
        context.insert(entry)
        item.lastUsedGrams = grams
        item.lastUsedAt = .now
        save()
        sync(entry)
        return entry
    }

    func update(_ entry: FoodEntry, grams: Double, meal: MealType, date: Date) {
        entry.grams = grams
        entry.meal = meal
        entry.date = date
        entry.healthSyncPending = true
        entry.item?.lastUsedGrams = grams
        save()
        sync(entry)
    }

    func delete(_ entry: FoodEntry) {
        let uuids = entry.healthKitUUIDs
        context.delete(entry)
        save()
        guard !uuids.isEmpty else { return }
        let health = health
        Task { try? await health.deleteFoodSamples(uuids) }
    }

    // MARK: - Wiederholen & eigene Mahlzeiten

    /// Kopiert die Einträge eines Tages (optional nur eine Mahlzeit) auf einen anderen Tag, gleiche Uhrzeit.
    @discardableResult
    func copyEntries(from sourceDay: DayKey, to targetDay: DayKey, meal: MealType? = nil, now: Date = .now) -> Int {
        let entries = self.entries(on: sourceDay).filter { meal == nil || $0.meal == meal }
        for entry in entries {
            let date = MealRepeat.copiedDate(entry.date, to: targetDay, now: now, calendar: calendar)
            let copy = FoodEntry(copying: entry, date: date, source: .repeated)
            context.insert(copy)
            sync(copy)
        }
        save()
        return entries.count
    }

    @discardableResult
    func apply(_ template: MealTemplate, meal: MealType, date: Date) -> Int {
        var count = 0
        for part in template.sortedItems {
            guard let item = part.item else { continue }
            let entry = FoodEntry(item: item, grams: part.grams, meal: meal, date: date, source: .template)
            context.insert(entry)
            sync(entry)
            count += 1
        }
        template.lastUsedAt = .now
        save()
        return count
    }

    /// Speichert die Einträge einer Mahlzeit als eigene Mahlzeit.
    @discardableResult
    func saveTemplate(name: String, from entries: [FoodEntry]) -> MealTemplate {
        let template = MealTemplate(name: name)
        context.insert(template)
        for (index, entry) in entries.sorted(by: { $0.date < $1.date }).enumerated() {
            guard let item = entry.item else { continue }
            let part = MealTemplateItem(item: item, grams: entry.grams, position: index)
            part.template = template
            context.insert(part)
        }
        save()
        return template
    }

    // MARK: - Tagesstatus

    func status(for day: DayKey) -> DayStatus? {
        let key = day.description
        var descriptor = FetchDescriptor<DayStatus>(predicate: #Predicate { $0.dayKey == key })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    func setIncomplete(_ incomplete: Bool, for day: DayKey) {
        if let existing = status(for: day) {
            existing.markedIncomplete = incomplete
        } else {
            context.insert(DayStatus(day: day, markedIncomplete: incomplete))
        }
        save()
    }

    func entries(on day: DayKey) -> [FoodEntry] {
        let start = day.startDate(in: calendar)
        let end = day.endDate(in: calendar)
        let descriptor = FetchDescriptor<FoodEntry>(
            predicate: #Predicate { $0.date >= start && $0.date < end },
            sortBy: [SortDescriptor(\.date)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    // MARK: - Apple Health

    /// Schreibt alle noch nicht übertragenen Einträge (z. B. nach fehlender Berechtigung oder Abbruch).
    func syncPending() {
        let descriptor = FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.healthSyncPending == true })
        for entry in (try? context.fetch(descriptor)) ?? [] {
            sync(entry)
        }
    }

    /// Ersetzt die Samples eines Eintrags in Apple Health durch den aktuellen Stand.
    func sync(_ entry: FoodEntry) {
        guard AppSettings.writeNutritionToHealth else { return }
        let sample = FoodHealthSample(
            entryID: entry.id, date: entry.date, meal: entry.meal, name: entry.name, nutrients: entry.nutrients
        )
        let oldUUIDs = entry.healthKitUUIDs
        let health = health
        let context = context
        Task { @MainActor in
            var removedOld = oldUUIDs.isEmpty
            do {
                if !removedOld {
                    try await health.deleteFoodSamples(oldUUIDs)
                    removedOld = true
                }
                let newUUIDs = try await health.saveFood(sample)
                if entry.isDeleted || entry.modelContext == nil {
                    // Eintrag wurde in der Zwischenzeit gelöscht → gerade geschriebene Samples wieder entfernen.
                    try? await health.deleteFoodSamples(newUUIDs)
                    return
                }
                entry.healthKitUUIDs = newUUIDs
                entry.healthSyncPending = false
                try? context.save()
            } catch {
                // Bleibt `pending` und wird beim nächsten App-Start erneut versucht.
                if !entry.isDeleted && entry.modelContext != nil {
                    if removedOld { entry.healthKitUUIDs = [] }
                    entry.healthSyncPending = true
                    try? context.save()
                }
            }
        }
    }

    private func save() {
        try? context.save()
    }
}
