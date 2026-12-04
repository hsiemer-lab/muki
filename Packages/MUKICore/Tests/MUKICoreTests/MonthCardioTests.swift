import Foundation
import Testing
@testable import MUKICore

@Suite("Monatsübersicht")
struct MonthSummaryTests {
    let calendar = TestCalendar.utc

    @Test("November 2026: 30 Tage, beginnt Sonntag → 6 Leerfelder")
    func layout() {
        let month = DayKey(year: 2026, month: 11, day: 17)
        #expect(MonthSummary.days(in: month, calendar: calendar).count == 30)
        #expect(MonthSummary.mondayIndex(of: DayKey(year: 2026, month: 11, day: 1), calendar: calendar) == 6)
        #expect(MonthSummary.adding(months: 1, to: month, calendar: calendar) == DayKey(year: 2026, month: 12, day: 1))
        #expect(MonthSummary.adding(months: -11, to: month, calendar: calendar) == DayKey(year: 2025, month: 12, day: 1))
    }

    @Test("Schnitt nur über vollständige, vergangene Tage; Fortschritt gegen Ziel; Trend im Monat")
    func summary() {
        let month = DayKey(year: 2026, month: 11, day: 1)
        let today = DayKey(year: 2026, month: 11, day: 10)
        let intake = [
            DailyIntakeRecord(day: DayKey(year: 2026, month: 11, day: 2), kcal: 2000, proteinGrams: 150, isComplete: true),
            DailyIntakeRecord(day: DayKey(year: 2026, month: 11, day: 3), kcal: 2400, proteinGrams: 170, isComplete: true),
            DailyIntakeRecord(day: DayKey(year: 2026, month: 11, day: 4), kcal: 600, proteinGrams: 30, isComplete: false),
            DailyIntakeRecord(day: today, kcal: 900, proteinGrams: 60, isComplete: true),
        ]
        let trend = [
            TrendPoint(day: DayKey(year: 2026, month: 10, day: 31), measured: nil, trend: 86),
            TrendPoint(day: DayKey(year: 2026, month: 11, day: 9), measured: nil, trend: 85.2),
        ]
        let summary = MonthSummary.build(
            month: month, today: today, intake: intake, targetKcal: 2000,
            trainingDays: [DayKey(year: 2026, month: 11, day: 3)], sleepByDay: [:], weightTrend: trend, calendar: calendar
        )
        #expect(summary.averageKcal == 2200)
        #expect(summary.averageProtein == 160)
        #expect(summary.loggedDays == 4)
        #expect(summary.trainingDays == 1)
        #expect(summary.days[2].progress == 1.2)
        #expect(summary.days[3].progress == nil)
        #expect(summary.days[20].isFuture)
        #expect(abs((summary.trendChangeKg ?? 0) + 0.8) < 0.001)
    }
}

@Suite("Cardio")
struct CardioTests {
    func point(_ lat: Double, _ lon: Double, _ t: Double, accuracy: Double = 5, altitude: Double? = nil) -> RoutePoint {
        RoutePoint(latitude: lat, longitude: lon, altitude: altitude, time: Date(timeIntervalSince1970: t), horizontalAccuracy: accuracy)
    }

    @Test("MET aus Geschwindigkeit bzw. Intensität, kcal = MET × kg × h")
    func energy() {
        #expect(CardioEnergy.met(activity: .running, speedKmh: 10, intensity: .moderate) == 9.8)
        #expect(CardioEnergy.met(activity: .walking, speedKmh: 5, intensity: .moderate) == 3.5)
        #expect(CardioEnergy.met(activity: .cycling, speedKmh: 20, intensity: .moderate) == 8.0)
        #expect(CardioEnergy.met(activity: .crossTrainer, speedKmh: nil, intensity: .vigorous) == 6.8)
        #expect(CardioEnergy.kcal(met: 10, weightKg: 80, duration: 1800) == 400)
    }

    @Test("Strecke: 0,01° Breite ≈ 1112 m, Pausen-Abschnitte werden nicht verbunden")
    func distance() {
        let a = point(52.0, 13.0, 0), b = point(52.01, 13.0, 300)
        #expect(abs(RouteMath.distance(a, b) - 1112) < 3)
        let c = point(52.05, 13.0, 900), d = point(52.06, 13.0, 1200)
        #expect(abs(RouteMath.totalDistance([[a, b], [c, d]]) - 2224) < 6)
        #expect(RouteMath.pace(distanceMeters: 5000, movingTime: 1500) == 300)
        #expect(RouteMath.speedKmh(distanceMeters: 10000, movingTime: 3600) == 10)
    }

    @Test("Ungenaue Punkte und GPS-Sprünge werden verworfen")
    func filter() {
        let a = point(52.0, 13.0, 0)
        #expect(RouteMath.accept(a, after: nil, activity: .running))
        #expect(!RouteMath.accept(point(52.0, 13.0, 1, accuracy: 60), after: a, activity: .running))
        #expect(!RouteMath.accept(point(52.01, 13.0, 10), after: a, activity: .running)) // 1,1 km in 10 s
        #expect(RouteMath.accept(point(52.0005, 13.0, 20), after: a, activity: .running))
    }

    @Test("Höhenmeter ignorieren Rauschen unter 3 m")
    func elevation() {
        let points = [100.0, 101, 99, 104, 103, 110, 108].enumerated().map { point(52, 13, Double($0.offset), altitude: $0.element) }
        #expect(RouteMath.elevationGain([points]) == 10) // Bezug bleibt 100 (99 ist nur −1): 100 → 104 (+4), 104 → 110 (+6)
    }

    @Test("Uhr: Pausen zählen nicht zur Bewegungszeit")
    func clock() {
        var clock = ActivityClock(startedAt: Date(timeIntervalSince1970: 0))
        clock.pause(at: Date(timeIntervalSince1970: 600))
        #expect(clock.movingTime(at: Date(timeIntervalSince1970: 900)) == 600)
        clock.resume(at: Date(timeIntervalSince1970: 900))
        #expect(clock.movingTime(at: Date(timeIntervalSince1970: 1500)) == 1200)
    }
}
