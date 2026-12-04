import Foundation
import Testing
@testable import MUKICore

@Suite("Herzgesundheit")
struct HeartHealthTests {
    let calendar = TestCalendar.utc

    @Test("Aktive Herzminuten: moderat 40–59 % HRR, intensiv ≥ 60 %, WHO-Äquivalent")
    func activeMinutes() {
        let start = DayKey.at(0).date(hour: 18)
        // Ruhe 60, Max 180: 120 bpm = 50 % (moderat), 140 bpm = 67 % (intensiv), 80 bpm = 17 % (nichts)
        var samples = (0..<30).map { MeasuredValue(date: start.addingTimeInterval(Double($0) * 60), value: 120) }
        samples += (30..<50).map { MeasuredValue(date: start.addingTimeInterval(Double($0) * 60), value: 140) }
        samples += (50..<80).map { MeasuredValue(date: start.addingTimeInterval(Double($0) * 60), value: 80) }
        let result = HeartHealth.activeMinutes(samples: samples, restingHR: 60, maxHR: 180)
        #expect(result.moderate == 30)
        #expect(result.vigorous == 20)
        #expect(result.equivalent == 70)
        #expect(abs(result.progress - 70.0 / 150) < 1e-9)
    }

    @Test("Ruhepuls-Einordnung")
    func resting() {
        #expect(HeartHealth.restingRating(55) == .good)
        #expect(HeartHealth.restingRating(72) == .okay)
        #expect(HeartHealth.restingRating(88) == .attention)
        #expect(HeartHealth.restingRating(105) == .checkWithDoctor)
        #expect(HeartHealth.restingRating(38) == .attention)
    }

    @Test("Persönlicher Trend: letzte 7 Tage gegen die 8–60 Tage davor")
    func trend() {
        var values: [DayKey: Double] = [:]
        for offset in 7...40 { values[.at(-offset)] = 50 }
        for offset in 0...6 { values[.at(-offset)] = 44 }
        guard case .lower(let percent) = HeartHealth.personalTrend(values, today: .at(0), calendar: calendar) else {
            Issue.record("Erwartet: niedriger")
            return
        }
        #expect(abs(percent - 12) < 0.001)
        for offset in 0...6 { values[.at(-offset)] = 51 }
        #expect(HeartHealth.personalTrend(values, today: .at(0), calendar: calendar) == .stable)
        #expect(HeartHealth.personalTrend([.at(0): 50], today: .at(0), calendar: calendar) == .notEnoughData)
    }

    @Test("Blutdruck nach ESC 2024, Mittelwert der letzten 7 Tage")
    func bloodPressure() {
        #expect(HeartHealth.bloodPressureCategory(systolic: 115, diastolic: 68) == .nonElevated)
        #expect(HeartHealth.bloodPressureCategory(systolic: 118, diastolic: 75) == .elevated)
        #expect(HeartHealth.bloodPressureCategory(systolic: 132, diastolic: 65) == .elevated)
        #expect(HeartHealth.bloodPressureCategory(systolic: 141, diastolic: 85) == .hypertension)
        #expect(HeartHealth.bloodPressureCategory(systolic: 130, diastolic: 92) == .hypertension)
        let readings = [
            (date: DayKey.at(-10).date(hour: 8), systolic: 150.0, diastolic: 95.0),
            (date: DayKey.at(-2).date(hour: 8), systolic: 124.0, diastolic: 78.0),
            (date: DayKey.at(-1).date(hour: 8), systolic: 120.0, diastolic: 76.0),
        ]
        let average = HeartHealth.averageBloodPressure(readings, since: DayKey.at(-7).date(hour: 0))
        #expect(average?.systolic == 122)
        #expect(average?.diastolic == 77)
        #expect(average?.count == 2)
    }

    @Test("Erholung, Sauerstoff, Atmung, METs")
    func others() {
        #expect(HeartHealth.recoveryRating(dropBpm: 10) == .attention)
        #expect(HeartHealth.recoveryRating(dropBpm: 25) == .good)
        #expect(HeartHealth.oxygenRating(percent: 97) == .good)
        #expect(HeartHealth.oxygenRating(percent: 88) == .checkWithDoctor)
        #expect(HeartHealth.respiratoryRating(perMinute: 15) == .good)
        #expect(HeartHealth.respiratoryRating(perMinute: 24) == .attention)
        #expect(HeartHealth.mets(vo2max: 42) == 12)
    }
}
