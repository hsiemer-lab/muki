import MUKICore
import SwiftData
import SwiftUI

/// Abhaken und Rückgängigmachen von Einnahmen; Supplements mit Nährwerten landen im Essen.
@MainActor
struct SupplementJournal {
    let context: ModelContext
    let health: any HealthService
    var calendar: Calendar = .current

    func isTaken(_ supplement: Supplement, on day: DayKey) -> Bool {
        !supplement.intakeRecords(on: day).isEmpty
    }

    func toggle(_ supplement: Supplement, on day: DayKey) {
        let existing = supplement.intakeRecords(on: day)
        if !existing.isEmpty {
            for intake in existing {
                if let entryID = intake.foodEntryID { removeFoodEntry(entryID) }
                if let stock = supplement.stockServings { supplement.stockServings = stock + intake.servings }
                context.delete(intake)
            }
            try? context.save()
            return
        }
        let date = Self.date(for: day, time: supplement.time, calendar: calendar)
        let intake = SupplementIntake(supplement: supplement, date: date, servings: 1, calendar: calendar)
        context.insert(intake)
        if let stock = supplement.stockServings { supplement.stockServings = max(0, stock - 1) }
        if let item = foodItem(for: supplement), let grams = supplement.servingGrams, grams > 0 {
            let entry = FoodJournal(context: context, health: health, calendar: calendar)
                .log(item: item, grams: grams, meal: supplement.time.meal, date: date, source: .supplement)
            intake.foodEntryID = entry.id
        }
        try? context.save()
    }

    /// Verstecktes Lebensmittel mit den Nährwerten einer Einnahme (pro 100 g umgerechnet).
    func foodItem(for supplement: Supplement) -> FoodItem? {
        guard let perServing = supplement.nutrientsPerServing, let grams = supplement.servingGrams, grams > 0 else { return nil }
        let per100g = perServing.scaled(by: 100 / grams)
        if let item = supplement.foodItem {
            item.name = supplement.name
            item.brand = supplement.brand
            item.per100g = per100g
            item.servingGrams = grams
            return item
        }
        let item = FoodItem(name: supplement.name, brand: supplement.brand, per100g: per100g, source: .supplement)
        item.servingGrams = grams
        context.insert(item)
        supplement.foodItem = item
        return item
    }

    private func removeFoodEntry(_ id: UUID) {
        var descriptor = FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        if let entry = try? context.fetch(descriptor).first {
            FoodJournal(context: context, health: health, calendar: calendar).delete(entry)
        }
    }

    /// Heute: jetzt. Anderer Tag: typische Uhrzeit der Einnahme.
    static func date(for day: DayKey, time: SupplementTime, calendar: Calendar) -> Date {
        if day == DayKey(.now, calendar: calendar) { return .now }
        let hour: Double = switch time {
        case .morning: 8
        case .noon: 12.5
        case .evening: 19
        case .beforeTraining, .afterTraining, .anytime: 15
        }
        return day.startDate(in: calendar).addingTimeInterval(hour * 3600)
    }
}

/// Supplements eines Tages abhaken.
struct SupplementCheckList: View {
    let day: DayKey
    @Environment(\.modelContext) private var context
    @Environment(\.healthService) private var health
    @Query(filter: #Predicate<Supplement> { !$0.isArchived }, sort: \Supplement.position) private var supplements: [Supplement]
    @Query private var sessions: [WorkoutSession]
    @State private var managing = false
    @State private var toggled = 0

    private var calendar: Calendar { .current }

    private var hasTraining: Bool {
        sessions.contains { DayKey($0.startedAt, calendar: calendar) == day }
    }

    private var due: [Supplement] {
        supplements.filter { $0.schedule.isDue(on: day, hasTraining: hasTraining, calendar: calendar) }
    }

    private var other: [Supplement] {
        supplements.filter { !$0.schedule.isDue(on: day, hasTraining: hasTraining, calendar: calendar) }
    }

    var body: some View {
        List {
            if supplements.isEmpty {
                ContentUnavailableView {
                    Label("Noch keine Supplements", systemImage: "pills")
                } description: {
                    Text("Leg deine Supplements einmal an (z. B. Vitamin D3, Magnesium, Proteinpulver) – danach reicht ein Tipp pro Tag.")
                } actions: {
                    Button("Supplement anlegen") { managing = true }.buttonStyle(.borderedProminent)
                }
            }
            if !due.isEmpty {
                Section("Heute dran") {
                    ForEach(due) { row($0) }
                }
            }
            if !other.isEmpty {
                Section("Bei Bedarf / andere Tage") {
                    ForEach(other) { row($0) }
                }
            }
        }
        .navigationTitle("Supplements")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Verwalten") { managing = true }
            }
        }
        .sheet(isPresented: $managing) {
            NavigationStack { SupplementListView() }
        }
        .sensoryFeedback(.success, trigger: toggled)
    }

    private func row(_ supplement: Supplement) -> some View {
        let journal = SupplementJournal(context: context, health: health)
        let taken = journal.isTaken(supplement, on: day)
        return Button {
            journal.toggle(supplement, on: day)
            toggled += 1
        } label: {
            HStack(spacing: 12) {
                Image(systemName: taken ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(taken ? Theme.accent : .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(supplement.displayName).foregroundStyle(.primary)
                    Text("\(supplement.servingText) · \(supplement.time.displayName)")
                        .font(.caption).foregroundStyle(.secondary)
                    if let nutrients = supplement.nutrientsPerServing {
                        Text("Zählt zum Essen: \(Fmt.kcal(nutrients.kcal)), \(Fmt.grams(nutrients.proteinGrams)) Eiweiß")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if let stock = supplement.stockServings, stock <= 7 {
                        Label("Noch \(Fmt.number(stock)) Einnahmen – Zeit nachzubestellen", systemImage: "shippingbox")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .accessibilityLabel("\(supplement.displayName), \(taken ? "genommen" : "nicht genommen")")
        .accessibilityHint(taken ? "Tippen zum Rückgängigmachen" : "Tippen zum Abhaken")
    }
}

/// Supplements pflegen: anlegen, ändern, sortieren, archivieren.
struct SupplementListView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Supplement.position) private var supplements: [Supplement]
    @State private var editing: Supplement?
    @State private var creating = false

    var body: some View {
        List {
            Section {
                ForEach(supplements.filter { !$0.isArchived }) { supplement in
                    Button { editing = supplement } label: { SupplementRow(supplement: supplement) }
                        .buttonStyle(.plain)
                }
                .onMove(perform: move)
                .onDelete { offsets in
                    let active = supplements.filter { !$0.isArchived }
                    for index in offsets { active[index].isArchived = true }
                    try? context.save()
                }
            } footer: {
                Text("Wischen zum Archivieren – bisherige Einnahmen bleiben erhalten. Inhaltsstoffe stehen auf der Packung oder in der Produktbeschreibung des Shops.")
            }
            let archived = supplements.filter(\.isArchived)
            if !archived.isEmpty {
                Section("Archiviert") {
                    ForEach(archived) { supplement in
                        HStack {
                            Text(supplement.displayName).foregroundStyle(.secondary)
                            Spacer()
                            Button("Zurückholen") {
                                supplement.isArchived = false
                                try? context.save()
                            }
                            .font(.caption)
                        }
                    }
                }
            }
        }
        .navigationTitle("Meine Supplements")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Fertig", systemImage: "checkmark") { dismiss() }.labelStyle(.iconOnly) }
            ToolbarItem(placement: .primaryAction) {
                Button("Neu", systemImage: "plus") { creating = true }
            }
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
        }
        .sheet(item: $editing) { supplement in
            NavigationStack { SupplementEditor(supplement: supplement) }
        }
        .sheet(isPresented: $creating) {
            NavigationStack { SupplementEditor(supplement: nil) }
        }
    }

    private func move(from source: IndexSet, to destination: Int) {
        var active = supplements.filter { !$0.isArchived }
        active.move(fromOffsets: source, toOffset: destination)
        for (index, supplement) in active.enumerated() { supplement.position = index }
        try? context.save()
    }
}

struct SupplementRow: View {
    let supplement: Supplement

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: supplement.form.systemImage)
                .frame(width: 28)
                .foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(supplement.displayName)
                Text("\(supplement.servingText) · \(supplement.scheduleKind.displayName) · \(supplement.time.displayName)")
                    .font(.caption).foregroundStyle(.secondary)
                if !supplement.ingredients.isEmpty {
                    Text(supplement.ingredients).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
        .contentShape(.rect)
    }
}

struct SupplementEditor: View {
    let supplement: Supplement?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var all: [Supplement]

    @State private var name = ""
    @State private var brand = ""
    @State private var form: SupplementForm = .capsule
    @State private var servingAmount: Double = 1
    @State private var servingUnit = ""
    @State private var ingredients = ""
    @State private var schedule: SupplementScheduleKind = .daily
    @State private var weekdays: Set<Int> = []
    @State private var time: SupplementTime = .morning
    @State private var countsAsFood = false
    @State private var servingGrams: Double?
    @State private var kcal: Double?
    @State private var protein: Double?
    @State private var carbs: Double?
    @State private var fat: Double?
    @State private var stock: Double?
    @State private var note = ""
    @State private var loaded = false

    private let weekdayNames = Calendar.current.shortWeekdaySymbols

    var body: some View {
        Form {
            Section {
                TextField("Name, z. B. Vitamin D3 + K2", text: $name)
                TextField("Marke / Shop, z. B. Fromed", text: $brand)
                Picker("Form", selection: $form) {
                    ForEach(SupplementForm.allCases) { Label($0.displayName, systemImage: $0.systemImage).tag($0) }
                }
            }
            Section("Pro Einnahme") {
                LabeledContent("Menge") {
                    HStack {
                        TextField("1", value: $servingAmount, format: .number.precision(.fractionLength(0...1)).locale(Fmt.locale))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 70)
                        TextField(form.displayName, text: $servingUnit)
                            .frame(maxWidth: 110)
                    }
                }
                TextField("Inhaltsstoffe, z. B. Vitamin D3 2000 IE, K2 100 µg", text: $ingredients, axis: .vertical)
                    .lineLimit(2...5)
            }
            Section("Wann") {
                Picker("Plan", selection: $schedule) {
                    ForEach(SupplementScheduleKind.allCases) { Text($0.displayName).tag($0) }
                }
                if schedule == .weekdays {
                    HStack {
                        ForEach(1...7, id: \.self) { day in
                            let selected = weekdays.contains(day)
                            Button(weekdayName(day)) {
                                if selected { weekdays.remove(day) } else { weekdays.insert(day) }
                            }
                            .buttonStyle(.bordered)
                            .tint(selected ? Theme.accent : .secondary)
                            .font(.caption)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                }
                Picker("Tageszeit", selection: $time) {
                    ForEach(SupplementTime.allCases) { Text($0.displayName).tag($0) }
                }
            }
            Section {
                Toggle("Zählt zum Essen", isOn: $countsAsFood)
                if countsAsFood {
                    numberRow("Portion", unit: "g", value: $servingGrams)
                    numberRow("Kalorien", unit: "kcal", value: $kcal)
                    numberRow("Eiweiß", unit: "g", value: $protein)
                    numberRow("Kohlenhydrate", unit: "g", value: $carbs)
                    numberRow("Fett", unit: "g", value: $fat)
                }
            } header: {
                Text("Nährwerte")
            } footer: {
                Text("Für Proteinpulver, Riegel oder Shakes: Werte pro Einnahme von der Packung. Beim Abhaken landen sie automatisch im Essen. Vitamine und Mineralstoffe zählen nicht.")
            }
            Section {
                numberRow("Vorrat", unit: "Einnahmen", value: $stock)
                TextField("Notiz", text: $note, axis: .vertical)
            } footer: {
                Text("Optional: MUKI zählt beim Abhaken herunter und erinnert, wenn noch eine Woche übrig ist.")
            }
        }
        .navigationTitle(supplement == nil ? "Neues Supplement" : "Supplement")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Sichern", action: save)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || (countsAsFood && (kcal == nil || (servingGrams ?? 0) <= 0)))
            }
        }
        .onAppear(perform: load)
    }

    /// Wochentag 1 = Montag … 7 = Sonntag; `shortWeekdaySymbols` beginnt mit Sonntag.
    private func weekdayName(_ day: Int) -> String {
        let index = day % 7
        return weekdayNames.indices.contains(index) ? String(weekdayNames[index].prefix(2)) : "\(day)"
    }

    private func numberRow(_ title: String, unit: String, value: Binding<Double?>) -> some View {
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
        guard let supplement else { return }
        name = supplement.name
        brand = supplement.brand ?? ""
        form = supplement.form
        servingAmount = supplement.servingAmount
        servingUnit = supplement.servingUnit
        ingredients = supplement.ingredients
        schedule = supplement.scheduleKind
        weekdays = Set(supplement.weekdays)
        time = supplement.time
        countsAsFood = supplement.countsAsFood
        servingGrams = supplement.servingGrams
        kcal = supplement.kcalPerServing
        protein = supplement.proteinPerServing
        carbs = supplement.carbsPerServing
        fat = supplement.fatPerServing
        stock = supplement.stockServings
        note = supplement.note
    }

    private func save() {
        let target: Supplement
        if let supplement {
            target = supplement
        } else {
            target = Supplement(name: name)
            target.position = (all.map(\.position).max() ?? -1) + 1
            context.insert(target)
        }
        target.name = name.trimmingCharacters(in: .whitespaces)
        let trimmedBrand = brand.trimmingCharacters(in: .whitespaces)
        target.brand = trimmedBrand.isEmpty ? nil : trimmedBrand
        target.form = form
        target.servingAmount = max(servingAmount, 0)
        target.servingUnit = servingUnit.trimmingCharacters(in: .whitespaces)
        target.ingredients = ingredients.trimmingCharacters(in: .whitespacesAndNewlines)
        target.scheduleKind = schedule
        target.weekdays = weekdays.sorted()
        target.time = time
        target.countsAsFood = countsAsFood
        target.servingGrams = servingGrams
        target.kcalPerServing = kcal
        target.proteinPerServing = protein
        target.carbsPerServing = carbs
        target.fatPerServing = fat
        target.stockServings = stock
        target.note = note
        try? context.save()
        dismiss()
    }
}

#Preview {
    NavigationStack {
        SupplementCheckList(day: DayKey(.now, calendar: .current))
    }
    .modelContainer(PreviewData.container)
}
