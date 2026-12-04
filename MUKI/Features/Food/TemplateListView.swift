import MUKICore
import SwiftData
import SwiftUI

/// Eigene Mahlzeiten: mit einem Tipp eintragen, umbenennen, löschen.
struct TemplateListView: View {
    let meal: MealType
    let date: Date
    let onApplied: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.healthService) private var health
    @Query(sort: \MealTemplate.name) private var templates: [MealTemplate]
    @State private var renaming: MealTemplate?
    @State private var newName = ""
    @State private var applied = 0

    var body: some View {
        List {
            if templates.isEmpty {
                ContentUnavailableView(
                    "Noch keine eigenen Mahlzeiten",
                    systemImage: "square.stack",
                    description: Text("Im Tagebuch beim Mahlzeit-Titel auf ⋯ tippen und „Als eigene Mahlzeit speichern“ wählen.")
                )
            }
            ForEach(templates) { template in
                Button {
                    FoodJournal(context: context, health: health).apply(template, meal: meal, date: date)
                    applied += 1
                    onApplied()
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(template.name).font(.headline)
                            Spacer()
                            Text(Fmt.kcal(template.nutrients.kcal)).monospacedDigit()
                        }
                        Text(template.sortedItems.compactMap { part in
                            part.item.map { "\($0.name) \(Fmt.grams(part.grams))" }
                        }.joined(separator: ", "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint("Trägt alle Lebensmittel als \(meal.displayName) ein")
                .swipeActions {
                    Button("Löschen", systemImage: "trash", role: .destructive) {
                        context.delete(template)
                        try? context.save()
                    }
                    Button("Umbenennen", systemImage: "pencil") {
                        newName = template.name
                        renaming = template
                    }
                }
            }
        }
        .navigationTitle("Eigene Mahlzeiten")
        .sensoryFeedback(.success, trigger: applied)
        .alert("Umbenennen", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Sichern") {
                let name = newName.trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { renaming?.name = name }
                try? context.save()
            }
            Button("Abbrechen", role: .cancel) {}
        }
    }
}

#Preview {
    NavigationStack {
        TemplateListView(meal: .breakfast, date: .now) {}
    }
    .modelContainer(PreviewData.container)
}
