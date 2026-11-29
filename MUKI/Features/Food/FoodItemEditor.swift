import MUKICore
import SwiftData
import SwiftUI

/// Lebensmittel anlegen oder bearbeiten (Werte pro 100 g von der Packung abschreiben).
struct FoodItemEditor: View {
    /// Bestehendes Lebensmittel; `nil` legt ein neues an.
    var item: FoodItem?
    var barcode: String?
    /// Vorbefüllung, z. B. aus Open Food Facts mit unvollständigen Werten.
    var prefill: FoodProductData?
    /// Vorbelegter Name (z. B. aus der Suche).
    var initialName: String = ""
    let onSave: (FoodItem) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var brand = ""
    @State private var kcal: Double?
    @State private var protein: Double?
    @State private var carbs: Double?
    @State private var fat: Double?
    @State private var fiber: Double?
    @State private var servingGrams: Double?
    @State private var loaded = false

    private var nutrients: Nutrients? {
        guard let kcal, let protein, let carbs, let fat else { return nil }
        return Nutrients(kcal: kcal, proteinGrams: protein, carbsGrams: carbs, fatGrams: fat, fiberGrams: fiber)
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && nutrients != nil
    }

    var body: some View {
        Form {
            Section {
                TextField("Name, z. B. Magerquark", text: $name)
                    .textInputAutocapitalization(.sentences)
                TextField("Marke (optional)", text: $brand)
            }
            Section {
                numberRow("Kalorien", unit: "kcal", value: $kcal)
                numberRow("Eiweiß", unit: "g", value: $protein)
                numberRow("Kohlenhydrate", unit: "g", value: $carbs)
                numberRow("Fett", unit: "g", value: $fat)
                numberRow("Ballaststoffe (optional)", unit: "g", value: $fiber)
            } header: {
                Text("Nährwerte pro 100 g")
            } footer: {
                Text("Steht auf der Packung in der Nährwerttabelle, Spalte „pro 100 g“. Bei Getränken „pro 100 ml“.")
            }
            if let nutrients, !NutritionPlausibility.check(per100g: nutrients).isPlausible {
                Section {
                    PlausibilityWarning(result: NutritionPlausibility.check(per100g: nutrients))
                }
            }
            Section {
                numberRow("Eine Portion", unit: "g", value: $servingGrams)
            } footer: {
                Text("Optional, z. B. 150 g für einen Becher. Dann reicht später ein Tipp auf „1 Portion“.")
            }
            if let code = barcode ?? item?.barcode {
                Section("Barcode") { Text(code).monospacedDigit().foregroundStyle(.secondary) }
            }
        }
        .navigationTitle(item == nil ? "Neues Lebensmittel" : "Lebensmittel bearbeiten")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Sichern", action: save).disabled(!canSave)
            }
        }
        .onAppear(perform: load)
    }

    private func numberRow(_ title: String, unit: String, value: Binding<Double?>) -> some View {
        LabeledContent(title) {
            HStack(spacing: 4) {
                TextField("0", value: value, format: .number.precision(.fractionLength(0...1)).locale(Fmt.locale))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(maxWidth: 90)
                Text(unit).foregroundStyle(.secondary)
            }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let item {
            name = item.name
            brand = item.brand ?? ""
            kcal = item.kcalPer100g
            protein = item.proteinPer100g
            carbs = item.carbsPer100g
            fat = item.fatPer100g
            fiber = item.fiberPer100g
            servingGrams = item.servingGrams
        } else if let prefill {
            name = prefill.name == "Unbekanntes Produkt" ? "" : prefill.name
            brand = prefill.brand ?? ""
            kcal = prefill.per100g?.kcal
            protein = prefill.per100g?.proteinGrams
            carbs = prefill.per100g?.carbsGrams
            fat = prefill.per100g?.fatGrams
            fiber = prefill.per100g?.fiberGrams
            servingGrams = prefill.servingGrams
        } else {
            name = initialName
        }
    }

    private func save() {
        guard let nutrients else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        let trimmedBrand = brand.trimmingCharacters(in: .whitespaces)
        let target: FoodItem
        if let item {
            target = item
            target.name = trimmedName
            target.per100g = nutrients
            target.energyConvertedFromKJ = false
        } else {
            target = FoodItem(
                name: trimmedName, barcode: barcode ?? prefill?.barcode, per100g: nutrients,
                source: prefill == nil ? .manual : .openFoodFacts
            )
            target.servingLabel = prefill?.servingLabel
            context.insert(target)
        }
        target.brand = trimmedBrand.isEmpty ? nil : trimmedBrand
        target.servingGrams = servingGrams.flatMap { $0 > 0 ? $0 : nil }
        try? context.save()
        onSave(target)
    }
}

#Preview {
    NavigationStack {
        FoodItemEditor(barcode: "4000417025005") { _ in }
    }
    .modelContainer(PreviewData.container)
}
