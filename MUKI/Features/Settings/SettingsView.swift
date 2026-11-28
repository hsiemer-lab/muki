import MUKICore
import SwiftData
import SwiftUI

/// Phase 1: Profil & Ziele ansehen und bearbeiten. Weitere Einstellungen folgen in späteren Phasen.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.healthService) private var health
    @Query(sort: \ProfileRecord.createdAt) private var records: [ProfileRecord]
    @State private var editing = false

    private var record: ProfileRecord? { records.first }

    var body: some View {
        NavigationStack {
            List {
                if let profile = record?.profile {
                    Section("Ziel") {
                        LabeledContent("Modus", value: profile.mode.displayName)
                        LabeledContent("Tempo", value: profile.tempo.displayName)
                        if let weight = profile.targetWeightKg {
                            LabeledContent("Zielgewicht", value: Fmt.kg(weight))
                        }
                        if let fat = profile.targetBodyFatFraction {
                            LabeledContent("Ziel-Körperfett", value: Fmt.percent(fraction: fat))
                        }
                    }
                    Section("Profil") {
                        LabeledContent("Geschlecht", value: profile.sex.displayName)
                        LabeledContent("Größe", value: "\(Fmt.number(profile.heightCm)) cm")
                        LabeledContent("Geburtsjahr", value: String(profile.birthYear))
                        LabeledContent("Trainingstage/Woche", value: "\(profile.trainingDaysPerWeek)")
                        LabeledContent(
                            "Eiweiß",
                            value: "\(Fmt.number(profile.protein.gramsPerKg, decimals: 1)) g/kg \(profile.protein.basis.displayName)"
                        )
                    }
                    Section {
                        Button("Profil & Ziele bearbeiten") { editing = true }
                    }
                }
                Section("Apple Health") {
                    Button("Zugriff erneut anfragen") {
                        Task { try? await health.requestAuthorization() }
                    }
                }
                Section {
                    Text("MUKI ersetzt keine ärztliche oder ernährungsmedizinische Beratung.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fertig") { dismiss() } }
            }
            .fullScreenCover(isPresented: $editing) {
                OnboardingView(
                    existing: record?.profile,
                    health: health,
                    onFinish: { profile in
                        record?.update(from: profile)
                        try? context.save()
                        editing = false
                    },
                    onCancel: { editing = false }
                )
            }
        }
    }
}

#Preview {
    SettingsView()
        .modelContainer(PreviewData.container)
}
