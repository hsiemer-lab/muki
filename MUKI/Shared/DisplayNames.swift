import MUKICore

// Deutsche Anzeigenamen für Domain-Typen (die Domain bleibt sprachneutral).

extension Sex {
    var displayName: String {
        switch self {
        case .male: "Männlich"
        case .female: "Weiblich"
        }
    }
}

extension GoalOption {
    var displayName: String {
        switch self {
        case .loseFat: "Abnehmen"
        case .buildMuscle: "Muskelaufbau"
        case .maintain: "Gewicht halten"
        case .endurance: "Ausdauer"
        case .overviewOnly: "Nur Überblick"
        }
    }

    var systemImage: String {
        switch self {
        case .loseFat: "arrow.down.right"
        case .buildMuscle: "dumbbell"
        case .maintain: "equal"
        case .endurance: "figure.run"
        case .overviewOnly: "eye"
        }
    }

    var detail: String {
        switch self {
        case .loseFat: "Körperfett reduzieren"
        case .buildMuscle: "Kraft und Muskelmasse steigern"
        case .maintain: "Aktuelles Gewicht stabil halten"
        case .endurance: "Mehr Energie für Ausdauertraining"
        case .overviewOnly: "Nur Werte ansehen, kein Kalorienziel"
        }
    }
}

extension GoalMode {
    var displayName: String {
        switch self {
        case .loseWeight: "Abnehmen"
        case .buildMuscle: "Muskelaufbau"
        case .recomposition: "Abnehmen + Muskelaufbau"
        case .maintain: "Gewicht halten"
        case .endurance: "Ausdauer"
        case .overview: "Nur Überblick"
        }
    }
}

extension Tempo {
    var displayName: String {
        switch self {
        case .gentle: "Sanft"
        case .moderate: "Moderat"
        case .fast: "Zügig"
        }
    }
}

extension ProteinSettings.Basis {
    var displayName: String {
        switch self {
        case .bodyMass: "Körpergewicht"
        case .leanMass: "Magermasse"
        }
    }
}
