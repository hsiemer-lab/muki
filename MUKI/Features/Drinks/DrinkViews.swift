import MUKICore
import SwiftData
import SwiftUI

/// Ein Getränk im Getränkezähler (bis zu 3, selbst festgelegt).
@Model
final class TrackedDrink {
    var id: UUID = UUID()
    var name: String = ""
    /// Menge pro Portion (Glas, Tasse, Dose) in ml.
    var servingMl: Double = 250
    var kcalPerServing: Double = 0
    var proteinPerServing: Double = 0
    var carbsPerServing: Double = 0
    var fatPerServing: Double = 0
    /// Zählt zur Trinkmenge in Litern.
    var countsAsFluid: Bool = true
    var symbolRaw: String = DrinkSymbol.water.rawValue
    var position: Int = 0
    /// Verstecktes Lebensmittel für die Einträge im Essen-Tagebuch.
    var foodItem: FoodItem?

    init(name: String, servingMl: Double, kcal: Double = 0, protein: Double = 0, carbs: Double = 0, fat: Double = 0, symbol: DrinkSymbol, position: Int) {
        self.name = name
        self.servingMl = servingMl
        self.kcalPerServing = kcal
        self.proteinPerServing = protein
        self.carbsPerServing = carbs
        self.fatPerServing = fat
        self.symbolRaw = symbol.rawValue
        self.position = position
    }

    var symbol: DrinkSymbol {
        get { DrinkSymbol(rawValue: symbolRaw) ?? .glass }
        set { symbolRaw = newValue.rawValue }
    }

    var nutrientsPerServing: Nutrients {
        Nutrients(kcal: kcalPerServing, proteinGrams: proteinPerServing, carbsGrams: carbsPerServing, fatGrams: fatPerServing)
    }

    static let maximumCount = 3
}

enum DrinkSymbol: String, CaseIterable, Identifiable {
    case water, coffee, tea, can, bottle, glass, juice
    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .water: "drop.fill"
        case .coffee: "cup.and.saucer.fill"
        case .tea: "mug.fill"
        case .can: "takeoutbag.and.cup.and.straw.fill"
        case .bottle: "waterbottle.fill"
        case .glass: "wineglass"
        case .juice: "carrot.fill"
        }
    }

    var color: Color {
        switch self {
        case .water: .blue
        case .coffee: .brown
        case .tea: .green
        case .can: .red.opacity(0.8)
        case .bottle: .teal
        case .glass: .purple
        case .juice: .orange
        }
    }
}

/// Getränkezähler: Portionen hinzufügen → Eintrag im Essen-Tagebuch (Kalorien zählen mit).
@MainActor
struct DrinkCounter {
    let context: ModelContext
    let health: any HealthService
    var calendar: Calendar = .current

    /// Standard-Getränke beim ersten Öffnen.
    static func seedIfNeeded(in context: ModelContext) {
        let existing = (try? context.fetchCount(FetchDescriptor<TrackedDrink>())) ?? 0
        guard existing == 0 else { return }
        context.insert(TrackedDrink(name: String(localized: "Wasser"), servingMl: 250, symbol: .water, position: 0))
        context.insert(TrackedDrink(name: String(localized: "Kaffee"), servingMl: 200, kcal: 4, protein: 0.6, symbol: .coffee, position: 1))
        context.insert(TrackedDrink(name: String(localized: "Cola Zero"), servingMl: 330, kcal: 1, symbol: .can, position: 2))
        try? context.save()
    }

    func add(_ drink: TrackedDrink, now: Date = .now) {
        let item = foodItem(for: drink)
        let meal = AppSettings.mealWindows().mainMeal(at: now, calendar: calendar)
        FoodJournal(context: context, health: health, calendar: calendar)
            .log(item: item, grams: drink.servingMl, meal: meal, date: now, source: .drink)
    }

    /// Letzte Portion von heute entfernen.
    func undoLast(_ drink: TrackedDrink, now: Date = .now) {
        guard let last = entries(of: drink, on: DayKey(now, calendar: calendar)).last else { return }
        FoodJournal(context: context, health: health, calendar: calendar).delete(last)
    }

    func entries(of drink: TrackedDrink, on day: DayKey) -> [FoodEntry] {
        guard let itemID = drink.foodItem?.id else { return [] }
        return FoodJournal(context: context, health: health, calendar: calendar)
            .entries(on: day)
            .filter { $0.item?.id == itemID }
    }

    /// Verstecktes Lebensmittel mit den Nährwerten pro 100 ml (1 ml ≈ 1 g).
    func foodItem(for drink: TrackedDrink) -> FoodItem {
        let serving = max(drink.servingMl, 1)
        let per100 = drink.nutrientsPerServing.scaled(by: 100 / serving)
        if let item = drink.foodItem {
            item.name = drink.name
            item.per100g = per100
            item.servingGrams = drink.servingMl
            return item
        }
        let item = FoodItem(name: drink.name, per100g: per100, source: .drink)
        item.servingGrams = drink.servingMl
        item.servingLabel = String(localized: "1 Portion (\(Fmt.number(drink.servingMl)) ml)")
        context.insert(item)
        drink.foodItem = item
        return item
    }
}

/// Karte auf „Heute“.
struct DrinkCounterCard: View {
    let day: DayKey
    @Environment(\.modelContext) private var context
    @Environment(\.healthService) private var health
    @Query(sort: \TrackedDrink.position) private var drinks: [TrackedDrink]
    @Query private var todaysEntries: [FoodEntry]
    @State private var editing = false
    @State private var added = 0

    init(day: DayKey) {
        self.day = day
        let start = day.startDate(in: .current)
        let end = day.endDate(in: .current)
        _todaysEntries = Query(filter: #Predicate<FoodEntry> { $0.date >= start && $0.date < end })
    }

    private var shown: [TrackedDrink] { Array(drinks.prefix(TrackedDrink.maximumCount)) }

    private func count(_ drink: TrackedDrink) -> Int {
        guard let id = drink.foodItem?.id else { return 0 }
        return todaysEntries.filter { $0.item?.id == id }.count
    }

    /// Trinkmenge: Zähler-Getränke plus alkoholfreie Getränke aus der Basisliste.
    private var hydration: Hydration.Summary {
        let drinkItems = Dictionary(drinks.compactMap { drink in drink.foodItem.map { ($0.id, drink.countsAsFluid) } }, uniquingKeysWith: { first, _ in first })
        let catalogDrinkIDs = Set(FoodCatalog.drinks.filter { !$0.isAlcoholic }.map(\.id))
        let portions = todaysEntries.compactMap { entry -> (milliliters: Double, countsAsFluid: Bool)? in
            if let id = entry.item?.id, let counts = drinkItems[id] { return (entry.grams, counts) }
            if let catalogID = entry.item?.catalogID, catalogDrinkIDs.contains(catalogID) { return (entry.grams, true) }
            return nil
        }
        return Hydration.summary(portions: portions)
    }

    var body: some View {
        let hydration = hydration
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Getränke", systemImage: "drop")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Bearbeiten") { editing = true }
                        .font(.footnote)
                }
                HStack(spacing: 8) {
                    ForEach(shown) { drink in counter(drink) }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Heute \(Fmt.number(hydration.liters, decimals: 2)) l getrunken")
                        .font(.headline)
                        .monospacedDigit()
                    ProgressView(value: min(hydration.progress, 1))
                        .tint(.blue)
                    Text(hydration.reachedReference
                        ? String(localized: "Richtwert von ca. 1,5 l erreicht – gut gemacht.")
                        : String(localized: "Orientierung: rund 1,5 l am Tag (DGE), bei Sport und Hitze mehr."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: added)
        .task { DrinkCounter.seedIfNeeded(in: context) }
        .sheet(isPresented: $editing) {
            NavigationStack { DrinkSettingsView() }
        }
    }

    private func counter(_ drink: TrackedDrink) -> some View {
        let count = count(drink)
        return Button {
            DrinkCounter(context: context, health: health).add(drink)
            added += 1
        } label: {
            VStack(spacing: 2) {
                Image(systemName: drink.symbol.systemImage).foregroundStyle(drink.symbol.color)
                Text("\(count)").font(.title3.weight(.semibold)).monospacedDigit()
                Text(drink.name).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
                Text("\(Fmt.number(drink.servingMl)) ml").font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
        .buttonStyle(.bordered)
        .contextMenu {
            Button("Letzte Portion löschen", systemImage: "arrow.uturn.backward", role: .destructive) {
                DrinkCounter(context: context, health: health).undoLast(drink)
            }
        }
        .accessibilityLabel("\(drink.name): \(count) heute")
        .accessibilityHint("Tippen fügt eine Portion hinzu. Lange drücken zum Rückgängigmachen.")
    }
}

/// Bis zu 3 Getränke festlegen.
struct DrinkSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \TrackedDrink.position) private var drinks: [TrackedDrink]
    @State private var editingDrink: TrackedDrink?
    @State private var creating = false

    var body: some View {
        List {
            Section {
                ForEach(drinks) { drink in
                    Button { editingDrink = drink } label: {
                        HStack(spacing: 12) {
                            Image(systemName: drink.symbol.systemImage).foregroundStyle(drink.symbol.color).frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(drink.name).foregroundStyle(.primary)
                                Text("\(Fmt.number(drink.servingMl)) ml · \(Fmt.kcal(drink.kcalPerServing))")
                                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                            }
                        }
                    }
                }
                .onDelete { offsets in
                    for index in offsets { context.delete(drinks[index]) }
                    try? context.save()
                }
                .onMove { source, destination in
                    var list = drinks
                    list.move(fromOffsets: source, toOffset: destination)
                    for (index, drink) in list.enumerated() { drink.position = index }
                    try? context.save()
                }
                if drinks.count < TrackedDrink.maximumCount {
                    Button("Getränk hinzufügen", systemImage: "plus") { creating = true }
                }
            } footer: {
                Text("Bis zu 3 Getränke für den Zähler auf „Heute“. Kalorien und Nährwerte pro Portion zählen gleich in deine Tagesbilanz.")
            }
        }
        .navigationTitle("Getränkezähler")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Schließen", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly) }
            ToolbarItem(placement: .topBarLeading) { EditButton() }
        }
        .sheet(item: $editingDrink) { drink in
            NavigationStack { DrinkEditor(drink: drink) }
        }
        .sheet(isPresented: $creating) {
            NavigationStack { DrinkEditor(drink: nil, position: drinks.count) }
        }
    }
}

struct DrinkEditor: View {
    let drink: TrackedDrink?
    var position: Int = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var name = ""
    @State private var servingMl: Double = 250
    @State private var kcal: Double = 0
    @State private var protein: Double = 0
    @State private var carbs: Double = 0
    @State private var fat: Double = 0
    @State private var countsAsFluid = true
    @State private var symbol: DrinkSymbol = .water
    @State private var loaded = false
    @Environment(\.foodLookup) private var lookup
    @Environment(\.foodAI) private var ai
    @Query(sort: \FoodItem.name) private var myFoods: [FoodItem]
    /// Gewählte Nährwerte pro 100 ml – damit sich die Werte mit der Portion mitrechnen.
    @State private var per100: Nutrients?
    @State private var valueSource: String?
    /// Name, zu dem zuletzt Werte übernommen wurden (dann keine Vorschläge mehr, bis der Name geändert wird).
    @State private var pickedName: String?
    @State private var onlineResults: [FoodProductData] = []
    @State private var searching = false
    @State private var searchMessage: String?

    private var trimmedName: String { name.trimmingCharacters(in: .whitespaces) }
    private var showsSuggestions: Bool { trimmedName.count >= 2 && trimmedName != pickedName }

    @AppStorage(PersonalSettings.drinksAlcoholKey) private var drinksAlcohol = true

    /// Ohne Alkohol im Alltag: keine alkoholischen Vorschläge.
    private var catalogMatches: [CatalogFood] {
        FoodCatalog.drinkSearch(trimmedName).filter { drinksAlcohol || !$0.isAlcoholic }
    }

    private var ownMatches: [FoodItem] {
        myFoods.filter { $0.name.localizedCaseInsensitiveContains(trimmedName) && $0.source != .drink }.prefix(3).map { $0 }
    }

    var body: some View {
        Form {
            Section {
                TextField("Name, z. B. Wasser", text: $name)
                    .onChange(of: name) { _, newValue in
                        if newValue.trimmingCharacters(in: .whitespaces) != pickedName {
                            onlineResults = []
                            searchMessage = nil
                        }
                    }
                if let valueSource, !showsSuggestions {
                    Label(valueSource, systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(Theme.accent)
                }
            }
            if showsSuggestions {
                suggestionSection
            }
            Section {
                Picker("Symbol", selection: $symbol) {
                    ForEach(DrinkSymbol.allCases) { item in
                        Image(systemName: item.systemImage).foregroundStyle(item.color).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                numberRow("Portion", unit: "ml", value: $servingMl)
                    .onChange(of: servingMl) { _, _ in applyPer100() }
                Toggle("Zählt zur Trinkmenge", isOn: $countsAsFluid)
            } footer: {
                Text("Portion = ein Glas, eine Tasse oder eine Dose. Alkoholische Getränke am besten nicht zur Trinkmenge zählen.")
            }
            Section {
                numberRow("Kalorien", unit: "kcal", value: $kcal)
                numberRow("Eiweiß", unit: "g", value: $protein)
                numberRow("Kohlenhydrate", unit: "g", value: $carbs)
                numberRow("Fett", unit: "g", value: $fat)
            } header: {
                Text("Pro Portion")
            } footer: {
                Text("Werden automatisch ausgefüllt, wenn du oben ein Getränk aus den Vorschlägen wählst, und rechnen sich mit der Portion mit. Du kannst sie jederzeit selbst ändern.")
            }
        }
        .navigationTitle(drink == nil ? String(localized: "Neues Getränk") : String(localized: "Getränk"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Sichern", action: save)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || servingMl <= 0)
            }
        }
        .onAppear(perform: load)
    }

    // MARK: - Vorschläge

    @ViewBuilder
    private var suggestionSection: some View {
        Section {
            ForEach(catalogMatches) { food in
                Button { pick(name: food.name(languageCode: FoodSources.languageCode), per100: food.per100g, portion: food.portion?.grams, alcoholic: food.isAlcoholic, source: String(localized: "Werte aus der MUKI-Basisliste")) } label: {
                    CatalogFoodRow(food: food)
                }
                .buttonStyle(.plain)
            }
            ForEach(ownMatches) { item in
                Button { pick(name: item.name, per100: item.per100g, portion: item.servingGrams, alcoholic: item.isAlcoholic, source: String(localized: "Werte aus deinen Lebensmitteln")) } label: {
                    FoodItemRow(item: item)
                }
                .buttonStyle(.plain)
            }
            ForEach(onlineResults, id: \.barcode) { product in
                Button {
                    if let per100 = product.per100g {
                        pick(name: product.brand.map { "\(product.name) (\($0))" } ?? product.name, per100: per100, portion: product.servingGrams, alcoholic: false, source: String(localized: "Werte von Open Food Facts"))
                    }
                } label: { ProductRow(product: product) }
                .buttonStyle(.plain)
            }
            Button(action: searchOnline) {
                HStack {
                    Label("Markenprodukte online suchen", systemImage: "magnifyingglass")
                    if searching { Spacer(); ProgressView() }
                }
            }
            .disabled(searching)
            Button(action: estimateWithAI) {
                Label("Mit KI schätzen", systemImage: "sparkles")
            }
            .disabled(searching)
            if let searchMessage {
                Text(searchMessage).font(.footnote).foregroundStyle(.secondary)
            }
        } header: {
            Text("Nährwerte automatisch übernehmen")
        } footer: {
            Text("Tippe auf ein Getränk – Kalorien und Nährwerte werden für deine Portion ausgefüllt.")
        }
    }

    private func pick(name pickedTitle: String, per100 values: Nutrients, portion: Double?, alcoholic: Bool, source: String) {
        name = pickedTitle
        pickedName = pickedTitle.trimmingCharacters(in: .whitespaces)
        per100 = values
        valueSource = source
        if let portion, portion > 0 { servingMl = portion }
        countsAsFluid = !alcoholic
        symbol = Self.guessSymbol(for: pickedTitle, alcoholic: alcoholic)
        applyPer100()
    }

    /// Werte pro Portion aus den Werten pro 100 ml.
    private func applyPer100() {
        guard let per100, servingMl > 0 else { return }
        let portion = per100.scaled(by: servingMl / 100)
        kcal = (portion.kcal * 10).rounded() / 10
        protein = (portion.proteinGrams * 10).rounded() / 10
        carbs = (portion.carbsGrams * 10).rounded() / 10
        fat = (portion.fatGrams * 10).rounded() / 10
    }

    private func searchOnline() {
        let query = trimmedName
        searching = true
        searchMessage = nil
        Task {
            defer { searching = false }
            do {
                onlineResults = Array(try await lookup.search(query: query).prefix(6))
                if onlineResults.isEmpty { searchMessage = String(localized: "Keine Produkte mit vollständigen Nährwerten gefunden.") }
            } catch {
                searchMessage = error.localizedDescription
            }
        }
    }

    private func estimateWithAI() {
        let query = trimmedName
        searching = true
        searchMessage = nil
        Task {
            defer { searching = false }
            do {
                let estimate = try await ai.estimatePer100g(food: query)
                let (values, _) = SuggestionReview.sanitize(per100g: estimate.portion)
                pick(name: query, per100: values, portion: nil, alcoholic: false, source: String(localized: "KI-Schätzung – bitte prüfen"))
            } catch {
                searchMessage = error.localizedDescription
            }
        }
    }

    static func guessSymbol(for name: String, alcoholic: Bool) -> DrinkSymbol {
        let text = name.lowercased()
        if alcoholic { return .glass }
        if text.contains("wasser") || text.contains("water") { return .water }
        if ["kaffee", "coffee", "latte", "cappuccino", "espresso"].contains(where: { text.contains($0) }) { return .coffee }
        if text.contains("tee") || text.contains("tea") { return .tea }
        if ["saft", "juice", "schorle"].contains(where: { text.contains($0) }) { return .juice }
        if ["cola", "coke", "limo", "fanta", "sprite", "energy", "pepsi", "spezi"].contains(where: { text.contains($0) }) { return .can }
        return .bottle
    }

    private func numberRow(_ title: String, unit: String, value: Binding<Double>) -> some View {
        LabeledContent(LocalizedStringKey(title)) {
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
        guard let drink else { return }
        name = drink.name
        pickedName = drink.name
        servingMl = drink.servingMl
        kcal = drink.kcalPerServing
        protein = drink.proteinPerServing
        carbs = drink.carbsPerServing
        fat = drink.fatPerServing
        countsAsFluid = drink.countsAsFluid
        symbol = drink.symbol
    }

    private func save() {
        let target: TrackedDrink
        if let drink {
            target = drink
        } else {
            target = TrackedDrink(name: name, servingMl: servingMl, symbol: symbol, position: position)
            context.insert(target)
        }
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.servingMl = servingMl
        target.kcalPerServing = max(kcal, 0)
        target.proteinPerServing = max(protein, 0)
        target.carbsPerServing = max(carbs, 0)
        target.fatPerServing = max(fat, 0)
        target.countsAsFluid = countsAsFluid
        target.symbol = symbol
        // Nährwerte des versteckten Lebensmittels für künftige Einträge aktualisieren.
        if let item = target.foodItem {
            item.name = target.name
            item.per100g = target.nutrientsPerServing.scaled(by: 100 / max(target.servingMl, 1))
            item.servingGrams = target.servingMl
        }
        try? context.save()
        dismiss()
    }
}

#Preview {
    ScrollView {
        DrinkCounterCard(day: DayKey(.now, calendar: .current)).padding()
    }
    .modelContainer(PreviewData.container)
}
