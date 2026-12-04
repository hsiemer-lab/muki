import Foundation

/// Erfasste Zufuhr eines vergangenen Tages.
public struct DailyIntakeRecord: Sendable, Equatable {
    public let day: DayKey
    public let kcal: Double
    public let proteinGrams: Double
    /// `false`, wenn als „nicht vollständig“ markiert oder unter 800 kcal.
    public let isComplete: Bool

    public init(day: DayKey, kcal: Double, proteinGrams: Double = 0, isComplete: Bool) {
        self.day = day
        self.kcal = kcal
        self.proteinGrams = proteinGrams
        self.isComplete = isComplete
    }
}

/// Robuste Steigungen. Theil-Sen: Median aller paarweisen Steigungen.
/// Einzelne Ausreißer (z. B. +1,5 kg Wasser nach einem salzigen Abend) kippen das Ergebnis nicht.
public enum RobustSlope {
    /// Steigung in Einheiten pro Tag. Braucht mindestens 2 Punkte an verschiedenen Tagen.
    public static func theilSen(_ points: [(x: Double, y: Double)]) -> Double? {
        var slopes: [Double] = []
        for i in points.indices {
            for j in points.indices where j > i {
                let dx = points[j].x - points[i].x
                if dx != 0 { slopes.append((points[j].y - points[i].y) / dx) }
            }
        }
        return median(slopes)
    }

    /// Wiederholter Median (Siegel 1982): für jeden Punkt der Median seiner Steigungen zu allen anderen,
    /// davon wieder der Median. Bricht erst bei 50 % Ausreißern (Theil-Sen bei ca. 29 %).
    public static func repeatedMedian(_ points: [(x: Double, y: Double)]) -> Double? {
        var perPoint: [Double] = []
        for i in points.indices {
            var slopes: [Double] = []
            for j in points.indices where j != i {
                let dx = points[j].x - points[i].x
                if dx != 0 { slopes.append((points[j].y - points[i].y) / dx) }
            }
            if let value = median(slopes) { perPoint.append(value) }
        }
        return median(perPoint)
    }

    /// Kleinste-Quadrate-Steigung (für geglättete Trendwerte).
    public static func leastSquares(_ points: [(x: Double, y: Double)]) -> Double? {
        guard points.count >= 2 else { return nil }
        let n = Double(points.count)
        let meanX = points.map(\.x).reduce(0, +) / n
        let meanY = points.map(\.y).reduce(0, +) / n
        var numerator = 0.0
        var denominator = 0.0
        for point in points {
            numerator += (point.x - meanX) * (point.y - meanY)
            denominator += (point.x - meanX) * (point.x - meanX)
        }
        return denominator > 0 ? numerator / denominator : nil
    }

    public static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }
}

/// Beobachteter Tagesbedarf aus Zufuhr und Gewichtsverlauf eines Fensters.
public struct ObservedTDEE: Sendable, Equatable {
    public let kcal: Double
    /// Erster Tag des Fensters (inklusive).
    public let windowStart: DayKey
    /// Letzter Tag des Fensters (inklusive).
    public let windowEnd: DayKey
    public let intakeDays: Int
    public let weightDays: Int
    public let meanIntakeKcal: Double
    /// Gewichtsänderung in kg pro Tag (negativ = Abnahme).
    public let weightSlopeKgPerDay: Double
    public let energyDensityKcalPerKg: Double
    /// Tage, die wegen unplausibel hoher Werte (vermutlich Tippfehler) nicht mitgezählt wurden.
    public let excludedOutlierDays: [DayKey]
}

/// Adaptiver Tagesbedarf (Spezifikation 5.2).
///
/// `TDEE_beobachtet = Ø Zufuhr − Gewichtssteigung (kg/Tag) × Energiedichte (kcal/kg)`
public enum AdaptiveTDEE {
    public static let windowDays = 21
    /// So viele Tage Vorlauf braucht die erste Berechnung.
    public static let minimumHistoryDays = 14
    public static let minimumIntakeDays = 10
    public static let minimumWeightDays = 8
    /// Tage über `outlierFactor` × Median gelten als Eingabefehler (z. B. 1000 g statt 100 g).
    public static let outlierFactor = 3.0

    /// Beobachteter TDEE aus den Tagen **vor** `day` (höchstens 21, mindestens 14 Tage Daten).
    ///
    /// - Parameters:
    ///   - weights: früheste Gewichtsmessung je Tag (keine Trendwerte – die robuste Steigung (wiederholter Median)
    ///     ist robust gegen Ausreißer und hat keine Verzögerung wie der EMA).
    ///   - firstDataDay: erster Tag, an dem MUKI überhaupt Daten hat (Essen oder Gewicht).
    public static func observed(
        before day: DayKey,
        intake: [DayKey: DailyIntakeRecord],
        weights: [DayKey: Double],
        firstDataDay: DayKey,
        energyDensityKcalPerKg: Double,
        calendar: Calendar
    ) -> ObservedTDEE? {
        let end = day.adding(days: -1, calendar: calendar)
        let earliest = day.adding(days: -windowDays, calendar: calendar)
        let start = max(earliest, firstDataDay)
        guard start <= end, start.days(until: day, calendar: calendar) >= minimumHistoryDays else { return nil }

        var intakeValues: [(DayKey, Double)] = []
        var weightPoints: [(x: Double, y: Double)] = []
        var current = start
        while current <= end {
            if let record = intake[current], record.isComplete {
                intakeValues.append((current, record.kcal))
            }
            if let weight = weights[current] {
                weightPoints.append((x: Double(start.days(until: current, calendar: calendar)), y: weight))
            }
            current = current.adding(days: 1, calendar: calendar)
        }

        let medianIntake = RobustSlope.median(intakeValues.map(\.1)) ?? 0
        let outliers = intakeValues.filter { $0.1 > medianIntake * outlierFactor }.map(\.0)
        let usedIntake = intakeValues.filter { !outliers.contains($0.0) }

        guard usedIntake.count >= minimumIntakeDays, weightPoints.count >= minimumWeightDays,
              let slope = RobustSlope.repeatedMedian(weightPoints) else { return nil }

        let meanIntake = usedIntake.map(\.1).reduce(0, +) / Double(usedIntake.count)
        return ObservedTDEE(
            kcal: meanIntake - slope * energyDensityKcalPerKg,
            windowStart: start,
            windowEnd: end,
            intakeDays: usedIntake.count,
            weightDays: weightPoints.count,
            meanIntakeKcal: meanIntake,
            weightSlopeKgPerDay: slope,
            energyDensityKcalPerKg: energyDensityKcalPerKg,
            excludedOutlierDays: outliers
        )
    }
}

/// Ein Tag im Kalibrierungsverlauf.
public struct CalibrationPoint: Sendable, Equatable {
    public let day: DayKey
    /// Korrekturfaktor für das Wearable an diesem Tag.
    public let factor: Double
    /// Beobachteter TDEE (falls an diesem Tag berechenbar).
    public let observedKcal: Double?
    /// Tagesbedarf, mit dem MUKI an diesem Tag gerechnet hat.
    public let tdeeKcal: Double?
}

/// Ergebnis der Kalibrierung bis heute.
public struct Calibration: Sendable, Equatable {
    /// Aktueller Korrekturfaktor k für das Wearable (1,0 = unverändert).
    public let factor: Double
    /// Anzahl Tage, an denen ein beobachteter TDEE vorlag.
    public let calibratedDays: Int
    /// Erster Tag mit beobachtetem TDEE.
    public let calibratedSince: DayKey?
    /// Letzter beobachteter TDEE (Fenster vor heute).
    public let latestObserved: ObservedTDEE?
    /// Geglätteter Tagesbedarf, falls es keine Wearable-Daten gibt.
    public let smoothedTDEEWithoutWearable: Double?
    /// Verlauf für den Körper-Tab.
    public let history: [CalibrationPoint]

    public var isCalibrated: Bool { calibratedDays > 0 }

    public static let none = Calibration(
        factor: 1, calibratedDays: 0, calibratedSince: nil, latestObserved: nil,
        smoothedTDEEWithoutWearable: nil, history: []
    )
}

/// Korrekturfaktor `k = TDEE_beobachtet / Ø Wearable-Verbrauch`, begrenzt auf 0,75–1,25
/// und langsam angepasst (höchstens ± 0,02 pro Tag). Wird Tag für Tag aus der Historie
/// nachgerechnet – dadurch reproduzierbar und ohne gespeicherten Zustand.
public enum CalibrationCalculator {
    public static let factorRange: ClosedRange<Double> = 0.75...1.25
    public static let maxFactorStepPerDay = 0.02
    /// Ohne Wearable: höchstens so viele kcal Änderung pro Tag.
    public static let maxKcalStepPerDay = 40.0
    /// So viele Wearable-Tage braucht der Vergleich im Fenster.
    public static let minimumWearableDays = 7

    public struct Input: Sendable {
        public var today: DayKey
        /// Ab diesem Tag wird gerechnet (z. B. heute − 120).
        public var historyStart: DayKey
        public var intake: [DailyIntakeRecord]
        public var energy: [DailyEnergy]
        public var weights: [DayKey: Double]
        public var energyDensityKcalPerKg: Double
        /// Startwert ohne Wearable (Formel).
        public var formulaTDEEKcal: Double?
        /// Mindest-Gesamtverbrauch, damit ein Wearable-Tag zählt (siehe Start-TDEE).
        public var minimumWearableDayKcal: Double

        public init(
            today: DayKey, historyStart: DayKey, intake: [DailyIntakeRecord], energy: [DailyEnergy],
            weights: [DayKey: Double], energyDensityKcalPerKg: Double, formulaTDEEKcal: Double?,
            minimumWearableDayKcal: Double
        ) {
            self.today = today
            self.historyStart = historyStart
            self.intake = intake
            self.energy = energy
            self.weights = weights
            self.energyDensityKcalPerKg = energyDensityKcalPerKg
            self.formulaTDEEKcal = formulaTDEEKcal
            self.minimumWearableDayKcal = minimumWearableDayKcal
        }
    }

    public static func calibrate(_ input: Input, calendar: Calendar) -> Calibration {
        let intakeByDay = Dictionary(input.intake.map { ($0.day, $0) }, uniquingKeysWith: { first, _ in first })
        let energyByDay = Dictionary(input.energy.map { ($0.day, $0) }, uniquingKeysWith: { first, _ in first })
        let dataDays = input.intake.filter { $0.kcal > 0 }.map(\.day) + Array(input.weights.keys)
        guard let firstData = dataDays.filter({ $0 >= input.historyStart }).min() else { return .none }

        var factor = 1.0
        var smoothed = input.formulaTDEEKcal
        var calibratedDays = 0
        var since: DayKey?
        var latest: ObservedTDEE?
        var history: [CalibrationPoint] = []

        var day = firstData.adding(days: AdaptiveTDEE.minimumHistoryDays, calendar: calendar)
        while day <= input.today {
            let observed = AdaptiveTDEE.observed(
                before: day, intake: intakeByDay, weights: input.weights, firstDataDay: firstData,
                energyDensityKcalPerKg: input.energyDensityKcalPerKg, calendar: calendar
            )
            var wearableMean: Double?
            if let observed {
                calibratedDays += 1
                since = since ?? day
                latest = observed
                wearableMean = meanWearable(
                    energyByDay, from: observed.windowStart, through: observed.windowEnd,
                    minimumDayKcal: input.minimumWearableDayKcal, calendar: calendar
                )
                if let wearableMean, wearableMean > 0 {
                    let target = (observed.kcal / wearableMean).clamped(to: factorRange)
                    factor += (target - factor).clamped(to: -maxFactorStepPerDay...maxFactorStepPerDay)
                }
                if let current = smoothed {
                    smoothed = current + (observed.kcal - current).clamped(to: -maxKcalStepPerDay...maxKcalStepPerDay)
                } else {
                    smoothed = observed.kcal
                }
            }
            let tdee = wearableMean.map { $0 * factor } ?? smoothed
            history.append(CalibrationPoint(day: day, factor: factor, observedKcal: observed?.kcal, tdeeKcal: tdee))
            day = day.adding(days: 1, calendar: calendar)
        }

        return Calibration(
            factor: factor,
            calibratedDays: calibratedDays,
            calibratedSince: since,
            latestObserved: latest,
            smoothedTDEEWithoutWearable: calibratedDays > 0 ? smoothed : nil,
            history: history
        )
    }

    static func meanWearable(
        _ energy: [DayKey: DailyEnergy], from start: DayKey, through end: DayKey,
        minimumDayKcal: Double, calendar: Calendar
    ) -> Double? {
        var values: [Double] = []
        var day = start
        while day <= end {
            if let value = energy[day], value.basalKcal > 0, value.totalKcal >= minimumDayKcal {
                values.append(value.totalKcal)
            }
            day = day.adding(days: 1, calendar: calendar)
        }
        guard values.count >= minimumWearableDays else { return nil }
        return values.reduce(0, +) / Double(values.count)
    }
}
