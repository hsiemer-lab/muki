import MUKICore
import SwiftData
import SwiftUI

/// Live-Training: Sätze abhaken, Gewicht/Wdh. anpassen, Pausen-Timer.
/// Jede Änderung wird sofort gespeichert – auch wenn die App abstürzt oder beendet wird.
struct LiveWorkoutView: View {
    @Bindable var session: WorkoutSession

    @Environment(\.modelContext) private var context
    @Environment(\.healthService) private var health
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppSettings.Key.showRIR) private var showRIR = false
    @State private var confirmFinish = false
    @State private var confirmDiscard = false
    @State private var addingExercise = false
    @State private var completedCount = 0
    @State private var restFinishedCount = 0
    @State private var restAlarm: Task<Void, Never>?
    @State private var recordMessage: String?
    @State private var summary: WorkoutSession?
    @State private var setupEditing: ExerciseBlock?

    private var blocks: [ExerciseBlock] { session.exerciseBlocks }

    /// Nächster offener Satz (Supersätze abwechselnd).
    private var nextSetID: UUID? {
        let slots = blocks.map { PlannedSlot(sets: $0.sets.count, supersetGroup: $0.supersetGroup) }
        for step in WorkoutSequencer.steps(slots) {
            let set = blocks[step.exerciseIndex].sets[step.setIndex]
            if !set.isCompleted { return set.id }
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: Theme.spacing) {
                        if blocks.isEmpty {
                            ContentUnavailableView("Noch keine Übung", systemImage: "dumbbell", description: Text("Tippe unten auf „Übung hinzufügen“."))
                        }
                        ForEach(Array(blocks.enumerated()), id: \.element.id) { index, block in
                            ExerciseCard(
                                block: block,
                                supersetPartner: supersetPartner(of: index),
                                nextSetID: nextSetID,
                                showRIR: showRIR,
                                session: session,
                                onComplete: { set in complete(set, in: block, index: index) },
                                onEditSetup: { setupEditing = block }
                            )
                            .id(block.id)
                        }
                        Button {
                            addingExercise = true
                        } label: {
                            Label("Übung hinzufügen", systemImage: "plus").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    }
                    .padding()
                    .padding(.bottom, 120)
                }
                .onChange(of: nextSetID) { _, id in
                    guard let id, let block = blocks.first(where: { $0.sets.contains { $0.id == id } }) else { return }
                    withAnimation { proxy.scrollTo(block.id, anchor: .top) }
                }
            }
            .safeAreaInset(edge: .bottom) {
                RestTimerBar(session: session, onSkip: stopRest, onAdjust: {
                guard let timer = session.restTimer, let started = session.restStartedAt else { return }
                RestTimerActivity.update(endsAt: started.addingTimeInterval(timer.duration), startedAt: started, nextUp: nextUpText)
                scheduleRestAlarm()
            })
            }
            .overlay(alignment: .top) {
                if let recordMessage {
                    Label(recordMessage, systemImage: "trophy.fill")
                        .font(.headline)
                        .padding(12)
                        .background(.thinMaterial, in: .capsule)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .padding(.top, 8)
                }
            }
            .navigationTitle(session.planName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button("Minimieren", systemImage: "chevron.down") { dismiss() }
                        Button("Training verwerfen", systemImage: "trash", role: .destructive) { confirmDiscard = true }
                    } label: {
                        Image(systemName: "ellipsis.circle").accessibilityLabel("Mehr")
                    }
                }
                ToolbarItem(placement: .principal) {
                    TimelineView(.periodic(from: session.startedAt, by: 1)) { context in
                        VStack(spacing: 0) {
                            Text(session.planName).font(.headline)
                            Text(Fmt.clock(context.date.timeIntervalSince(session.startedAt)))
                                .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Beenden") { confirmFinish = true }
                }
            }
            .confirmationDialog("Training beenden?", isPresented: $confirmFinish, titleVisibility: .visible) {
                Button("Beenden und speichern") { finish() }
            } message: {
                let open = session.sets.filter { !$0.isCompleted }.count
                Text(open > 0 ? "\(open) nicht abgehakte Sätze werden nicht gespeichert." : "Gut gemacht!")
            }
            .confirmationDialog("Training verwerfen?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Verwerfen", role: .destructive) {
                    context.delete(session)
                    try? context.save()
                    dismiss()
                }
            } message: {
                Text("Alle Sätze dieses Trainings werden gelöscht.")
            }
            .sheet(isPresented: $addingExercise) {
                ExercisePickerView { exercise, machine in
                    WorkoutStarter.addExercise(exercise, machine: machine, to: session, in: context)
                    try? context.save()
                    addingExercise = false
                }
            }
            .sheet(item: $setupEditing) { block in
                if let exercise = block.exercise, let machine = block.machine {
                    MachineSetupEditor(exercise: exercise, machine: machine)
                }
            }
            .sheet(item: $summary, onDismiss: { dismiss() }) { finished in
                WorkoutSummaryView(session: finished)
            }
            .sensoryFeedback(.success, trigger: completedCount)
            .sensoryFeedback(.warning, trigger: restFinishedCount)
            .onAppear(perform: scheduleRestAlarm)
            .onDisappear { restAlarm?.cancel() }
        }
    }

    private func supersetPartner(of index: Int) -> String? {
        guard let group = blocks[index].supersetGroup else { return nil }
        let partners = blocks.enumerated().filter { $0.offset != index && $0.element.supersetGroup == group && abs($0.offset - index) <= 2 }
        return partners.map(\.element.name).first
    }

    // MARK: - Aktionen

    private func complete(_ set: SetEntry, in block: ExerciseBlock, index: Int) {
        if set.isCompleted {
            set.isCompleted = false
            set.completedAt = nil
            try? context.save()
            return
        }
        if let exercise = block.exercise {
            let history = TrainingHistory.performances(exercise: exercise, machine: block.machine, excluding: session)
            if PersonalRecords.isNewBest(set.performed.completedCopy, comparedTo: history) {
                showRecord("Neue Bestleistung: \(block.name)")
            }
        }
        set.isCompleted = true
        set.completedAt = .now
        completedCount += 1

        // Pause: im Supersatz erst nach der letzten Übung der Runde.
        let restsNow: Bool
        if let group = block.supersetGroup {
            let groupOrders = blocks.filter { $0.supersetGroup == group }.map(\.order)
            restsNow = block.order == groupOrders.max()
        } else {
            restsNow = true
        }
        if restsNow && nextSetID != nil {
            let now = Date.now
            session.restStartedAt = now
            session.restDuration = Double(set.restSeconds)
            RestTimerActivity.start(workout: session.planName, endsAt: now.addingTimeInterval(Double(set.restSeconds)), nextUp: nextUpText)
        }
        try? context.save()
        scheduleRestAlarm()
        WatchBridge.shared.refresh()
    }

    /// „Beinpresse – Satz 3“ für die Live Activity.
    private var nextUpText: String {
        guard let id = nextSetID,
              let block = blocks.first(where: { $0.sets.contains { $0.id == id } }),
              let set = block.sets.first(where: { $0.id == id }) else { return String(localized: "Training beenden") }
        return String(localized: "\(block.name) – Satz \(set.setIndex + 1)")
    }

    private func stopRest() {
        RestTimerActivity.stop()
        session.restStartedAt = nil
        try? context.save()
        restAlarm?.cancel()
    }

    /// Vibriert, wenn die Pause vorbei ist (solange die App offen ist).
    private func scheduleRestAlarm() {
        restAlarm?.cancel()
        guard let timer = session.restTimer else { return }
        let remaining = timer.remaining(at: .now)
        guard remaining > 0 else { return }
        restAlarm = Task {
            try? await Task.sleep(for: .seconds(remaining))
            guard !Task.isCancelled else { return }
            restFinishedCount += 1
        }
    }

    private func showRecord(_ message: String) {
        withAnimation { recordMessage = message }
        Task {
            try? await Task.sleep(for: .seconds(3))
            withAnimation { recordMessage = nil }
        }
    }

    private func finish() {
        for set in session.sets where !set.isCompleted {
            context.delete(set)
        }
        session.endedAt = .now
        session.restStartedAt = nil
        RestTimerActivity.stop()
        try? context.save()
        restAlarm?.cancel()
        WatchBridge.shared.refresh()
        let finished = session
        Task {
            await WorkoutHealthSync(context: context, health: health).process(finished)
        }
        summary = finished
    }
}

private extension PerformedSet {
    var completedCopy: PerformedSet { PerformedSet(weightKg: weightKg, reps: reps, rir: rir, completed: true) }
}

// MARK: - Übungskarte

private struct ExerciseCard: View {
    let block: ExerciseBlock
    let supersetPartner: String?
    let nextSetID: UUID?
    let showRIR: Bool
    let session: WorkoutSession
    let onComplete: (SetEntry) -> Void
    let onEditSetup: () -> Void

    @Environment(\.modelContext) private var context
    @State private var showsGuide = false
    @State private var warmUpDone: Set<Int> = []

    private var step: Double {
        block.machine?.stepKg ?? 2.5
    }

    /// Aufwärmen nur vor der ersten Übung je Muskelgruppe und solange noch kein Arbeitssatz erledigt ist.
    private var warmUp: [WarmUp.Step] {
        guard let exercise = block.exercise, !exercise.isBodyweight,
              !block.sets.contains(where: \.isCompleted),
              let working = block.sets.first?.weightKg else { return [] }
        let earlier = session.exerciseBlocks.filter { $0.order < block.order }
        guard !earlier.contains(where: { $0.exercise?.primaryMuscle == exercise.primaryMuscle }) else { return [] }
        return WarmUp.sets(workingWeightKg: working, stepKg: block.machine?.stepKg)
    }

    private var suggestion: ProgressionSuggestion? {
        guard let exercise = block.exercise else { return nil }
        return TrainingHistory.suggestion(
            exercise: exercise, machine: block.machine, repRange: block.repRange,
            targetSets: block.targetSets, excluding: session
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if let suggestion { SuggestionBanner(suggestion: suggestion, isBodyweight: block.exercise?.isBodyweight ?? false) }
            if !warmUp.isEmpty { warmUpList }
            ForEach(block.sets) { set in
                SetRow(
                    set: set,
                    number: set.setIndex + 1,
                    stepKg: step,
                    isNext: set.id == nextSetID,
                    isBodyweight: block.exercise?.isBodyweight ?? false,
                    showRIR: showRIR,
                    onComplete: { onComplete(set) }
                )
                .contextMenu {
                    Button("Satz löschen", systemImage: "trash", role: .destructive) {
                        context.delete(set)
                        try? context.save()
                    }
                }
            }
            Button {
                addSet()
            } label: {
                Label("Satz hinzufügen", systemImage: "plus.circle")
            }
            .font(.subheadline)
        }
        .padding()
        .background(.background.secondary, in: .rect(cornerRadius: Theme.cardCornerRadius))
        .overlay {
            if supersetPartner != nil {
                RoundedRectangle(cornerRadius: Theme.cardCornerRadius).strokeBorder(Theme.accent.opacity(0.5), lineWidth: 2)
            }
        }
    }

    private var warmUpList: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Aufwärmen (optional)", systemImage: "flame").font(.subheadline.weight(.semibold))
            ForEach(Array(warmUp.enumerated()), id: \.offset) { index, step in
                Button {
                    if warmUpDone.contains(index) { warmUpDone.remove(index) } else { warmUpDone.insert(index) }
                } label: {
                    HStack {
                        Image(systemName: warmUpDone.contains(index) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(warmUpDone.contains(index) ? Theme.accent : .secondary)
                        Text("\(Fmt.weight(step.weightKg)) × \(String(step.reps))").monospacedDigit()
                        Spacer()
                    }
                }
                .buttonStyle(.plain)
            }
            Text("Leichte Sätze mit kurzer Pause – sie zählen nicht zu Volumen und Bestleistungen.")
                .font(.caption2).foregroundStyle(.secondary)
        }
        .font(.subheadline)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.tertiary, in: .rect(cornerRadius: 12))
        .sensoryFeedback(.selection, trigger: warmUpDone)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(block.name).font(.title3.weight(.semibold))
                Spacer()
                if let exercise = block.exercise {
                    Button("Anleitung", systemImage: "info.circle") { showsGuide = true }
                        .labelStyle(.iconOnly)
                        .font(.title3)
                        .sheet(isPresented: $showsGuide) { ExerciseGuideView(exercise: exercise) }
                }
            }
            // Ein Text statt HStack: bricht bei langen Gerätenamen um, statt die Karte zu verbreitern.
            Text(goalLine)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let partner = supersetPartner {
                Label("Supersatz mit \(partner): abwechselnd je 1 Satz, Pause nach der Runde", systemImage: "arrow.left.arrow.right")
                    .font(.caption)
                    .foregroundStyle(Theme.accent)
            }
            if let machine = block.machine, let exercise = block.exercise {
                Button(action: onEditSetup) {
                    let settings = exercise.setup(on: machine)?.settings ?? ""
                    Label(settings.isEmpty ? "Geräte-Einstellung notieren (z. B. Sitz 4)" : settings, systemImage: "slider.horizontal.3")
                        .font(.caption)
                }
                if machine.kind.supportsRatio && machine.ratio > 1 {
                    Text("Übersetzung \(Fmt.number(machine.ratio)):1 – am Griff wirkt etwa \(Fmt.number(100 / machine.ratio)) % des angezeigten Gewichts.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var goalLine: String {
        let goal = String(localized: "Ziel \(block.targetSets) × \(block.repRange.lower)–\(block.repRange.upper) Wdh.")
        guard let machine = block.machine else { return goal }
        return "\(goal) · \(machine.displayName)"
    }

    private func addSet() {
        guard let exercise = block.exercise, let last = block.sets.last else { return }
        let set = SetEntry(
            exercise: exercise, machine: block.machine, exerciseOrder: block.order,
            setIndex: last.setIndex + 1, weightKg: last.weightKg, reps: last.reps
        )
        set.targetSets = last.targetSets
        set.repMin = last.repMin
        set.repMax = last.repMax
        set.restSeconds = last.restSeconds
        set.supersetGroup = last.supersetGroup
        set.session = session
        context.insert(set)
        try? context.save()
    }
}

/// Hinweis zur Progression in Alltagssprache.
private struct SuggestionBanner: View {
    let suggestion: ProgressionSuggestion
    let isBodyweight: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            switch suggestion.reason {
            case .firstTime:
                Label("Erstes Mal: Wähle ein Gewicht, mit dem du \(suggestion.targetReps) saubere Wiederholungen schaffst.", systemImage: "lightbulb")
            case let .increase(previous, increment):
                Label("Mehr Gewicht: \(Fmt.weight(previous + increment)) statt \(Fmt.weight(previous)). Letztes Mal hast du alle Sätze geschafft.", systemImage: "arrow.up.circle.fill")
                    .foregroundStyle(Theme.accent)
            case .keepWeight:
                Label("Gleiches Gewicht, versuch je Satz 1 Wiederholung mehr als letztes Mal (Ziel \(suggestion.targetReps)).", systemImage: "arrow.right.circle")
            }
            if suggestion.isStalled {
                Label("Seit \(suggestion.sessionsWithoutProgress) Trainings keine Steigerung – ganz normal. Ideen: 5–10 % leichter neu aufbauen, einen anderen Wiederholungsbereich (z. B. 6–8 statt 8–12) oder eine ähnliche Übung im Plan tauschen. Schlaf und Eiweiß helfen auch.", systemImage: "pause.circle")
                    .foregroundStyle(Theme.over)
            }
        }
        .font(.footnote)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.tertiary, in: .rect(cornerRadius: 12))
    }
}

// MARK: - Satzzeile

private struct SetRow: View {
    @Bindable var set: SetEntry
    let number: Int
    let stepKg: Double
    let isNext: Bool
    let isBodyweight: Bool
    let showRIR: Bool
    let onComplete: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            // Breite Anordnung in einer Zeile, wenn sie passt (große iPhones, kleine Schrift);
            // sonst zwei Zeilen. So wird die Karte nie breiter als der Bildschirm.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    numberBadge
                    weightStepper
                    repsStepper
                    Spacer(minLength: 0)
                    checkButton
                }
                VStack(spacing: 8) {
                    HStack {
                        numberBadge
                        Spacer(minLength: 0)
                        checkButton
                    }
                    HStack(spacing: 8) {
                        weightStepper.frame(maxWidth: .infinity)
                        repsStepper.frame(maxWidth: .infinity)
                    }
                }
            }
            if showRIR {
                Picker("Reserve", selection: Binding(get: { set.rir ?? -1 }, set: { set.rir = $0 < 0 ? nil : $0 })) {
                    Text("Reserve –").tag(-1)
                    Text("0").tag(0)
                    Text("1").tag(1)
                    Text("2").tag(2)
                    Text("3+").tag(3)
                }
                .pickerStyle(.segmented)
                .accessibilityHint("Wie viele Wiederholungen du noch geschafft hättest")
            }
        }
        .padding(8)
        .background(isNext ? Theme.accent.opacity(0.08) : .clear, in: .rect(cornerRadius: 12))
        .opacity(set.isCompleted ? 0.75 : 1)
    }

    private var numberBadge: some View {
        Text("\(number)")
            .font(.headline)
            .frame(width: 28, height: 28)
            .background(isNext ? Theme.accent.opacity(0.2) : .clear, in: .circle)
            .accessibilityLabel("Satz \(number)")
    }

    private var checkButton: some View {
        Button(action: onComplete) {
            Image(systemName: set.isCompleted ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 40))
                .foregroundStyle(set.isCompleted ? Theme.accent : .secondary)
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(set.isCompleted ? "Satz \(number) erledigt, tippen zum Rückgängigmachen" : "Satz \(number) abhaken")
    }

    private var weightStepper: some View {
        stepper(
            value: Fmt.weight(set.weightKg),
            caption: isBodyweight ? String(localized: "Zusatz") : String(localized: "Gewicht"),
            minus: { set.weightKg = max(0, set.weightKg - stepKg) },
            plus: { set.weightKg += stepKg },
            minusLabel: String(localized: "\(Fmt.weight(stepKg)) weniger"),
            plusLabel: String(localized: "\(Fmt.weight(stepKg)) mehr")
        )
    }

    private var repsStepper: some View {
        stepper(
            value: "\(set.reps)",
            caption: String(localized: "Wdh."),
            minus: { set.reps = max(0, set.reps - 1) },
            plus: { set.reps += 1 },
            minusLabel: String(localized: "1 Wiederholung weniger"),
            plusLabel: String(localized: "1 Wiederholung mehr")
        )
    }

    private func stepper(
        value: String, caption: String, minus: @escaping () -> Void, plus: @escaping () -> Void,
        minusLabel: String, plusLabel: String
    ) -> some View {
        HStack(spacing: 4) {
            Button(action: minus) { Image(systemName: "minus").frame(width: 28, height: 36) }
                .buttonStyle(.bordered)
                .accessibilityLabel(minusLabel)
            VStack(spacing: 0) {
                Text(value).font(.headline).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                Text(caption).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(minWidth: 52)
            Button(action: plus) { Image(systemName: "plus").frame(width: 28, height: 36) }
                .buttonStyle(.bordered)
                .accessibilityLabel(plusLabel)
        }
        .disabled(set.isCompleted)
    }
}

// MARK: - Pausen-Timer

private struct RestTimerBar: View {
    @Bindable var session: WorkoutSession
    let onSkip: () -> Void
    var onAdjust: () -> Void = {}

    var body: some View {
        if let timer = session.restTimer {
            TimelineView(.periodic(from: .now, by: 0.5)) { context in
                let remaining = timer.remaining(at: context.date)
                // Zwei Zeilen: Zeit oben, Bedienung unten – passt auch auf kleine iPhones und mit großer Schrift.
                VStack(spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(remaining > 0 ? "Pause" : "Pause vorbei – weiter geht’s!")
                            .font(.subheadline).foregroundStyle(.secondary)
                            .lineLimit(2)
                        Spacer(minLength: 8)
                        Text(Fmt.clock(remaining))
                            .font(.system(.title, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .contentTransition(.numericText(countsDown: true))
                    }
                    HStack(spacing: 8) {
                        Button("−15 s") { adjust(-15) }.buttonStyle(.bordered)
                        Button("+15 s") { adjust(15) }.buttonStyle(.bordered)
                        Button(action: onSkip) {
                            Text(remaining > 0 ? "Überspringen" : "OK")
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 10)
                .background(.bar)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Pause, noch \(Int(remaining)) Sekunden")
            }
        }
    }

    private func adjust(_ seconds: TimeInterval) {
        guard let timer = session.restTimer else { return }
        session.restDuration = timer.adjusted(by: seconds, now: .now).duration
        onAdjust()
    }
}

#Preview {
    let container = PreviewData.container
    let plan = try? container.mainContext.fetch(FetchDescriptor<WorkoutPlan>()).first
    let session = WorkoutStarter.start(plan: plan, in: container.mainContext)
    return LiveWorkoutView(session: session)
        .modelContainer(container)
}
