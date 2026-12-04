import MUKICore
import SwiftData
import SwiftUI

/// Essen-Tab: Tagebuch nach Mahlzeiten, Tag wechseln per Wischen oder Pfeilen.
struct FoodDiaryView: View {
    @State private var day = DayKey(.now, calendar: .current)
    /// Eigenes Objekt je Öffnen: `sheet(item:)` übergibt die gewählte Mahlzeit zuverlässig
    /// (bei `sheet(isPresented:)` kam manchmal noch der alte Wert an → „Snacks“).
    @State private var addRequest: AddRequest?

    struct AddRequest: Identifiable {
        let id = UUID()
        let meal: MealType?
    }

    private var calendar: Calendar { .current }
    private var today: DayKey { DayKey(.now, calendar: calendar) }

    var body: some View {
        NavigationStack {
            DayJournal(day: day, onAdd: { meal in
                addRequest = AddRequest(meal: meal)
            })
            .id(day)
            .safeAreaInset(edge: .top, spacing: 0) { dayBar }
            .overlay(alignment: .bottomTrailing) {
                AddFoodButton {
                    addRequest = AddRequest(meal: nil)
                }
                .padding()
            }
            .navigationTitle("Essen")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $addRequest) { request in
                AddFoodSheet(day: day, meal: request.meal)
            }
        }
    }

    /// Tagesauswahl. Nach links/rechts wischen wechselt den Tag.
    private var dayBar: some View {
        HStack {
            Button("Vorheriger Tag", systemImage: "chevron.left") { move(-1) }
                .labelStyle(.iconOnly)
                .font(.title3)
                .frame(width: 44, height: 44)
            Spacer()
            VStack(spacing: 0) {
                Text(dayTitle).font(.headline)
                if day != today {
                    Button("Zu heute") { withAnimation { day = today } }.font(.caption)
                }
            }
            Spacer()
            Button("Nächster Tag", systemImage: "chevron.right") { move(1) }
                .labelStyle(.iconOnly)
                .font(.title3)
                .frame(width: 44, height: 44)
                .disabled(day >= today)
        }
        .padding(.horizontal)
        .padding(.vertical, 4)
        .background(.bar)
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 30).onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                move(value.translation.width < 0 ? 1 : -1)
            }
        )
        .accessibilityElement(children: .contain)
    }

    private var dayTitle: String {
        if day == today { return "Heute" }
        if day == today.adding(days: -1, calendar: calendar) { return "Gestern" }
        return Fmt.weekday(day.startDate(in: calendar))
    }

    private func move(_ days: Int) {
        let target = day.adding(days: days, calendar: calendar)
        guard target <= today else { return }
        withAnimation(.snappy) { day = target }
    }
}

/// Einträge eines Tages mit Summen und „Tag nicht vollständig“.
private struct DayJournal: View {
    let day: DayKey
    let onAdd: (MealType) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.healthService) private var health
    @Query private var entries: [FoodEntry]
    @Query private var statuses: [DayStatus]
    @State private var editing: FoodEntry?
    @State private var templateSource: MealType?
    @State private var templateName = ""
    @State private var deleted = 0

    init(day: DayKey, onAdd: @escaping (MealType) -> Void) {
        self.day = day
        self.onAdd = onAdd
        let start = day.startDate(in: .current)
        let end = day.endDate(in: .current)
        _entries = Query(filter: #Predicate<FoodEntry> { $0.date >= start && $0.date < end }, sort: \FoodEntry.date)
        let key = day.description
        _statuses = Query(filter: #Predicate<DayStatus> { $0.dayKey == key })
    }

    private var journal: FoodJournal { FoodJournal(context: context, health: health) }
    private var isToday: Bool { day == DayKey(.now, calendar: .current) }
    private var markedIncomplete: Bool { statuses.first?.markedIncomplete ?? false }

    private var summary: DayIntake {
        IntakeSummary.day(day, items: entries.map(\.intakeItem), markedIncomplete: markedIncomplete, calendar: .current)
    }

    var body: some View {
        List {
            Section {
                NutrientSummary(nutrients: summary.total, large: true)
                    .padding(.vertical, 4)
                completenessRow
            }
            ForEach(MealType.allCases, id: \.self) { meal in
                mealSection(meal)
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.bottom, 80, for: .scrollContent)
        .sheet(item: $editing) { EntryEditView(entry: $0) }
        .sensoryFeedback(.impact(weight: .light), trigger: deleted)
        .alert("Als eigene Mahlzeit speichern", isPresented: Binding(get: { templateSource != nil }, set: { if !$0 { templateSource = nil } })) {
            TextField("Name, z. B. Frühstück Standard", text: $templateName)
            Button("Speichern") {
                if let meal = templateSource {
                    let name = templateName.trimmingCharacters(in: .whitespaces)
                    journal.saveTemplate(name: name.isEmpty ? meal.displayName : name, from: entries.filter { $0.meal == meal })
                }
                templateName = ""
            }
            Button("Abbrechen", role: .cancel) { templateName = "" }
        } message: {
            Text("Danach kannst du die ganze Mahlzeit mit einem Tipp erneut eintragen.")
        }
    }

    @ViewBuilder
    private var completenessRow: some View {
        Toggle(isOn: Binding(get: { markedIncomplete }, set: { journal.setIncomplete($0, for: day) })) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Tag nicht vollständig")
                Text("Einschalten, wenn du nicht alles eingetragen hast. Der Tag zählt dann nicht für die spätere Kalibrierung.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        if !isToday && !markedIncomplete && summary.completeness == .belowMinimum && summary.entryCount > 0 {
            Label("Unter \(Fmt.kcal(DayCompleteness.minimumKcal)) erfasst – der Tag zählt automatisch als unvollständig.", systemImage: "info.circle")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func mealSection(_ meal: MealType) -> some View {
        let mealEntries = entries.filter { $0.meal == meal }
        let total = summary.byMeal[meal] ?? .zero
        return Section {
            ForEach(mealEntries) { entry in
                Button { editing = entry } label: { EntryRow(entry: entry) }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button("Löschen", systemImage: "trash", role: .destructive) {
                            journal.delete(entry)
                            deleted += 1
                        }
                    }
                    .contextMenu {
                        Button("Ändern", systemImage: "pencil") { editing = entry }
                        if let item = entry.item {
                            Button(item.isFavorite ? "Kein Favorit mehr" : "Als Favorit", systemImage: "star") {
                                item.isFavorite.toggle()
                                try? context.save()
                            }
                        }
                        Button("Löschen", systemImage: "trash", role: .destructive) { journal.delete(entry) }
                    }
            }
            Button {
                onAdd(meal)
            } label: {
                Label("Hinzufügen", systemImage: "plus.circle")
            }
        } header: {
            HStack {
                Label(meal.displayName, systemImage: meal.systemImage)
                Spacer()
                if total.kcal > 0 {
                    Text(Fmt.kcal(total.kcal)).monospacedDigit()
                }
                if !mealEntries.isEmpty {
                    Menu {
                        Button("Als eigene Mahlzeit speichern", systemImage: "square.stack") { templateSource = meal }
                    } label: {
                        Image(systemName: "ellipsis.circle").accessibilityLabel("Mehr zu \(meal.displayName)")
                    }
                }
            }
        }
    }
}

private struct EntryRow: View {
    let entry: FoodEntry

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                HStack(spacing: 6) {
                    Text(Fmt.grams(entry.grams))
                    Text("·")
                    Text("\(Fmt.grams(entry.nutrients.proteinGrams)) Eiweiß")
                    if entry.healthSyncPending && AppSettings.writeNutritionToHealth {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .accessibilityLabel("Noch nicht in Apple Health")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }
            Spacer()
            Text(Fmt.kcal(entry.nutrients.kcal)).monospacedDigit()
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Tippen zum Ändern")
    }
}

#Preview {
    FoodDiaryView()
        .modelContainer(PreviewData.container)
}
