import Foundation
import MUKICore
import SwiftData

/// Verlauf einer Übung – immer getrennt nach Gerät, weil Gewichte verschiedener Geräte nicht vergleichbar sind.
@MainActor
enum TrainingHistory {
    /// Abgeschlossene Einheiten dieser Übung an diesem Gerät (ohne `excluding`).
    static func performances(exercise: Exercise, machine: Machine?, excluding session: WorkoutSession? = nil) -> [ExercisePerformance] {
        let relevant = exercise.sets.filter { set in
            set.machine?.id == machine?.id
                && set.session?.endedAt != nil
                && set.session?.id != session?.id
        }
        let grouped = Dictionary(grouping: relevant) { $0.session?.id }
        return grouped.compactMap { _, sets -> ExercisePerformance? in
            guard let date = sets.first?.session?.startedAt else { return nil }
            return ExercisePerformance(date: date, sets: sets.sorted { $0.setIndex < $1.setIndex }.map(\.performed))
        }
        .sorted { $0.date < $1.date }
    }

    /// Sätze der letzten abgeschlossenen Einheit (für die Vorbefüllung).
    static func lastSets(exercise: Exercise, machine: Machine?, excluding session: WorkoutSession? = nil) -> [SetEntry] {
        let relevant = exercise.sets.filter { set in
            set.machine?.id == machine?.id && set.isCompleted && set.session?.endedAt != nil && set.session?.id != session?.id
        }
        guard let latest = relevant.compactMap(\.session).max(by: { $0.startedAt < $1.startedAt }) else { return [] }
        return relevant.filter { $0.session?.id == latest.id }.sorted { $0.setIndex < $1.setIndex }
    }

    static func suggestion(
        exercise: Exercise, machine: Machine?, repRange: RepRange, targetSets: Int, excluding session: WorkoutSession? = nil
    ) -> ProgressionSuggestion {
        ProgressionAdvisor.suggest(
            history: performances(exercise: exercise, machine: machine, excluding: session),
            repRange: repRange,
            targetSets: targetSets,
            incrementKg: exercise.increment(machine: machine)
        )
    }
}

/// Leichtere Woche (Deload): Vorschlag, Annahme, Pause.
enum DeloadSettings {
    static let enabledKey = "training.deloadSuggestions"
    static let activeUntilKey = "training.deloadUntil"
    static let lastWeekKey = "training.lastDeloadWeek"
    static let snoozeKey = "training.deloadSnooze"

    private static func day(_ key: String) -> DayKey? {
        UserDefaults.standard.string(forKey: key).flatMap(DayKey.init(string:))
    }

    static var isEnabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

    /// Läuft gerade eine leichtere Woche?
    static func isActive(today: DayKey = DayKey(.now, calendar: .current)) -> Bool {
        day(activeUntilKey).map { today <= $0 } ?? false
    }

    static var lastDeloadWeek: DayKey? { day(lastWeekKey) }
    static var snoozedUntil: DayKey? { day(snoozeKey) }

    /// Diese Woche (bis Sonntag) leichter trainieren.
    static func start(today: DayKey = DayKey(.now, calendar: .current), calendar: Calendar = .current) {
        let week = WeeklyBudget.weekStart(of: today, calendar: calendar)
        UserDefaults.standard.set(week.adding(days: 6, calendar: calendar).description, forKey: activeUntilKey)
        UserDefaults.standard.set(week.description, forKey: lastWeekKey)
    }

    static func stop() {
        UserDefaults.standard.removeObject(forKey: activeUntilKey)
    }

    /// „Nicht jetzt“: 2 Wochen Ruhe.
    static func snooze(today: DayKey = DayKey(.now, calendar: .current), calendar: Calendar = .current) {
        UserDefaults.standard.set(today.adding(days: 14, calendar: calendar).description, forKey: snoozeKey)
    }

    /// Vorschlag für heute (nur wenn eingeschaltet und gerade keine leichte Woche läuft).
    @MainActor
    static func advice(sessions: [WorkoutSession], plan: WorkoutPlan?, today: DayKey = DayKey(.now, calendar: .current), calendar: Calendar = .current) -> DeloadAdvisor.Reason? {
        guard isEnabled, !isActive(today: today) else { return nil }
        var perWeek: [DayKey: Int] = [:]
        for session in sessions where !session.isRunning {
            perWeek[WeeklyBudget.weekStart(of: DayKey(session.startedAt, calendar: calendar), calendar: calendar), default: 0] += 1
        }
        let weeks = DeloadAdvisor.consecutiveWeeks(
            sessionsPerWeek: perWeek, currentWeek: WeeklyBudget.weekStart(of: today, calendar: calendar),
            lastDeloadWeek: lastDeloadWeek, calendar: calendar
        )
        var stalled = 0, tracked = 0
        for planned in plan?.sortedExercises ?? [] {
            guard let exercise = planned.exercise else { continue }
            let suggestion = TrainingHistory.suggestion(exercise: exercise, machine: planned.machine, repRange: planned.repRange, targetSets: planned.targetSets)
            guard suggestion.reason != .firstTime else { continue }
            tracked += 1
            if suggestion.isStalled { stalled += 1 }
        }
        return DeloadAdvisor.advise(consecutiveWeeks: weeks, stalledExercises: stalled, trackedExercises: tracked, snoozedUntil: snoozedUntil, today: today)
    }
}

/// Startet Trainings und legt die vorbefüllten Sätze an.
@MainActor
enum WorkoutStarter {
    static func start(plan: WorkoutPlan?, in context: ModelContext) -> WorkoutSession {
        let session = WorkoutSession(plan: plan)
        session.restDuration = Double(AppSettings.defaultRestSeconds)
        context.insert(session)
        // In der leichteren Woche: gleiche Gewichte, etwa 40 % weniger Sätze.
        let deload = DeloadSettings.isActive()
        for planned in plan?.sortedExercises ?? [] {
            guard let exercise = planned.exercise, !exercise.isArchived else { continue }
            addExercise(
                exercise, machine: planned.machine, to: session, order: planned.position,
                targetSets: deload ? DeloadAdvisor.deloadSets(planned.targetSets) : planned.targetSets, repRange: planned.repRange,
                restSeconds: planned.restSeconds, supersetGroup: planned.supersetGroup, in: context
            )
        }
        try? context.save()
        return session
    }

    /// Fügt eine Übung mit vorbefüllten Sätzen hinzu: letzte Werte bzw. Steigerungsvorschlag.
    static func addExercise(
        _ exercise: Exercise, machine: Machine?, to session: WorkoutSession, order: Int? = nil,
        targetSets: Int = 3, repRange: RepRange = RepRange(8, 12), restSeconds: Int? = nil,
        supersetGroup: Int? = nil, in context: ModelContext
    ) {
        let exerciseOrder = order ?? ((session.sets.map(\.exerciseOrder).max() ?? -1) + 1)
        let suggestion = TrainingHistory.suggestion(
            exercise: exercise, machine: machine, repRange: repRange, targetSets: targetSets, excluding: session
        )
        let last = TrainingHistory.lastSets(exercise: exercise, machine: machine, excluding: session)
        for index in 0..<max(1, targetSets) {
            let previous = index < last.count ? last[index] : last.last
            var weight = previous?.weightKg ?? 0
            var reps = previous?.reps ?? repRange.lower
            if case .increase = suggestion.reason, let suggested = suggestion.weightKg {
                weight = suggested
                reps = suggestion.targetReps
            }
            let set = SetEntry(
                exercise: exercise, machine: machine, exerciseOrder: exerciseOrder, setIndex: index,
                weightKg: LoadIncrement.round(weight, toStep: machine?.stepKg), reps: reps
            )
            set.targetSets = targetSets
            set.repMin = repRange.lower
            set.repMax = repRange.upper
            set.restSeconds = restSeconds ?? AppSettings.defaultRestSeconds
            set.supersetGroup = supersetGroup
            set.session = session
            context.insert(set)
        }
    }
}

/// Verknüpft beendete Trainings mit Workouts des Trackers (Polar, Whoop, Apple Watch …) bzw. schreibt sie (optional) selbst nach Apple Health.
@MainActor
struct WorkoutHealthSync {
    let context: ModelContext
    let health: any HealthService

    /// Suchfenster um das Protokoll herum.
    static let searchMargin: TimeInterval = 3 * 3600
    /// Nur Trainings der letzten 14 Tage werden automatisch geprüft.
    static let lookback: TimeInterval = 14 * 86_400

    func processFinishedSessions(now: Date = .now) async {
        let descriptor = FetchDescriptor<WorkoutSession>(
            predicate: #Predicate { $0.endedAt != nil && $0.linkedHKWorkoutUUID == nil && $0.exportedHKWorkoutUUID == nil }
        )
        let open = ((try? context.fetch(descriptor)) ?? []).filter { now.timeIntervalSince($0.startedAt) < Self.lookback }
        for session in open {
            await process(session, now: now)
        }
    }

    /// Ergebnis für die Anzeige („Mit Polar verknüpft“ / „Polar-Daten noch nicht da“ …).
    @discardableResult
    func process(_ session: WorkoutSession, now: Date = .now) async -> StrengthWorkoutExport.Decision {
        guard let end = session.endedAt else { return .nothing }
        let start = session.startedAt
        let candidates = (try? await health.workouts(
            from: start.addingTimeInterval(-Self.searchMargin), to: end.addingTimeInterval(Self.searchMargin)
        )) ?? []
        let decision = StrengthWorkoutExport.decide(
            enabled: AppSettings.writeStrengthWorkouts,
            alreadyHandled: session.isHandledInHealth,
            logStart: start, logEnd: end, now: now, candidates: candidates,
            preferredSource: AppSettings.tracker.sourceKeyword
        )
        switch decision {
        case .link(let workout):
            session.linkedHKWorkoutUUID = workout.id
            session.linkedKcal = workout.activeKcal
            session.linkedAverageHeartRate = workout.averageHeartRate
            session.linkedSourceName = workout.sourceName
            try? context.save()
        case .export:
            if let uuid = try? await health.saveStrengthWorkout(start: start, end: end, sessionID: session.id) {
                session.exportedHKWorkoutUUID = uuid
                try? context.save()
            }
        case .wait, .nothing:
            break
        }
        return decision
    }

    func unlink(_ session: WorkoutSession) {
        session.linkedHKWorkoutUUID = nil
        session.linkedKcal = nil
        session.linkedAverageHeartRate = nil
        session.linkedSourceName = nil
        try? context.save()
    }
}

extension WorkoutSession {
    /// Übungen der Einheit in Reihenfolge, mit ihren Sätzen.
    var exerciseBlocks: [ExerciseBlock] {
        let grouped = Dictionary(grouping: sets) { $0.exerciseOrder }
        return grouped.keys.sorted().compactMap { order in
            guard let sets = grouped[order]?.sorted(by: { $0.setIndex < $1.setIndex }), let first = sets.first else { return nil }
            return ExerciseBlock(order: order, exercise: first.exercise, machine: first.machine, name: first.exerciseName, sets: sets)
        }
    }

    /// Volumen (angezeigtes Gewicht × Wdh.).
    var tonnage: Double { TrainingVolume.tonnage(completedSets.map(\.performed)) }
}

struct ExerciseBlock: Identifiable {
    let order: Int
    let exercise: Exercise?
    let machine: Machine?
    let name: String
    let sets: [SetEntry]

    var id: Int { order }
    var supersetGroup: Int? { sets.first?.supersetGroup }
    var repRange: RepRange { sets.first?.repRange ?? RepRange(8, 12) }
    var targetSets: Int { sets.first?.targetSets ?? sets.count }
}
