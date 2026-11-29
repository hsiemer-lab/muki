import Foundation
import Testing
@testable import MUKICore

@Suite("Ziele")
struct GoalResolverTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let goals: Set<GoalOption>
        let expected: GoalMode
        var testDescription: String { "\(goals.map(\.rawValue).sorted()) → \(expected.rawValue)" }
    }

    static let cases: [Case] = [
        Case(goals: [.loseFat, .buildMuscle], expected: .recomposition),
        Case(goals: [.loseFat, .buildMuscle, .endurance], expected: .recomposition),
        Case(goals: [.loseFat], expected: .loseWeight),
        Case(goals: [.loseFat, .endurance], expected: .loseWeight),
        Case(goals: [.buildMuscle], expected: .buildMuscle),
        Case(goals: [.buildMuscle, .maintain], expected: .buildMuscle),
        Case(goals: [.endurance], expected: .endurance),
        Case(goals: [.maintain], expected: .maintain),
        Case(goals: [], expected: .maintain),
        Case(goals: [.overviewOnly, .loseFat], expected: .overview),
    ]

    @Test("Zielkombinationen", arguments: cases)
    func resolve(_ testCase: Case) {
        #expect(GoalResolver.resolve(testCase.goals) == testCase.expected)
    }
}

@Suite("Kalorienziel")
struct CalorieTargetTests {
    @Test("Rekomposition, moderates Tempo = TDEE − 400")
    func recompositionDefault() {
        let target = CalorieTargetCalculator.target(tdeeKcal: 2600, mode: .recomposition, tempo: .moderate, sex: .male)!
        #expect(target.targetKcal == 2200)
        #expect(target.goalAdjustmentKcal == -400)
        #expect(!target.raisedToMinimum)
    }

    @Test("Anpassungen liegen in den Bereichen der Spezifikation")
    func adjustmentRanges() {
        for tempo in Tempo.allCases {
            let lose = CalorieTargetCalculator.goalAdjustment(mode: .loseWeight, tempo: tempo)!
            let recomp = CalorieTargetCalculator.goalAdjustment(mode: .recomposition, tempo: tempo)!
            let build = CalorieTargetCalculator.goalAdjustment(mode: .buildMuscle, tempo: tempo)!
            #expect((-700 ... -300).contains(lose))
            #expect((-500 ... -300).contains(recomp))
            #expect((200...300).contains(build))
            #expect(CalorieTargetCalculator.goalAdjustment(mode: .maintain, tempo: tempo) == 0)
        }
    }

    @Test("„Nur Überblick“ hat kein Kalorienziel")
    func overviewHasNoTarget() {
        #expect(CalorieTargetCalculator.target(tdeeKcal: 2500, mode: .overview, tempo: .moderate, sex: .female) == nil)
    }

    @Test("Ziel fällt nie unter die Untergrenze")
    func minimumIntake() {
        let target = CalorieTargetCalculator.target(tdeeKcal: 1800, mode: .loseWeight, tempo: .fast, sex: .female)!
        #expect(target.targetKcal == 1200)
        #expect(target.raisedToMinimum)
    }
}

@Suite("Eiweißziel")
struct ProteinTargetTests {
    @Test("Standard im Defizit 2,0 g/kg, sonst 1,8 g/kg")
    func defaults() {
        #expect(ProteinTargetCalculator.defaultBodyMassFactor(for: .recomposition) == 2.0)
        #expect(ProteinTargetCalculator.defaultBodyMassFactor(for: .loseWeight) == 2.0)
        #expect(ProteinTargetCalculator.defaultBodyMassFactor(for: .buildMuscle) == 1.8)
    }

    @Test func bodyMassBased() {
        let target = ProteinTargetCalculator.target(
            settings: .init(basis: .bodyMass, gramsPerKg: 2.0), bodyMassKg: 85, leanMassKg: nil, mode: .recomposition
        )
        #expect(target.grams == 170)
        #expect(!target.fellBackToBodyMass)
    }

    @Test func leanMassBased() {
        let target = ProteinTargetCalculator.target(
            settings: .init(basis: .leanMass, gramsPerKg: 2.5), bodyMassKg: 85, leanMassKg: 66, mode: .recomposition
        )
        #expect(target.grams == 165)
        #expect(target.basis == .leanMass)
    }

    @Test("Ohne Magermasse wird auf Körpergewicht zurückgefallen")
    func leanMassFallback() {
        let target = ProteinTargetCalculator.target(
            settings: .init(basis: .leanMass, gramsPerKg: 2.5), bodyMassKg: 80, leanMassKg: nil, mode: .recomposition
        )
        #expect(target.grams == 160)
        #expect(target.basis == .bodyMass)
        #expect(target.fellBackToBodyMass)
    }

    @Test("Faktor wird auf den erlaubten Bereich begrenzt")
    func clamped() {
        let high = ProteinTargetCalculator.target(
            settings: .init(basis: .bodyMass, gramsPerKg: 4.0), bodyMassKg: 80, leanMassKg: nil, mode: .maintain
        )
        #expect(high.gramsPerKg == 2.4)
        let low = ProteinTargetCalculator.target(
            settings: .init(basis: .leanMass, gramsPerKg: 1.0), bodyMassKg: 80, leanMassKg: 60, mode: .maintain
        )
        #expect(low.gramsPerKg == 2.2)
    }
}
