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

/// Adresse des Polar-Anmeldedienstes (Cloudflare Worker, `server/polar-worker`).
/// Steht in Info.plist unter `MUKIPolarService` (z. B. https://muki-polar.<konto>.workers.dev);
/// leer = Anmeldung in der App nicht verfügbar.
enum PolarConfig {
    static var serviceURL: URL? {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "MUKIPolarService") as? String,
              !text.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return URL(string: text.trimmingCharacters(in: .whitespaces))
    }

    /// Client-ID von MUKI bei Polar (öffentlich, steht in jeder Anmeldeadresse). Info.plist `MUKIPolarClientID`.
    static var clientID: String? {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "MUKIPolarClientID") as? String,
              !text.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        return text.trimmingCharacters(in: .whitespaces)
    }
}

/// Nur für eigene Xcode-Builds (Debug): übernimmt einen am Mac per Skript geholten Zugangsschlüssel
/// aus `MUKI/PolarSecrets.plist` in den Keychain. In Release-Builds (TestFlight/App Store) wird nichts gelesen,
/// sonst wären andere mit deinem Polar-Konto verbunden. Der Keychain-Eintrag übersteht App-Updates,
/// die Datei kann nach dem ersten Start also auch gelöscht werden.
enum PolarSecretsImporter {
    static func importIfPresent(bundle: Bundle = .main) {
        // Aufräumen: frühere Versionen legten Client-ID und Secret auf dem iPhone ab.
        Keychain.set(nil, for: PolarSettings.KeychainAccount.clientID)
        Keychain.set(nil, for: PolarSettings.KeychainAccount.clientSecret)
        #if DEBUG
        let values = bundle.url(forResource: "PolarSecrets", withExtension: "plist")
            .flatMap { NSDictionary(contentsOf: $0) as? [String: Any] } ?? [:]
        let token = (values["AccessToken"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let userID = (values["UserID"] as? String) ?? (values["UserID"] as? Int).map { String($0) } ?? ""
        guard !token.isEmpty, Keychain.string(PolarSettings.KeychainAccount.accessToken) != token else { return }
        Keychain.set(token, for: PolarSettings.KeychainAccount.accessToken)
        Keychain.set(userID.isEmpty ? nil : userID, for: PolarSettings.KeychainAccount.userID)
        UserDefaults.standard.set(true, forKey: PolarSettings.connectedKey)
        #endif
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
        case .missingCredentials: String(localized: "Der Polar-Anmeldedienst ist in dieser App-Version nicht eingerichtet.")
        case .notConnected: String(localized: "Polar ist nicht verbunden.")
        case .http(let status, let path): String(localized: "Polar antwortet mit Fehler \(String(status)) (\(path)).")
        }
    }
}

/// Schlüsseltausch über den MUKI-Anmeldedienst (Cloudflare Worker). Nur der Dienst kennt das Client Secret.
struct ServicePolarTokenExchanger: PolarTokenExchanging {
    func exchange(code: String) async throws -> PolarAccessLink.Token {
        guard let base = PolarConfig.serviceURL else { throw PolarError.missingCredentials }
        var request = URLRequest(url: base.appending(path: "polar/token"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["code": code])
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

    init(exchanger: any PolarTokenExchanging = ServicePolarTokenExchanger()) {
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

    private func markDisconnected() async {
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
    /// 403 heißt nur „für diese Daten keine Berechtigung“ und trennt nie. Bei 401 prüft MUKI erst
    /// über das Nutzerprofil, ob der Zugang wirklich widerrufen ist – ein einzelner Fehler meldet nicht ab.
    private func get(_ path: String) async throws -> Data? {
        let (status, data) = try await request(path)
        switch status {
        case 200: return data
        case 204, 404: return nil
        case 401:
            if await accessRevoked() {
                await markDisconnected()
                throw PolarError.notConnected
            }
            throw PolarError.http(status, path)
        default: throw PolarError.http(status, path)
        }
    }

    private func request(_ path: String) async throws -> (Int, Data) {
        guard let token = Keychain.string(PolarSettings.KeychainAccount.accessToken) else { throw PolarError.notConnected }
        var request = URLRequest(url: PolarAccessLink.apiBase.appending(path: path))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: request)
        return ((response as? HTTPURLResponse)?.statusCode ?? 0, data)
    }

    /// Widerrufen nur, wenn auch das Nutzerprofil mit 401 abgelehnt wird (Netzfehler zählen nicht).
    private func accessRevoked() async -> Bool {
        guard let userID = Keychain.string(PolarSettings.KeychainAccount.userID) else { return false }
        guard let (status, _) = try? await request("users/\(userID)") else { return false }
        return status == 401
    }
}
