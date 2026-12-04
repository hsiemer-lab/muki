import CoreLocation
import Foundation
import MUKICore

/// Einstellungen für Guten-Morgen-Gruß, Wetter und Jahreszeiten-Optik.
enum MorningSettings {
    /// Gruß beim ersten Öffnen am Morgen.
    static let greetingKey = "morning.greeting"
    /// Mitteilung, sobald Apple Health das Ende der Nacht meldet.
    static let notifyKey = "morning.notify"
    /// Wetter von Open-Meteo (braucht den ungefähren Standort).
    static let weatherKey = "morning.weather"
    /// Schneefall & Co. je nach Jahreszeit.
    static let seasonalLookKey = "season.look"
    /// App-Symbol mit Weihnachtsmütze im Advent.
    static let seasonalIconKey = "season.icon"

    static let greetedDayKey = "morning.greetedDay"
    static let notifiedDayKey = "morning.notifiedDay"

    static func registerDefaults(in defaults: UserDefaults = .standard) {
        defaults.register(defaults: [
            greetingKey: true,
            notifyKey: false,
            weatherKey: false,
            seasonalLookKey: true,
            seasonalIconKey: true,
        ])
    }

    static var lastGreetedDay: DayKey? {
        UserDefaults.standard.string(forKey: greetedDayKey).flatMap(DayKey.init(string:))
    }

    static func markGreeted(_ day: DayKey) {
        UserDefaults.standard.set(day.description, forKey: greetedDayKey)
    }
}

/// Holt die Tagesvorhersage bei Open-Meteo (kostenlos, ohne Schlüssel, ohne Konto).
/// Gesendet wird nur der auf ca. 10 km gerundete Ort. Ergebnis wird pro Tag zwischengespeichert.
enum WeatherService {
    private static let latitudeKey = "weather.latitude"
    private static let longitudeKey = "weather.longitude"
    private static let cacheKey = "weather.cache"
    private static let cacheDayKey = "weather.cacheDay"

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: MorningSettings.weatherKey) }

    /// Gespeicherter (gerundeter) Ort, falls schon einmal bestimmt.
    static var storedCoordinate: (latitude: Double, longitude: Double)? {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: latitudeKey) != nil else { return nil }
        return (defaults.double(forKey: latitudeKey), defaults.double(forKey: longitudeKey))
    }

    static func store(_ location: CoarseLocation.Coordinate) {
        let defaults = UserDefaults.standard
        defaults.set(OpenMeteo.roundedCoordinate(location.latitude), forKey: latitudeKey)
        defaults.set(OpenMeteo.roundedCoordinate(location.longitude), forKey: longitudeKey)
    }

    static func forget() {
        let defaults = UserDefaults.standard
        for key in [latitudeKey, longitudeKey, cacheKey, cacheDayKey] { defaults.removeObject(forKey: key) }
    }

    /// Wetter von heute aus dem Zwischenspeicher.
    static func cached(for day: DayKey) -> DailyWeather? {
        let defaults = UserDefaults.standard
        guard defaults.string(forKey: cacheDayKey) == day.description,
              let data = defaults.data(forKey: cacheKey) else { return nil }
        return try? JSONDecoder().decode(DailyWeather.self, from: data)
    }

    /// Heutiges Wetter. `refreshLocation` nur im Vordergrund (fragt beim ersten Mal nach dem Standort).
    static func today(refreshLocation: Bool) async -> DailyWeather? {
        guard isEnabled else { return nil }
        let day = DayKey(.now, calendar: .current)
        if let cached = cached(for: day) { return cached }
        if refreshLocation || storedCoordinate == nil, let location = await CoarseLocation.current() {
            store(location)
        }
        guard let coordinate = storedCoordinate,
              let url = OpenMeteo.url(latitude: coordinate.latitude, longitude: coordinate.longitude) else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("MUKI/1.0 (privat)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let weather = try? OpenMeteo.parse(data) else { return nil }
        if let encoded = try? JSONEncoder().encode(weather) {
            UserDefaults.standard.set(encoded, forKey: cacheKey)
            UserDefaults.standard.set(day.description, forKey: cacheDayKey)
        }
        return weather
    }
}

/// Einmalige, grobe Standortbestimmung (nur wenn die App offen ist).
enum CoarseLocation {
    struct Coordinate: Sendable {
        let latitude: Double
        let longitude: Double
    }

    @MainActor
    static func current(timeout: Duration = .seconds(8)) async -> Coordinate? {
        let session = CLServiceSession(authorization: .whenInUse)
        defer { session.invalidate() }
        return await withTaskGroup(of: Coordinate?.self) { group in
            group.addTask {
                do {
                    for try await update in CLLocationUpdate.liveUpdates(.default) {
                        if let location = update.location {
                            return Coordinate(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
                        }
                        if update.authorizationDenied || update.authorizationDeniedGlobally || update.authorizationRestricted { return nil }
                    }
                } catch {}
                return nil
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }
}
