import MUKICore

// Deutsche Anzeigenamen für Domain-Typen (die Domain bleibt sprachneutral).

extension Sex {
    var displayName: String {
        switch self {
        case .male: String(localized: "Männlich")
        case .female: String(localized: "Weiblich")
        }
    }
}

extension GoalOption {
    var displayName: String {
        switch self {
        case .loseFat: String(localized: "Abnehmen")
        case .buildMuscle: String(localized: "Muskelaufbau")
        case .maintain: String(localized: "Gewicht halten")
        case .endurance: String(localized: "Ausdauer")
        case .overviewOnly: String(localized: "Nur Überblick")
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
        case .loseFat: String(localized: "Körperfett reduzieren")
        case .buildMuscle: String(localized: "Kraft und Muskelmasse steigern")
        case .maintain: String(localized: "Aktuelles Gewicht stabil halten")
        case .endurance: String(localized: "Mehr Energie für Ausdauertraining")
        case .overviewOnly: String(localized: "Nur Werte ansehen, kein Kalorienziel")
        }
    }
}

extension GoalMode {
    var displayName: String {
        switch self {
        case .loseWeight: String(localized: "Abnehmen")
        case .buildMuscle: String(localized: "Muskelaufbau")
        case .recomposition: String(localized: "Abnehmen + Muskelaufbau")
        case .maintain: String(localized: "Gewicht halten")
        case .endurance: String(localized: "Ausdauer")
        case .overview: String(localized: "Nur Überblick")
        }
    }
}

extension Tempo {
    var displayName: String {
        switch self {
        case .gentle: String(localized: "Sanft")
        case .moderate: String(localized: "Moderat")
        case .fast: String(localized: "Zügig")
        }
    }
}

extension ProteinSettings.Basis {
    var displayName: String {
        switch self {
        case .bodyMass: String(localized: "Körpergewicht")
        case .leanMass: String(localized: "Magermasse")
        }
    }
}

extension MealType {
    var displayName: String {
        switch self {
        case .breakfast: String(localized: "Frühstück")
        case .lunch: String(localized: "Mittagessen")
        case .dinner: String(localized: "Abendessen")
        case .snack: String(localized: "Snacks")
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
        case .chest: String(localized: "Brust")
        case .back: String(localized: "Rücken")
        case .shoulders: String(localized: "Schultern")
        case .biceps: String(localized: "Bizeps")
        case .triceps: String(localized: "Trizeps")
        case .forearms: String(localized: "Unterarme")
        case .abs: String(localized: "Bauch")
        case .quads: String(localized: "Oberschenkel vorne")
        case .hamstrings: String(localized: "Oberschenkel hinten")
        case .glutes: String(localized: "Po")
        case .calves: String(localized: "Waden")
        }
    }
}

extension BodyRegion {
    var displayName: String {
        switch self {
        case .upper: String(localized: "Oberkörper")
        case .lower: String(localized: "Unterkörper")
        case .core: String(localized: "Rumpf")
        }
    }
}

extension Equipment {
    var displayName: String {
        switch self {
        case .machine: String(localized: "Gerät")
        case .cable: String(localized: "Kabelzug")
        case .barbell: String(localized: "Langhantel")
        case .dumbbell: String(localized: "Kurzhantel")
        case .bodyweight: String(localized: "Eigengewicht")
        case .other: String(localized: "Sonstiges")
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
        case .selectorized: String(localized: "Gerät mit Steckgewicht")
        case .plateLoaded: String(localized: "Gerät mit Hantelscheiben")
        case .cable: String(localized: "Kabelzug / Kabelturm")
        case .smith: String(localized: "Multipresse")
        case .other: String(localized: "Sonstiges")
        }
    }

    var detail: String {
        switch self {
        case .selectorized: String(localized: "Gewichtsblock, du steckst einen Stift um.")
        case .plateLoaded: String(localized: "Du legst Scheiben auf (z. B. Beinpresse, Hammer Strength).")
        case .cable: String(localized: "Seilzug mit Griff, oft mit Umlenkrollen.")
        case .smith: String(localized: "Langhantel in einer Führung.")
        case .other: String(localized: "Passt nicht in die anderen Gruppen.")
        }
    }
}
