import Foundation

// MARK: - Jahreszeit

/// Meteorologische Jahreszeiten (Nordhalbkugel) plus Advents- und Weihnachtszeit für Deko.
public enum Season: String, Sendable, CaseIterable {
    case winter, spring, summer, autumn

    public static func of(_ date: Date, calendar: Calendar) -> Season {
        switch calendar.component(.month, from: date) {
        case 3...5: .spring
        case 6...8: .summer
        case 9...11: .autumn
        default: .winter
        }
    }

    /// Erster Advent: der Sonntag zwischen 27. November und 3. Dezember.
    public static func firstAdvent(year: Int, calendar: Calendar) -> Date? {
        for day in 27...33 {
            let parts = DateComponents(year: year, month: day <= 30 ? 11 : 12, day: day <= 30 ? day : day - 30)
            if let date = calendar.date(from: parts), calendar.component(.weekday, from: date) == 1 {
                return calendar.startOfDay(for: date)
            }
        }
        return nil
    }

    /// Vom ersten Advent bis 26. Dezember: Weihnachtsdeko (Mütze am Icon).
    public static func isChristmasTime(_ date: Date, calendar: Calendar) -> Bool {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, month >= 11 else { return false }
        if month == 12, (parts.day ?? 0) > 26 { return false }
        guard let advent = firstAdvent(year: year, calendar: calendar) else { return false }
        return date >= advent
    }

    /// Jahreszeit für die Optik: Winter beginnt schon mit dem ersten Advent.
    public static func look(_ date: Date, calendar: Calendar) -> Season {
        isChristmasTime(date, calendar: calendar) ? .winter : of(date, calendar: calendar)
    }
}

// MARK: - Wetter

/// Tagesvorhersage (z. B. von Open-Meteo), schon in MUKI-Einheiten.
public struct DailyWeather: Sendable, Equatable, Codable {
    public enum Condition: String, Sendable, Codable {
        case clear, partlyCloudy, cloudy, fog, drizzle, rain, snow, thunderstorm
    }

    public let date: String
    public let minC: Double
    public let maxC: Double
    /// Höchste Regenwahrscheinlichkeit des Tages in % (0–100).
    public let precipitationProbability: Double
    public let windMaxKmh: Double
    public let uvIndexMax: Double?
    public let condition: Condition

    public init(date: String, minC: Double, maxC: Double, precipitationProbability: Double, windMaxKmh: Double, uvIndexMax: Double?, condition: Condition) {
        self.date = date
        self.minC = minC
        self.maxC = maxC
        self.precipitationProbability = precipitationProbability
        self.windMaxKmh = windMaxKmh
        self.uvIndexMax = uvIndexMax
        self.condition = condition
    }

    /// WMO-Wettercode (Open-Meteo) → Zustand.
    public static func condition(wmoCode code: Int) -> Condition {
        switch code {
        case 0: .clear
        case 1, 2: .partlyCloudy
        case 3: .cloudy
        case 45, 48: .fog
        case 51...57: .drizzle
        case 61...67, 80...82: .rain
        case 71...77, 85, 86: .snow
        case 95...99: .thunderstorm
        default: .cloudy
        }
    }
}

/// Liest die Tagesvorhersage von Open-Meteo (kostenlos, ohne Schlüssel).
public enum OpenMeteo {
    /// Standort auf 0,1° gerundet (ca. 10 km) – genauer braucht es fürs Wetter nicht.
    public static func roundedCoordinate(_ value: Double) -> Double {
        (value * 10).rounded() / 10
    }

    public static func url(latitude: Double, longitude: Double) -> URL? {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        components?.queryItems = [
            URLQueryItem(name: "latitude", value: String(roundedCoordinate(latitude))),
            URLQueryItem(name: "longitude", value: String(roundedCoordinate(longitude))),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,wind_speed_10m_max,uv_index_max"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: "1"),
        ]
        return components?.url
    }

    public enum ParseError: Error { case invalid }

    public static func parse(_ data: Data) throws -> DailyWeather {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let daily = root["daily"] as? [String: Any] else { throw ParseError.invalid }
        func first(_ key: String) -> Double? {
            (daily[key] as? [Any])?.first.flatMap { ($0 as? NSNumber)?.doubleValue }
        }
        guard let min = first("temperature_2m_min"), let max = first("temperature_2m_max") else { throw ParseError.invalid }
        let date = (daily["time"] as? [String])?.first ?? ""
        return DailyWeather(
            date: date, minC: min, maxC: max,
            precipitationProbability: first("precipitation_probability_max") ?? 0,
            windMaxKmh: first("wind_speed_10m_max") ?? 0,
            uvIndexMax: first("uv_index_max"),
            condition: DailyWeather.condition(wmoCode: Int(first("weather_code") ?? 3))
        )
    }
}

/// Lockere Tipps zum Wetter – die Formulierung macht die App.
public enum WeatherAdvice: Sendable, Equatable {
    case icy          // Glätte möglich (Tiefstwert ≤ 0 °C und Niederschlag)
    case freezing     // Frost
    case dressWarm    // Höchstwert < 8 °C
    case umbrella     // Regen ≥ 50 % oder Regen/Gewitter
    case snow
    case windy        // Böen ≥ 40 km/h
    case sunscreen    // UV ≥ 6
    case hot          // Höchstwert ≥ 28 °C → trinken
    case niceDay      // schön und mild

    public static func advice(for weather: DailyWeather) -> [WeatherAdvice] {
        var result: [WeatherAdvice] = []
        let wet = weather.precipitationProbability >= 50 || [.rain, .drizzle, .thunderstorm, .snow].contains(weather.condition)
        if weather.minC <= 0 && wet { result.append(.icy) } else if weather.minC <= 0 { result.append(.freezing) }
        if weather.condition == .snow { result.append(.snow) }
        if weather.maxC < 8 { result.append(.dressWarm) }
        if wet && weather.condition != .snow { result.append(.umbrella) }
        if weather.windMaxKmh >= 40 { result.append(.windy) }
        if let uv = weather.uvIndexMax, uv >= 6 { result.append(.sunscreen) }
        if weather.maxC >= 28 { result.append(.hot) }
        if result.isEmpty, weather.maxC >= 15, [.clear, .partlyCloudy].contains(weather.condition) { result.append(.niceDay) }
        return result
    }
}

// MARK: - Wann der Gruß kommt

public enum MorningGreeting {
    /// Zeitfenster für den Gruß.
    public static let window = 4..<12

    /// Gruß einmal pro Tag, morgens, und nur wenn die Nacht heute zu Ende ging
    /// (oder es keine Schlafdaten gibt – dann beim ersten Öffnen am Morgen).
    public static func shouldGreet(now: Date, lastGreetedDay: DayKey?, lastNightEnd: Date?, calendar: Calendar) -> Bool {
        let hour = calendar.component(.hour, from: now)
        guard window.contains(hour) else { return false }
        let today = DayKey(now, calendar: calendar)
        if lastGreetedDay == today { return false }
        if let lastNightEnd {
            return calendar.isDate(lastNightEnd, inSameDayAs: now) && lastNightEnd <= now
        }
        return true
    }

    /// Einordnung einer einzelnen Nacht: ≥ 7 h gut (AASM/SRS), 6–7 h solide, darunter knapp.
    public static func nightRating(asleep: TimeInterval) -> SleepAnalysis.Rating {
        switch asleep {
        case 25_200...: .good
        case 21_600..<25_200: .okay
        default: .low
        }
    }

    /// Abschlusssatz wechselt täglich, bleibt aber am selben Tag gleich.
    public static func rotatingIndex(day: DayKey, count: Int, calendar: Calendar) -> Int {
        guard count > 0 else { return 0 }
        let ordinal = calendar.ordinality(of: .day, in: .year, for: day.startDate(in: calendar)) ?? 1
        return (ordinal + day.year) % count
    }
}
