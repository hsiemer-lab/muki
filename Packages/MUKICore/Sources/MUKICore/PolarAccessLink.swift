import Foundation

/// Polar AccessLink (API v3): Anmeldung, Antworten lesen und Pulswerte mit Apple Health zusammenführen.
/// Reine Logik ohne Netzwerk – das Netzwerk liegt in der App (`PolarAccessLinkService`).
/// Doku: https://www.polar.com/accesslink-api/
public enum PolarAccessLink {
    public static let authorizationURL = URL(string: "https://flow.polar.com/oauth2/authorization")!
    public static let tokenURL = URL(string: "https://polarremote.com/v2/oauth2/token")!
    public static let apiBase = URL(string: "https://www.polaraccesslink.com/v3")!
    /// Rücksprung in die App nach der Anmeldung. Genau so bei admin.polaraccesslink.com eintragen.
    public static let redirectURI = "muki://polar-callback"
    public static let callbackScheme = "muki"
    public static let scope = "accesslink.read_all"

    // MARK: Anmeldung (OAuth2)

    /// Adresse der Polar-Anmeldeseite. Ohne `redirect_uri` und `scope` nimmt Polar die beim Client
    /// hinterlegte Redirect-URL – so kann keine abweichende Schreibweise zu „Hoppla, ein Fehler“ führen.
    public static func authorizationRequest(clientID: String, state: String, sendRedirectURI: Bool = false) -> URL {
        var components = URLComponents(url: authorizationURL, resolvingAgainstBaseURL: false)!
        var items = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: clientID),
        ]
        if sendRedirectURI {
            items.append(URLQueryItem(name: "redirect_uri", value: redirectURI))
            items.append(URLQueryItem(name: "scope", value: scope))
        }
        items.append(URLQueryItem(name: "state", value: state))
        components.queryItems = items
        return components.url!
    }

    public enum CallbackError: Error, Equatable {
        /// Polar meldet einen Fehler (z. B. „access_denied“, wenn du abbrichst).
        case denied(String)
        /// Der Rücksprung gehört nicht zu dieser Anmeldung (Schutz vor untergeschobenen Codes).
        case stateMismatch
        case missingCode
    }

    /// Liest den Code aus dem Rücksprung `muki://polar-callback?code=…&state=…`.
    public static func code(fromCallback url: URL, expectedState: String) throws -> String {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        if let error = value("error") { throw CallbackError.denied(error) }
        guard value("state") == expectedState else { throw CallbackError.stateMismatch }
        guard let code = value("code"), !code.isEmpty else { throw CallbackError.missingCode }
        return code
    }

    /// `Authorization: Basic base64(client_id:client_secret)` für den Schlüsseltausch.
    public static func basicAuthorization(clientID: String, clientSecret: String) -> String {
        "Basic " + Data("\(clientID):\(clientSecret)".utf8).base64EncodedString()
    }

    /// Formular für den Schlüsseltausch. `redirect_uri` nur, wenn sie auch bei der Anmeldung mitgeschickt wurde.
    public static func tokenRequestBody(code: String, sendRedirectURI: Bool = false) -> Data {
        var components = URLComponents()
        components.queryItems = [
            URLQueryItem(name: "grant_type", value: "authorization_code"),
            URLQueryItem(name: "code", value: code),
        ]
        if sendRedirectURI { components.queryItems?.append(URLQueryItem(name: "redirect_uri", value: redirectURI)) }
        return Data((components.percentEncodedQuery ?? "").utf8)
    }

    public struct Token: Decodable, Sendable, Equatable {
        public let accessToken: String
        public let userID: Int?
        public let expiresIn: Int?

        enum CodingKeys: String, CodingKey {
            case accessToken = "access_token"
            case userID = "x_user_id"
            case expiresIn = "expires_in"
        }

        public init(accessToken: String, userID: Int?, expiresIn: Int?) {
            self.accessToken = accessToken
            self.userID = userID
            self.expiresIn = expiresIn
        }
    }

    // MARK: Durchgehender Puls

    /// Antwort von `GET /v3/users/continuous-heart-rate/{date}`: Werte im 5-Minuten-Takt, Uhrzeit des Tages.
    public struct ContinuousHeartRate: Decodable, Sendable {
        public struct Sample: Decodable, Sendable {
            public let heartRate: Double
            public let sampleTime: String

            enum CodingKeys: String, CodingKey {
                case heartRate = "heart_rate"
                case sampleTime = "sample_time"
            }
        }

        public let date: String
        public let samples: [Sample]

        enum CodingKeys: String, CodingKey {
            case date
            case samples = "heart_rate_samples"
        }

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            date = try container.decode(String.self, forKey: .date)
            samples = try container.decodeIfPresent([Sample].self, forKey: .samples) ?? []
        }
    }

    /// Pulswerte als Zeitpunkte. Polar liefert die Uhrzeit des Geräts, deshalb im Kalender des iPhones.
    public static func heartRateSamples(_ response: ContinuousHeartRate, calendar: Calendar) -> [MeasuredValue] {
        guard let day = DayKey(string: response.date) else { return [] }
        let start = day.startDate(in: calendar)
        return response.samples.compactMap { sample in
            guard sample.heartRate > 0, let seconds = secondsOfDay(sample.sampleTime) else { return nil }
            return MeasuredValue(date: start.addingTimeInterval(seconds), value: sample.heartRate)
        }
        .sorted { $0.date < $1.date }
    }

    /// „HH:mm:ss“ oder „HH:mm“ → Sekunden seit Mitternacht.
    static func secondsOfDay(_ text: String) -> TimeInterval? {
        let parts = text.split(separator: ":").map { Double($0) }
        guard parts.count >= 2, parts.allSatisfy({ $0 != nil }) else { return nil }
        let hours = parts[0]!, minutes = parts[1]!, seconds = parts.count > 2 ? parts[2]! : 0
        guard (0..<24).contains(hours), (0..<60).contains(minutes), (0..<61).contains(seconds) else { return nil }
        return hours * 3600 + minutes * 60 + seconds
    }

    // MARK: Nightly Recharge

    /// Eine Nacht aus `GET /v3/users/nightly-recharge`.
    public struct NightlyRecharge: Decodable, Sendable, Equatable {
        public let date: String
        /// Ø Puls in den ersten Stunden des Schlafs (bpm).
        public let heartRateAverage: Double?
        /// Ø Herzfrequenzvariabilität (RMSSD, ms).
        public let hrvAverage: Double?
        /// Ø Atemfrequenz (Atemzüge pro Minute).
        public let breathingRateAverage: Double?
        /// Polars Gesamtbewertung 1–6.
        public let status: Int?

        enum CodingKeys: String, CodingKey {
            case date
            case heartRateAverage = "heart_rate_avg"
            case hrvAverage = "heart_rate_variability_avg"
            case breathingRateAverage = "breathing_rate_avg"
            case status = "nightly_recharge_status"
        }

        public init(date: String, heartRateAverage: Double?, hrvAverage: Double?, breathingRateAverage: Double?, status: Int?) {
            self.date = date
            self.heartRateAverage = heartRateAverage
            self.hrvAverage = hrvAverage
            self.breathingRateAverage = breathingRateAverage
            self.status = status
        }

        public var day: DayKey? { DayKey(string: date) }
    }

    /// Liste `{"recharges": [...]}`.
    public struct NightlyRechargeList: Decodable, Sendable {
        public let recharges: [NightlyRecharge]

        public init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            recharges = try container.decodeIfPresent([NightlyRecharge].self, forKey: .recharges) ?? []
        }

        enum CodingKeys: String, CodingKey { case recharges }
    }

    // MARK: Zusammenführen

    /// Ergänzt Apple-Health-Pulswerte um Polar-Werte. Ein Polar-Wert steht für die folgenden `window` Sekunden;
    /// gibt es darin schon einen Wert aus Apple Health (z. B. dichter Trainingspuls), hat Apple Health Vorrang.
    public static func merge(health: [MeasuredValue], polar: [MeasuredValue], window: TimeInterval = 300) -> [MeasuredValue] {
        guard !polar.isEmpty else { return health }
        let healthDates = health.map(\.date).sorted()
        func healthCovers(_ start: Date) -> Bool {
            // Binäre Suche: erster Apple-Health-Wert ab `start`.
            var low = 0, high = healthDates.count
            while low < high {
                let mid = (low + high) / 2
                if healthDates[mid] < start { low = mid + 1 } else { high = mid }
            }
            return low < healthDates.count && healthDates[low] < start.addingTimeInterval(window)
        }
        let additions = polar.filter { !healthCovers($0.date) }
        return (health + additions).sorted { $0.date < $1.date }
    }

    /// Nachtwerte je Tag. Polar ordnet die Nacht dem Tag des Aufwachens zu – wie MUKIs Schlaf.
    public static func nightlyByDay(_ nights: [NightlyRecharge], _ value: KeyPath<NightlyRecharge, Double?>) -> [DayKey: Double] {
        var result: [DayKey: Double] = [:]
        for night in nights {
            guard let day = night.day, let number = night[keyPath: value], number > 0 else { continue }
            result[day] = number
        }
        return result
    }

    /// Ergänzt Tageswerte aus Apple Health nur dort, wo Apple Health nichts hat.
    public static func fill(_ base: [DayKey: Double], with extra: [DayKey: Double]) -> [DayKey: Double] {
        base.merging(extra) { health, _ in health }
    }

    /// Stundenwerte (Ø und Spitze) aus einem Pulsverlauf.
    public static func hourly(_ samples: [MeasuredValue], calendar: Calendar) -> [HourlyHeartRate] {
        var groups: [Date: [Double]] = [:]
        for sample in samples {
            guard let hour = calendar.dateInterval(of: .hour, for: sample.date)?.start else { continue }
            groups[hour, default: []].append(sample.value)
        }
        return groups.keys.sorted().compactMap { hour in
            guard let values = groups[hour], let maximum = values.max() else { return nil }
            return HourlyHeartRate(hour: hour, average: values.reduce(0, +) / Double(values.count), max: maximum)
        }
    }
}
