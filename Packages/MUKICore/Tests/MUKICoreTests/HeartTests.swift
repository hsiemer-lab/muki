import Foundation
import Testing
@testable import MUKICore

@Suite("Herz & Schlafring")
struct HeartTests {
    let calendar = TestCalendar.utc

    func series(base: Double, recent: Double) -> [DayKey: Double] {
        var result: [DayKey: Double] = [:]
        for offset in -20 ... -3 { result[.at(offset)] = base + Double(offset % 3) }
        for offset in -2...0 { result[.at(offset)] = recent }
        return result
    }

    @Test("Ruhepuls erhöht, niedriger, normal")
    func restingTrend() {
        let today = DayKey.at(0)
        #expect(HeartTrend.resting(series(base: 55, recent: 62), today: today, calendar: calendar) == .restingElevated(by: 62 - averageBase()))
        if case .restingLower = HeartTrend.resting(series(base: 55, recent: 50), today: today, calendar: calendar) {} else { Issue.record("Erwartet: niedriger") }
        #expect(HeartTrend.resting(series(base: 55, recent: 55), today: today, calendar: calendar) == .normal)
        #expect(HeartTrend.resting([today: 60], today: today, calendar: calendar) == .notEnoughData)
    }

    private func averageBase() -> Double {
        let values = (-20 ... -3).map { 55 + Double($0 % 3) }
        return values.reduce(0, +) / Double(values.count)
    }

    @Test("Neueste Werte und Schlafring-Fortschritt")
    func latestAndRing() {
        let summary = HeartSummary(restingByDay: [.at(-1): 58, .at(0): 56], hrvByDay: [.at(-2): 48])
        #expect(summary.latestResting?.bpm == 56)
        #expect(summary.latestHRV?.ms == 48)
        #expect(!summary.isEmpty)
        #expect(HeartSummary().isEmpty)
        #expect(SleepGoal.progress(asleep: 6 * 3600) == 0.75)
    }
}

@Suite("Aktivitätsziel & Pulsspitzen")
struct ActivityGoalTests {
    let calendar = TestCalendar.utc

    @Test("Automatisch: Median der letzten 14 Tage, nicht getragene Tage zählen nicht")
    func automaticGoal() {
        var energy = (1...14).map { DailyEnergy(day: .at(-$0), basalKcal: 1800, activeKcal: 400 + Double($0 % 5) * 20) }
        energy.append(DailyEnergy(day: .at(-2), basalKcal: 1800, activeKcal: 10))
        energy.append(DailyEnergy(day: .at(0), basalKcal: 900, activeKcal: 2000)) // heute zählt nicht
        #expect(ActivityGoal.automatic(energy: energy, today: .at(0), calendar: calendar) == 440)
        #expect(ActivityGoal.goal(manual: 600, energy: energy, today: .at(0), calendar: calendar) == 600)
        #expect(ActivityGoal.automatic(energy: Array(energy.prefix(2)), today: .at(0), calendar: calendar) == nil)
        let low = (1...5).map { DailyEnergy(day: .at(-$0), basalKcal: 1800, activeKcal: 60) }
        #expect(ActivityGoal.automatic(energy: low, today: .at(0), calendar: calendar) == 150)
    }

    @Test("Spitzen: deutlich über dem Tagesschnitt, höchste zuerst")
    func peaks() {
        let base = DayKey.at(0).startDate(in: calendar)
        let hourly = [(70.0, 85.0), (75, 140), (68, 80), (90, 160), (72, 95)].enumerated().map {
            HourlyHeartRate(hour: base.addingTimeInterval(Double($0.offset) * 3600), average: $0.element.0, max: $0.element.1)
        }
        let summary = HeartSummary(todayAverage: 75, todayHourly: hourly)
        #expect(summary.peaks().map(\.max) == [160, 140, 95])
        #expect(summary.peaks(limit: 1).count == 1)
    }
}

@Suite("Trinkmenge")
struct HydrationTests {
    @Test("Summe in Litern, nicht zählende Getränke bleiben außen vor")
    func summary() {
        let result = Hydration.summary(portions: [(250, true), (250, true), (330, true), (200, false), (500, true)])
        #expect(result.totalMilliliters == 1330)
        #expect(result.liters == 1.33)
        #expect(!result.reachedReference)
        #expect(abs(result.progress - 1330.0 / 1500) < 1e-9)
        #expect(Hydration.summary(portions: [(1600, true)]).reachedReference)
    }
}

@Suite("Cardio Load (TRIMP)")
struct CardioLoadTests {
    func samples(bpm: Double, minutes: Int, start: Date = DayKey.at(0).date(hour: 18)) -> [MeasuredValue] {
        (0..<minutes).map { MeasuredValue(date: start.addingTimeInterval(Double($0) * 60), value: bpm) }
    }

    @Test("30 Min. bei 75 % HRR: bekannter TRIMP-Wert")
    func knownValue() {
        // Ruhe 60, Max 180 → 150 bpm = 75 % HRR → 30 × 0,75 × 0,64 × e^(1,44) ≈ 60,7
        let load = CardioLoad.trimp(samples: samples(bpm: 150, minutes: 30), restingHR: 60, maxHR: 180, sex: .male)
        #expect(abs(load - 30 * 0.75 * 0.64 * exp(1.92 * 0.75)) < 0.01)
        #expect(abs(load - 60.7) < 0.2)
    }

    @Test("Ohne Schwelle: am Ruhepuls keine Last, darüber jede Minute; Lücken begrenzt; höherer Puls = mehr Last")
    func thresholdsAndGaps() {
        #expect(CardioLoad.trimp(samples: samples(bpm: 60, minutes: 60), restingHR: 60, maxHR: 180, sex: .male) == 0)
        #expect(CardioLoad.trimp(samples: samples(bpm: 90, minutes: 60), restingHR: 60, maxHR: 180, sex: .male) > 0)
        let gap = [MeasuredValue(date: DayKey.at(0).date(hour: 8), value: 150), MeasuredValue(date: DayKey.at(0).date(hour: 12), value: 150)]
        let gapLoad = CardioLoad.trimp(samples: gap, restingHR: 60, maxHR: 180, sex: .male)
        #expect(gapLoad < 20) // höchstens 5 + 1 Minute gezählt
        let easy = CardioLoad.trimp(samples: samples(bpm: 130, minutes: 30), restingHR: 60, maxHR: 180, sex: .female)
        let hard = CardioLoad.trimp(samples: samples(bpm: 165, minutes: 30), restingHR: 60, maxHR: 180, sex: .female)
        #expect(hard > easy * 1.5)
        #expect(CardioLoad.maxHeartRate(ageYears: 40) == 180)
    }

    @Test("Einordnung gegenüber dem 7-Tage-Schnitt")
    func levels() {
        #expect(CardioLoad.level(today: 10, sevenDayAverage: 100) == .rest)
        #expect(CardioLoad.level(today: 50, sevenDayAverage: 100) == .light)
        #expect(CardioLoad.level(today: 100, sevenDayAverage: 100) == .usual)
        #expect(CardioLoad.level(today: 140, sevenDayAverage: 100) == .high)
        #expect(CardioLoad.level(today: 40, sevenDayAverage: nil) == .noBaseline)
    }
}

@Suite("Pulsverlauf")
struct PulseCurveTests {
    @Test("Minuten → 5-Minuten-Mittel, Spitzen mit Abstand")
    func curve() {
        let start = DayKey.at(0).date(hour: 6)
        let minutes = (0..<120).map { minute -> MeasuredValue in
            // Training 7:00–7:20 mit Spitze ~145, sonst ~70
            let value: Double = (60...80).contains(minute) ? 140 + Double(minute % 6) : 70
            return MeasuredValue(date: start.addingTimeInterval(Double(minute) * 60), value: value)
        }
        let bins = PulseCurve.bins(minutes)
        #expect(bins.count == 24)
        #expect(bins.allSatisfy { $0.value >= 70 && $0.value <= 146 })
        let peaks = PulseCurve.peaks(bins, average: 80)
        #expect(peaks.count == 1) // alle hohen Abschnitte liegen innerhalb einer Stunde
        #expect(peaks[0].value > 140)
    }
}

