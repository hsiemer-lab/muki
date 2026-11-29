import MUKICore
import SwiftData
import SwiftUI

/// Training-Tab: nächstes Training groß mit „Starten“, Woche, Verlauf, Verwaltung.
struct TrainingView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<WorkoutPlan> { !$0.isArchived }, sort: \WorkoutPlan.position) private var plans: [WorkoutPlan]
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @State private var activeSession: WorkoutSession?
    @State private var chosenPlanID: UUID?
    @AppStorage(AppSettings.sportsKey) private var sportsRaw = ""

    private var running: WorkoutSession? { sessions.first { $0.isRunning } }
    private var finished: [WorkoutSession] { sessions.filter { !$0.isRunning } }

    private var nextPlan: WorkoutPlan? {
        if let chosenPlanID, let plan = plans.first(where: { $0.id == chosenPlanID }) { return plan }
        let last = finished.first { $0.plan != nil }?.plan?.id
        let next = PlanRotation.next(orderedPlans: plans.map(\.id), lastCompleted: last)
        return plans.first { $0.id == next }
    }

    var body: some View {
        NavigationStack {
            List {
                Section { startCard }
                Section {
                    NavigationLink { SportProgramsView() } label: { sportSummary }
                } header: {
                    Text("Mein Sport")
                }
                Section {
                    NavigationLink { WeeklyVolumeView() } label: { weekSummary }
                } header: {
                    Text("Diese Woche")
                }
                Section("Verlauf") {
                    if finished.isEmpty {
                        Text("Noch kein Training gespeichert.").foregroundStyle(.secondary)
                    }
                    ForEach(finished.prefix(15)) { session in
                        NavigationLink { SessionDetailView(session: session) } label: { SessionRow(session: session) }
                    }
                }
                Section("Verwalten") {
                    NavigationLink { PlanListView() } label: { Label("Trainingspläne", systemImage: "list.bullet.rectangle") }
                    NavigationLink { ExerciseLibraryView() } label: { Label("Übungen", systemImage: "figure.strengthtraining.traditional") }
                    NavigationLink { MachineListView() } label: { Label("Geräte im Studio", systemImage: "gearshape.2") }
                }
            }
            .navigationTitle("Training")
            .fullScreenCover(item: $activeSession) { session in
                LiveWorkoutView(session: session)
            }
        }
    }

    private var sportSummary: some View {
        let selected = AppSettings.parseSports(sportsRaw)
        let sports = Sport.allCases.filter { selected.contains($0) }
        return HStack(spacing: 12) {
            Image(systemName: sports.first?.systemImage ?? "sportscourt")
                .font(.title2)
                .foregroundStyle(Theme.accent)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(sports.isEmpty ? String(localized: "Sportart wählen") : sports.map(\.title).joined(separator: ", "))
                    .font(.headline)
                Text(sports.isEmpty
                    ? String(localized: "z. B. Golf oder Basketball – MUKI schlägt dir passende Kraftpläne nach Studienlage vor.")
                    : String(localized: "Passende Kraft- und Athletikpläne ansehen"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var startCard: some View {
        if let running {
            VStack(alignment: .leading, spacing: 12) {
                Label("Training läuft", systemImage: "timer").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
                Text(running.planName).font(.title2.weight(.bold))
                Text("\(running.completedSets.count) von \(running.sets.count) Sätzen erledigt")
                    .foregroundStyle(.secondary)
                bigButton("Fortsetzen") { activeSession = running }
            }
            .padding(.vertical, 8)
        } else if let plan = nextPlan {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Als Nächstes").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    if plans.count > 1 {
                        Menu("Anderer Plan") {
                            ForEach(plans) { option in
                                Button(option.name) { chosenPlanID = option.id }
                            }
                        }
                        .font(.subheadline)
                    }
                }
                Text(plan.name).font(.title.weight(.bold))
                Text(plan.sortedExercises.compactMap { $0.exercise?.name }.joined(separator: " · "))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                bigButton("Starten") { start(plan) }
                Button("Freies Training ohne Plan") { start(nil) }.font(.subheadline)
            }
            .padding(.vertical, 8)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                Text("Noch kein Trainingsplan").font(.headline)
                NavigationLink("Plan anlegen") { PlanListView() }
                Button("Freies Training starten") { start(nil) }
            }
        }
    }

    private func bigButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.title3.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 8)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }

    private var weekSummary: some View {
        let start = TrainingVolume.weekStart(for: .now, calendar: .current)
        let thisWeek = finished.filter { $0.startedAt >= start }
        let sets = thisWeek.reduce(0) { $0 + $1.completedSets.count }
        return HStack {
            BigValue(value: "\(thisWeek.count)", caption: thisWeek.count == 1 ? "Training" : "Trainings")
            Spacer()
            BigValue(value: "\(sets)", caption: "Sätze")
            Spacer()
            Image(systemName: "chart.bar").foregroundStyle(.secondary)
        }
    }

    private func start(_ plan: WorkoutPlan?) {
        chosenPlanID = nil
        activeSession = WorkoutStarter.start(plan: plan, in: context)
    }
}

struct SessionRow: View {
    let session: WorkoutSession

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(session.planName)
            HStack(spacing: 6) {
                Text(Fmt.date(session.startedAt))
                Text("·")
                Text(Fmt.duration(session.duration))
                Text("·")
                Text("\(session.completedSets.count) Sätze")
                if let kcal = session.linkedKcal {
                    Text("·")
                    Text(Fmt.kcal(kcal))
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }
    }
}

#Preview {
    TrainingView()
        .modelContainer(PreviewData.container)
}
