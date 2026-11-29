import MUKICore
import SwiftData
import SwiftUI

/// Trainingspläne verwalten. Die Reihenfolge bestimmt die Rotation (A → B → A …).
struct PlanListView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<WorkoutPlan> { !$0.isArchived }, sort: \WorkoutPlan.position) private var plans: [WorkoutPlan]
    @State private var newPlanName = ""
    @State private var askingName = false

    var body: some View {
        List {
            Section {
                ForEach(plans) { plan in
                    NavigationLink { PlanEditorView(plan: plan) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(plan.name)
                            Text("\(plan.exercises.count) Übungen").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .onMove { from, to in
                    var ordered = plans
                    ordered.move(fromOffsets: from, toOffset: to)
                    for (index, plan) in ordered.enumerated() { plan.position = index }
                    try? context.save()
                }
                .onDelete { offsets in
                    for index in offsets { plans[index].isArchived = true }
                    try? context.save()
                }
            } footer: {
                Text("MUKI schlägt die Pläne der Reihe nach vor. Zum Umsortieren auf „Bearbeiten“ tippen und ziehen.")
            }
        }
        .navigationTitle("Pläne")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Neuer Plan", systemImage: "plus") { askingName = true }
            }
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
        }
        .alert("Neuer Plan", isPresented: $askingName) {
            TextField("z. B. Oberkörper", text: $newPlanName)
            Button("Anlegen") {
                let name = newPlanName.trimmingCharacters(in: .whitespaces)
                context.insert(WorkoutPlan(name: name.isEmpty ? "Neuer Plan" : name, position: (plans.map(\.position).max() ?? -1) + 1))
                try? context.save()
                newPlanName = ""
            }
            Button("Abbrechen", role: .cancel) { newPlanName = "" }
        }
    }
}

/// Plan bearbeiten: Übungen hinzufügen, per Ziehen sortieren, Sätze/Wdh./Pause, Supersatz.
struct PlanEditorView: View {
    @Bindable var plan: WorkoutPlan
    @Environment(\.modelContext) private var context
    @State private var adding = false

    private var items: [PlannedExercise] { plan.sortedExercises }

    var body: some View {
        List {
            Section {
                TextField("Name", text: $plan.name)
            }
            Section {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, planned in
                    PlannedExerciseRow(
                        planned: planned,
                        canLinkNext: index < items.count - 1,
                        isLinkedToNext: index < items.count - 1 && planned.supersetGroup != nil
                            && planned.supersetGroup == items[index + 1].supersetGroup,
                        onToggleSuperset: { toggleSuperset(at: index) }
                    )
                }
                .onMove(perform: move)
                .onDelete(perform: delete)
                Button { adding = true } label: { Label("Übung hinzufügen", systemImage: "plus") }
            } header: {
                Text("Übungen")
            } footer: {
                Text("Zum Umsortieren auf „Bearbeiten“ tippen und an den drei Strichen ziehen. „Supersatz“ verbindet eine Übung mit der nächsten: abwechselnd je ein Satz, Pause erst nach beiden.")
            }
        }
        .navigationTitle(plan.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
        .sheet(isPresented: $adding) {
            ExercisePickerView { exercise, machine in
                let planned = PlannedExercise(
                    exercise: exercise, machine: machine, position: (items.map(\.position).max() ?? -1) + 1,
                    restSeconds: AppSettings.defaultRestSeconds
                )
                planned.plan = plan
                context.insert(planned)
                try? context.save()
                adding = false
            }
        }
        .onDisappear { try? context.save() }
    }

    private func move(from: IndexSet, to: Int) {
        var ordered = items
        ordered.move(fromOffsets: from, toOffset: to)
        for (index, planned) in ordered.enumerated() { planned.position = index }
        try? context.save()
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets { context.delete(items[index]) }
        try? context.save()
    }

    /// Verbindet Übung `index` mit der nächsten zu einem Supersatz bzw. löst die Verbindung.
    private func toggleSuperset(at index: Int) {
        guard index < items.count - 1 else { return }
        let current = items[index]
        let next = items[index + 1]
        if let group = current.supersetGroup, group == next.supersetGroup {
            next.supersetGroup = nil
            // Bleibt die aktuelle Übung allein in ihrer Gruppe, Gruppe auflösen.
            if index == 0 || items[index - 1].supersetGroup != group { current.supersetGroup = nil }
        } else {
            let group = current.supersetGroup ?? ((items.compactMap(\.supersetGroup).max() ?? 0) + 1)
            current.supersetGroup = group
            next.supersetGroup = group
        }
        try? context.save()
    }
}

private struct PlannedExerciseRow: View {
    @Bindable var planned: PlannedExercise
    let canLinkNext: Bool
    let isLinkedToNext: Bool
    let onToggleSuperset: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(planned.exercise?.name ?? "Übung gelöscht").font(.headline)
            if let machine = planned.machine {
                Text(machine.displayName).font(.caption).foregroundStyle(.secondary)
            }
            Stepper("\(planned.targetSets) Sätze", value: $planned.targetSets, in: 1...10)
            Stepper("Wdh. von \(planned.repMin)", value: Binding(
                get: { planned.repMin }, set: { planned.repMin = min($0, planned.repMax) }
            ), in: 1...50)
            Stepper("Wdh. bis \(planned.repMax)", value: Binding(
                get: { planned.repMax }, set: { planned.repMax = max($0, planned.repMin) }
            ), in: 1...50)
            Stepper("Pause \(Fmt.clock(Double(planned.restSeconds)))", value: $planned.restSeconds, in: 15...600, step: 15)
            if canLinkNext {
                Button(action: onToggleSuperset) {
                    Label(isLinkedToNext ? "Supersatz mit nächster Übung lösen" : "Supersatz mit nächster Übung",
                          systemImage: isLinkedToNext ? "link.badge.plus" : "link")
                }
                .font(.subheadline)
                .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    NavigationStack { PlanListView() }
        .modelContainer(PreviewData.container)
}
