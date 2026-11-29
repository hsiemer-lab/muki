import Foundation
import MUKICore
import SwiftData

/// Hersteller von Trainingsgeräten (Auswahlliste; „Sonstige“ mit eigenem Namen).
enum MachineManufacturer: String, Codable, CaseIterable, Identifiable {
    case matrix
    case technogym
    case lifeFitness
    case hammerStrength
    case gym80
    case eGym
    case milon
    case precor
    case cybex
    case nautilus
    case hoist
    case panatta
    case starTrac
    case bodyBike
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .matrix: "Matrix"
        case .technogym: "Technogym"
        case .lifeFitness: "Life Fitness"
        case .hammerStrength: "Hammer Strength"
        case .gym80: "gym80"
        case .eGym: "eGym"
        case .milon: "milon"
        case .precor: "Precor"
        case .cybex: "Cybex"
        case .nautilus: "Nautilus"
        case .hoist: "Hoist"
        case .panatta: "Panatta"
        case .starTrac: "Star Trac"
        case .bodyBike: "BODYBIKE"
        case .other: String(localized: "Sonstige")
        }
    }
}

/// Ein konkretes Gerät im Studio (z. B. „Matrix Kabelturm links“).
@Model
final class Machine {
    var id: UUID = UUID()
    var manufacturerRaw: String = MachineManufacturer.other.rawValue
    /// Eigener Herstellername, wenn „Sonstige“ gewählt ist.
    var customManufacturer: String?
    /// Modell bzw. eigene Bezeichnung, z. B. „Ultra Brustpresse“ oder „Kabelturm links“.
    var name: String = ""
    var kindRaw: String = MachineKind.selectorized.rawValue
    /// Übersetzung beim Kabelzug: 1 = 1:1, 2 = 2:1, 4 = 4:1.
    var ratio: Double = 1
    /// Grundwiderstand (Schlitten/Hebel) in kg.
    var baseResistanceKg: Double = 0
    /// Kleinste einstellbare Stufe in kg (Block-Schritt bzw. Zusatzgewicht).
    var stepKg: Double?
    /// Studio-Notiz, z. B. „hinten links, Block geht schwer“.
    var note: String = ""
    var isArchived: Bool = false
    var createdAt: Date = Date.now

    @Relationship(deleteRule: .nullify, inverse: \PlannedExercise.machine)
    var plannedUses: [PlannedExercise] = []
    @Relationship(deleteRule: .nullify, inverse: \SetEntry.machine)
    var sets: [SetEntry] = []
    @Relationship(deleteRule: .cascade, inverse: \MachineSetup.machine)
    var setups: [MachineSetup] = []

    init(manufacturer: MachineManufacturer, name: String, kind: MachineKind) {
        self.manufacturerRaw = manufacturer.rawValue
        self.name = name
        self.kindRaw = kind.rawValue
    }

    var manufacturer: MachineManufacturer {
        get { MachineManufacturer(rawValue: manufacturerRaw) ?? .other }
        set { manufacturerRaw = newValue.rawValue }
    }

    var kind: MachineKind {
        get { MachineKind(rawValue: kindRaw) ?? .other }
        set { kindRaw = newValue.rawValue }
    }

    var manufacturerName: String {
        if manufacturer == .other, let customManufacturer, !customManufacturer.isEmpty { return customManufacturer }
        return manufacturer.displayName
    }

    var displayName: String {
        manufacturer == .other && (customManufacturer ?? "").isEmpty ? name : "\(manufacturerName) · \(name)"
    }

    var profile: MachineProfile {
        MachineProfile(kind: kind, ratio: kind.supportsRatio ? ratio : 1, baseResistanceKg: baseResistanceKg, stepKg: stepKg)
    }
}

/// Einstellungen einer Übung an einem bestimmten Gerät (Sitzhöhe, Polster, Griff …).
@Model
final class MachineSetup {
    var machine: Machine?
    var exercise: Exercise?
    var settings: String = ""
    var updatedAt: Date = Date.now

    init(machine: Machine, exercise: Exercise, settings: String) {
        self.machine = machine
        self.exercise = exercise
        self.settings = settings
    }
}

/// Eine Übung der Bibliothek (gerätunabhängig, z. B. „Brustpresse“).
@Model
final class Exercise {
    var id: UUID = UUID()
    /// Schlüssel der vorbefüllten Bibliothek; `nil` bei eigenen Übungen.
    var seedKey: String?
    var name: String = ""
    var primaryMuscleRaw: String = MuscleGroup.chest.rawValue
    var secondaryMusclesRaw: [String] = []
    var regionRaw: String = BodyRegion.upper.rawValue
    var equipmentRaw: String = Equipment.machine.rawValue
    /// Eigener Steigerungsschritt; `nil` = automatisch (Region bzw. Gerätestufe).
    var incrementKg: Double?
    /// Allgemeine Notiz zur Ausführung.
    var note: String = ""
    var isCustom: Bool = false
    var isArchived: Bool = false
    var createdAt: Date = Date.now

    @Relationship(deleteRule: .nullify, inverse: \PlannedExercise.exercise)
    var plannedUses: [PlannedExercise] = []
    @Relationship(deleteRule: .nullify, inverse: \SetEntry.exercise)
    var sets: [SetEntry] = []
    @Relationship(deleteRule: .cascade, inverse: \MachineSetup.exercise)
    var setups: [MachineSetup] = []

    init(
        name: String, primary: MuscleGroup, secondary: [MuscleGroup] = [], region: BodyRegion,
        equipment: Equipment, seedKey: String? = nil, isCustom: Bool = false
    ) {
        self.name = name
        self.primaryMuscleRaw = primary.rawValue
        self.secondaryMusclesRaw = secondary.map(\.rawValue)
        self.regionRaw = region.rawValue
        self.equipmentRaw = equipment.rawValue
        self.seedKey = seedKey
        self.isCustom = isCustom
    }

    var primaryMuscle: MuscleGroup {
        get { MuscleGroup(rawValue: primaryMuscleRaw) ?? .chest }
        set { primaryMuscleRaw = newValue.rawValue }
    }

    var secondaryMuscles: [MuscleGroup] {
        get { secondaryMusclesRaw.compactMap(MuscleGroup.init(rawValue:)) }
        set { secondaryMusclesRaw = newValue.map(\.rawValue) }
    }

    var region: BodyRegion {
        get { BodyRegion(rawValue: regionRaw) ?? .upper }
        set { regionRaw = newValue.rawValue }
    }

    var equipment: Equipment {
        get { Equipment(rawValue: equipmentRaw) ?? .other }
        set { equipmentRaw = newValue.rawValue }
    }

    var isBodyweight: Bool { equipment == .bodyweight }

    /// Ob für diese Übung ein Gerät gewählt werden kann.
    var usesMachine: Bool { equipment != .dumbbell && equipment != .bodyweight }

    func increment(machine: Machine?) -> Double {
        LoadIncrement.resolve(region: region, exerciseOverrideKg: incrementKg, machineStepKg: machine?.stepKg)
    }

    func setup(on machine: Machine?) -> MachineSetup? {
        guard let machine else { return nil }
        return setups.first { $0.machine?.id == machine.id }
    }
}

/// Trainingsplan, z. B. „Ganzkörper A“.
@Model
final class WorkoutPlan {
    var id: UUID = UUID()
    var name: String = ""
    var position: Int = 0
    var isArchived: Bool = false
    var createdAt: Date = Date.now
    @Relationship(deleteRule: .cascade, inverse: \PlannedExercise.plan)
    var exercises: [PlannedExercise] = []
    @Relationship(deleteRule: .nullify, inverse: \WorkoutSession.plan)
    var sessions: [WorkoutSession] = []

    init(name: String, position: Int) {
        self.name = name
        self.position = position
    }

    var sortedExercises: [PlannedExercise] { exercises.sorted { $0.position < $1.position } }
}

/// Übung im Plan mit Ziel-Sätzen, Wiederholungsbereich und optionalem Gerät.
@Model
final class PlannedExercise {
    var id: UUID = UUID()
    var plan: WorkoutPlan?
    var exercise: Exercise?
    var machine: Machine?
    var position: Int = 0
    var targetSets: Int = 3
    var repMin: Int = 8
    var repMax: Int = 12
    var restSeconds: Int = 90
    /// Aufeinanderfolgende Übungen mit gleicher Gruppe = Supersatz.
    var supersetGroup: Int?

    init(exercise: Exercise, machine: Machine? = nil, position: Int, targetSets: Int = 3, repRange: RepRange = RepRange(8, 12), restSeconds: Int = 90) {
        self.exercise = exercise
        self.machine = machine
        self.position = position
        self.targetSets = targetSets
        self.repMin = repRange.lower
        self.repMax = repRange.upper
        self.restSeconds = restSeconds
    }

    var repRange: RepRange { RepRange(repMin, repMax) }
}

/// Eine Trainingseinheit (Live-Protokoll). Jeder Satz wird sofort gespeichert.
@Model
final class WorkoutSession {
    var id: UUID = UUID()
    var plan: WorkoutPlan?
    var planName: String = ""
    var startedAt: Date = Date.now
    var endedAt: Date?
    var note: String = ""
    /// Verknüpftes Workout aus Apple Health (z. B. Polar).
    var linkedHKWorkoutUUID: UUID?
    var linkedKcal: Double?
    var linkedAverageHeartRate: Double?
    var linkedSourceName: String?
    /// Von MUKI selbst nach Apple Health geschriebenes Workout.
    var exportedHKWorkoutUUID: UUID?
    /// Laufender Pausen-Timer (Wanduhr), überlebt App-Neustarts.
    var restStartedAt: Date?
    var restDuration: Double = 90
    @Relationship(deleteRule: .cascade, inverse: \SetEntry.session)
    var sets: [SetEntry] = []

    init(plan: WorkoutPlan?, startedAt: Date = .now) {
        self.plan = plan
        self.planName = plan?.name ?? "Freies Training"
        self.startedAt = startedAt
    }

    var isRunning: Bool { endedAt == nil }

    var sortedSets: [SetEntry] {
        sets.sorted { ($0.exerciseOrder, $0.setIndex) < ($1.exerciseOrder, $1.setIndex) }
    }

    var completedSets: [SetEntry] { sets.filter(\.isCompleted) }

    var duration: TimeInterval { (endedAt ?? .now).timeIntervalSince(startedAt) }

    var restTimer: RestTimer? {
        restStartedAt.map { RestTimer(startedAt: $0, duration: restDuration) }
    }

    var isHandledInHealth: Bool { linkedHKWorkoutUUID != nil || exportedHKWorkoutUUID != nil }
}

/// Ein Satz. Gewicht ist das am Gerät **angezeigte** Gewicht (bei Körpergewichtsübungen Zusatzgewicht).
@Model
final class SetEntry {
    var id: UUID = UUID()
    var session: WorkoutSession?
    var exercise: Exercise?
    var machine: Machine?
    var exerciseName: String = ""
    /// Reihenfolge der Übung in der Einheit.
    var exerciseOrder: Int = 0
    var setIndex: Int = 0
    var weightKg: Double = 0
    var reps: Int = 0
    var rir: Int?
    var isCompleted: Bool = false
    var completedAt: Date?
    var targetSets: Int = 3
    var repMin: Int = 8
    var repMax: Int = 12
    var restSeconds: Int = 90
    var supersetGroup: Int?

    init(exercise: Exercise, machine: Machine?, exerciseOrder: Int, setIndex: Int, weightKg: Double, reps: Int) {
        self.exercise = exercise
        self.machine = machine
        self.exerciseName = exercise.name
        self.exerciseOrder = exerciseOrder
        self.setIndex = setIndex
        self.weightKg = weightKg
        self.reps = reps
    }

    var performed: PerformedSet {
        PerformedSet(weightKg: weightKg, reps: reps, rir: rir, completed: isCompleted)
    }

    var repRange: RepRange { RepRange(repMin, repMax) }
}
