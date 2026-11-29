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

/// Startet Trainings und legt die vorbefüllten Sätze an.
@MainActor
enum WorkoutStarter {
    static func start(plan: WorkoutPlan?, in context: ModelContext) -> WorkoutSession {
        let session = WorkoutSession(plan: plan)
        session.restDuration = Double(AppSettings.defaultRestSeconds)
        context.insert(session)
        for planned in plan?.sortedExercises ?? [] {
            guard let exercise = planned.exercise, !exercise.isArchived else { continue }
            addExercise(
                exercise, machine: planned.machine, to: session, order: planned.position,
                targetSets: planned.targetSets, repRange: planned.repRange,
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
