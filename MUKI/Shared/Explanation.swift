import SwiftUI

/// „So berechnet“: jede Kennzahl ist nachvollziehbar.
struct Explanation: Identifiable {
    struct Row: Identifiable {
        let id = UUID()
        let label: String
        let value: String
        var emphasized = false
    }

    let id = UUID()
    let title: String
    let summary: String
    var rows: [Row] = []
    var formula: String?
    var notes: [String] = []
    var source: String?
}

struct ExplanationSheet: View {
    let explanation: Explanation
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(explanation.summary)
                }
                if !explanation.rows.isEmpty {
                    Section("Werte") {
                        ForEach(explanation.rows) { row in
                            LabeledContent(row.label) {
                                Text(row.value)
                                    .monospacedDigit()
                                    .fontWeight(row.emphasized ? .semibold : .regular)
                                    .foregroundStyle(row.emphasized ? .primary : .secondary)
                            }
                        }
                    }
                }
                if let formula = explanation.formula {
                    Section("Formel") {
                        Text(formula)
                            .font(.callout.monospaced())
                    }
                }
                if !explanation.notes.isEmpty {
                    Section("Hinweise") {
                        ForEach(explanation.notes, id: \.self) { note in
                            Text(note).font(.callout)
                        }
                    }
                }
                if let source = explanation.source {
                    Section("Quelle") {
                        Text(source).font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(explanation.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig", systemImage: "checkmark") { dismiss() }.labelStyle(.iconOnly)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

#Preview {
    ExplanationSheet(explanation: Explanation(
        title: "Kalorienziel",
        summary: "Dein Tagesziel basiert auf dem geglätteten Tagesbedarf, damit es tagsüber nicht springt.",
        rows: [
            .init(label: "Tagesbedarf (TDEE)", value: "2.600 kcal"),
            .init(label: "Zielanpassung", value: "−400 kcal"),
            .init(label: "Kalorienziel", value: "2.200 kcal", emphasized: true),
        ],
        formula: "Ziel = TDEE + Zielanpassung",
        notes: ["Schätzung, bis genug eigene Daten vorliegen."],
        source: "Tracker über Apple Health"
    ))
}
