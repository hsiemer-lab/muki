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
    @Query(sort: \CardioSession.startedAt, order: .reverse) private var cardioSessions: [CardioSession]
    @State private var showsCardioStart = false
    @State private var showsCardioLive = false
    @State private var recorder = CardioRecorder.shared
    @State private var deloadRefresh = 0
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
                deloadSection
                Section {
                    cardioCard
                } header: {
                    Text("Ausdauer")
                }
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
                    if history.isEmpty {
                        Text("Noch kein Training gespeichert.").foregroundStyle(.secondary)
                    }
                    ForEach(history.prefix(20)) { item in
                        switch item {
                        case .strength(let session):
                            NavigationLink { SessionDetailView(session: session) } label: { SessionRow(session: session) }
                        case .cardio(let session):
                            NavigationLink { CardioDetailView(session: session) } label: { CardioRow(session: session) }
                        }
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
            .sheet(isPresented: $showsCardioStart) {
                CardioStartSheet { showsCardioLive = true }
            }
            .fullScreenCover(isPresented: $showsCardioLive) { CardioLiveView() }
            .onChange(of: recorder.requestsLiveView, initial: true) { _, requested in
                guard requested else { return }
                recorder.requestsLiveView = false
                showsCardioLive = true
            }
            .task {
                // Nach einem Neustart: laufende Ausdauer-Einheit wieder aufnehmen.
                if !recorder.isRecording, let running = cardioSessions.first(where: \.isRunning) {
                    recorder.resume(running)
                }
            }
        }
    }

    // MARK: - Leichtere Woche

    @ViewBuilder
    private var deloadSection: some View {
        let _ = deloadRefresh
        if DeloadSettings.isActive() {
            Section {
                Label("Leichtere Woche: gleiche Gewichte, etwa 40 % weniger Sätze. Nächste Woche geht's normal weiter.", systemImage: "leaf")
                    .foregroundStyle(Theme.accent)
                Button("Doch normal trainieren") {
                    DeloadSettings.stop()
                    deloadRefresh += 1
                }
            }
        } else if running == nil, let reason = DeloadSettings.advice(sessions: sessions, plan: nextPlan) {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Zeit für eine leichtere Woche?", systemImage: "leaf").font(.headline)
                    Text(Self.deloadText(reason)).font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button("Ja, diese Woche") {
                            DeloadSettings.start()
                            deloadRefresh += 1
                        }
                        .buttonStyle(.borderedProminent)
                        Button("Nicht jetzt") {
                            DeloadSettings.snooze()
                            deloadRefresh += 1
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.vertical, 4)
            } footer: {
                Text("Kurze Entlastung (gleiche Gewichte, weniger Sätze) hilft vielen, danach wieder zuzulegen. Abschaltbar in den Einstellungen.")
            }
        }
    }

    static func deloadText(_ reason: DeloadAdvisor.Reason) -> String {
        switch reason {
        case .longBlock(let weeks):
            String(localized: "Du trainierst seit \(weeks) Wochen am Stück richtig fleißig. Eine Woche mit weniger Sätzen gibt Muskeln, Sehnen und Kopf Zeit aufzuholen.")
        case .stalls(let count):
            String(localized: "Bei \(count) Übungen geht es gerade nicht weiter. Oft hilft eine leichtere Woche – danach klappt die nächste Steigerung leichter.")
        }
    }

    // MARK: - Ausdauer

    enum HistoryItem: Identifiable {
        case strength(WorkoutSession)
        case cardio(CardioSession)

        var id: UUID {
            switch self {
            case .strength(let session): session.id
            case .cardio(let session): session.id
            }
        }

        var date: Date {
            switch self {
            case .strength(let session): session.startedAt
            case .cardio(let session): session.startedAt
            }
        }
    }

    /// Kraft und Ausdauer gemeinsam, neueste zuerst.
    private var history: [HistoryItem] {
        (finished.map(HistoryItem.strength) + cardioSessions.filter { !$0.isRunning }.map(HistoryItem.cardio))
            .sorted { $0.date > $1.date }
    }

    @ViewBuilder
    private var cardioCard: some View {
        if let session = recorder.session {
            Button { showsCardioLive = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: session.activity.systemImage)
                        .font(.title2)
                        .foregroundStyle(Theme.accent)
                        .symbolEffect(.pulse, isActive: !recorder.isPaused)
                        .frame(width: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(session.activity.title) läuft").font(.headline)
                        TimelineView(.periodic(from: .now, by: 1)) { timeline in
                            Text(CardioFormat.time(recorder.movingTime(at: timeline.date)))
                                .monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
            }
            .buttonStyle(.plain)
        } else {
            Button { showsCardioStart = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "figure.run")
                        .font(.title2)
                        .foregroundStyle(Theme.accent)
                        .frame(width: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Aktivität starten").font(.headline)
                        Text("Laufen, Rad, Crosstrainer … – draußen auf Wunsch mit Strecke")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "play.circle.fill").font(.title).foregroundStyle(Theme.accent)
                }
            }
            .buttonStyle(.plain)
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
