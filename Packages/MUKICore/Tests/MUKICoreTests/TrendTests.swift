import Foundation
import Testing
@testable import MUKICore

@Suite("Gewichtstrend (EMA)")
struct TrendTests {
    let calendar = TestCalendar.utc

    @Test("Pro Tag zählt die früheste Messung")
    func earliestMeasurementWins() {
        let day = DayKey.at(0)
        let measurements = [
            MeasuredValue(date: day.date(hour: 19), value: 81.4),
            MeasuredValue(date: day.date(hour: 6, minute: 30), value: 80.2),
            MeasuredValue(date: day.date(hour: 12), value: 80.9),
            MeasuredValue(date: DayKey.at(1).date(hour: 7), value: 80.0),
        ]
        let daily = TrendCalculator.firstMeasurementPerDay(measurements, calendar: calendar)
        #expect(daily[day] == 80.2)
        #expect(daily[.at(1)] == 80.0)
        #expect(daily.count == 2)
    }

    @Test("EMA mit α = 0,1 rechnet exakt")
    func emaValues() {
        let daily: [DayKey: Double] = [.at(0): 80, .at(1): 81, .at(2): 79]
        let points = TrendCalculator.exponentialTrend(daily: daily, calendar: calendar)
        #expect(points.count == 3)
        #expect(points[0].trend == 80)
        #expect(abs(points[1].trend - 80.1) < 1e-9)        // 80 + 0,1 · (81 − 80)
        #expect(abs(points[2].trend - 79.99) < 1e-9)       // 80,1 + 0,1 · (79 − 80,1)
    }

    @Test("Fehlende Tage: Trend wird fortgeschrieben, nicht interpoliert")
    func gapsCarryForward() {
        let daily: [DayKey: Double] = [.at(0): 80, .at(4): 90]
        let points = TrendCalculator.exponentialTrend(daily: daily, calendar: calendar)
        #expect(points.map(\.day) == (0...4).map { DayKey.at($0) })
        #expect(points[1].trend == 80 && points[1].measured == nil)
        #expect(points[3].trend == 80)
        #expect(abs(points[4].trend - 81) < 1e-9)
    }

    @Test("Trend reicht bis zum gewünschten Endtag")
    func extendsToEndDay() {
        let daily: [DayKey: Double] = [.at(0): 80]
        let points = TrendCalculator.exponentialTrend(daily: daily, through: .at(3), calendar: calendar)
        #expect(points.count == 4)
        #expect(points.last?.trend == 80)
        #expect(points.last?.measured == nil)
    }

    @Test("Konstante Werte ergeben konstanten Trend")
    func constantSeries() {
        let daily = Dictionary(uniqueKeysWithValues: (0..<30).map { (DayKey.at($0), 75.0) })
        let points = TrendCalculator.exponentialTrend(daily: daily, calendar: calendar)
        #expect(points.allSatisfy { abs($0.trend - 75) < 1e-9 })
    }

    @Test("Ein Ausreißer (z. B. Wassereinlagerung) verschiebt den Trend nur um 10 %")
    func outlierDamped() {
        var daily = Dictionary(uniqueKeysWithValues: (0..<10).map { (DayKey.at($0), 80.0) })
        daily[.at(10)] = 82.0
        let points = TrendCalculator.exponentialTrend(daily: daily, calendar: calendar)
        #expect(abs((points.last?.trend ?? 0) - 80.2) < 1e-9)
    }

    @Test("Trend folgt einem linearen Rückgang mit bekannter Verzögerung")
    func followsLinearDecline() {
        // −0,1 kg/Tag. Stationäre EMA-Verzögerung = Steigung · (1 − α) / α = 0,9 kg.
        let daily = Dictionary(uniqueKeysWithValues: (0..<120).map { (DayKey.at($0), 90.0 - 0.1 * Double($0)) })
        let points = TrendCalculator.exponentialTrend(daily: daily, calendar: calendar)
        let last = points.last!
        #expect(abs(last.trend - (last.measured! + 0.9)) < 0.01)
        let weekly = TrendCalculator.change(of: points, overDays: 7)!
        #expect(abs(weekly - (-0.7)) < 0.01)
    }

    @Test("Fett- und Magermasse nur an Tagen mit Gewicht und Körperfett")
    func fatAndLeanMass() {
        let weights: [DayKey: Double] = [.at(0): 80, .at(1): 79]
        let fat: [DayKey: Double] = [.at(0): 0.20]
        let fatMass = TrendCalculator.fatMass(weights: weights, bodyFatFractions: fat)
        let leanMass = TrendCalculator.leanMass(weights: weights, bodyFatFractions: fat)
        #expect(fatMass.count == 1 && leanMass.count == 1)
        #expect(abs((fatMass[.at(0)] ?? 0) - 16) < 1e-9)
        #expect(abs((leanMass[.at(0)] ?? 0) - 64) < 1e-9)
    }

    @Test func emptyInput() {
        #expect(TrendCalculator.exponentialTrend(daily: [:], calendar: calendar).isEmpty)
        #expect(TrendCalculator.change(of: [], overDays: 7) == nil)
    }
}
