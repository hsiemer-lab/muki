import MUKICore
import SwiftData
import SwiftUI

/// Menge wählen und Eintrag speichern (neues Lebensmittel im Tagebuch).
struct PortionView: View {
    @Bindable var item: FoodItem
    @Binding var meal: MealType
    let date: Date
    let source: FoodEntrySource
    let onSaved: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.healthService) private var health
    @State private var grams: Double
    @State private var editingItem = false
    @State private var saved = false

    init(item: FoodItem, meal: Binding<MealType>, date: Date, source: FoodEntrySource, onSaved: @escaping () -> Void) {
        _item = Bindable(item)
        self._meal = meal
        self.date = date
        self.source = source
        self.onSaved = onSaved
        _grams = State(initialValue: item.suggestedGrams)
    }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.name).font(.title3.weight(.semibold))
                    if let brand = item.brand { Text(brand).foregroundStyle(.secondary) }
                }
                .padding(.vertical, 4)
            }
            Section("Wie viel?") {
                GramsInput(grams: $grams, choices: item.portionChoices)
                    .padding(.vertical, 8)
            }
            Section("Das sind") {
                NutrientSummary(nutrients: PortionCalculator.nutrients(per100g: item.per100g, grams: grams), large: true)
            }
            Section {
                MealPicker(meal: $meal)
            }
            if !item.plausibility.isPlausible || item.energyConvertedFromKJ {
                Section {
                    PlausibilityWarning(result: item.plausibility, convertedFromKJ: item.energyConvertedFromKJ)
                    Button("Nährwerte korrigieren") { editingItem = true }
                }
            }
            Section {
                Toggle(isOn: $item.isFavorite) {
                    Label("Favorit", systemImage: item.isFavorite ? "star.fill" : "star")
                }
                Button("Nährwerte bearbeiten") { editingItem = true }
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Pro 100 g: \(Fmt.kcal(item.kcalPer100g)) · Quelle: \(item.sourceDescription)")
                    if item.isAlcoholic, let alcohol = item.alcoholPer100g {
                        Text("Enthält etwa \(Fmt.grams(alcohol * grams / 100)) Alkohol – die Kalorien daraus sind schon eingerechnet.")
                    }
                }
            }
        }
        .navigationTitle("Menge")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button {
                FoodJournal(context: context, health: health).log(item: item, grams: grams, meal: meal, date: date, source: source)
                saved = true
                onSaved()
            } label: {
                Text("Hinzufügen").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(grams <= 0)
            .padding()
            .background(.bar)
        }
        .sensoryFeedback(.success, trigger: saved)
        .sheet(isPresented: $editingItem) {
            NavigationStack {
                FoodItemEditor(item: item) { _ in editingItem = false }
            }
        }
    }
}

/// Bestehenden Eintrag ändern oder löschen.
struct EntryEditView: View {
    @Bindable var entry: FoodEntry
    @Environment(\.modelContext) private var context
    @Environment(\.healthService) private var health
    @Environment(\.dismiss) private var dismiss
    @State private var grams: Double
    @State private var meal: MealType
    @State private var date: Date
    @State private var confirmDelete = false

    init(entry: FoodEntry) {
        _entry = Bindable(entry)
        _grams = State(initialValue: entry.grams)
        _meal = State(initialValue: entry.meal)
        _date = State(initialValue: entry.date)
    }

    private var choices: [PortionChoice] {
        var result = entry.item?.portionChoices ?? []
        if !result.contains(where: { $0.grams == entry.grams }) {
            result.insert(PortionChoice(label: "Bisher (\(Fmt.grams(entry.grams)))", grams: entry.grams), at: 0)
        }
        return result
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(entry.name).font(.title3.weight(.semibold))
                }
                Section("Wie viel?") {
                    GramsInput(grams: $grams, choices: choices).padding(.vertical, 8)
                }
                Section("Das sind") {
                    NutrientSummary(nutrients: PortionCalculator.nutrients(per100g: entry.per100g, grams: grams), large: true)
                }
                Section {
                    MealPicker(meal: $meal)
                    DatePicker("Uhrzeit", selection: $date)
                }
                Section {
                    Button("Eintrag löschen", role: .destructive) { confirmDelete = true }
                }
            }
            .navigationTitle("Eintrag ändern")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        FoodJournal(context: context, health: health).update(entry, grams: grams, meal: meal, date: date)
                        dismiss()
                    }
                    .disabled(grams <= 0)
                }
            }
            .confirmationDialog("Eintrag löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Löschen", role: .destructive) {
                    FoodJournal(context: context, health: health).delete(entry)
                    dismiss()
                }
            }
        }
    }
}

/// Auswahl der Mahlzeit als große Segmente.
struct MealPicker: View {
    @Binding var meal: MealType

    var body: some View {
        Picker("Mahlzeit", selection: $meal) {
            ForEach(MealType.allCases, id: \.self) { meal in
                Text(meal.shortName).tag(meal)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityLabel("Mahlzeit")
    }
}

extension MealType {
    var shortName: String {
        switch self {
        case .breakfast: String(localized: "Früh")
        case .lunch: String(localized: "Mittag")
        case .dinner: String(localized: "Abend")
        case .snack: String(localized: "Snack")
        }
    }
}

#Preview {
    @Previewable @State var meal = MealType.breakfast
    let item = FoodItem(name: "Magerquark", brand: "Milsani", per100g: Nutrients(kcal: 67, proteinGrams: 12, carbsGrams: 4, fatGrams: 0.2), source: .openFoodFacts)
    NavigationStack {
        PortionView(item: item, meal: $meal, date: .now, source: .list) {}
    }
    .modelContainer(PreviewData.container)
}
