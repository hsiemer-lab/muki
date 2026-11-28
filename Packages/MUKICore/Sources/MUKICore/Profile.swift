import Foundation

/// Biologisches Geschlecht – nur für die Start-Schätzung des Grundumsatzes
/// (Mifflin-St-Jeor) und die Mindestzufuhr. Muss im Onboarding gewählt werden.
public enum Sex: String, Codable, Sendable, CaseIterable {
    case male
    case female
}

/// Einzelne Ziele, die im Onboarding kombiniert werden können.
public enum GoalOption: String, Codable, Sendable, CaseIterable, Hashable {
    case loseFat
    case buildMuscle
    case maintain
    case endurance
    case overviewOnly
}

/// Der wirksame Modus, der sich aus der Zielkombination ergibt.
public enum GoalMode: String, Codable, Sendable, CaseIterable {
    case loseWeight
    case buildMuscle
    case recomposition
    case maintain
    case endurance
    case overview
}

/// Tempo für Ab- bzw. Zunahme.
public enum Tempo: String, Codable, Sendable, CaseIterable {
    case gentle
    case moderate
    case fast
}

/// Löst eine Zielkombination in genau einen Modus auf.
///
/// Regeln (Priorität von oben nach unten):
/// 1. „Nur Überblick“ schließt alles andere aus.
/// 2. Abnehmen + Muskelaufbau → Rekomposition.
/// 3. Abnehmen → Abnehmen (Ausdauer wird als Zusatz gemerkt).
/// 4. Muskelaufbau → Muskelaufbau.
/// 5. Ausdauer → Ausdauer.
/// 6. Halten (oder nichts gewählt) → Halten.
public enum GoalResolver {
    public static func resolve(_ goals: Set<GoalOption>) -> GoalMode {
        if goals.contains(.overviewOnly) { return .overview }
        let lose = goals.contains(.loseFat)
        let build = goals.contains(.buildMuscle)
        if lose && build { return .recomposition }
        if lose { return .loseWeight }
        if build { return .buildMuscle }
        if goals.contains(.endurance) { return .endurance }
        return .maintain
    }

    /// Ob zusätzlich zum Modus ein Ausdauer-Schwerpunkt gewählt wurde
    /// (relevant für spätere Kohlenhydrat-Empfehlungen).
    public static func hasEnduranceEmphasis(_ goals: Set<GoalOption>) -> Bool {
        goals.contains(.endurance) && !goals.contains(.overviewOnly)
    }
}

/// Einstellungen für das Eiweißziel.
public struct ProteinSettings: Codable, Sendable, Equatable {
    public enum Basis: String, Codable, Sendable, CaseIterable {
        /// Gramm pro kg Körpergewicht (Trendgewicht).
        case bodyMass
        /// Gramm pro kg Magermasse (wenn Körperfett-Werte vorhanden).
        case leanMass
    }

    public var basis: Basis
    public var gramsPerKg: Double

    public init(basis: Basis, gramsPerKg: Double) {
        self.basis = basis
        self.gramsPerKg = gramsPerKg
    }
}

/// Das Nutzerprofil aus dem Onboarding.
public struct UserProfile: Codable, Sendable, Equatable {
    public var goals: Set<GoalOption>
    public var sex: Sex
    public var heightCm: Double
    public var birthYear: Int
    public var targetWeightKg: Double?
    /// Ziel-Körperfett als Anteil 0…1 (z. B. 0,15 für 15 %).
    public var targetBodyFatFraction: Double?
    public var tempo: Tempo
    public var trainingDaysPerWeek: Int
    public var protein: ProteinSettings

    public init(
        goals: Set<GoalOption>,
        sex: Sex,
        heightCm: Double,
        birthYear: Int,
        targetWeightKg: Double? = nil,
        targetBodyFatFraction: Double? = nil,
        tempo: Tempo = .moderate,
        trainingDaysPerWeek: Int,
        protein: ProteinSettings
    ) {
        self.goals = goals
        self.sex = sex
        self.heightCm = heightCm
        self.birthYear = birthYear
        self.targetWeightKg = targetWeightKg
        self.targetBodyFatFraction = targetBodyFatFraction
        self.tempo = tempo
        self.trainingDaysPerWeek = trainingDaysPerWeek
        self.protein = protein
    }

    public var mode: GoalMode { GoalResolver.resolve(goals) }

    /// Alter in Jahren (aus dem Geburtsjahr, daher ± 1 Jahr genau).
    public func age(in year: Int) -> Int {
        max(0, year - birthYear)
    }
}
