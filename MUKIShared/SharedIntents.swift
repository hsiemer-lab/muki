import AppIntents
import Foundation

// Diese Datei gehört zu App UND Widget-Erweiterung (Ordner MUKIShared).
// Die Intents sind `LiveActivityIntent`: iOS führt `perform()` im Prozess der App aus –
// auch wenn der Knopf im Widget oder auf dem Sperrbildschirm gedrückt wird.
// So schreibt ein Tipp im Widget direkt ins Tagebuch, ohne dass die Datenbank umziehen muss.

/// Von der App beim Start gesetzt. In der Widget-Erweiterung bleibt alles `nil` (dort läuft `perform()` nicht).
@MainActor
enum SharedIntentHandlers {
    static var addDrink: ((String) async -> Void)?
    static var toggleCardioPause: (() async -> Void)?
}

/// +1 Portion eines Zähler-Getränks (Homescreen-Widget).
struct AddDrinkIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Getränk hinzufügen"
    static let isDiscoverable = false

    @Parameter(title: "Getränk")
    var drinkID: String

    init() {}

    init(drinkID: String) {
        self.drinkID = drinkID
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await SharedIntentHandlers.addDrink?(drinkID)
        return .result()
    }
}

/// Pause / Weiter einer laufenden Ausdauer-Einheit (Sperrbildschirm, Dynamic Island).
struct ToggleCardioPauseIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Aktivität pausieren oder fortsetzen"
    static let isDiscoverable = false

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        await SharedIntentHandlers.toggleCardioPause?()
        return .result()
    }
}
