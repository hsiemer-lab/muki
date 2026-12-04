import Foundation
import Testing
@testable import MUKICore

@Suite("Körperfigur")
struct BodyFigureTests {
    @Test("Mehr Körperfett → breiter, Männer vor allem am Bauch, Frauen an Hüfte")
    func fat() {
        let lean = BodyFigure.proportions(bodyFat: 0.12, sex: .male)
        let more = BodyFigure.proportions(bodyFat: 0.28, sex: .male)
        #expect(more.waist > lean.waist)
        #expect(more.waist - lean.waist > more.hips - lean.hips)
        let woman = BodyFigure.proportions(bodyFat: 0.30, sex: .female)
        let womanMore = BodyFigure.proportions(bodyFat: 0.40, sex: .female)
        #expect(womanMore.hips - woman.hips >= womanMore.chest - woman.chest)
        #expect(woman.hips > woman.waist)
        #expect(BodyFigure.fatLevel(bodyFat: 0.02, sex: .male) == 0)
        #expect(BodyFigure.fatLevel(bodyFat: 0.70, sex: .male) == 1)
    }

    @Test("Magermasse: Innenkontur immer innerhalb, mehr Muskeln → breitere Schultern")
    func lean() {
        let outer = BodyFigure.proportions(bodyFat: 0.10, leanMassKg: 65, heightCm: 180, sex: .male)
        let inner = BodyFigure.leanProportions(leanMassKg: 65, heightCm: 180, sex: .male)
        #expect(inner.waist < outer.waist && inner.shoulders < outer.shoulders && inner.thigh < outer.thigh)
        let strong = BodyFigure.proportions(bodyFat: 0.15, leanMassKg: 78, heightCm: 180, sex: .male)
        let normal = BodyFigure.proportions(bodyFat: 0.15, leanMassKg: 62, heightCm: 180, sex: .male)
        #expect(strong.shoulders > normal.shoulders)
    }
}

@Suite("Tipp des Tages")
struct DailyTipsTests {
    let calendar = TestCalendar.utc
    func context(mode: GoalMode = .recomposition, training: Bool = false, sleep: TimeInterval? = 8 * 3600, protein: Double? = 1, steps: Double? = 9000, season: Season = .winter, lifestyle: Lifestyle = Lifestyle()) -> DailyTips.Context {
        DailyTips.Context(mode: mode, isTrainingDay: training, lastNightAsleep: sleep, proteinYesterdayRatio: protein, stepsYesterday: steps, season: season, lifestyle: lifestyle)
    }

    @Test("Passende Lage hat Vorrang (kurze Nacht)")
    func situational() throws {
        let tip = try #require(DailyTips.pick(context: context(sleep: 5 * 3600), history: [:], today: .at(0), calendar: calendar))
        #expect(tip.topic == .sleep)
        #expect(tip.isSituational)
    }

    @Test("Am selben Tag gleicher Tipp, danach 14 Tage Pause")
    func repetition() throws {
        let first = try #require(DailyTips.pick(context: context(), history: [:], today: .at(0), calendar: calendar))
        var history = [first.id: DayKey.at(0)]
        #expect(DailyTips.pick(context: context(), history: history, today: .at(0), calendar: calendar) == first)
        for offset in 1...13 {
            let tip = try #require(DailyTips.pick(context: context(), history: history, today: .at(offset), calendar: calendar))
            #expect(tip.id != first.id)
            history[tip.id] = .at(offset)
        }
    }

    @Test("Nichtraucher ohne Alkohol: keine solchen Tipps; sonst höchstens einmal pro Woche")
    func sensitive() {
        var history: [String: DayKey] = [:]
        for offset in 0..<30 {
            if let tip = DailyTips.pick(context: context(lifestyle: Lifestyle(smokingKinds: [], drinksAlcohol: false)), history: history, today: .at(offset), calendar: calendar) {
                #expect(tip.topic != .alcohol && tip.topic != .smoking)
                history[tip.id] = .at(offset)
            }
        }
        history = [:]
        var sensitive: [(day: Int, topic: DailyTips.Topic)] = []
        for offset in 0..<40 {
            if let tip = DailyTips.pick(context: context(lifestyle: Lifestyle(smokingKinds: [.vape], drinksAlcohol: true)), history: history, today: .at(offset), calendar: calendar) {
                if tip.topic == .alcohol || tip.topic == .smoking { sensitive.append((offset, tip.topic)) }
                history[tip.id] = .at(offset)
            }
        }
        #expect(!sensitive.isEmpty)
        for topic in [DailyTips.Topic.alcohol, .smoking] {
            let days = sensitive.filter { $0.topic == topic }.map(\.day)
            for (a, b) in zip(days, days.dropFirst()) { #expect(b - a >= 7) }
        }
    }

    @Test("Alle Tipp-IDs eindeutig, jede mit Quelle")
    func catalog() {
        #expect(Set(DailyTips.all.map(\.id)).count == DailyTips.all.count)
        #expect(DailyTips.all.allSatisfy { !$0.source.isEmpty })
    }
}

@Suite("Wochenrückblick")
struct WeeklyRecapTests {
    let calendar = TestCalendar.utc

    @Test("Sonntag ab 19 Uhr bis Montag 12 Uhr, einmal pro Woche")
    func due() {
        // 2026-11-29 ist ein Sonntag, die Woche begann am 23.11.
        let week = DayKey(year: 2026, month: 11, day: 23)
        let sunday = DayKey(year: 2026, month: 11, day: 29)
        #expect(WeeklyRecap.due(now: sunday.date(hour: 18, minute: 59), lastShownWeek: nil, calendar: calendar) == nil)
        #expect(WeeklyRecap.due(now: sunday.date(hour: 19), lastShownWeek: nil, calendar: calendar) == week)
        #expect(WeeklyRecap.due(now: DayKey(year: 2026, month: 11, day: 30).date(hour: 8), lastShownWeek: nil, calendar: calendar) == week)
        #expect(WeeklyRecap.due(now: DayKey(year: 2026, month: 11, day: 30).date(hour: 8), lastShownWeek: week, calendar: calendar) == nil)
        #expect(WeeklyRecap.due(now: DayKey(year: 2026, month: 11, day: 30).date(hour: 13), lastShownWeek: nil, calendar: calendar) == nil)
    }

    @Test("Highlights: Bestleistung, Trainings, Trend, Eiweiß, rauchfreie Tage")
    func highlights() {
        let week = DayKey(year: 2026, month: 11, day: 23)
        let days = WeeklyRecap.days(from: week, calendar: calendar)
        let intake = days.map { DailyIntakeRecord(day: $0, kcal: 2000, proteinGrams: 165, isComplete: true) }
        let trend = [TrendPoint(day: week.adding(days: -1, calendar: calendar), measured: nil, trend: 85.0),
                     TrendPoint(day: days[6], measured: nil, trend: 84.6)]
        let lifts = [
            WeeklyRecap.LiftRecord(key: "bench|A", exercise: "Bankdrücken", day: week.adding(days: -7, calendar: calendar), oneRepMaxKg: 80),
            WeeklyRecap.LiftRecord(key: "bench|A", exercise: "Bankdrücken", day: days[2], oneRepMaxKg: 83.3),
        ]
        let recap = WeeklyRecap.build(WeeklyRecap.Input(
            weekStart: week, mode: .recomposition, intake: intake, proteinTargetGrams: 160,
            trainingDays: [days[0], days[2], days[4]], sleepByDay: Dictionary(uniqueKeysWithValues: days.map { ($0, 7.4 * 3600) }),
            weightTrend: trend, smokingByDay: [days[0]: 3, days[1]: 2], smokingPreviousWeek: 20,
            fluidMlByDay: [days[0]: 1500, days[1]: 2500], activeMinutesEquivalent: 160, lifts: lifts
        ), calendar: calendar)
        #expect(recap.trainings == 3)
        #expect(recap.proteinTargetDays == 7)
        #expect(abs((recap.trendChangeKg ?? 0) + 0.4) < 0.001)
        #expect(recap.smokeFreeDays == 5)
        #expect(recap.fluidLitersPerDay == 2)
        #expect(recap.highlights.first == .personalBest(exercise: "Bankdrücken", oneRepMaxKg: 83.3))
        #expect(recap.highlights.contains(.trendOnTrack(changeKg: recap.trendChangeKg!)))
        #expect(recap.highlights.contains(.lessSmoking(percent: 75)))
        #expect(recap.highlights.contains(.activeMinutesGoal))
        #expect(recap.highlights.contains(.loggedEveryDay))
    }
}

@Suite("VO₂max-Einordnung (FRIEND)")
struct VO2maxTests {
    @Test("Perzentile nach Alter und Geschlecht")
    func percentiles() {
        #expect(HeartHealth.vo2maxPercentiles(age: 36, sex: .male).p50 == 42.4)
        #expect(HeartHealth.vo2maxPercentiles(age: 18, sex: .female).p50 == 37.6)
        #expect(HeartHealth.vo2maxPercentiles(age: 85, sex: .male).p50 == 24.4)
        #expect(HeartHealth.vo2maxPercentile(42.4, age: 36, sex: .male) == 50)
        let p = HeartHealth.vo2maxPercentile(45.8, age: 36, sex: .male)
        #expect(p > 50 && p < 75)
        #expect(HeartHealth.vo2maxPercentile(70, age: 36, sex: .male) <= 99)
    }

    @Test("Eigener Bereich braucht mindestens 7 Werte")
    func range() throws {
        #expect(HeartHealth.personalRange([1, 2, 3]) == nil)
        let range = try #require(HeartHealth.personalRange(Array(stride(from: 30.0, through: 70.0, by: 5))))
        #expect(range.median == 50)
        #expect(range.low < range.median && range.high > range.median)
    }
}
