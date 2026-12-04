import MUKICore
import SwiftData
import SwiftUI

/// Einstieg „Essen hinzufügen“: Barcode, Favoriten, Zuletzt, Gestern wiederholen, eigene Mahlzeiten, manuell.
struct AddFoodSheet: View {
    let day: DayKey
    /// Für „Passt heute noch“: Restbudget und fehlendes Eiweiß (nur heute).
    var remainingKcal: Double?
    var proteinGapGrams: Double?
    @State private var meal: MealType

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.healthService) private var health
    @Environment(\.foodLookup) private var lookup
    @Environment(\.foodAI) private var ai
    @Query(filter: #Predicate<FoodItem> { $0.isFavorite == true }, sort: \FoodItem.name) private var favorites: [FoodItem]
    @Query(sort: \FoodItem.name) private var allItems: [FoodItem]
    @Query(sort: \MealTemplate.name) private var templates: [MealTemplate]
    @State private var search = ""
    @State private var path = NavigationPath()
    @State private var repeatMessage: String?
    @State private var addedCount = 0
    @State private var onlineResults: [FoodProductData]?
    @State private var searchingOnline = false
    @State private var onlineError: String?
    @State private var estimating = false
    @State private var aiAvailable = false

    enum Destination: Hashable {
        case barcode
        case newItem
        case portion(PersistentIdentifier)
        case templates
        case ai(AIMealCaptureView.Mode)
        case supplements
        case recipes
    }

    /// - Parameters:
    ///   - day: Tag, für den erfasst wird.
    ///   - meal: vorgewählte Mahlzeit; ohne Angabe die Hauptmahlzeit nach Uhrzeit (Früh/Mittag/Abend, nie Snack).
    init(day: DayKey, meal: MealType? = nil, remainingKcal: Double? = nil, proteinGapGrams: Double? = nil) {
        self.day = day
        self.remainingKcal = remainingKcal
        self.proteinGapGrams = proteinGapGrams
        _meal = State(initialValue: meal ?? AppSettings.mealWindows().mainMeal(at: .now, calendar: .current))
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

    private var trimmedSearch: String { search.trimmingCharacters(in: .whitespaces) }

    private var searchResults: [FoodItem] {
        let query = trimmedSearch
        guard !query.isEmpty else { return [] }
        return allItems.filter {
            $0.name.localizedCaseInsensitiveContains(query) || ($0.brand ?? "").localizedCaseInsensitiveContains(query)
        }
    }

    /// Basisliste ohne Einträge, die schon als eigenes Lebensmittel existieren.
    private var catalogResults: [CatalogFood] {
        let ownCatalogIDs = Set(searchResults.compactMap(\.catalogID))
        return FoodCatalog.search(trimmedSearch).filter { !ownCatalogIDs.contains($0.id) }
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
                    fitSection
                    captureSection
                    drinksSection
                    quickSection
                    itemSection("Favoriten", items: favorites, emptyText: "Tippe in der Mengen-Ansicht auf den Stern, um Favoriten anzulegen.")
                    itemSection("Zuletzt gegessen", items: recent, emptyText: nil)
                } else {
                    itemSection("Meine Lebensmittel", items: searchResults, emptyText: nil)
                    catalogSection
                    onlineSection
                    Section {
                        if aiAvailable {
                            Button(action: estimateWithAI) {
                                HStack {
                                    Label("„\(trimmedSearch)“ mit KI schätzen", systemImage: "sparkles")
                                    if estimating { Spacer(); ProgressView() }
                                }
                            }
                            .disabled(estimating)
                        }
                        NavigationLink(value: Destination.newItem) {
                            Label("„\(search)“ selbst anlegen", systemImage: "square.and.pencil")
                        }
                    } footer: {
                        if aiAvailable {
                            Text("Die KI-Schätzung läuft auf deinem iPhone und ist ein Richtwert. Werte von der Packung sind genauer.")
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: "Lebensmittel suchen, z. B. Mandarine")
            .onSubmit(of: .search) { searchOnline() }
            .onChange(of: search) { _, _ in
                onlineResults = nil
                onlineError = nil
            }
            .task { aiAvailable = await ai.availability().isAvailable }
            .navigationTitle("Essen hinzufügen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly) }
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
                case .ai(let mode):
                    AIMealCaptureView(mode: mode, meal: $meal, date: entryDate, onSaved: finish)
                case .supplements:
                    SupplementCheckList(day: day)
                case .recipes:
                    RecipeListView { item in path.append(Destination.portion(item.persistentModelID)) }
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
            NavigationLink(value: Destination.ai(.photo)) {
                Label("Foto der Mahlzeit", systemImage: "camera")
            }
            NavigationLink(value: Destination.ai(.text)) {
                Label("Text / Diktat", systemImage: "text.bubble")
            }
            NavigationLink(value: Destination.ai(.restaurant)) {
                Label("Auswärts / Restaurant", systemImage: "fork.knife.circle")
            }
            NavigationLink(value: Destination.newItem) {
                Label("Selbst eintragen", systemImage: "square.and.pencil")
            }
        }
    }

    /// Getränke mit einem Tipp – Wein, Glühwein, Bier ganz normal, ohne Kommentar.
    private var drinksSection: some View {
        Section("Getränke") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(FoodCatalog.drinks) { drink in
                        Button {
                            openCatalog(drink)
                        } label: {
                            VStack(spacing: 2) {
                                Text(drink.name(languageCode: FoodSources.languageCode)).font(.subheadline.weight(.medium))
                                if let portion = drink.portion {
                                    Text(Fmt.kcal(drink.per100g.kcal * portion.grams / 100))
                                        .font(.caption2).monospacedDigit().foregroundStyle(.secondary)
                                }
                            }
                            .padding(.horizontal, 4)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.vertical, 4)
            }
            .listRowInsets(EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12))
        }
    }

    @ViewBuilder
    private var catalogSection: some View {
        let results = catalogResults
        if !results.isEmpty {
            Section {
                ForEach(results) { food in
                    Button { openCatalog(food) } label: { CatalogFoodRow(food: food) }
                        .buttonStyle(.plain)
                }
            } header: {
                Text("Basisliste")
            } footer: {
                Text("Richtwerte für unverpackte Lebensmittel. Für Markenprodukte: Barcode scannen oder online suchen.")
            }
        }
    }

    @ViewBuilder
    private var onlineSection: some View {
        Section {
            if let onlineResults {
                if onlineResults.isEmpty {
                    Text("Keine Produkte mit vollständigen Nährwerten gefunden.").font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(onlineResults, id: \.barcode) { product in
                    Button { openProduct(product) } label: { ProductRow(product: product) }
                        .buttonStyle(.plain)
                }
            } else {
                Button(action: searchOnline) {
                    HStack {
                        Label("Produkte online suchen", systemImage: "magnifyingglass")
                        if searchingOnline { Spacer(); ProgressView() }
                    }
                }
                .disabled(searchingOnline || trimmedSearch.count < 2)
            }
            if let onlineError {
                Text(onlineError).font(.footnote).foregroundStyle(.secondary)
            }
        } header: {
            Text("Open Food Facts")
        } footer: {
            Text("Freie Produktdatenbank. Die Suche startet, wenn du auf „Suchen“ tippst.")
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
            NavigationLink(value: Destination.recipes) {
                Label("Rezepte", systemImage: "book.closed")
            }
            NavigationLink(value: Destination.supplements) {
                Label("Supplements abhaken", systemImage: "pills")
            }
        }
    }

    // MARK: - Passt heute noch

    private var fitSuggestions: [FitSuggestions.Suggestion] {
        guard isToday, let remainingKcal else { return [] }
        let cutoff = Date.now.addingTimeInterval(-60 * 86_400)
        var candidates: [FitSuggestions.Candidate] = []
        var ownCatalogIDs = Set<String>()
        let known = Set(favorites.map(\.id)).union(recent.map(\.id))
        for item in allItems where known.contains(item.id) || item.source == .recipe {
            guard item.source != .drink, item.source != .supplement else { continue }
            if let catalogID = item.catalogID { ownCatalogIDs.insert(catalogID) }
            let portion = item.lastUsedGrams ?? item.servingGrams ?? 100
            candidates.append(.init(
                id: "item:\(item.id.uuidString)", name: item.displayName, portionGrams: portion,
                per100g: item.per100g, timesEaten: item.entries.filter { $0.date >= cutoff }.count
            ))
        }
        for food in FoodCatalog.all where food.category != .drink && !ownCatalogIDs.contains(food.id) {
            guard let portion = food.portion else { continue }
            candidates.append(.init(id: "cat:\(food.id)", name: food.name(languageCode: FoodSources.languageCode), portionGrams: portion.grams, per100g: food.per100g, timesEaten: 0))
        }
        return FitSuggestions.rank(candidates, remainingKcal: remainingKcal, proteinGapGrams: proteinGapGrams ?? 0, limit: 6)
    }

    @ViewBuilder
    private var fitSection: some View {
        let suggestions = fitSuggestions
        if !suggestions.isEmpty {
            Section {
                ForEach(suggestions) { suggestion in
                    Button { openSuggestion(suggestion) } label: { FitSuggestionRow(suggestion: suggestion) }
                        .buttonStyle(.plain)
                }
            } header: {
                Text("Passt heute noch")
            } footer: {
                Text("Aus deinen Favoriten, zuletzt Gegessenem, Rezepten und der Basisliste – sortiert danach, wie gut es in dein Restbudget (\(Fmt.kcal(remainingKcal ?? 0))) passt\((proteinGapGrams ?? 0) > 5 ? String(localized: " und die Eiweißlücke schließt") : "").")
            }
        }
    }

    private func openSuggestion(_ suggestion: FitSuggestions.Suggestion) {
        let id = suggestion.candidate.id
        if id.hasPrefix("item:"), let uuid = UUID(uuidString: String(id.dropFirst(5))),
           let item = allItems.first(where: { $0.id == uuid }) {
            path.append(Destination.portion(item.persistentModelID))
        } else if id.hasPrefix("cat:"), let food = FoodCatalog.all.first(where: { $0.id == String(id.dropFirst(4)) }) {
            openCatalog(food)
        }
    }

    // MARK: - Quellen

    private func openCatalog(_ food: CatalogFood) {
        let item = FoodSources.item(for: food, in: context)
        path.append(Destination.portion(item.persistentModelID))
    }

    private func openProduct(_ product: FoodProductData) {
        guard let item = FoodSources.item(for: product, in: context) else { return }
        path.append(Destination.portion(item.persistentModelID))
    }

    private func searchOnline() {
        let query = trimmedSearch
        guard query.count >= 2, !searchingOnline else { return }
        searchingOnline = true
        onlineError = nil
        Task {
            defer { searchingOnline = false }
            do {
                let results = try await lookup.search(query: query)
                if trimmedSearch == query { onlineResults = results }
            } catch {
                onlineError = error.localizedDescription
            }
        }
    }

    private func estimateWithAI() {
        let query = trimmedSearch
        estimating = true
        Task {
            defer { estimating = false }
            do {
                let estimate = try await ai.estimatePer100g(food: query)
                let item = FoodSources.item(forAIEstimate: estimate, in: context)
                path.append(Destination.portion(item.persistentModelID))
            } catch {
                onlineError = error.localizedDescription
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

/// Treffer aus Open Food Facts.
struct ProductRow: View {
    let product: FoodProductData

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(product.name).lineLimit(2)
                if let brand = product.brand {
                    Text(brand).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let per100g = product.per100g {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(Fmt.kcal(per100g.kcal)).font(.subheadline).monospacedDigit()
                    Text("pro 100 g").font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .contentShape(.rect)
    }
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

/// Zeile in „Passt heute noch“: Name, Portion, kcal, Eiweiß, Gründe.
struct FitSuggestionRow: View {
    let suggestion: FitSuggestions.Suggestion

    var body: some View {
        let portion = suggestion.candidate.portion
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(suggestion.candidate.name).lineLimit(1)
                HStack(spacing: 6) {
                    ForEach(Array(suggestion.reasons.prefix(2).enumerated()), id: \.offset) { _, reason in
                        Text(Self.title(reason))
                            .font(.caption2.weight(.medium))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Theme.accent.opacity(0.12), in: .capsule)
                            .foregroundStyle(Theme.accent)
                    }
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.kcal(portion.kcal)).font(.subheadline.weight(.semibold)).monospacedDigit()
                Text("\(Fmt.grams(portion.proteinGrams)) Eiweiß · \(Fmt.number(suggestion.candidate.portionGrams)) g")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    static func title(_ reason: FitSuggestions.Reason) -> String {
        switch reason {
        case .proteinRich: String(localized: "eiweißreich")
        case .fitsBudget: String(localized: "passt ins Budget")
        case .light: String(localized: "leicht")
        case .favorite: String(localized: "isst du oft")
        }
    }
}
