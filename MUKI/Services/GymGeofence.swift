import CoreLocation
import Foundation
import MUKICore
import SwiftData
import UserNotifications

/// Studio-Geofence: Betrittst du dein Studio, fragt MUKI „Heute: Ganzkörper B starten?“.
/// Der Standort wird nur auf dem iPhone gespeichert und nie übertragen.
@MainActor
final class GymGeofence {
    static let shared = GymGeofence()

    enum Key {
        static let enabled = "gym.enabled"
        static let latitude = "gym.latitude"
        static let longitude = "gym.longitude"
        static let lastNotified = "gym.lastNotified"
    }

    static let monitorName = "muki.gym"
    static let conditionID = "gym"
    static let notificationID = "muki.gym-checkin"

    private let manager = CLLocationManager()
    private var monitor: CLMonitor?
    private var observeTask: Task<Void, Never>?
    private var container: ModelContainer?

    var isEnabled: Bool { UserDefaults.standard.bool(forKey: Key.enabled) }

    var gymLocation: CLLocationCoordinate2D? {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: Key.latitude) != nil else { return nil }
        return CLLocationCoordinate2D(latitude: defaults.double(forKey: Key.latitude), longitude: defaults.double(forKey: Key.longitude))
    }

    private init() {}

    /// Beim App-Start aufrufen – iOS weckt die App bei Betreten des Bereichs, dann müssen die Ereignisse gelesen werden.
    func start(container: ModelContainer) {
        self.container = container
        guard isEnabled, let location = gymLocation else { return }
        observe(location)
    }

    /// Aktuellen Ort als Studio speichern und Überwachung starten.
    func useCurrentLocationAsGym() async throws -> CLLocationCoordinate2D {
        manager.requestWhenInUseAuthorization()
        for try await update in CLLocationUpdate.liveUpdates() {
            if let location = update.location, location.horizontalAccuracy >= 0, location.horizontalAccuracy < 200 {
                let coordinate = location.coordinate
                UserDefaults.standard.set(coordinate.latitude, forKey: Key.latitude)
                UserDefaults.standard.set(coordinate.longitude, forKey: Key.longitude)
                return coordinate
            }
        }
        throw CLError(.locationUnknown)
    }

    func setEnabled(_ enabled: Bool) async {
        UserDefaults.standard.set(enabled, forKey: Key.enabled)
        if enabled, let location = gymLocation {
            // Für Erinnerungen im Hintergrund braucht es „Immer“.
            manager.requestAlwaysAuthorization()
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            observe(location)
        } else {
            observeTask?.cancel()
            if let monitor { await monitor.remove(Self.conditionID) }
        }
    }

    private func observe(_ location: CLLocationCoordinate2D) {
        observeTask?.cancel()
        observeTask = Task {
            let monitor = await CLMonitor(Self.monitorName)
            self.monitor = monitor
            await monitor.add(
                CLMonitor.CircularGeographicCondition(center: location, radius: GymCheckIn.defaultRadiusMeters),
                identifier: Self.conditionID,
                assuming: .unsatisfied
            )
            do {
                for try await event in await monitor.events where event.identifier == Self.conditionID && event.state == .satisfied {
                    await notifyIfNeeded()
                }
            } catch {
                // Überwachung beendet (z. B. Berechtigung entzogen) – beim nächsten Start erneut.
            }
        }
    }

    private func notifyIfNeeded(now: Date = .now) async {
        let calendar = Calendar.current
        let lastNotified = UserDefaults.standard.object(forKey: Key.lastNotified) as? Date
        let (hasWorkoutToday, nextPlan) = trainingState(now: now, calendar: calendar)
        guard GymCheckIn.shouldNotify(now: now, lastNotified: lastNotified, hasWorkoutToday: hasWorkoutToday, calendar: calendar) else { return }

        let content = UNMutableNotificationContent()
        content.title = String(localized: "Im Studio?")
        content.body = nextPlan.map { String(localized: "Heute: \($0) starten?") } ?? String(localized: "Training in MUKI starten?")
        content.sound = .default
        let request = UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
        UserDefaults.standard.set(now, forKey: Key.lastNotified)
    }

    /// Ob heute schon ein Training läuft oder lief, und welcher Plan als Nächstes dran ist.
    private func trainingState(now: Date, calendar: Calendar) -> (Bool, String?) {
        guard let context = container?.mainContext else { return (false, nil) }
        let sessions = (try? context.fetch(FetchDescriptor<WorkoutSession>(sortBy: [SortDescriptor(\.startedAt, order: .reverse)]))) ?? []
        let today = DayKey(now, calendar: calendar)
        let hasToday = sessions.contains { DayKey($0.startedAt, calendar: calendar) == today }
        let plans = (try? context.fetch(FetchDescriptor<WorkoutPlan>(
            predicate: #Predicate { !$0.isArchived }, sortBy: [SortDescriptor(\.position)]
        ))) ?? []
        let lastPlanID = sessions.first { !$0.isRunning && $0.plan != nil }?.plan?.id
        let nextID = PlanRotation.next(orderedPlans: plans.map(\.id), lastCompleted: lastPlanID)
        return (hasToday, plans.first { $0.id == nextID }?.name)
    }
}
