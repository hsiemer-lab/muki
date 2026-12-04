import Foundation
import MUKICore
import SwiftData
import WatchConnectivity

/// Verbindung zur Apple-Watch-App (WatchConnectivity).
/// Das iPhone schickt einen kleinen Zustand (Restbudget, Eiweiß, Getränke, laufendes Training);
/// die Uhr schickt Aktionen zurück (Getränk +1, Satz erledigt). Alles bleibt zwischen deinen Geräten.
@MainActor
final class WatchBridge: NSObject {
    static let shared = WatchBridge()

    private var lastContext: [String: String] = [:]

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Aktuellen Stand an die Uhr schicken (nur bei Änderungen).
    func refresh() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated,
              WCSession.default.isPaired, WCSession.default.isWatchAppInstalled else { return }
        let context = buildContext()
        guard context != lastContext else { return }
        lastContext = context
        try? WCSession.default.updateApplicationContext(context)
    }

    /// Alle Werte als Text (JSON), damit beide Seiten nur Foundation brauchen.
    private func buildContext(now: Date = .now) -> [String: String] {
        let defaults = UserDefaults(suiteName: WidgetSnapshot.appGroup)
        var payload = WatchPayload(day: DayKey(now, calendar: .current).description)
        if let display = WidgetSnapshot.load(from: defaults)?.display(at: now, calendar: .current) {
            payload.remainingKcal = display.remainingKcal
            payload.targetKcal = display.targetKcal
            payload.eatenKcal = display.eatenKcal
            payload.proteinGrams = display.proteinGrams
            payload.proteinTargetGrams = display.proteinTargetGrams
        }
        if let home = HomeWidgetSnapshot.load(from: defaults)?.display(at: now, calendar: .current) {
            payload.drinks = home.drinks.map { .init(id: $0.id, name: $0.name, symbol: $0.symbol, count: $0.countToday) }
            payload.fluidLiters = home.fluidLiters
        }
        if let session = runningSession(), let next = nextSet(in: session) {
            let block = session.exerciseBlocks.first { $0.sets.contains { $0.id == next.id } }
            payload.workout = .init(
                name: session.planName,
                exercise: block?.name ?? next.exerciseName,
                setNumber: next.setIndex + 1,
                setCount: block?.sets.count ?? next.targetSets,
                weightKg: next.weightKg,
                reps: next.reps,
                restEndsAt: session.restStartedAt.map { $0.addingTimeInterval(session.restDuration).timeIntervalSince1970 },
                doneSets: session.completedSets.count,
                totalSets: session.sets.count
            )
        }
        guard let data = try? JSONEncoder().encode(payload), let json = String(data: data, encoding: .utf8) else { return [:] }
        return ["payload": json]
    }

    private func runningSession() -> WorkoutSession? {
        guard let context = SharedIntentSetup.container?.mainContext else { return nil }
        let sessions = (try? context.fetch(FetchDescriptor<WorkoutSession>())) ?? []
        return sessions.filter(\.isRunning).max { $0.startedAt < $1.startedAt }
    }

    /// Nächster offener Satz – gleiche Reihenfolge wie im Live-Training (Supersätze abwechselnd).
    private func nextSet(in session: WorkoutSession) -> SetEntry? {
        let blocks = session.exerciseBlocks
        let slots = blocks.map { PlannedSlot(sets: $0.sets.count, supersetGroup: $0.supersetGroup) }
        for step in WorkoutSequencer.steps(slots) {
            let set = blocks[step.exerciseIndex].sets[step.setIndex]
            if !set.isCompleted { return set }
        }
        return nil
    }

    // MARK: Aktionen von der Uhr

    private func handle(_ message: [String: Any]) async {
        switch message["action"] as? String {
        case "addDrink":
            if let id = message["id"] as? String { await SharedIntentHandlers.addDrink?(id) }
        case "completeSet":
            completeNextSet()
        default:
            break
        }
        refresh()
    }

    /// Nächsten Satz abhaken und die Pause starten (wie im Live-Training).
    private func completeNextSet() {
        guard let context = SharedIntentSetup.container?.mainContext,
              let session = runningSession(), let set = nextSet(in: session) else { return }
        set.isCompleted = true
        set.completedAt = .now
        // Pause: im Supersatz erst nach der letzten Übung der Runde.
        let blocks = session.exerciseBlocks
        var restsNow = true
        if let block = blocks.first(where: { $0.sets.contains { $0.id == set.id } }), let group = block.supersetGroup {
            restsNow = block.order == blocks.filter { $0.supersetGroup == group }.map(\.order).max()
        }
        if restsNow, let upcoming = nextSet(in: session) {
            let now = Date.now
            session.restStartedAt = now
            session.restDuration = Double(set.restSeconds)
            RestTimerActivity.start(
                workout: session.planName, endsAt: now.addingTimeInterval(Double(set.restSeconds)),
                nextUp: String(localized: "\(upcoming.exerciseName) – Satz \(String(upcoming.setIndex + 1))")
            )
        }
        try? context.save()
    }
}

extension WatchBridge: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in WatchBridge.shared.refresh() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in WatchBridge.shared.refresh() }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        let action = message["action"] as? String
        let id = message["id"] as? String
        Task { @MainActor in await WatchBridge.shared.handle(Self.message(action: action, id: id)) }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        let action = userInfo["action"] as? String
        let id = userInfo["id"] as? String
        Task { @MainActor in await WatchBridge.shared.handle(Self.message(action: action, id: id)) }
    }

    /// Nur Sendable-Werte über die Actor-Grenze.
    nonisolated private static func message(action: String?, id: String?) -> [String: Any] {
        var result: [String: Any] = [:]
        if let action { result["action"] = action }
        if let id { result["id"] = id }
        return result
    }
}

/// Was die Uhr anzeigt. Gleiche Struktur in `MUKIWatch/WatchPayload.swift`.
struct WatchPayload: Codable, Equatable {
    struct Drink: Codable, Equatable {
        var id: String
        var name: String
        var symbol: String
        var count: Int
    }

    struct Workout: Codable, Equatable {
        var name: String
        var exercise: String
        var setNumber: Int
        var setCount: Int
        var weightKg: Double
        var reps: Int
        var restEndsAt: Double?
        var doneSets: Int
        var totalSets: Int
    }

    var day: String
    var remainingKcal: Double?
    var targetKcal: Double?
    var eatenKcal: Double = 0
    var proteinGrams: Double = 0
    var proteinTargetGrams: Double?
    var drinks: [Drink] = []
    var fluidLiters: Double = 0
    var workout: Workout?
}
