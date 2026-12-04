import Foundation

/// Eingaben für die Tagesbilanz.
public struct DailyBalanceInput: Sendable {
    public var profile: UserProfile
    public var today: DayKey
    /// Wearable-Verbrauch der letzten Tage inkl. heute (heute ist unvollständig).
    public var energy: [DailyEnergy]
    /// Gewichtstrend; der letzte Punkt ist der aktuelle Trendwert.
    public var weightTrend: [TrendPoint]
    /// Aktuelle Magermasse (Trend), falls Körperfett-Werte vorhanden.
    public var leanMassKg: Double?
    public var eatenKcal: Double
    public var eatenProteinGrams: Double
    /// Korrekturfaktor für den Wearable-Verbrauch, falls keine Kalibrierung vorliegt (sonst deren Faktor).
    public var wearableCorrectionFactor: Double
    /// Kalibrierung aus Zufuhr und Gewichtsverlauf (adaptiver TDEE).
    public var calibration: Calibration?
    /// Wochenbudget: Zufuhr der Tage dieser Woche (vergangene Tage). `nil` = Wochenbudget aus.
    public var weekIntake: [DayKey: DailyIntakeRecord]?
    /// Geplante Genuss-Extras je Tag (kcal).
    public var plannedExtras: [DayKey: Double]
    /// Trainings-Wochentage (1 = Mo … 7 = So) für die Trainingstag-Logik; leer = aus.
    public var trainingWeekdays: Set<Int>

    public init(
        profile: UserProfile,
        today: DayKey,
        energy: [DailyEnergy],
        weightTrend: [TrendPoint],
        leanMassKg: Double? = nil,
        eatenKcal: Double = 0,
        eatenProteinGrams: Double = 0,
        wearableCorrectionFactor: Double = 1.0,
        calibration: Calibration? = nil,
        weekIntake: [DayKey: DailyIntakeRecord]? = nil,
        plannedExtras: [DayKey: Double] = [:],
        trainingWeekdays: Set<Int> = []
    ) {
        self.profile = profile
        self.today = today
        self.energy = energy
        self.weightTrend = weightTrend
        self.leanMassKg = leanMassKg
        self.eatenKcal = eatenKcal
        self.eatenProteinGrams = eatenProteinGrams
        self.wearableCorrectionFactor = wearableCorrectionFactor
        self.calibration = calibration
        self.weekIntake = weekIntake
        self.plannedExtras = plannedExtras
        self.trainingWeekdays = trainingWeekdays
    }
}

public struct DailyBalance: Sendable, Equatable {
    public let mode: GoalMode
    public let currentWeightKg: Double?
    public let formula: StartTDEE.Formula?
    public let tdee: TDEEEstimate?
    /// Grund-Tagesziel (ohne Wochenausgleich).
    public let calorieTarget: CalorieTargetBreakdown?
    /// Wochenplan, falls das Wochenbudget aktiv ist.
    public let weekPlan: WeeklyBudget.Plan?
    /// Ziel für heute: aus dem Wochenplan, sonst das Grund-Tagesziel (+ Trainingstag-Anpassung).
    public let todayTargetKcal: Double?
    /// Trainingstag-Anpassung heute (0 = aus).
    public let trainingDayAdjustmentKcal: Double
    public let eatenKcal: Double
    /// Restbudget = Ziel heute − gegessen (negativ = darüber).
    public let remainingKcal: Double?
    public let protein: ProteinTargetBreakdown?
    public let eatenProteinGrams: Double
    /// Bisheriger Verbrauch heute laut Wearable (roh).
    public let energyToday: DailyEnergy?
    /// Bisheriger Verbrauch heute × Korrekturfaktor.
    public let energyTodayCorrectedKcal: Double?
    public let wearableCorrectionFactor: Double
}

public enum DailyBalanceCalculator {
    public static func compute(_ input: DailyBalanceInput, calendar: Calendar) -> DailyBalance {
        let profile = input.profile
        let mode = profile.mode
        let weight = input.weightTrend.last?.trend

        let formula = weight.map { weight in
            StartTDEE.Formula(
                bmrKcal: BMRFormula.mifflinStJeor(
                    weightKg: weight,
                    heightCm: profile.heightCm,
                    ageYears: profile.age(in: input.today.year),
                    sex: profile.sex
                ),
                activityFactor: ActivityFactor.forTrainingDays(profile.trainingDaysPerWeek)
            )
        }

        let start = StartTDEE.estimate(energy: input.energy, today: input.today, formula: formula, calendar: calendar)
        var tdee = start
        var factor = input.wearableCorrectionFactor
        if let calibration = input.calibration, calibration.isCalibrated {
            factor = calibration.factor
            if let start, case .wearable = start.source {
                tdee = TDEEEstimate(
                    kcal: start.kcal * calibration.factor,
                    source: .calibrated(wearableKcal: start.kcal, factor: calibration.factor, calibratedDays: calibration.calibratedDays),
                    usedDays: start.usedDays,
                    excludedDays: start.excludedDays
                )
            } else if let smoothed = calibration.smoothedTDEEWithoutWearable {
                tdee = TDEEEstimate(kcal: smoothed, source: .observed(calibratedDays: calibration.calibratedDays))
            }
        }
        let target = tdee.flatMap {
            CalorieTargetCalculator.target(tdeeKcal: $0.kcal, mode: mode, tempo: profile.tempo, sex: profile.sex)
        }
        let weekdays = input.trainingWeekdays
        let adjustment: (DayKey) -> Double = { day in
            TrainingDayAdjustment.adjustment(for: day, trainingWeekdays: weekdays, calendar: calendar)
        }
        let weekPlan: WeeklyBudget.Plan? = target.flatMap { target in
            guard let weekIntake = input.weekIntake else { return nil }
            return WeeklyBudget.plan(
                today: input.today, baseTargetKcal: target.targetKcal, minimumKcal: target.minimumKcal,
                eaten: weekIntake, plannedExtras: input.plannedExtras, dayAdjustment: adjustment, calendar: calendar
            )
        }
        let todayAdjustment = target == nil ? 0 : adjustment(input.today)
        let todayTarget = weekPlan?.todayTargetKcal
            ?? target.map { max($0.targetKcal + todayAdjustment, $0.minimumKcal) }
        let protein = weight.map {
            ProteinTargetCalculator.target(settings: profile.protein, bodyMassKg: $0, leanMassKg: input.leanMassKg, mode: mode)
        }
        let energyToday = input.energy.first { $0.day == input.today }

        return DailyBalance(
            mode: mode,
            currentWeightKg: weight,
            formula: formula,
            tdee: tdee,
            calorieTarget: target,
            weekPlan: weekPlan,
            todayTargetKcal: todayTarget,
            trainingDayAdjustmentKcal: todayAdjustment,
            eatenKcal: input.eatenKcal,
            remainingKcal: todayTarget.map { $0 - input.eatenKcal },
            protein: protein,
            eatenProteinGrams: input.eatenProteinGrams,
            energyToday: energyToday,
            energyTodayCorrectedKcal: energyToday.map { $0.totalKcal * factor },
            wearableCorrectionFactor: factor
        )
    }
}
