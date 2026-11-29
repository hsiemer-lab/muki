import MUKICore
import SwiftData
import SwiftUI

/// Übung wählen, danach (bei Geräte-/Kabelübungen) das konkrete Gerät.
struct ExercisePickerView: View {
    let onPick: (Exercise, Machine?) -> Void

    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Exercise> { !$0.isArchived }, sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""
    @State private var creating = false

    private var filtered: [Exercise] {
        let query = search.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return exercises }
        return exercises.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { creating = true } label: { Label("Eigene Übung anlegen", systemImage: "plus") }
                }
                ForEach(MuscleGroup.allCases, id: \.self) { muscle in
                    let group = filtered.filter { $0.primaryMuscle == muscle }
                    if !group.isEmpty {
                        Section(muscle.displayName) {
                            ForEach(group) { exercise in
                                if exercise.usesMachine {
                                    NavigationLink {
                                        MachineChoiceView(exercise: exercise) { machine in onPick(exercise, machine) }
                                    } label: {
                                        ExerciseRow(exercise: exercise)
                                    }
                                } else {
                                    Button { onPick(exercise, nil) } label: { ExerciseRow(exercise: exercise) }
                                        .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: "Übung suchen")
            .navigationTitle("Übung wählen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
            }
            .sheet(isPresented: $creating) {
                NavigationStack { ExerciseEditor(exercise: nil) }
            }
        }
    }
}

struct ExerciseRow: View {
    let exercise: Exercise

    var body: some View {
        HStack {
            Image(systemName: exercise.equipment.systemImage)
                .foregroundStyle(.secondary)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name)
                Text(exercise.equipment.displayName).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .contentShape(.rect)
    }
}

/// Gerät für eine Übung wählen. Verlauf und Steigerung gelten je Gerät.
struct MachineChoiceView: View {
    let exercise: Exercise
    let onPick: (Machine?) -> Void

    @Query(filter: #Predicate<Machine> { !$0.isArchived }, sort: \Machine.name) private var machines: [Machine]
    @State private var creating = false
    @State private var showAll = false

    private var compatibleKinds: Set<MachineKind> {
        switch exercise.equipment {
        case .cable: [.cable]
        case .machine: [.selectorized, .plateLoaded, .other]
        case .barbell: [.smith, .other]
        default: Set(MachineKind.allCases)
        }
    }

    private var shown: [Machine] {
        showAll ? machines : machines.filter { compatibleKinds.contains($0.kind) }
    }

    var body: some View {
        List {
            Section {
                Button { onPick(nil) } label: {
                    Label("Ohne bestimmtes Gerät", systemImage: "circle.dashed")
                }
            } footer: {
                Text("Tipp: Wähle das Gerät, an dem du trainierst. Gewichte verschiedener Geräte sind nicht vergleichbar – MUKI merkt sich Verlauf und Steigerung deshalb je Gerät.")
            }
            Section("Meine Geräte") {
                if shown.isEmpty {
                    Text("Noch kein passendes Gerät angelegt.").foregroundStyle(.secondary)
                }
                ForEach(shown) { machine in
                    Button { onPick(machine) } label: { MachineRow(machine: machine) }
                        .buttonStyle(.plain)
                }
                Button { creating = true } label: { Label("Neues Gerät anlegen", systemImage: "plus") }
                if machines.count != shown.count || showAll {
                    Toggle("Alle Geräte zeigen", isOn: $showAll)
                }
            }
        }
        .navigationTitle(exercise.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $creating) {
            NavigationStack {
                MachineEditor(machine: nil, suggestedKind: suggestedKind) { machine in
                    creating = false
                    onPick(machine)
                }
            }
        }
    }

    private var suggestedKind: MachineKind {
        switch exercise.equipment {
        case .cable: .cable
        case .barbell: .smith
        default: .selectorized
        }
    }
}

struct MachineRow: View {
    let machine: Machine

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(machine.name.isEmpty ? machine.kind.displayName : machine.name)
            HStack(spacing: 4) {
                Text(machine.manufacturerName)
                Text("·")
                Text(machine.kind.displayName)
                if machine.kind.supportsRatio && machine.ratio > 1 {
                    Text("· \(Fmt.number(machine.ratio)):1")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .contentShape(.rect)
    }
}

/// Einstellungen einer Übung an einem Gerät (Sitzhöhe, Polster …).
struct MachineSetupEditor: View {
    let exercise: Exercise
    let machine: Machine

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var settings = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("z. B. Sitz 4, Rückenlehne 2, Griff mittel", text: $settings, axis: .vertical)
                        .lineLimit(2...5)
                } header: {
                    Text("\(exercise.name) an \(machine.displayName)")
                } footer: {
                    Text("Wird beim nächsten Training an diesem Gerät angezeigt, damit du nicht neu suchen musst.")
                }
            }
            .navigationTitle("Geräte-Einstellung")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        let text = settings.trimmingCharacters(in: .whitespacesAndNewlines)
                        if let setup = exercise.setup(on: machine) {
                            setup.settings = text
                            setup.updatedAt = .now
                        } else if !text.isEmpty {
                            context.insert(MachineSetup(machine: machine, exercise: exercise, settings: text))
                        }
                        try? context.save()
                        dismiss()
                    }
                }
            }
            .onAppear { settings = exercise.setup(on: machine)?.settings ?? "" }
        }
        .presentationDetents([.medium])
    }
}

#Preview {
    ExercisePickerView { _, _ in }
        .modelContainer(PreviewData.container)
}
