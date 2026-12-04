import MUKICore
import SwiftData
import SwiftUI

/// Essen per Foto oder Text (KI auf dem iPhone) → Vorschläge prüfen → übernehmen.
struct AIMealCaptureView: View {
    enum Mode: Hashable { case photo, text, restaurant }

    let mode: Mode
    @Binding var meal: MealType
    let date: Date
    let onSaved: () -> Void

    @Environment(\.foodAI) private var ai
    @Query(sort: \FoodItem.name) private var myFoods: [FoodItem]
    @State private var availability: FoodAIAvailability?
    @State private var text = ""
    @State private var hint = ""
    @State private var image: UIImage?
    @State private var working = false
    @State private var errorMessage: String?
    @State private var suggestions: [MealComponentSuggestion]?
    @FocusState private var textFocused: Bool

    var body: some View {
        Group {
            if let suggestions {
                SuggestionReviewView(
                    suggestions: suggestions, meal: $meal, date: date,
                    source: mode == .photo ? .photo : .text, onSaved: onSaved,
                    onRetry: { self.suggestions = nil }
                )
            } else {
                input
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task { availability = await ai.availability() }
    }

    private var input: some View {
        Form {
            if let availability, !availability.isAvailable, mode != .photo {
                Section {
                    Label(availability.explanation, systemImage: "info.circle").font(.callout)
                }
            }
            switch mode {
            case .restaurant:
                Section {
                    TextField("z. B. Schnitzel mit Pommes und Salat, großer Teller", text: $text, axis: .vertical)
                        .lineLimit(3...8)
                        .focused($textFocused)
                } header: {
                    Text("Was gab es?")
                } footer: {
                    Text("Restaurantportionen sind oft größer und fetter als zu Hause – MUKI schätzt deshalb eher großzügig. Es bleibt eine Schätzung: Mengen kannst du gleich anpassen.")
                }
            case .text:
                Section {
                    TextField("z. B. 200 g Magerquark, eine Banane und ein Kaffee mit Milch", text: $text, axis: .vertical)
                        .lineLimit(3...8)
                        .focused($textFocused)
                } header: {
                    Text("Was hast du gegessen?")
                } footer: {
                    Text("Tipp: Tippe auf der Tastatur auf das Mikrofon, um zu diktieren. Mengen helfen („2 Scheiben“, „ein großer Teller“).")
                }
            case .photo:
                Section {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 260)
                            .frame(maxWidth: .infinity)
                            .clipShape(.rect(cornerRadius: 12))
                            .accessibilityLabel("Foto der Mahlzeit")
                    }
                    PhotoSourceButtons { image = $0 }
                        .listRowBackground(Color.clear)
                } footer: {
                    Text("Das Foto wird nur auf deinem iPhone ausgewertet und nicht gespeichert. Am besten von schräg oben, ganzer Teller im Bild.")
                }
                Section {
                    TextField("Optional: z. B. „mit Öl gebraten“, „große Portion“", text: $hint)
                } header: {
                    Text("Zusatzinfo")
                } footer: {
                    Text("Angaben zu Zubereitung und Soßen machen die Schätzung deutlich genauer.")
                }
            }
            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.bubble").font(.callout)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: analyze) {
                HStack {
                    if working { ProgressView().padding(.trailing, 4) }
                    Text(working ? "Schaue mir das an …" : "Auswerten").font(.headline)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(working || !canAnalyze)
            .padding()
            .background(.bar)
        }
        .onAppear { if mode != .photo { textFocused = true } }
    }

    private var title: String {
        switch mode {
        case .photo: String(localized: "Foto")
        case .text: String(localized: "Text / Diktat")
        case .restaurant: String(localized: "Auswärts gegessen")
        }
    }

    private var canAnalyze: Bool {
        switch mode {
        case .text, .restaurant: text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2
        case .photo: image != nil
        }
    }

    private func analyze() {
        errorMessage = nil
        working = true
        textFocused = false
        Task {
            defer { working = false }
            do {
                let components: [AIComponent]
                switch mode {
                case .text:
                    components = try await ai.parseMeal(text: text)
                case .restaurant:
                    // Hinweis für die KI: typische Restaurantportion inkl. Öl, Butter und Soßen.
                    components = try await ai.parseMeal(text: "Im Restaurant gegessen, typische Restaurantportion inklusive Öl, Butter und Soßen: " + text)
                case .photo:
                    guard let cgImage = image?.preparedCGImage() else { return }
                    components = try await ai.analyzeMeal(image: cgImage, hint: hint)
                }
                suggestions = components.map { FoodSources.suggestion(for: $0, myFoods: myFoods) }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// Bestätigungsansicht: jede Komponente sichtbar, Menge anpassbar, löschen/hinzufügen, dann „Übernehmen“.
struct SuggestionReviewView: View {
    @State var suggestions: [MealComponentSuggestion]
    @Binding var meal: MealType
    let date: Date
    let source: FoodEntrySource
    let onSaved: () -> Void
    var onRetry: (() -> Void)?

    @Environment(\.modelContext) private var context
    @Environment(\.healthService) private var health
    @Query(sort: \FoodItem.name) private var myFoods: [FoodItem]
    @State private var adding = false
    @State private var saved = 0

    private var total: Nutrients { suggestions.reduce(.zero) { $0 + $1.nutrients } }

    var body: some View {
        List {
            Section {
                NutrientSummary(nutrients: total, large: true)
            } header: {
                Text("Zusammen")
            } footer: {
                Text("Das ist ein Vorschlag. Prüf die Mengen – Schätzungen aus Fotos liegen oft etwas zu niedrig, vor allem bei großen Portionen und Soßen.")
            }
            Section("Erkannt") {
                ForEach($suggestions) { $suggestion in
                    SuggestionRow(suggestion: $suggestion)
                }
                .onDelete { suggestions.remove(atOffsets: $0) }
                Button {
                    adding = true
                } label: {
                    Label("Etwas hinzufügen", systemImage: "plus.circle")
                }
            }
            Section {
                MealPicker(meal: $meal)
            }
            if let onRetry {
                Section {
                    Button("Neu auswerten", systemImage: "arrow.counterclockwise", action: onRetry)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: save) {
                Text("Übernehmen (\(Fmt.kcal(total.kcal)))").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(suggestions.isEmpty)
            .padding()
            .background(.bar)
        }
        .sensoryFeedback(.success, trigger: saved)
        .sheet(isPresented: $adding) {
            CatalogPickerSheet { catalog in
                let grams = catalog.portion?.grams ?? 100
                suggestions.append(MealComponentSuggestion(
                    name: catalog.name(languageCode: FoodSources.languageCode), grams: grams,
                    per100g: catalog.per100g, confidence: 1, valueSource: .catalog(id: catalog.id)
                ))
            }
        }
    }

    private func save() {
        let journal = FoodJournal(context: context, health: health)
        for suggestion in suggestions where suggestion.grams > 0 {
            let item = FoodSources.item(for: suggestion, myFoods: myFoods, in: context)
            journal.log(item: item, grams: suggestion.grams, meal: meal, date: date, source: source)
        }
        saved += 1
        onSaved()
    }
}

private struct SuggestionRow: View {
    @Binding var suggestion: MealComponentSuggestion

    private var flags: [SuggestionReview.Flag] { SuggestionReview.flags(for: suggestion) }
    private var isUnsure: Bool { flags.contains(.lowConfidence) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                TextField("Name", text: $suggestion.name)
                    .font(.headline)
                Spacer(minLength: 8)
                Text(Fmt.kcal(suggestion.nutrients.kcal)).monospacedDigit().font(.subheadline.weight(.semibold))
            }
            HStack(spacing: 8) {
                Button { suggestion.grams = max(5, suggestion.grams - 10) } label: { Image(systemName: "minus") }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("10 Gramm weniger")
                Text(Fmt.grams(suggestion.grams))
                    .font(.body.weight(.medium))
                    .monospacedDigit()
                    .frame(minWidth: 64)
                Button { suggestion.grams += 10 } label: { Image(systemName: "plus") }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("10 Gramm mehr")
                Slider(value: $suggestion.grams, in: 5...max(600, (suggestion.grams * 1.5).rounded()), step: 5)
                    .accessibilityLabel("Menge")
                    .accessibilityValue("\(Fmt.number(suggestion.grams)) Gramm")
            }
            Text(sourceText)
                .font(.caption)
                .foregroundStyle(.secondary)
            if isUnsure {
                Label("Unsicher erkannt – bitte Menge und Lebensmittel prüfen", systemImage: "questionmark.circle.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.orange)
            }
            if flags.contains(.largePortion) {
                Label("Große Portion – Schätzungen liegen hier oft zu niedrig", systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .listRowBackground(isUnsure ? Color.yellow.opacity(0.15) : nil)
    }

    private var sourceText: String {
        let per100 = "\(Fmt.kcal(suggestion.per100g.kcal)) / 100 g · E \(Fmt.grams(suggestion.nutrients.proteinGrams))"
        switch suggestion.valueSource {
        case .catalog: return "\(per100) · Werte aus der MUKI-Basisliste"
        case .myFoods: return "\(per100) · Werte aus deinen Lebensmitteln"
        case .aiEstimate: return "\(per100) · KI-Schätzung (\(Fmt.number(suggestion.confidence * 100)) % sicher)"
        }
    }
}

/// Auswahl aus der Basisliste (z. B. in der Bestätigungsansicht).
struct CatalogPickerSheet: View {
    let onPick: (CatalogFood) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var results: [CatalogFood] {
        query.count >= 2 ? FoodCatalog.search(query, limit: 40) : FoodCatalog.all
    }

    var body: some View {
        NavigationStack {
            List(results) { food in
                Button {
                    onPick(food)
                    dismiss()
                } label: {
                    CatalogFoodRow(food: food)
                }
                .buttonStyle(.plain)
            }
            .searchable(text: $query, prompt: "Lebensmittel suchen")
            .navigationTitle("Hinzufügen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } } }
        }
    }
}

struct CatalogFoodRow: View {
    let food: CatalogFood

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(food.name(languageCode: FoodSources.languageCode))
                if let portion = food.portion {
                    Text("\(FoodSources.languageCode == "de" ? portion.de : portion.en) = \(Fmt.grams(portion.grams))")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.kcal(food.per100g.kcal)).font(.subheadline).monospacedDigit()
                Text(food.category == .drink ? "pro 100 ml" : "pro 100 g").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .contentShape(.rect)
    }
}

#Preview("Text") {
    @Previewable @State var meal = MealType.lunch
    NavigationStack {
        AIMealCaptureView(mode: .text, meal: $meal, date: .now) {}
    }
    .modelContainer(PreviewData.container)
}
