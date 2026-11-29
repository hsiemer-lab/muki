import Foundation
import Testing
@testable import MUKICore

/// Synthetische Datenreihen: echter Bedarf 2600 kcal, Zufuhr 2100 kcal → 500 kcal Defizit.
private enum Synthetic {
    static let trueTDEE = 2600.0
    static let intake = 2100.0
    static let density = 7000.0
    static let startWeight = 90.0
    /// Deterministisches „Rauschen“ der Waage (Wasser, Uhrzeit) in kg.
    static let noise: [Double] = [0.3, -0.2, 0.1, -0.4, 0.25, 0.0, -0.15, 0.35, -0.3, 0.05, 0.2, -0.25, 0.1, -0.05]

    static var slope: Double { (intake - trueTDEE) / density }

    static func weights(days: Int, everyNthDay: Int = 1, from start: Int = 0) -> [DayKey: Double] {
        var result: [DayKey: Double] = [:]
        for offset in start..<(start + days) where offset % everyNthDay == 0 {
            result[.at(offset)] = startWeight + slope * Double(offset) + noise[offset % noise.count]
        }
        return result
    }

    static func intakeRecords(days: Int, kcal: Double = intake) -> [DayKey: DailyIntakeRecord] {
        var result: [DayKey: DailyIntakeRecord] = [:]
        for offset in 0..<days {
            result[.at(offset)] = DailyIntakeRecord(day: .at(offset), kcal: kcal, isComplete: true)
        }
        return result
    }
}

@Suite("Energiedichte (Forbes/Hall)")
struct EnergyDensityTests {
    @Test("Mehr Fettmasse → höhere Energiedichte, Bereich plausibel")
    func densityRisesWithFatMass() {
        let lean = EnergyDensity.kcalPerKg(fatMassKg: 12)
        let medium = EnergyDensity.kcalPerKg(fatMassKg: 20)
        let high = EnergyDensity.kcalPerKg(fatMassKg: 35)
        #expect(lean < medium && medium < high)
        #expect(abs(medium - 6830) < 30)
        #expect(high < EnergyDensity.fatKcalPerKg)
        #expect(lean > EnergyDensity.leanKcalPerKg)
    }

    @Test("Faustregel 7700 stimmt erst bei ca. 35 kg Fett (Hall 2008)")
    func ruleOfThumbOnlyForHighFat() {
        #expect(EnergyDensity.kcalPerKg(fatMassKg: 20) < 7000)
        #expect(EnergyDensity.kcalPerKg(fatMassKg: 30) < 7700)
        #expect(EnergyDensity.kcalPerKg(fatMassKg: 40) > 7700)
    }

    @Test("Ohne Waagen-Körperfett: BMI-Schätzung")
    func fallbackToBMI() {
        let estimate = EnergyDensity.estimate(weightKg: 90, bodyFatFraction: nil, heightCm: 180, ageYears: 36, sex: .male)
        #expect(estimate.source == .bmiEstimate)
        // BMI 27,8 → KF ≈ 25,4 % → Fett ≈ 22,9 kg
        #expect(abs(estimate.fatMassKg - 22.9) < 0.5)
        let scale = EnergyDensity.estimate(weightKg: 90, bodyFatFraction: 0.18, heightCm: 180, ageYears: 36, sex: .male)
        #expect(scale.source == .scale)
        #expect(abs(scale.fatMassKg - 16.2) < 0.01)
    }
}

@Suite("Adaptiver TDEE")
struct AdaptiveTDEETests {
    let calendar = TestCalendar.utc

    @Test("Konstantes Defizit ergibt den echten Bedarf ± 3 %")
    func constantDeficit() throws {
        let observed = try #require(AdaptiveTDEE.observed(
            before: .at(21), intake: Synthetic.intakeRecords(days: 21), weights: Synthetic.weights(days: 21),
            firstDataDay: .at(0), energyDensityKcalPerKg: Synthetic.density, calendar: calendar
        ))
        #expect(abs(observed.kcal - Synthetic.trueTDEE) / Synthetic.trueTDEE < 0.03)
        #expect(observed.intakeDays == 21)
        #expect(observed.windowStart == .at(0) && observed.windowEnd == .at(20))
    }

    @Test("Einzelne Ausreißer auf der Waage: ein einzelnes Fenster bleibt innerhalb ± 5 %")
    func weightOutliers() throws {
        var weights = Synthetic.weights(days: 21)
        weights[.at(17)] = (weights[.at(17)] ?? 0) + 2.0   // salziger Abend
        weights[.at(4)] = (weights[.at(4)] ?? 0) - 1.8
        let observed = try #require(AdaptiveTDEE.observed(
            before: .at(21), intake: Synthetic.intakeRecords(days: 21), weights: weights,
            firstDataDay: .at(0), energyDensityKcalPerKg: Synthetic.density, calendar: calendar
        ))
        #expect(abs(observed.kcal - Synthetic.trueTDEE) / Synthetic.trueTDEE < 0.05)
    }

    @Test("Mehrere Ausreißer am Fensterende: robust deutlich besser als einfache Regression")
    func clusteredOutliers() throws {
        var weights = Synthetic.weights(days: 21)
        weights[.at(19)] = (weights[.at(19)] ?? 0) + 2.0
        weights[.at(20)] = (weights[.at(20)] ?? 0) + 1.5
        weights[.at(2)] = (weights[.at(2)] ?? 0) - 1.8
        let observed = try #require(AdaptiveTDEE.observed(
            before: .at(21), intake: Synthetic.intakeRecords(days: 21), weights: weights,
            firstDataDay: .at(0), energyDensityKcalPerKg: Synthetic.density, calendar: calendar
        ))
        let points = weights.map { (x: Double(DayKey.at(0).days(until: $0.key, calendar: calendar)), y: $0.value) }
        let naiveSlope = try #require(RobustSlope.leastSquares(points))
        let naive = Synthetic.intake - naiveSlope * Synthetic.density
        let robustError = abs(observed.kcal - Synthetic.trueTDEE)
        #expect(robustError / Synthetic.trueTDEE < 0.06)
        #expect(abs(naive - Synthetic.trueTDEE) > 2 * robustError)
    }

    @Test("Tippfehler-Tag (> 3 × Median) wird ignoriert, echter Genuss-Tag zählt")
    func intakeOutliers() throws {
        var intake = Synthetic.intakeRecords(days: 21)
        intake[.at(5)] = DailyIntakeRecord(day: .at(5), kcal: 21_000, isComplete: true)
        intake[.at(12)] = DailyIntakeRecord(day: .at(12), kcal: 3_500, isComplete: true)
        let observed = try #require(AdaptiveTDEE.observed(
            before: .at(21), intake: intake, weights: Synthetic.weights(days: 21),
            firstDataDay: .at(0), energyDensityKcalPerKg: Synthetic.density, calendar: calendar
        ))
        #expect(observed.excludedOutlierDays == [.at(5)])
        #expect(observed.intakeDays == 20)
        // Der Genuss-Tag hebt den Schnitt ehrlich um (3500 − 2100) / 20 = 70 kcal.
        #expect(abs(observed.meanIntakeKcal - 2170) < 0.1)
    }

    @Test("Unvollständige Tage zählen nicht")
    func incompleteDaysExcluded() throws {
        var intake = Synthetic.intakeRecords(days: 21)
        for offset in [3, 7, 11] {
            intake[.at(offset)] = DailyIntakeRecord(day: .at(offset), kcal: 600, isComplete: false)
        }
        let observed = try #require(AdaptiveTDEE.observed(
            before: .at(21), intake: intake, weights: Synthetic.weights(days: 21),
            firstDataDay: .at(0), energyDensityKcalPerKg: Synthetic.density, calendar: calendar
        ))
        #expect(observed.intakeDays == 18)
        #expect(observed.meanIntakeKcal == 2100)
    }

    @Test("Zu wenig Daten: unter 14 Tagen, < 10 Essens- oder < 8 Gewichtstage → keine Berechnung")
    func notEnoughData() {
        let tooShort = AdaptiveTDEE.observed(
            before: .at(13), intake: Synthetic.intakeRecords(days: 13), weights: Synthetic.weights(days: 13),
            firstDataDay: .at(0), energyDensityKcalPerKg: Synthetic.density, calendar: calendar
        )
        #expect(tooShort == nil)
        let fewWeights = AdaptiveTDEE.observed(
            before: .at(21), intake: Synthetic.intakeRecords(days: 21), weights: Synthetic.weights(days: 21, everyNthDay: 3),
            firstDataDay: .at(0), energyDensityKcalPerKg: Synthetic.density, calendar: calendar
        )
        #expect(fewWeights == nil) // 7 Messungen
        let enoughWeights = AdaptiveTDEE.observed(
            before: .at(21), intake: Synthetic.intakeRecords(days: 21), weights: Synthetic.weights(days: 21, everyNthDay: 2),
            firstDataDay: .at(0), energyDensityKcalPerKg: Synthetic.density, calendar: calendar
        )
        #expect(enoughWeights != nil) // 11 Messungen
    }

    @Test("Theil-Sen ist robust, kleinste Quadrate exakt bei Geraden")
    func slopes() throws {
        let line = (0..<10).map { (x: Double($0), y: 2 * Double($0) + 1) }
        #expect(try #require(RobustSlope.leastSquares(line)) == 2)
        var withOutlier = line
        withOutlier[9] = (x: 9, y: 100)
        #expect(abs(try #require(RobustSlope.theilSen(withOutlier)) - 2) < 0.01)
        #expect(abs(try #require(RobustSlope.repeatedMedian(withOutlier)) - 2) < 0.01)
        #expect(RobustSlope.median([3, 1, 2]) == 2)
        #expect(RobustSlope.median([4, 1, 2, 3]) == 2.5)
    }
}

@Suite("Kalibrierung (Korrekturfaktor)")
struct CalibrationTests {
    let calendar = TestCalendar.utc

    func input(days: Int, wearableKcal: Double?) -> CalibrationCalculator.Input {
        let intake = Synthetic.intakeRecords(days: days).values.sorted { $0.day < $1.day }
        let energy = wearableKcal.map { kcal in
            (0..<days).map { DailyEnergy(day: .at($0), basalKcal: 1900, activeKcal: kcal - 1900) }
        } ?? []
        return CalibrationCalculator.Input(
            today: .at(days), historyStart: .at(0), intake: intake, energy: energy,
            weights: Synthetic.weights(days: days), energyDensityKcalPerKg: Synthetic.density,
            formulaTDEEKcal: 2400, minimumWearableDayKcal: 1500
        )
    }

    @Test("Wearable überschätzt um 11 % → Faktor nähert sich 0,9, höchstens 0,02 pro Tag")
    func factorConverges() throws {
        let result = CalibrationCalculator.calibrate(input(days: 60, wearableKcal: 2900), calendar: calendar)
        #expect(result.isCalibrated)
        #expect(result.calibratedSince == .at(14))
        #expect(abs(result.factor - Synthetic.trueTDEE / 2900) < 0.02)
        let factors = result.history.map(\.factor)
        for (previous, next) in zip(factors, factors.dropFirst()) {
            #expect(abs(next - previous) <= CalibrationCalculator.maxFactorStepPerDay + 1e-9)
        }
        let last = try #require(result.history.last?.tdeeKcal)
        #expect(abs(last - Synthetic.trueTDEE) / Synthetic.trueTDEE < 0.03)
    }

    @Test("Ausreißer über Wochen verteilt: kalibrierter Bedarf bleibt ± 3 %")
    func outliersOverWeeks() throws {
        var base = input(days: 70, wearableKcal: 2900)
        for offset in stride(from: 5, to: 70, by: 9) {
            base.weights[.at(offset)] = (base.weights[.at(offset)] ?? 0) + (offset.isMultiple(of: 2) ? 1.8 : -1.5)
        }
        let result = CalibrationCalculator.calibrate(base, calendar: calendar)
        let last = try #require(result.history.last?.tdeeKcal)
        #expect(abs(last - Synthetic.trueTDEE) / Synthetic.trueTDEE < 0.03)
    }

    @Test("Faktor bleibt in 0,75–1,25")
    func factorClamped() {
        let result = CalibrationCalculator.calibrate(input(days: 80, wearableKcal: 4500), calendar: calendar)
        #expect(result.factor >= 0.75 - 1e-9)
        #expect(abs(result.factor - 0.75) < 1e-6)
    }

    @Test("Ohne Wearable: geglätteter beobachteter Bedarf")
    func withoutWearable() throws {
        let result = CalibrationCalculator.calibrate(input(days: 60, wearableKcal: nil), calendar: calendar)
        #expect(result.factor == 1)
        let smoothed = try #require(result.smoothedTDEEWithoutWearable)
        #expect(abs(smoothed - Synthetic.trueTDEE) / Synthetic.trueTDEE < 0.03)
    }

    @Test("Noch nicht kalibriert in den ersten 13 Tagen")
    func notYetCalibrated() {
        let result = CalibrationCalculator.calibrate(input(days: 13, wearableKcal: 2900), calendar: calendar)
        #expect(!result.isCalibrated)
        #expect(result.factor == 1)
    }

    @Test("Tagesbilanz nutzt kalibrierten TDEE und Faktor")
    func balanceUsesCalibration() throws {
        let calibration = CalibrationCalculator.calibrate(input(days: 60, wearableKcal: 2900), calendar: calendar)
        let energy = (53..<61).map { DailyEnergy(day: .at($0), basalKcal: 1900, activeKcal: 1000) }
        let trend = [TrendPoint(day: .at(60), measured: 86, trend: 86)]
        let balance = DailyBalanceCalculator.compute(
            DailyBalanceInput(profile: .sample(), today: .at(60), energy: energy, weightTrend: trend, calibration: calibration),
            calendar: calendar
        )
        let tdee = try #require(balance.tdee)
        #expect(tdee.source.isCalibrated)
        #expect(abs(tdee.kcal - 2900 * calibration.factor) < 0.01)
        #expect(balance.wearableCorrectionFactor == calibration.factor)
        #expect(abs((balance.energyTodayCorrectedKcal ?? 0) - 2900 * calibration.factor) < 0.01)
    }
}
