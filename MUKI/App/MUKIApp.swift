import MUKICore
import SwiftData
import SwiftUI

@main
struct MUKIApp: App {
    private let health: any HealthService
    private let container: ModelContainer

    init() {
        #if targetEnvironment(simulator)
        // Im Simulator gibt es keine Polar-/Withings-Daten → synthetische Werte.
        health = MockHealthService()
        #else
        health = HealthKitService()
        #endif
        do {
            container = try ModelContainer(for: ProfileRecord.self)
        } catch {
            fatalError("Datenbank konnte nicht geöffnet werden: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.healthService, health)
        }
        .modelContainer(container)
    }
}

extension EnvironmentValues {
    @Entry var healthService: any HealthService = MockHealthService()
}
