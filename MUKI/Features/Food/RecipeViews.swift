import MUKICore
import SwiftData
import SwiftUI

/// Eigene Rezepte: Liste, anlegen, bearbeiten. Ein Rezept ist danach ein normales Lebensmittel.
struct RecipeListView: View {
    /// Antippen eines Rezepts: erfassen (im „Essen hinzufügen“-Ablauf) – ohne: bearbeiten.
    var onPick: ((FoodItem) -> Void)?
    @Environment(\.modelContext) private var context
    @Query(sort: \Recipe.name) private var recipes: [Recipe]
    @State private var editing: Recipe?
    @State private var creating = false

    var body: some View {
        List {
            if recipes.isEmpty {
                ContentUnavailableView(
                    "Noch keine Rezepte",
                    systemImage: "book.closed",
                    description: Text("Zutaten eintragen, Portionen festlegen – MUKI rechnet die Nährwerte pro Portion aus.")
                )
            }
            ForEach(recipes) { recipe in
                Button {
                    if let onPick, let item = recipe.foodItem { onPick(item) } else { editing = recipe }
                } label: {
                    RecipeRow(recipe: recipe)
                }
                .buttonStyle(.plain)
                .swipeActions {
                    Button("Bearbeiten", systemImage: "pencil") { editing = recipe }.tint(.blue)
                    Button("Löschen", systemImage: "trash", role: .destructive) {
                        context.delete(recipe)
                        try? context.save()
                    }
                }
            }
        }
        .navigationTitle("Rezepte")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Neues Rezept", systemImage: "plus") { creating = true }
            }
        }
        .sheet(isPresented: $creating) { NavigationStack { RecipeEditorView(recipe: nil) } }
        .sheet(item: $editing) { recipe in NavigationStack { RecipeEditorView(recipe: recipe) } }
    }
}

private struct RecipeRow: View {
    let recipe: Recipe

    var body: some View {
        HStack {
            Image(systemName: "book.closed.fill").foregroundStyle(Theme.accent).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(recipe.name).font(.headline)
                Text(String(localized: "\(recipe.ingredients.count) Zutaten · \(String(recipe.portions)) Portionen"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let result = recipe.result {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(Fmt.kcal(result.perPortion.kcal)).font(.subheadline.weight(.semibold)).monospacedDigit()
                    Text("\(Fmt.grams(result.perPortion.proteinGrams)) Eiweiß").font(.caption).foregroundStyle(.secondary).monospacedDigit()
                }
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

struct RecipeEditorView: View {
    let recipe: Recipe?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var name = ""
    @State private var portions = 2
    @State private var cookedWeight: Double?
    @State private var ingredients: [RecipeCalculator.Ingredient] = []
    @State private var addsIngredient = false
    @State private var loaded = false

    private var result: RecipeCalculator.Result? {
        RecipeCalculator.calculate(ingredients, portions: portions, cookedWeight: (cookedWeight ?? 0) > 0 ? cookedWeight : nil)
    }

    var body: some View {
        Form {
            Section {
                TextField("Name, z. B. Chili con Carne", text: $name)
                Stepper(value: $portions, in: 1...20) {
                    LabeledContent("Portionen", value: "\(portions)")
                }
            }
            Section {
                ForEach($ingredients) { $ingredient in
                    HStack {
                        Text(ingredient.name).lineLimit(2)
                        Spacer()
                        TextField("g", value: $ingredient.grams, format: .number.precision(.fractionLength(0)))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 70)
                            .monospacedDigit()
                        Text("g").foregroundStyle(.secondary)
                    }
                }
                .onDelete { ingredients.remove(atOffsets: $0) }
                Button("Zutat hinzufügen", systemImage: "plus.circle") { addsIngredient = true }
            } header: {
                Text("Zutaten (roh)")
            }
            Section {
                HStack {
                    Text("Gewicht fertig gekocht")
                    Spacer()
                    TextField("optional", value: $cookedWeight, format: .number.precision(.fractionLength(0)))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 90)
                    Text("g").foregroundStyle(.secondary)
                }
            } footer: {
                Text("Wiege den ganzen Topf nach dem Kochen (ohne Topf). Beim Kochen verdampft Wasser oder Nudeln/Reis nehmen welches auf – dann stimmen die Werte pro 100 g. Ohne Angabe gilt die Summe der Zutaten.")
            }
            if let result {
                Section("Pro Portion (\(Fmt.number(result.portionGrams)) g)") {
                    NutrientSummary(nutrients: result.perPortion)
                }
                Section("Ganzes Rezept") {
                    LabeledContent("Energie", value: Fmt.kcal(result.total.kcal))
                    LabeledContent("Pro 100 g", value: Fmt.kcal(result.per100g.kcal))
                }
            }
        }
        .navigationTitle(recipe == nil ? "Neues Rezept" : "Rezept")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Sichern", systemImage: "checkmark", action: save)
                    .labelStyle(.iconOnly)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || result == nil)
            }
        }
        .sheet(isPresented: $addsIngredient) {
            NavigationStack {
                IngredientPicker { ingredient in
                    ingredients.append(ingredient)
                    addsIngredient = false
                }
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let recipe else { return }
        name = recipe.name
        portions = recipe.portions
        cookedWeight = recipe.cookedWeightGrams > 0 ? recipe.cookedWeightGrams : nil
        ingredients = recipe.ingredients
    }

    private func save() {
        let target = recipe ?? {
            let new = Recipe(name: name)
            context.insert(new)
            return new
        }()
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.portions = portions
        target.cookedWeightGrams = cookedWeight ?? 0
        target.ingredients = ingredients.filter { $0.grams > 0 }
        target.syncFoodItem(in: context)
        try? context.save()
        dismiss()
    }
}

/// Zutat suchen: eigene Lebensmittel und Basisliste, dann Menge.
struct IngredientPicker: View {
    let onPicked: (RecipeCalculator.Ingredient) -> Void
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \FoodItem.name) private var myFoods: [FoodItem]
    @State private var search = ""
    @State private var chosen: (name: String, per100g: Nutrients)?
    @State private var grams: Double = 100

    private var query: String { search.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        List {
            if let chosen {
                Section(chosen.name) {
                    HStack {
                        Text("Menge")
                        Spacer()
                        TextField("g", value: $grams, format: .number.precision(.fractionLength(0)))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                        Text("g").foregroundStyle(.secondary)
                    }
                    NutrientSummary(nutrients: chosen.per100g.scaled(by: grams / 100))
                    Button("Übernehmen", systemImage: "checkmark") {
                        onPicked(RecipeCalculator.Ingredient(name: chosen.name, grams: grams, per100g: chosen.per100g))
                    }
                    .disabled(grams <= 0)
                }
            } else {
                let own = query.isEmpty ? Array(myFoods.filter { $0.source != .recipe && $0.source != .drink }.prefix(20))
                    : myFoods.filter { $0.source != .recipe && $0.name.localizedCaseInsensitiveContains(query) }
                if !own.isEmpty {
                    Section("Meine Lebensmittel") {
                        ForEach(own) { item in
                            Button { choose(item.displayName, item.per100g, grams: item.lastUsedGrams ?? item.servingGrams) } label: { FoodItemRow(item: item) }
                                .buttonStyle(.plain)
                        }
                    }
                }
                let catalog = query.isEmpty ? [] : FoodCatalog.search(query)
                if !catalog.isEmpty {
                    Section("Basisliste") {
                        ForEach(catalog) { food in
                            Button { choose(food.name(languageCode: FoodSources.languageCode), food.per100g, grams: food.portion?.grams) } label: { CatalogFoodRow(food: food) }
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .searchable(text: $search, prompt: "Zutat suchen, z. B. Hackfleisch")
        .navigationTitle("Zutat")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Schließen", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly)
            }
        }
    }

    private func choose(_ name: String, _ per100g: Nutrients, grams: Double?) {
        chosen = (name, per100g)
        self.grams = grams ?? 100
    }
}
