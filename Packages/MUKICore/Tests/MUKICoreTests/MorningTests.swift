import Foundation
import Testing
@testable import MUKICore

@Suite("Guten Morgen, Wetter & Jahreszeit")
struct MorningTests {
    let calendar = TestCalendar.utc

    @Test("Jahreszeiten und Weihnachtszeit")
    func seasons() {
        let dec = DayKey(year: 2026, month: 12, day: 5).date(hour: 9)
        #expect(Season.of(dec, calendar: calendar) == .winter)
        #expect(Season.isChristmasTime(dec, calendar: calendar))
        #expect(!Season.isChristmasTime(DayKey(year: 2026, month: 12, day: 28).date(hour: 9), calendar: calendar))
        #expect(Season.of(DayKey(year: 2026, month: 4, day: 1).date(hour: 9), calendar: calendar) == .spring)
        #expect(Season.of(DayKey(year: 2026, month: 7, day: 1).date(hour: 9), calendar: calendar) == .summer)
        #expect(Season.of(DayKey(year: 2026, month: 10, day: 1).date(hour: 9), calendar: calendar) == .autumn)
    }

    @Test("Advent: Winter-Optik und Mütze ab dem ersten Advent")
    func advent() {
        // 1. Advent 2026 = 29. November, 2027 = 28. November, 2025 = 30. November
        #expect(Season.firstAdvent(year: 2026, calendar: calendar) == DayKey(year: 2026, month: 11, day: 29).startDate(in: calendar))
        #expect(Season.firstAdvent(year: 2027, calendar: calendar) == DayKey(year: 2027, month: 11, day: 28).startDate(in: calendar))
        #expect(Season.firstAdvent(year: 2025, calendar: calendar) == DayKey(year: 2025, month: 11, day: 30).startDate(in: calendar))
        let saturday = DayKey(year: 2026, month: 11, day: 28).date(hour: 20)
        let sunday = DayKey(year: 2026, month: 11, day: 29).date(hour: 8)
        #expect(!Season.isChristmasTime(saturday, calendar: calendar))
        #expect(Season.look(saturday, calendar: calendar) == .autumn)
        #expect(Season.isChristmasTime(sunday, calendar: calendar))
        #expect(Season.look(sunday, calendar: calendar) == .winter)
        #expect(Season.look(DayKey(year: 2027, month: 1, day: 10).date(hour: 9), calendar: calendar) == .winter)
    }

    @Test("Open-Meteo lesen, Standort gerundet")
    func parse() throws {
        let json = """
        {"daily":{"time":["2026-11-30"],"weather_code":[61],"temperature_2m_max":[4.2],"temperature_2m_min":[-1.0],
        "precipitation_probability_max":[80],"wind_speed_10m_max":[22.5],"uv_index_max":[0.8]}}
        """
        let weather = try OpenMeteo.parse(Data(json.utf8))
        #expect(weather.condition == .rain)
        #expect(weather.minC == -1 && weather.maxC == 4.2)
        #expect(WeatherAdvice.advice(for: weather) == [.icy, .dressWarm, .umbrella])
        let url = try #require(OpenMeteo.url(latitude: 52.5163, longitude: 13.3777)?.absoluteString)
        #expect(url.contains("latitude=52.5") && url.contains("longitude=13.4"))
    }

    @Test("Tipps: Hitze, Sonne, Wind, schöner Tag")
    func advice() {
        let hot = DailyWeather(date: "", minC: 18, maxC: 31, precipitationProbability: 5, windMaxKmh: 10, uvIndexMax: 8, condition: .clear)
        #expect(WeatherAdvice.advice(for: hot) == [.sunscreen, .hot])
        let mild = DailyWeather(date: "", minC: 10, maxC: 19, precipitationProbability: 10, windMaxKmh: 12, uvIndexMax: 4, condition: .partlyCloudy)
        #expect(WeatherAdvice.advice(for: mild) == [.niceDay])
        let storm = DailyWeather(date: "", minC: 6, maxC: 11, precipitationProbability: 30, windMaxKmh: 55, uvIndexMax: 1, condition: .cloudy)
        #expect(WeatherAdvice.advice(for: storm) == [.windy])
        #expect(DailyWeather.condition(wmoCode: 73) == .snow)
        #expect(DailyWeather.condition(wmoCode: 95) == .thunderstorm)
    }

    @Test("Gruß: morgens, einmal am Tag, nach dem Aufwachen")
    func greeting() {
        let morning = DayKey.at(0).date(hour: 7, minute: 30)
        let woke = DayKey.at(0).date(hour: 6, minute: 45)
        #expect(MorningGreeting.shouldGreet(now: morning, lastGreetedDay: nil, lastNightEnd: woke, calendar: calendar))
        #expect(!MorningGreeting.shouldGreet(now: morning, lastGreetedDay: .at(0), lastNightEnd: woke, calendar: calendar))
        #expect(!MorningGreeting.shouldGreet(now: DayKey.at(0).date(hour: 14), lastGreetedDay: nil, lastNightEnd: woke, calendar: calendar))
        #expect(!MorningGreeting.shouldGreet(now: morning, lastGreetedDay: nil, lastNightEnd: DayKey.at(-1).date(hour: 7), calendar: calendar))
        #expect(MorningGreeting.shouldGreet(now: morning, lastGreetedDay: .at(-1), lastNightEnd: nil, calendar: calendar))
    }

    @Test("Nacht einordnen und Abschlusssatz rotieren")
    func nightAndRotation() {
        #expect(MorningGreeting.nightRating(asleep: 7.5 * 3600) == .good)
        #expect(MorningGreeting.nightRating(asleep: 6.2 * 3600) == .okay)
        #expect(MorningGreeting.nightRating(asleep: 5 * 3600) == .low)
        let a = MorningGreeting.rotatingIndex(day: DayKey(year: 2026, month: 11, day: 29), count: 8, calendar: calendar)
        let b = MorningGreeting.rotatingIndex(day: DayKey(year: 2026, month: 11, day: 30), count: 8, calendar: calendar)
        #expect(a != b)
        #expect((0..<8).contains(a))
    }
}
