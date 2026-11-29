import MUKICore
import SwiftData
import SwiftUI

/// Einstieg „Essen hinzufügen“: Barcode, Favoriten, Zuletzt, Gestern wiederholen, eigene Mahlzeiten, manuell.
struct AddFoodSheet: View {
    let day: DayKey
    @State private var meal: MealType

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.healthService) private var health
    @Query(filter: #Predicate<FoodItem> { $0.isFavorite == true }, sort: \FoodItem.name) private var favorites: [FoodItem]
    @Query(sort: \FoodItem.name) private var allItems: [FoodItem]
    @Query(sort: \MealTemplate.name) private var templates: [MealTemplate]
    @State private var search = ""
    @State private var path = NavigationPath()
    @State private var repeatMessage: String?
    @State private var addedCount = 0

    enum Destination: Hashable {
        case barcode
        case newItem
        case portion(PersistentIdentifier)
        case templates
    }

    /// - Parameters:
    ///   - day: Tag, für den erfasst wird.
    ///   - meal: vorgewählte Mahlzeit; ohne Angabe nach Uhrzeit.
    init(day: DayKey, meal: MealType? = nil) {
        self.day = day
        _meal = State(initialValue: meal ?? AppSettings.mealWindows().meal(at: .now, calendar: .current))
    }

    private var calendar: Calendar { .current }
    private var isToday: Bool { day == DayKey(.now, calendar: calendar) }

    /// Zeitpunkt neuer Einträge: jetzt (heute) bzw. typische Uhrzeit der Mahlzeit (anderer Tag).
    private var entryDate: Date {
        if isToday { return .now }
        let minute = AppSettings.mealWindows().typicalMinute(for: meal)
        return day.startDate(in: calendar).addingTimeInterval(TimeInterval(minute * 60))
    }

    private var recent: [FoodItem] {
        let used = allItems.compactMap { item in item.lastUsedAt.map { (item, $0) } }
        return used.sorted { $0.1 > $1.1 }.prefix(15).map(\.0)
    }

    private var searchResults: [FoodItem] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return [] }
        return allItems.filter {
            $0.name.localizedCaseInsensitiveContains(query) || ($0.brand ?? "").localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    MealPicker(meal: $meal)
                } footer: {
                    if !isToday { Text("Für \(Fmt.weekday(day.startDate(in: calendar)))") }
                }
                if search.isEmpty {
                    captureSection
                    quickSection
                    itemSection("Favoriten", items: favorites, emptyText: "Tippe in der Mengen-Ansicht auf den Stern, um Favoriten anzulegen.")
                    itemSection("Zuletzt gegessen", items: recent, emptyText: nil)
                } else {
                    itemSection("Gefunden", items: searchResults, emptyText: "Nichts gefunden. Scanne den Barcode oder lege das Lebensmittel neu an.")
                    Section {
                        NavigationLink(value: Destination.newItem) {
                            Label("„\(search)“ neu anlegen", systemImage: "square.and.pencil")
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: "Meine Lebensmittel durchsuchen")
            .navigationTitle("Essen hinzufügen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen") { dismiss() } }
            }
            .navigationDestination(for: Destination.self) { destination in
                switch destination {
                case .barcode:
                    BarcodeScanView(meal: $meal, date: entryDate, onSaved: finish)
                case .newItem:
                    FoodItemEditor(initialName: search) { item in
                        path.removeLast()
                        path.append(Destination.portion(item.persistentModelID))
                    }
                case .portion(let id):
                    if let item = context.model(for: id) as? FoodItem {
                        PortionView(item: item, meal: $meal, date: entryDate, source: .list, onSaved: finish)
                    }
                case .templates:
                    TemplateListView(meal: meal, date: entryDate, onApplied: finish)
                }
            }
            .alert("Gestern wiederholen", isPresented: Binding(get: { repeatMessage != nil }, set: { if !$0 { repeatMessage = nil } })) {
                Button("OK") { if addedCount > 0 { finish() } }
            } message: {
                Text(repeatMessage ?? "")
            }
            .sensoryFeedback(.success, trigger: addedCount)
        }
    }

    private var captureSection: some View {
        Section("Erfassen") {
            NavigationLink(value: Destination.barcode) {
                Label("Barcode scannen", systemImage: "barcode.viewfinder")
            }
            NavigationLink(value: Destination.newItem) {
                Label("Selbst eintragen", systemImage: "square.and.pencil")
            }
            Label { Text("Foto (folgt in Phase 3)") } icon: { Image(systemName: "camera") }
                .foregroundStyle(.secondary)
                .accessibilityHint("Noch nicht verfügbar")
            Label { Text("Text / Diktat (folgt in Phase 3)") } icon: { Image(systemName: "text.bubble") }
                .foregroundStyle(.secondary)
                .accessibilityHint("Noch nicht verfügbar")
        }
    }

    private var quickSection: some View {
        Section("Schnell") {
            Button {
                repeatYesterday()
            } label: {
                Label("\(meal.displayName) von gestern wiederholen", systemImage: "arrow.counterclockwise")
            }
            NavigationLink(value: Destination.templates) {
                Label("Eigene Mahlzeiten (\(templates.count))", systemImage: "square.stack")
            }
        }
    }

    @ViewBuilder
    private func itemSection(_ title: String, items: [FoodItem], emptyText: String?) -> some View {
        if !items.isEmpty || emptyText != nil {
            Section(title) {
                if items.isEmpty, let emptyText {
                    Text(emptyText).font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(items) { item in
                    NavigationLink(value: Destination.portion(item.persistentModelID)) {
                        FoodItemRow(item: item)
                    }
                }
            }
        }
    }

    private func repeatYesterday() {
        let yesterday = day.adding(days: -1, calendar: calendar)
        let count = FoodJournal(context: context, health: health).copyEntries(from: yesterday, to: day, meal: meal)
        addedCount += count
        repeatMessage = count == 0
            ? "Gestern gibt es beim \(meal.displayName) keine Einträge."
            : "\(count) Einträge vom \(meal.displayName) übernommen. Du kannst sie im Tagebuch noch anpassen."
    }

    private func finish() { dismiss() }
}

struct FoodItemRow: View {
    let item: FoodItem

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(item.name)
                    if item.isFavorite {
                        Image(systemName: "star.fill").font(.caption2).foregroundStyle(.yellow)
                            .accessibilityLabel("Favorit")
                    }
                }
                if let brand = item.brand {
                    Text(brand).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.kcal(item.kcalPer100g)).font(.subheadline).monospacedDigit()
                Text("pro 100 g").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

#Preview {
    AddFoodSheet(day: DayKey(.now, calendar: .current))
        .modelContainer(PreviewData.container)
}
