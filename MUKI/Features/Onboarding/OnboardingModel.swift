import Foundation
import MUKICore
import Observation

/// Zustand des Onboardings (auch zum Bearbeiten eines bestehenden Profils).
@MainActor
@Observable
final class OnboardingModel {
    enum Step: Int, CaseIterable {
        case welcome, goals, body, target, training, lifestyle, health
    }

    var step: Step = .welcome

    private(set) var goals: Set<GoalOption> = [.loseFat, .buildMuscle]
    /// Muss aktiv gewählt werden – kein Standardwert.
    var sex: Sex?
    var heightCm: Int = 178
    var birthYear: Int = 1990

    var usesTargetWeight = false
    var targetWeightKg: Double = 78
    var usesTargetBodyFat = false
    var targetBodyFatPercent: Double = 15

    var tempo: Tempo = .moderate
    var trainingDaysPerWeek: Int = 3

    var proteinBasis: ProteinSettings.Basis = .bodyMass {
        didSet { if oldValue != proteinBasis { applyProteinDefault() } }
    }
    var proteinGramsPerKg: Double = 2.0
    private var proteinEdited = false

    var healthAuthorizationRequested = false
    var healthError: String?

    let isEditing: Bool
    let currentYear: Int

    init(existing: UserProfile? = nil, currentYear: Int = Calendar.current.component(.year, from: .now)) {
        self.currentYear = currentYear
        isEditing = existing != nil
        guard let existing else { return }
        goals = existing.goals
        sex = existing.sex
        heightCm = Int(existing.heightCm.rounded())
        birthYear = existing.birthYear
        if let weight = existing.targetWeightKg {
            usesTargetWeight = true
            targetWeightKg = weight
        }
        if let fat = existing.targetBodyFatFraction {
            usesTargetBodyFat = true
            targetBodyFatPercent = fat * 100
        }
        tempo = existing.tempo
        trainingDaysPerWeek = existing.trainingDaysPerWeek
        proteinBasis = existing.protein.basis
        proteinGramsPerKg = existing.protein.gramsPerKg
        proteinEdited = true
        step = .goals
    }

    // MARK: - Ziele

    var mode: GoalMode { GoalResolver.resolve(goals) }

    func isSelected(_ goal: GoalOption) -> Bool { goals.contains(goal) }

    /// Wählt ein Ziel an/ab und hält die Kombination widerspruchsfrei:
    /// „Nur Überblick“ und „Gewicht halten“ schließen Abnehmen/Muskelaufbau aus.
    func toggle(_ goal: GoalOption) {
        if goals.contains(goal) {
            goals.remove(goal)
        } else {
            switch goal {
            case .overviewOnly:
                goals = [.overviewOnly]
            case .maintain:
                goals.subtract([.overviewOnly, .loseFat, .buildMuscle])
                goals.insert(.maintain)
            case .loseFat, .buildMuscle:
                goals.subtract([.overviewOnly, .maintain])
                goals.insert(goal)
            case .endurance:
                goals.remove(.overviewOnly)
                goals.insert(.endurance)
            }
        }
        if !proteinEdited { applyProteinDefault() }
    }

    // MARK: - Tempo

    var hasTempo: Bool {
        switch mode {
        case .loseWeight, .recomposition, .buildMuscle: true
        case .maintain, .endurance, .overview: false
        }
    }

    func adjustment(for tempo: Tempo) -> Double? {
        CalorieTargetCalculator.goalAdjustment(mode: mode, tempo: tempo)
    }

    // MARK: - Eiweiß

    var proteinRange: ClosedRange<Double> {
        proteinBasis == .bodyMass ? ProteinTargetCalculator.bodyMassRange : ProteinTargetCalculator.leanMassRange
    }

    func markProteinEdited() { proteinEdited = true }

    private func applyProteinDefault() {
        proteinGramsPerKg = proteinBasis == .bodyMass
            ? ProteinTargetCalculator.defaultBodyMassFactor(for: mode)
            : ProteinTargetCalculator.defaultLeanMassFactor
    }

    // MARK: - Navigation

    var birthYearRange: ClosedRange<Int> { (currentYear - 100)...(currentYear - 14) }

    var canContinue: Bool {
        switch step {
        case .welcome, .target, .training, .lifestyle, .health: true
        case .goals: !goals.isEmpty
        case .body: sex != nil && (120...230).contains(heightCm) && birthYearRange.contains(birthYear)
        }
    }

    var isLastStep: Bool { step == Step.allCases.last }

    func next() {
        guard canContinue, let nextStep = Step(rawValue: step.rawValue + 1) else { return }
        step = nextStep
    }

    func back() {
        let minimum = isEditing ? Step.goals.rawValue : Step.welcome.rawValue
        guard step.rawValue > minimum, let previous = Step(rawValue: step.rawValue - 1) else { return }
        step = previous
    }

    /// Fertiges Profil; `nil`, solange Pflichtangaben fehlen.
    func makeProfile() -> UserProfile? {
        guard let sex, !goals.isEmpty else { return nil }
        return UserProfile(
            goals: goals,
            sex: sex,
            heightCm: Double(heightCm),
            birthYear: birthYear,
            targetWeightKg: usesTargetWeight ? targetWeightKg : nil,
            targetBodyFatFraction: usesTargetBodyFat ? targetBodyFatPercent / 100 : nil,
            tempo: tempo,
            trainingDaysPerWeek: trainingDaysPerWeek,
            protein: ProteinSettings(basis: proteinBasis, gramsPerKg: proteinGramsPerKg.clamped(to: proteinRange))
        )
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}
