import MUKICore
import SwiftData
import SwiftUI

@main
struct MUKIApp: App {
    private let health: any HealthService
    private let foodLookup: any FoodLookupService = OpenFoodFactsService()
    private let foodAI: any FoodAIService
    private let trainingAI: any TrainingAIService
    private let container: ModelContainer

    init() {
        AppSettings.register()
        MorningSettings.registerDefaults()
        PersonalSettings.registerDefaults()
        #if targetEnvironment(simulator)
        // Im Simulator gibt es keine Polar-/Withings-Daten → synthetische Werte.
        health = MockHealthService()
        // Apple Intelligence läuft im Simulator nur auf Macs mit Apple Intelligence – Mock ist verlässlicher.
        foodAI = MockFoodAIService()
        trainingAI = MockTrainingAI()
        #else
        let healthKit = HealthKitService()
        // Apple Health plus (falls verbunden) Polar AccessLink für Tagespuls und Nightly Recharge.
        health = PolarAugmentedHealthService(base: healthKit, polar: .shared)
        // Guten-Morgen-Mitteilung: Apple Health weckt MUKI, wenn neue Schlafdaten da sind.
        healthKit.startSleepObserver { await MorningNotifier.handleSleepUpdate(health: healthKit) }
        foodAI = OnDeviceFoodAI()
        trainingAI = OnDeviceTrainingAI()
        #endif
        // Datensicherung bzw. vorgemerkte Wiederherstellung – bevor die Datenbank geöffnet wird.
        BackupService.runAtLaunch()
        // Polar-Zugangsdaten aus der lokalen PolarSecrets.plist (falls vorhanden) in den Keychain.
        PolarSecretsImporter.importIfPresent()
        do {
            container = try ModelContainer(for: MUKISchema.schema)
        } catch {
            fatalError("Datenbank konnte nicht geöffnet werden: \(error)")
        }
        // Knöpfe im Getränke-Widget und in der Live Activity laufen im App-Prozess.
        SharedIntentSetup.register(container: container, health: health)
        // Apple-Watch-App: Restbudget, Getränke, Training.
        WatchBridge.shared.activate()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.healthService, health)
                .environment(\.foodLookup, foodLookup)
                .environment(\.foodAI, foodAI)
                .environment(\.trainingAI, trainingAI)
        }
        .modelContainer(container)
    }
}

extension EnvironmentValues {
    @Entry var healthService: any HealthService = MockHealthService()
    @Entry var foodLookup: any FoodLookupService = MockFoodLookupService()
    @Entry var foodAI: any FoodAIService = MockFoodAIService()
    @Entry var trainingAI: any TrainingAIService = MockTrainingAI()
}
