import Charts
import MUKICore
import SwiftData
import SwiftUI

/// Zusammenfassung direkt nach dem Training.
struct WorkoutSummaryView: View {
    let session: WorkoutSession
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 56)).foregroundStyle(Theme.accent)
                        Text("Training gespeichert").font(.title2.weight(.bold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical)
                }
                Section {
                    LabeledContent("Dauer", value: Fmt.duration(session.duration))
                    LabeledContent("Sätze", value: "\(session.completedSets.count)")
                    LabeledContent("Bewegtes Gewicht", value: Fmt.weight(session.tonnage.rounded()))
                }
                Section {
                    TrackerLinkInfo(session: session)
                }
            }
            .navigationTitle(session.planName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Fertig", systemImage: "checkmark") { dismiss() }.labelStyle(.iconOnly) }
            }
        }
    }
}

/// Anzeige der Verknüpfung mit dem Workout des Fitness-Trackers.
struct TrackerLinkInfo: View {
    @Bindable var session: WorkoutSession
    @Environment(\.modelContext) private var context
    @Environment(\.healthService) private var health
    @State private var searching = false
    @State private var message: String?

    var body: some View {
        if session.linkedHKWorkoutUUID != nil {
            VStack(alignment: .leading, spacing: 6) {
                Label("Verknüpft mit \(session.linkedSourceName ?? AppSettings.tracker.displayName)", systemImage: "link")
                    .font(.subheadline.weight(.semibold))
                if let kcal = session.linkedKcal {
                    LabeledContent("Verbrauch (aktiv)", value: Fmt.kcal(kcal))
                }
                if let heartRate = session.linkedAverageHeartRate {
                    LabeledContent("Ø Puls", value: "\(Fmt.number(heartRate)) /min")
                }
            }
            .monospacedDigit()
            Button("Verknüpfung lösen", role: .destructive) {
                WorkoutHealthSync(context: context, health: health).unlink(session)
            }
        } else if session.exportedHKWorkoutUUID != nil {
            Label("Als Krafttraining in Apple Health gespeichert", systemImage: "heart.text.square")
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Label("Noch nicht mit \(AppSettings.tracker.displayName) verknüpft", systemImage: "link.badge.plus")
                    .font(.subheadline.weight(.semibold))
                Text(message ?? "Hast du das Training auf deinem Tracker aufgezeichnet? Die Daten kommen oft erst später in Apple Health an, wenn du \(AppSettings.tracker.companionApp) öffnest. MUKI verknüpft dann automatisch (Kalorien und Puls).")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Button {
                Task { await search() }
            } label: {
                if searching { ProgressView() } else { Text("Jetzt suchen") }
            }
            .disabled(searching)
        }
    }

    private func search() async {
        searching = true
        let decision = await WorkoutHealthSync(context: context, health: health).process(session)
        searching = false
        switch decision {
        case .link: message = nil
        case .export: message = "Kein Tracker-Training gefunden – MUKI hat das Krafttraining selbst in Apple Health gespeichert."
        case .wait, .nothing: message = "Noch kein passendes Training gefunden. Öffne \(AppSettings.tracker.companionApp) und versuch es dann noch einmal."
        }
    }
}

/// Details einer vergangenen Einheit.
struct SessionDetailView: View {
    @Bindable var session: WorkoutSession
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    var body: some View {
        List {
            Section {
                LabeledContent("Datum", value: Fmt.weekday(session.startedAt))
                LabeledContent("Zeit", value: "\(Fmt.time(session.startedAt)) – \(session.endedAt.map(Fmt.time) ?? "läuft")")
                LabeledContent("Dauer", value: Fmt.duration(session.duration))
                LabeledContent("Bewegtes Gewicht", value: Fmt.weight(session.tonnage.rounded()))
            }
            Section("Fitness-Tracker") { TrackerLinkInfo(session: session) }
            ForEach(session.exerciseBlocks) { block in
                Section {
                    ForEach(block.sets.filter(\.isCompleted)) { set in
                        HStack {
                            Text("Satz \(set.setIndex + 1)")
                            Spacer()
                            Text("\(Fmt.weight(set.weightKg)) × \(set.reps)").monospacedDigit()
                            if let rir = set.rir { Text("Reserve \(rir)").font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                } header: {
                    VStack(alignment: .leading) {
                        Text(block.name)
                        if let machine = block.machine { Text(machine.displayName).font(.caption2) }
                    }
                }
            }
            Section {
                Button("Training löschen", role: .destructive) { confirmDelete = true }
            }
        }
        .navigationTitle(session.planName)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Training löschen?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Löschen", role: .destructive) {
                context.delete(session)
                try? context.save()
                dismiss()
            }
        }
    }
}

/// Harte Sätze pro Muskelgruppe in dieser und der letzten Woche.
struct WeeklyVolumeView: View {
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt != nil }, sort: \WorkoutSession.startedAt, order: .reverse)
    private var sessions: [WorkoutSession]
    @State private var weekOffset = 0

    private var weekStart: Date {
        let start = TrainingVolume.weekStart(for: .now, calendar: .current)
        return Calendar.current.date(byAdding: .day, value: 7 * weekOffset, to: start) ?? start
    }

    private struct VolumeRow: Identifiable {
        let muscle: MuscleGroup
        let sets: Double
        var id: MuscleGroup { muscle }
    }

    private var volume: [VolumeRow] {
        let end = Calendar.current.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart
        let muscleSets: [MuscleSet] = sessions.flatMap { session in
            session.completedSets.compactMap { set -> MuscleSet? in
                guard let exercise = set.exercise else { return nil }
                return MuscleSet(
                    date: set.completedAt ?? session.startedAt, primary: exercise.primaryMuscle,
                    secondary: exercise.secondaryMuscles, weightKg: set.weightKg, reps: set.reps
                )
            }
        }
        let result = TrainingVolume.setsPerMuscle(muscleSets, from: weekStart, to: end)
        return MuscleGroup.allCases.compactMap { muscle in result[muscle].map { VolumeRow(muscle: muscle, sets: $0) } }
    }

    var body: some View {
        List {
            Section {
                Picker("Woche", selection: $weekOffset) {
                    Text("Diese Woche").tag(0)
                    Text("Letzte Woche").tag(-1)
                }
                .pickerStyle(.segmented)
            }
            if volume.isEmpty {
                ContentUnavailableView("Keine Sätze", systemImage: "chart.bar", description: Text("In dieser Woche wurde noch nichts gespeichert."))
            } else {
                Section {
                    Chart(volume) { row in
                        BarMark(x: .value("Sätze", row.sets), y: .value("Muskel", row.muscle.displayName))
                            .foregroundStyle(Theme.accent)
                            .annotation(position: .trailing) {
                                Text(Fmt.number(row.sets, decimals: row.sets.rounded() == row.sets ? 0 : 1)).font(.caption).monospacedDigit()
                            }
                    }
                    .frame(height: CGFloat(volume.count) * 34 + 20)
                    .accessibilityLabel("Sätze pro Muskelgruppe")
                } footer: {
                    Text("Gezählt werden erledigte Sätze: voll für den Hauptmuskel, halb für Hilfsmuskeln. Häufige Empfehlung für Muskelaufbau: etwa 10–20 Sätze pro Muskel und Woche.")
                }
            }
        }
        .navigationTitle("Wochenvolumen")
    }
}
