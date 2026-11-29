import Foundation
import Testing
@testable import MUKICore

private func session(_ day: Int, _ sets: [(Double, Int)]) -> ExercisePerformance {
    ExercisePerformance(date: DayKey.at(day).date(hour: 18), sets: sets.map { PerformedSet(weightKg: $0.0, reps: $0.1) })
}

@Suite("1RM (Epley)")
struct OneRepMaxTests {
    @Test("Formel")
    func epley() {
        #expect(OneRepMax.epley(weightKg: 100, reps: 1) == 100)
        #expect(abs((OneRepMax.epley(weightKg: 60, reps: 10) ?? 0) - 80) < 0.0001)
        #expect(OneRepMax.epley(weightKg: 60, reps: 0) == nil)
        #expect(OneRepMax.epley(weightKg: 0, reps: 10) == nil)
    }

    @Test("Bester Satz, nicht erledigte ignoriert")
    func best() {
        let sets = [
            PerformedSet(weightKg: 60, reps: 10),
            PerformedSet(weightKg: 70, reps: 8),
            PerformedSet(weightKg: 90, reps: 5, completed: false),
        ]
        #expect(abs((OneRepMax.best(of: sets) ?? 0) - 70 * (1 + 8.0 / 30)) < 0.0001)
    }
}

@Suite("Double Progression")
struct ProgressionTests {
    let range = RepRange(8, 12)

    @Test("Ohne Historie: kein Gewichtsvorschlag")
    func firstTime() {
        let suggestion = ProgressionAdvisor.suggest(history: [], repRange: range, targetSets: 3, incrementKg: 2.5)
        #expect(suggestion.reason == .firstTime)
        #expect(suggestion.weightKg == nil)
        #expect(suggestion.targetReps == 8)
    }

    @Test("Alle Sätze am oberen Ende → +2,5 kg, wieder bei 8 Wdh.")
    func increase() {
        let history = [session(0, [(40, 12), (40, 12), (40, 12)])]
        let suggestion = ProgressionAdvisor.suggest(history: history, repRange: range, targetSets: 3, incrementKg: 2.5)
        #expect(suggestion.weightKg == 42.5)
        #expect(suggestion.targetReps == 8)
        #expect(suggestion.reason == .increase(previousKg: 40, incrementKg: 2.5))
    }

    @Test("Unterkörper-Schritt 5 kg")
    func lowerBody() {
        let history = [session(0, [(80, 12), (80, 12), (80, 13)])]
        let suggestion = ProgressionAdvisor.suggest(
            history: history, repRange: range, targetSets: 3, incrementKg: BodyRegion.lower.defaultIncrementKg
        )
        #expect(suggestion.weightKg == 85)
    }

    @Test("Nicht alle Sätze oben → Gewicht halten, +1 Wdh.")
    func keep() {
        let history = [session(0, [(40, 12), (40, 11), (40, 9)])]
        let suggestion = ProgressionAdvisor.suggest(history: history, repRange: range, targetSets: 3, incrementKg: 2.5)
        #expect(suggestion.weightKg == 40)
        #expect(suggestion.targetReps == 12)
        #expect(suggestion.reason == .keepWeight(missingSets: 2))
    }

    @Test("Zu wenige Sätze erledigt → keine Steigerung")
    func tooFewSets() {
        let history = [session(0, [(40, 12), (40, 12)])]
        let suggestion = ProgressionAdvisor.suggest(history: history, repRange: range, targetSets: 3, incrementKg: 2.5)
        #expect(suggestion.weightKg == 40)
        #expect(suggestion.reason == .keepWeight(missingSets: 1))
    }

    @Test("Aufwärmsatz mit weniger Gewicht zählt nicht als Arbeitssatz")
    func lighterSetsIgnored() {
        let history = [session(0, [(20, 12), (40, 12), (40, 12), (40, 12)])]
        let suggestion = ProgressionAdvisor.suggest(history: history, repRange: range, targetSets: 3, incrementKg: 2.5)
        #expect(suggestion.weightKg == 42.5)
    }

    @Test("Letzte Einheit zählt, Reihenfolge der Historie egal")
    func usesLatest() {
        let history = [session(7, [(42.5, 8), (42.5, 8), (42.5, 8)]), session(0, [(40, 12), (40, 12), (40, 12)])]
        let suggestion = ProgressionAdvisor.suggest(history: history, repRange: range, targetSets: 3, incrementKg: 2.5)
        #expect(suggestion.weightKg == 42.5)
        #expect(suggestion.targetReps == 9)
    }

    @Test("Gewichtssteigerung mit weniger Wdh. ist Fortschritt, kein Stillstand")
    func increaseIsProgress() {
        let history = [session(0, [(40, 12), (40, 12)]), session(3, [(42.5, 8), (42.5, 8)])]
        #expect(ProgressionAdvisor.sessionsWithoutProgress(history) == 0)
    }

    @Test("3 Einheiten ohne Steigerung → Stillstand")
    func stall() {
        let history = [
            session(0, [(40, 10), (40, 10), (40, 10)]),
            session(3, [(40, 10), (40, 10), (40, 9)]),
            session(7, [(40, 10), (40, 10), (40, 10)]),
            session(10, [(40, 9), (40, 9), (40, 9)]),
        ]
        #expect(ProgressionAdvisor.sessionsWithoutProgress(history) == 3)
        let suggestion = ProgressionAdvisor.suggest(history: history, repRange: range, targetSets: 3, incrementKg: 2.5)
        #expect(suggestion.isStalled)
        #expect(ProgressionAdvisor.sessionsWithoutProgress(Array(history.prefix(3))) == 2)
    }

    @Test("Einheiten ohne erledigte Sätze werden ignoriert")
    func emptySessions() {
        let empty = ExercisePerformance(date: DayKey.at(5).date(hour: 18), sets: [PerformedSet(weightKg: 40, reps: 10, completed: false)])
        let history = [session(0, [(40, 12), (40, 12), (40, 12)]), empty]
        let suggestion = ProgressionAdvisor.suggest(history: history, repRange: range, targetSets: 3, incrementKg: 2.5)
        #expect(suggestion.weightKg == 42.5)
    }
}

@Suite("Bestleistungen & Volumen")
struct RecordsVolumeTests {
    @Test("Bestleistungen")
    func records() {
        let history = [session(0, [(60, 10), (60, 8)]), session(3, [(70, 5), (65, 9)])]
        let records = PersonalRecords.compute(history)
        #expect(records.heaviestWeight?.value == 70)
        #expect(records.bestEstimatedOneRepMax?.weightKg == 65)
        #expect(records.bestEstimatedOneRepMax?.reps == 9)
        #expect(records.bestSessionVolume?.value == 1080)
        #expect(PersonalRecords.isNewBest(PerformedSet(weightKg: 70, reps: 9), comparedTo: history))
        #expect(!PersonalRecords.isNewBest(PerformedSet(weightKg: 60, reps: 10), comparedTo: history))
    }

    @Test("Sätze pro Muskel: Hilfsmuskeln halb, nur im Zeitraum")
    func setsPerMuscle() {
        let start = DayKey.at(0).date(hour: 0)
        let end = DayKey.at(7).date(hour: 0)
        let sets = [
            MuscleSet(date: DayKey.at(1).date(hour: 18), primary: .chest, secondary: [.triceps, .shoulders], weightKg: 60, reps: 10),
            MuscleSet(date: DayKey.at(1).date(hour: 18), primary: .chest, secondary: [.triceps], weightKg: 60, reps: 10),
            MuscleSet(date: DayKey.at(2).date(hour: 18), primary: .triceps, weightKg: 20, reps: 12),
            MuscleSet(date: DayKey.at(8).date(hour: 18), primary: .chest, weightKg: 60, reps: 10),
        ]
        let volume = TrainingVolume.setsPerMuscle(sets, from: start, to: end)
        #expect(volume[.chest] == 2)
        #expect(volume[.triceps] == 2)
        #expect(volume[.shoulders] == 0.5)
    }

    @Test("Tonnage")
    func tonnage() {
        let sets = [PerformedSet(weightKg: 50, reps: 10), PerformedSet(weightKg: 50, reps: 8, completed: false)]
        #expect(TrainingVolume.tonnage(sets) == 500)
    }

    @Test("Woche beginnt Montag")
    func weekStart() {
        // 2026-11-01 ist ein Sonntag → Wochenbeginn Montag 2026-10-26
        let start = TrainingVolume.weekStart(for: DayKey.at(0).date(hour: 12), calendar: TestCalendar.utc)
        #expect(DayKey(start, calendar: TestCalendar.utc) == DayKey(year: 2026, month: 10, day: 26))
    }
}

@Suite("Reihenfolge, Supersätze, Pläne, Timer")
struct SequencingTests {
    @Test("Ohne Supersatz: Übung für Übung")
    func straight() {
        let steps = WorkoutSequencer.steps([PlannedSlot(sets: 2), PlannedSlot(sets: 1)])
        #expect(steps.map(\.exerciseIndex) == [0, 0, 1])
        #expect(steps.map(\.restAfter) == [true, true, false])
    }

    @Test("Supersatz: abwechselnd, Pause nach der Runde")
    func superset() {
        let steps = WorkoutSequencer.steps([
            PlannedSlot(sets: 1),
            PlannedSlot(sets: 3, supersetGroup: 1),
            PlannedSlot(sets: 2, supersetGroup: 1),
            PlannedSlot(sets: 1),
        ])
        #expect(steps.map(\.exerciseIndex) == [0, 1, 2, 1, 2, 1, 3])
        #expect(steps.map(\.setIndex) == [0, 0, 0, 1, 1, 2, 0])
        #expect(steps.map(\.restAfter) == [true, false, true, false, true, true, false])
    }

    @Test("Gleiche Gruppe nur, wenn direkt aufeinanderfolgend")
    func nonAdjacent() {
        let steps = WorkoutSequencer.steps([
            PlannedSlot(sets: 1, supersetGroup: 1), PlannedSlot(sets: 1), PlannedSlot(sets: 1, supersetGroup: 1),
        ])
        #expect(steps.map(\.restAfter) == [true, true, false])
    }

    @Test("Plan-Rotation A → B → A")
    func rotation() {
        #expect(PlanRotation.next(orderedPlans: ["A", "B"], lastCompleted: nil) == "A")
        #expect(PlanRotation.next(orderedPlans: ["A", "B"], lastCompleted: "A") == "B")
        #expect(PlanRotation.next(orderedPlans: ["A", "B"], lastCompleted: "B") == "A")
        #expect(PlanRotation.next(orderedPlans: ["A", "B"], lastCompleted: "X") == "A")
        #expect(PlanRotation.next(orderedPlans: [String](), lastCompleted: nil) == nil)
    }

    @Test("Pausen-Timer nach Wanduhr")
    func restTimer() {
        let start = DayKey.at(0).date(hour: 18)
        let timer = RestTimer(startedAt: start, duration: 90)
        #expect(timer.remaining(at: start.addingTimeInterval(30)) == 60)
        #expect(timer.isFinished(at: start.addingTimeInterval(91)))
        #expect(timer.adjusted(by: 15, now: start).duration == 105)
        // Verkürzen nie unter die schon vergangene Zeit
        #expect(timer.adjusted(by: -80, now: start.addingTimeInterval(50)).duration == 50)
    }
}

@Suite("Polar-Verknüpfung & Export")
struct WorkoutLinkingTests {
    let logStart = DayKey.at(0).date(hour: 18)
    var logEnd: Date { logStart.addingTimeInterval(60 * 60) }

    func workout(startMinutes: Double, durationMinutes: Double, fromApp: Bool = false) -> ExternalWorkout {
        let start = logStart.addingTimeInterval(startMinutes * 60)
        return ExternalWorkout(
            id: UUID(), start: start, end: start.addingTimeInterval(durationMinutes * 60),
            activeKcal: 300, sourceName: "Polar Flow", isFromThisApp: fromApp
        )
    }

    @Test("Polar startet später und endet früher → verknüpft")
    func insideLog() {
        let polar = workout(startMinutes: 10, durationMinutes: 40)
        #expect(WorkoutMatcher.bestMatch(logStart: logStart, logEnd: logEnd, candidates: [polar]) == polar)
    }

    @Test("Weniger als 50 % Überlappung → nicht verknüpft")
    func smallOverlap() {
        let polar = workout(startMinutes: 40, durationMinutes: 60)   // 20 von 60 Min.
        #expect(WorkoutMatcher.bestMatch(logStart: logStart, logEnd: logEnd, candidates: [polar]) == nil)
    }

    @Test("Größte Überlappung gewinnt; eigene und sehr kurze Workouts ignoriert")
    func best() {
        let walk = workout(startMinutes: -30, durationMinutes: 50)        // 20 Min. Überlappung, 40 % der kürzeren
        let strength = workout(startMinutes: 5, durationMinutes: 55)
        let own = workout(startMinutes: 0, durationMinutes: 60, fromApp: true)
        let tiny = workout(startMinutes: 20, durationMinutes: 3)
        #expect(WorkoutMatcher.bestMatch(logStart: logStart, logEnd: logEnd, candidates: [walk, own, tiny, strength]) == strength)
    }

    @Test("Export wartet 2 h, verknüpft wenn Polar da, schreibt sonst")
    func export() {
        let polar = workout(startMinutes: 0, durationMinutes: 60)
        #expect(StrengthWorkoutExport.decide(
            enabled: true, alreadyHandled: false, logStart: logStart, logEnd: logEnd,
            now: logEnd.addingTimeInterval(600), candidates: []
        ) == .wait(until: logEnd.addingTimeInterval(7200)))
        #expect(StrengthWorkoutExport.decide(
            enabled: true, alreadyHandled: false, logStart: logStart, logEnd: logEnd,
            now: logEnd.addingTimeInterval(600), candidates: [polar]
        ) == .link(polar))
        #expect(StrengthWorkoutExport.decide(
            enabled: true, alreadyHandled: false, logStart: logStart, logEnd: logEnd,
            now: logEnd.addingTimeInterval(7300), candidates: []
        ) == .export)
        #expect(StrengthWorkoutExport.decide(
            enabled: false, alreadyHandled: false, logStart: logStart, logEnd: logEnd,
            now: logEnd.addingTimeInterval(7300), candidates: []
        ) == .nothing)
        #expect(StrengthWorkoutExport.decide(
            enabled: false, alreadyHandled: false, logStart: logStart, logEnd: logEnd,
            now: logEnd, candidates: [polar]
        ) == .link(polar))
    }
}

@Suite("Geräte & Widerstand")
struct MachineLoadTests {
    @Test("Kabelzug 2:1 halbiert die effektive Last")
    func cableRatio() {
        let cable = MachineProfile(kind: .cable, ratio: 2)
        #expect(cable.effectiveLoadKg(displayedKg: 40) == 20)
        let pulley = MachineProfile(kind: .cable, ratio: 4)
        #expect(pulley.effectiveLoadKg(displayedKg: 40) == 10)
    }

    @Test("Grundwiderstand wird addiert, ungültige Werte abgefangen")
    func base() {
        let legPress = MachineProfile(kind: .plateLoaded, baseResistanceKg: 45)
        #expect(legPress.effectiveLoadKg(displayedKg: 100) == 145)
        let broken = MachineProfile(kind: .cable, ratio: 0, baseResistanceKg: -5, stepKg: 0)
        #expect(broken.effectiveLoadKg(displayedKg: 30) == 30)
        #expect(broken.stepKg == nil)
    }

    @Test("Steigerung richtet sich nach der Gerätestufe")
    func increment() {
        #expect(LoadIncrement.resolve(region: .upper, exerciseOverrideKg: nil, machineStepKg: nil) == 2.5)
        #expect(LoadIncrement.resolve(region: .upper, exerciseOverrideKg: nil, machineStepKg: 5) == 5)
        #expect(LoadIncrement.resolve(region: .upper, exerciseOverrideKg: nil, machineStepKg: 1.25) == 2.5)
        #expect(LoadIncrement.resolve(region: .lower, exerciseOverrideKg: nil, machineStepKg: 7) == 7)
        #expect(LoadIncrement.resolve(region: .lower, exerciseOverrideKg: 2.5, machineStepKg: 5) == 2.5)
    }

    @Test("Runden auf einstellbare Stufe")
    func rounding() {
        #expect(LoadIncrement.round(42.5, toStep: 5) == 45)
        #expect(LoadIncrement.round(41, toStep: 5) == 40)
        #expect(LoadIncrement.round(41, toStep: nil) == 41)
    }
}

@Suite("Tracker-unabhängige Verknüpfung")
struct TrackerPreferenceTests {
    let logStart = DayKey.at(0).date(hour: 18)

    @Test("Bevorzugte Quelle gewinnt, auch bei kleinerer Überlappung")
    func preferred() {
        let end = logStart.addingTimeInterval(3600)
        let watch = ExternalWorkout(id: UUID(), start: logStart, end: end, sourceName: "Apple Watch von Max")
        let whoop = ExternalWorkout(id: UUID(), start: logStart.addingTimeInterval(600), end: end, sourceName: "WHOOP")
        #expect(WorkoutMatcher.bestMatch(logStart: logStart, logEnd: end, candidates: [watch, whoop], preferredSource: "whoop") == whoop)
        #expect(WorkoutMatcher.bestMatch(logStart: logStart, logEnd: end, candidates: [watch, whoop]) == watch)
        // Bevorzugte Quelle nicht vorhanden → beste andere
        #expect(WorkoutMatcher.bestMatch(logStart: logStart, logEnd: end, candidates: [watch], preferredSource: "garmin") == watch)
    }
}
