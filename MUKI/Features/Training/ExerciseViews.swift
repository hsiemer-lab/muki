import Charts
import MUKICore
import SwiftData
import SwiftUI

/// Übungsbibliothek: ansehen, eigene anlegen, Details mit Verlauf.
struct ExerciseLibraryView: View {
    @Query(filter: #Predicate<Exercise> { !$0.isArchived }, sort: \Exercise.name) private var exercises: [Exercise]
    @State private var search = ""
    @State private var creating = false

    var body: some View {
        List {
            ForEach(MuscleGroup.allCases, id: \.self) { muscle in
                let group = exercises.filter {
                    $0.primaryMuscle == muscle && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search))
                }
                if !group.isEmpty {
                    Section(muscle.displayName) {
                        ForEach(group) { exercise in
                            NavigationLink { ExerciseDetailView(exercise: exercise) } label: { ExerciseRow(exercise: exercise) }
                        }
                    }
                }
            }
        }
        .searchable(text: $search, prompt: "Übung suchen")
        .navigationTitle("Übungen")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Eigene Übung", systemImage: "plus") { creating = true }
            }
        }
        .sheet(isPresented: $creating) {
            NavigationStack { ExerciseEditor(exercise: nil) }
        }
    }
}

/// Eigene Übung anlegen oder bestehende anpassen.
struct ExerciseEditor: View {
    var exercise: Exercise?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var primary: MuscleGroup = .chest
    @State private var secondary: Set<MuscleGroup> = []
    @State private var region: BodyRegion = .upper
    @State private var equipment: Equipment = .machine
    @State private var customIncrement = false
    @State private var increment: Double = 2.5
    @State private var note = ""
    @State private var loaded = false

    var body: some View {
        Form {
            Section {
                TextField("Name, z. B. Brustpresse eng", text: $name)
                Picker("Womit?", selection: $equipment) {
                    ForEach(Equipment.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                Picker("Hauptmuskel", selection: $primary) {
                    ForEach(MuscleGroup.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                Picker("Körperbereich", selection: $region) {
                    ForEach(BodyRegion.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
            }
            Section {
                ForEach(MuscleGroup.allCases.filter { $0 != primary }, id: \.self) { muscle in
                    Toggle(muscle.displayName, isOn: Binding(
                        get: { secondary.contains(muscle) },
                        set: { if $0 { secondary.insert(muscle) } else { secondary.remove(muscle) } }
                    ))
                }
            } header: {
                Text("Hilfsmuskeln (optional)")
            } footer: {
                Text("Zählen im Wochenvolumen halb.")
            }
            Section {
                Toggle("Eigener Steigerungsschritt", isOn: $customIncrement)
                if customIncrement {
                    Stepper("\(Fmt.weight(increment))", value: $increment, in: 0.5...20, step: 0.5)
                }
            } footer: {
                Text("Standard: Oberkörper +2,5 kg, Unterkörper +5 kg – oder die kleinste Stufe des Geräts.")
            }
            Section("Notiz zur Ausführung") {
                TextField("Optional", text: $note, axis: .vertical)
            }
        }
        .navigationTitle(exercise == nil ? "Neue Übung" : "Übung bearbeiten")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Sichern", action: save).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        guard !loaded, let exercise else { loaded = true; return }
        loaded = true
        name = exercise.name
        primary = exercise.primaryMuscle
        secondary = Set(exercise.secondaryMuscles)
        region = exercise.region
        equipment = exercise.equipment
        customIncrement = exercise.incrementKg != nil
        increment = exercise.incrementKg ?? exercise.region.defaultIncrementKg
        note = exercise.note
    }

    private func save() {
        let target = exercise ?? Exercise(name: "", primary: primary, region: region, equipment: equipment, isCustom: true)
        if exercise == nil { context.insert(target) }
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.primaryMuscle = primary
        target.secondaryMuscles = MuscleGroup.allCases.filter { secondary.contains($0) && $0 != primary }
        target.region = region
        target.equipment = equipment
        target.incrementKg = customIncrement ? increment : nil
        target.note = note
        try? context.save()
        dismiss()
    }
}

/// Details einer Übung: Bestleistungen und Verlauf (geschätztes 1RM) je Gerät.
struct ExerciseDetailView: View {
    let exercise: Exercise
    @State private var machineID: UUID?
    @State private var editing = false

    /// Geräte, an denen diese Übung schon gemacht wurde (`nil` = ohne Gerät).
    private var machines: [Machine?] {
        var seen = Set<UUID?>()
        var result: [Machine?] = []
        for set in exercise.sets where set.session?.endedAt != nil {
            if seen.insert(set.machine?.id).inserted { result.append(set.machine) }
        }
        return result
    }

    private var machine: Machine? { machines.compactMap { $0 }.first { $0.id == machineID } }

    private var history: [ExercisePerformance] {
        TrainingHistory.performances(exercise: exercise, machine: machine)
    }

    var body: some View {
        List {
            if machines.count > 1 {
                Section {
                    Picker("Gerät", selection: $machineID) {
                        ForEach(Array(machines.enumerated()), id: \.offset) { _, machine in
                            Text(machine?.displayName ?? "Ohne Gerät").tag(machine?.id)
                        }
                    }
                } footer: {
                    Text("Werte verschiedener Geräte werden getrennt gezeigt, weil sie nicht vergleichbar sind.")
                }
            }
            if history.isEmpty {
                ContentUnavailableView("Noch kein Verlauf", systemImage: "chart.xyaxis.line", description: Text("Nach dem ersten Training mit dieser Übung siehst du hier deinen Fortschritt."))
            } else {
                Section("Bestleistungen") {
                    let records = PersonalRecords.compute(history)
                    if let best = records.bestEstimatedOneRepMax {
                        LabeledContent("Geschätztes Maximum (1 Wdh.)", value: Fmt.weight((best.value * 2).rounded() / 2))
                        Text("Aus \(Fmt.weight(best.weightKg)) × \(best.reps) am \(Fmt.date(best.date)), Formel nach Epley: Gewicht × (1 + Wdh. ÷ 30).")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if let heaviest = records.heaviestWeight {
                        LabeledContent("Schwerstes Gewicht", value: "\(Fmt.weight(heaviest.weightKg)) × \(heaviest.reps)")
                    }
                }
                Section("Verlauf") {
                    Chart(history, id: \.date) { session in
                        if let estimate = OneRepMax.best(of: session.sets) {
                            LineMark(x: .value("Datum", session.date), y: .value("1RM", estimate))
                                .foregroundStyle(Theme.accent)
                            PointMark(x: .value("Datum", session.date), y: .value("1RM", estimate))
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    .frame(height: 180)
                    .accessibilityLabel("Verlauf des geschätzten Maximums")
                    ForEach(history.reversed(), id: \.date) { session in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Fmt.date(session.date)).font(.subheadline.weight(.medium))
                            Text(session.completedSets.map { "\(Fmt.weight($0.weightKg)) × \($0.reps)" }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
            }
            if !exercise.note.isEmpty {
                Section("Notiz") { Text(exercise.note) }
            }
        }
        .navigationTitle(exercise.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { Button("Bearbeiten") { editing = true } }
        }
        .sheet(isPresented: $editing) {
            NavigationStack { ExerciseEditor(exercise: exercise) }
        }
        .onAppear {
            if machineID == nil { machineID = machines.first??.id }
        }
    }
}

#Preview {
    NavigationStack { ExerciseLibraryView() }
        .modelContainer(PreviewData.container)
}
