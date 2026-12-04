import AppIntents
import Foundation
import MUKICore
import SwiftData

// Siri, Kurzbefehle-App und Action Button. Alles läuft im App-Prozess mit der App-Datenbank.

// MARK: - Getränk

struct DrinkEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Getränk"
    static let defaultQuery = DrinkEntityQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct DrinkEntityQuery: EntityQuery {
    @MainActor
    func entities(for identifiers: [String]) async throws -> [DrinkEntity] {
        try await suggestedEntities().filter { identifiers.contains($0.id) }
    }

    @MainActor
    func suggestedEntities() async throws -> [DrinkEntity] {
        guard let context = SharedIntentSetup.container?.mainContext else { return [] }
        let drinks = (try? context.fetch(FetchDescriptor<TrackedDrink>(sortBy: [SortDescriptor(\.position)]))) ?? []
        return drinks.map { DrinkEntity(id: $0.id.uuidString, name: $0.name) }
    }
}

struct LogDrinkIntent: AppIntent {
    static let title: LocalizedStringResource = "Getränk eintragen"
    static let description = IntentDescription("Trägt eine Portion eines Zähler-Getränks ein.")

    @Parameter(title: "Getränk")
    var drink: DrinkEntity

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        await SharedIntentHandlers.addDrink?(drink.id)
        return .result(dialog: "\(drink.name) eingetragen.")
    }
}

// MARK: - Restbudget

struct RemainingBudgetIntent: AppIntent {
    static let title: LocalizedStringResource = "Wie viel kann ich noch essen?"
    static let description = IntentDescription("Sagt dein Restbudget und dein Eiweiß von heute.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let snapshot = WidgetSnapshot.load(from: UserDefaults(suiteName: WidgetSnapshot.appGroup)) else {
            return .result(dialog: "Öffne MUKI einmal, dann kann ich dir dein Restbudget sagen.")
        }
        let display = snapshot.display(at: .now, calendar: .current)
        var text: String
        if let remaining = display.remainingKcal {
            text = remaining >= 0
                ? String(localized: "Noch \(Fmt.number(remaining)) Kilokalorien.")
                : String(localized: "Heute \(Fmt.number(-remaining)) Kilokalorien mehr als geplant – das Wochenbudget gleicht das aus.")
        } else {
            text = String(localized: "Heute gegessen: \(Fmt.number(display.eatenKcal)) Kilokalorien.")
        }
        if let protein = display.proteinTargetGrams {
            text += " " + String(localized: "Eiweiß \(Fmt.number(display.proteinGrams)) von \(Fmt.number(protein)) Gramm.")
        }
        return .result(dialog: "\(text)")
    }
}

// MARK: - Ausdauer starten

enum CardioActivityOption: String, AppEnum {
    case running, walking, cycling, hiking, crossTrainer, treadmill, rowing, indoorCycling, swimming

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Aktivität"
    static let caseDisplayRepresentations: [CardioActivityOption: DisplayRepresentation] = [
        .running: "Laufen", .walking: "Gehen", .cycling: "Radfahren", .hiking: "Wandern",
        .crossTrainer: "Crosstrainer", .treadmill: "Laufband", .rowing: "Rudern",
        .indoorCycling: "Ergometer", .swimming: "Schwimmen",
    ]

    var activity: CardioActivity { CardioActivity(rawValue: rawValue) ?? .other }
}

struct StartCardioIntent: AppIntent {
    static let title: LocalizedStringResource = "Aktivität starten"
    static let description = IntentDescription("Startet die Aufzeichnung, draußen mit Strecke.")
    static let openAppWhenRun = true

    @Parameter(title: "Aktivität", default: .running)
    var activity: CardioActivityOption

    @MainActor
    func perform() async throws -> some IntentResult {
        let recorder = CardioRecorder.shared
        if !recorder.isRecording, let context = SharedIntentSetup.container?.mainContext {
            let withRoute = UserDefaults.standard.object(forKey: "cardio.route") as? Bool ?? true
            recorder.start(activity: activity.activity, intensity: .moderate, route: withRoute, context: context)
        }
        recorder.requestsLiveView = true
        return .result()
    }
}

// MARK: - Rauch-Zähler

enum SmokingKindOption: String, AppEnum {
    case cigarette, heatedTobacco, vape

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Art"
    static let caseDisplayRepresentations: [SmokingKindOption: DisplayRepresentation] = [
        .cigarette: "Zigarette", .heatedTobacco: "Tabak-Stick", .vape: "Vape",
    ]
}

struct CountSmokeIntent: AppIntent {
    static let title: LocalizedStringResource = "Rauch-Zähler +1"
    static let description = IntentDescription("Zählt eine Zigarette, einen Stick oder eine Vape-Session.")

    @Parameter(title: "Art", default: .cigarette)
    var kind: SmokingKindOption

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let context = SharedIntentSetup.container?.mainContext,
              let smokingKind = SmokingKind(rawValue: kind.rawValue) else { return .result(dialog: "Das hat nicht geklappt.") }
        SmokingSettings.markStarted()
        context.insert(SmokingEntry(kind: smokingKind))
        try? context.save()
        return .result(dialog: "Gezählt.")
    }
}

// MARK: - Sätze für Siri

struct MUKIShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogDrinkIntent(),
            phrases: [
                "\(\.$drink) in \(.applicationName)",
                "\(\.$drink) eintragen in \(.applicationName)",
                "Trink \(\.$drink) mit \(.applicationName)",
            ],
            shortTitle: "Getränk eintragen",
            systemImageName: "drop.fill"
        )
        AppShortcut(
            intent: RemainingBudgetIntent(),
            phrases: [
                "Wie viel kann ich in \(.applicationName) noch essen",
                "Restbudget in \(.applicationName)",
                "Wie viel ist in \(.applicationName) noch drin",
            ],
            shortTitle: "Restbudget",
            systemImageName: "flame"
        )
        AppShortcut(
            intent: StartCardioIntent(),
            phrases: [
                "Starte \(\.$activity) in \(.applicationName)",
                "\(\.$activity) starten mit \(.applicationName)",
            ],
            shortTitle: "Aktivität starten",
            systemImageName: "figure.run"
        )
        AppShortcut(
            intent: CountSmokeIntent(),
            phrases: [
                "\(\.$kind) in \(.applicationName)",
                "\(\.$kind) zählen in \(.applicationName)",
            ],
            shortTitle: "Rauch-Zähler",
            systemImageName: "smoke"
        )
    }
}
