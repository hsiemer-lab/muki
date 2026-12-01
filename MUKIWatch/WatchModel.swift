import Foundation
import Observation
import WatchConnectivity
import WatchKit

/// Empfängt den Stand vom iPhone und schickt Aktionen zurück.
@MainActor
@Observable
final class WatchModel: NSObject {
    static let shared = WatchModel()

    private(set) var payload: WatchPayload?
    private(set) var reachable = false
    private static let storageKey = "watch.payload"

    override init() {
        super.init()
        if let data = UserDefaults.standard.data(forKey: Self.storageKey) {
            payload = try? JSONDecoder().decode(WatchPayload.self, from: data)
        }
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    fileprivate func apply(json: String) {
        guard let data = json.data(using: .utf8), let decoded = try? JSONDecoder().decode(WatchPayload.self, from: data) else { return }
        payload = decoded
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }

    fileprivate func setReachable(_ value: Bool) {
        reachable = value
    }

    // MARK: Aktionen

    func addDrink(_ drink: WatchPayload.Drink) {
        // Sofort hochzählen, das iPhone bestätigt mit dem nächsten Stand.
        if var current = payload, let index = current.drinks.firstIndex(where: { $0.id == drink.id }) {
            current.drinks[index].count += 1
            payload = current
        }
        send(action: "addDrink", id: drink.id)
        WKInterfaceDevice.current().play(.click)
    }

    func completeSet() {
        send(action: "completeSet", id: nil)
        WKInterfaceDevice.current().play(.success)
    }

    /// Direkt, wenn das iPhone erreichbar ist – sonst in der Warteschlange (kommt später an).
    private func send(action: String, id: String?) {
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        if session.isReachable {
            session.sendMessage(Self.message(action: action, id: id), replyHandler: nil) { _ in
                WCSession.default.transferUserInfo(WatchModel.message(action: action, id: id))
            }
        } else {
            session.transferUserInfo(Self.message(action: action, id: id))
        }
    }

    nonisolated static func message(action: String, id: String?) -> [String: Any] {
        var result: [String: Any] = ["action": action]
        if let id { result["id"] = id }
        return result
    }
}

extension WatchModel: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let json = session.receivedApplicationContext["payload"] as? String
        let reachable = session.isReachable
        Task { @MainActor in
            if let json { WatchModel.shared.apply(json: json) }
            WatchModel.shared.setReachable(reachable)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        guard let json = applicationContext["payload"] as? String else { return }
        Task { @MainActor in WatchModel.shared.apply(json: json) }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor in WatchModel.shared.setReachable(reachable) }
    }
}
