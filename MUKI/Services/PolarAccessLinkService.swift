import Foundation
import MUKICore

/// Ob Polar AccessLink verbunden ist (Spiegel des Schlüssels im Keychain, damit Ansichten es billig prüfen können).
enum PolarSettings {
    static let connectedKey = "polar.connected"
    static let memberIDKey = "polar.memberID"
    /// Wird nach Verbinden/Trennen gesendet, damit „Heute“ neu lädt.
    static let didChange = Notification.Name("MUKIPolarDidChange")

    static var isConnected: Bool { UserDefaults.standard.bool(forKey: connectedKey) }

    enum KeychainAccount {
        static let clientID = "polar.clientID"
        static let clientSecret = "polar.clientSecret"
        static let accessToken = "polar.accessToken"
        static let userID = "polar.userID"
    }
}

/// Übernimmt Client-ID und Secret aus `MUKI/PolarSecrets.plist` in den Keychain.
/// Die Datei liegt nur lokal auf dem Mac (in .gitignore), landet beim Bauen in der App
/// und erspart das Abtippen in den Einstellungen. Ohne Datei passiert nichts.
enum PolarSecretsImporter {
    static func importIfPresent(bundle: Bundle = .main) {
        guard let url = bundle.url(forResource: "PolarSecrets", withExtension: "plist"),
              let values = NSDictionary(contentsOf: url) as? [String: String],
              let clientID = values["ClientID"]?.trimmingCharacters(in: .whitespacesAndNewlines), !clientID.isEmpty,
              let secret = values["ClientSecret"]?.trimmingCharacters(in: .whitespacesAndNewlines), !secret.isEmpty
        else { return }
        // Immer die Werte aus der Datei: ein neues Secret gilt nach dem nächsten Bauen sofort.
        if Keychain.string(PolarSettings.KeychainAccount.clientID) != clientID {
            Keychain.set(clientID, for: PolarSettings.KeychainAccount.clientID)
        }
        if Keychain.string(PolarSettings.KeychainAccount.clientSecret) != secret {
            Keychain.set(secret, for: PolarSettings.KeychainAccount.clientSecret)
        }
    }
}

/// Tauscht den Anmelde-Code gegen den Zugangsschlüssel. Austauschbar: jetzt direkt mit deinem eigenen
/// Client Secret aus dem Keychain, später (App Store/TestFlight) über einen kleinen Server, der das Secret hält.
protocol PolarTokenExchanging: Sendable {
    func exchange(code: String) async throws -> PolarAccessLink.Token
}

enum PolarError: LocalizedError {
    case missingCredentials
    case notConnected
    case http(Int, String)

    var errorDescription: String? {
        switch self {
        case .missingCredentials: String(localized: "Die Polar-Zugangsdaten fehlen (PolarSecrets.plist).")
        case .notConnected: String(localized: "Polar ist nicht verbunden.")
        case .http(let status, let path): String(localized: "Polar antwortet mit Fehler \(String(status)) (\(path)).")
        }
    }
}

/// Schlüsseltausch direkt vom iPhone – nur für die private Nutzung mit eigenem Polar-Zugang.
struct DirectPolarTokenExchanger: PolarTokenExchanging {
    func exchange(code: String) async throws -> PolarAccessLink.Token {
        guard let clientID = Keychain.string(PolarSettings.KeychainAccount.clientID),
              let secret = Keychain.string(PolarSettings.KeychainAccount.clientSecret) else { throw PolarError.missingCredentials }
        var request = URLRequest(url: PolarAccessLink.tokenURL)
        request.httpMethod = "POST"
        request.setValue(PolarAccessLink.basicAuthorization(clientID: clientID, clientSecret: secret), forHTTPHeaderField: "Authorization")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = PolarAccessLink.tokenRequestBody(code: code)
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw PolarError.http(status, "token") }
        return try JSONDecoder().decode(PolarAccessLink.Token.self, from: data)
    }
}

/// Polar AccessLink: verbinden, durchgehenden Puls und Nightly Recharge abrufen, trennen.
/// Daten laufen nur zwischen Polar und deinem iPhone und werden nur im Speicher zwischengehalten.
actor PolarAccessLinkService {
    static let shared = PolarAccessLinkService()

    private let exchanger: any PolarTokenExchanging
    private var heartRateCache: [DayKey: (fetched: Date, samples: [MeasuredValue])] = [:]
    private var nightlyCache: (fetched: Date, nights: [PolarAccessLink.NightlyRecharge])?
    private(set) var lastError: String?

    init(exchanger: any PolarTokenExchanging = DirectPolarTokenExchanger()) {
        self.exchanger = exchanger
    }

    // MARK: Verbinden

    /// Nach der Anmeldung: Schlüssel holen und dich bei Polar als Nutzer von MUKI registrieren.
    func connect(code: String) async throws {
        let token = try await exchanger.exchange(code: code)
        Keychain.set(token.accessToken, for: PolarSettings.KeychainAccount.accessToken)
        Keychain.set(token.userID.map { String($0) }, for: PolarSettings.KeychainAccount.userID)
        try await registerUser(token: token.accessToken)
        heartRateCache = [:]
        nightlyCache = nil
        lastError = nil
        await MainActor.run {
            UserDefaults.standard.set(true, forKey: PolarSettings.connectedKey)
            NotificationCenter.default.post(name: PolarSettings.didChange, object: nil)
        }
    }

    private func registerUser(token: String) async throws {
        let memberID = await MainActor.run { () -> String in
            if let id = UserDefaults.standard.string(forKey: PolarSettings.memberIDKey) { return id }
            let id = UUID().uuidString
            UserDefaults.standard.set(id, forKey: PolarSettings.memberIDKey)
            return id
        }
        var request = URLRequest(url: PolarAccessLink.apiBase.appending(path: "users"))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["member-id": memberID])
        let (_, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        // 409 = schon registriert (z. B. nach erneutem Verbinden) – in Ordnung.
        guard status == 200 || status == 201 || status == 409 else { throw PolarError.http(status, "users") }
    }

    /// Trennen: Zugang bei Polar widerrufen und alles lokal löschen (auch wenn Polar nicht erreichbar ist).
    func disconnect() async {
        if let token = Keychain.string(PolarSettings.KeychainAccount.accessToken),
           let userID = Keychain.string(PolarSettings.KeychainAccount.userID) {
            var request = URLRequest(url: PolarAccessLink.apiBase.appending(path: "users/\(userID)"))
            request.httpMethod = "DELETE"
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            _ = try? await URLSession.shared.data(for: request)
        }
        Keychain.set(nil, for: PolarSettings.KeychainAccount.accessToken)
        Keychain.set(nil, for: PolarSettings.KeychainAccount.userID)
        heartRateCache = [:]
        nightlyCache = nil
        await MainActor.run {
            UserDefaults.standard.set(false, forKey: PolarSettings.connectedKey)
            NotificationCenter.default.post(name: PolarSettings.didChange, object: nil)
        }
    }

    // MARK: Daten

    /// Durchgehender Puls (5-Minuten-Werte) für alle Tage im Zeitraum. Ohne Verbindung oder bei Fehlern leer.
    func heartRate(from: Date, to: Date, calendar: Calendar) async -> [MeasuredValue] {
        guard Keychain.string(PolarSettings.KeychainAccount.accessToken) != nil else { return [] }
        let today = DayKey(.now, calendar: calendar)
        var day = DayKey(from, calendar: calendar)
        let last = min(DayKey(to, calendar: calendar), today)
        var result: [MeasuredValue] = []
        while day <= last {
            result += await heartRate(on: day, today: today, calendar: calendar)
            day = day.adding(days: 1, calendar: calendar)
        }
        return result.filter { $0.date >= from && $0.date < to }
    }

    private func heartRate(on day: DayKey, today: DayKey, calendar: Calendar) async -> [MeasuredValue] {
        // Heute und gestern können noch nachkommen (Synchronisation), ältere Tage bleiben, wie sie sind.
        let maxAge: TimeInterval = day.days(until: today, calendar: calendar) <= 1 ? 120 : 6 * 3600
        if let cached = heartRateCache[day], Date.now.timeIntervalSince(cached.fetched) < maxAge { return cached.samples }
        do {
            guard let data = try await get("users/continuous-heart-rate/\(day.description)") else {
                heartRateCache[day] = (.now, [])
                return []
            }
            let response = try JSONDecoder().decode(PolarAccessLink.ContinuousHeartRate.self, from: data)
            let samples = PolarAccessLink.heartRateSamples(response, calendar: calendar)
            heartRateCache[day] = (.now, samples)
            lastError = nil
            return samples
        } catch {
            lastError = error.localizedDescription
            return heartRateCache[day]?.samples ?? []
        }
    }

    /// Nightly Recharge der letzten 28 Tage (HRV, Ø Puls und Atemfrequenz der Nacht).
    func nightlyRecharge() async -> [PolarAccessLink.NightlyRecharge] {
        guard Keychain.string(PolarSettings.KeychainAccount.accessToken) != nil else { return [] }
        if let cached = nightlyCache, Date.now.timeIntervalSince(cached.fetched) < 1800 { return cached.nights }
        do {
            let nights = try await get("users/nightly-recharge").map {
                try JSONDecoder().decode(PolarAccessLink.NightlyRechargeList.self, from: $0).recharges
            } ?? []
            nightlyCache = (.now, nights)
            return nights
        } catch {
            lastError = error.localizedDescription
            return nightlyCache?.nights ?? []
        }
    }

    /// GET mit Zugangsschlüssel. `nil` bei 204/404 (keine Daten für diesen Tag).
    private func get(_ path: String) async throws -> Data? {
        guard let token = Keychain.string(PolarSettings.KeychainAccount.accessToken) else { throw PolarError.notConnected }
        var request = URLRequest(url: PolarAccessLink.apiBase.appending(path: path))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200: return data
        case 204, 404: return nil
        default: throw PolarError.http(status, path)
        }
    }
}
