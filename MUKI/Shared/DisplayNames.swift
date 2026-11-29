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

extension MealType {
    var displayName: String {
        switch self {
        case .breakfast: "Frühstück"
        case .lunch: "Mittagessen"
        case .dinner: "Abendessen"
        case .snack: "Snacks"
        }
    }

    var systemImage: String {
        switch self {
        case .breakfast: "sunrise"
        case .lunch: "sun.max"
        case .dinner: "moon.stars"
        case .snack: "leaf"
        }
    }
}

extension MuscleGroup {
    var displayName: String {
        switch self {
        case .chest: "Brust"
        case .back: "Rücken"
        case .shoulders: "Schultern"
        case .biceps: "Bizeps"
        case .triceps: "Trizeps"
        case .forearms: "Unterarme"
        case .abs: "Bauch"
        case .quads: "Oberschenkel vorne"
        case .hamstrings: "Oberschenkel hinten"
        case .glutes: "Po"
        case .calves: "Waden"
        }
    }
}

extension BodyRegion {
    var displayName: String {
        switch self {
        case .upper: "Oberkörper"
        case .lower: "Unterkörper"
        case .core: "Rumpf"
        }
    }
}

extension Equipment {
    var displayName: String {
        switch self {
        case .machine: "Gerät"
        case .cable: "Kabelzug"
        case .barbell: "Langhantel"
        case .dumbbell: "Kurzhantel"
        case .bodyweight: "Eigengewicht"
        case .other: "Sonstiges"
        }
    }

    var systemImage: String {
        switch self {
        case .machine: "gearshape.2"
        case .cable: "cable.connector"
        case .barbell: "dumbbell"
        case .dumbbell: "dumbbell.fill"
        case .bodyweight: "figure.strengthtraining.functional"
        case .other: "square.grid.2x2"
        }
    }
}

extension MachineKind {
    var displayName: String {
        switch self {
        case .selectorized: "Gerät mit Steckgewicht"
        case .plateLoaded: "Gerät mit Hantelscheiben"
        case .cable: "Kabelzug / Kabelturm"
        case .smith: "Multipresse"
        case .other: "Sonstiges"
        }
    }

    var detail: String {
        switch self {
        case .selectorized: "Gewichtsblock, du steckst einen Stift um."
        case .plateLoaded: "Du legst Scheiben auf (z. B. Beinpresse, Hammer Strength)."
        case .cable: "Seilzug mit Griff, oft mit Umlenkrollen."
        case .smith: "Langhantel in einer Führung."
        case .other: "Passt nicht in die anderen Gruppen."
        }
    }
}
