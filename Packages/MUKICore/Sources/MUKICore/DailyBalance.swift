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
    /// Korrekturfaktor für den Wearable-Verbrauch (Phase 3; bis dahin 1,0).
    public var wearableCorrectionFactor: Double

    public init(
        profile: UserProfile,
        today: DayKey,
        energy: [DailyEnergy],
        weightTrend: [TrendPoint],
        leanMassKg: Double? = nil,
        eatenKcal: Double = 0,
        eatenProteinGrams: Double = 0,
        wearableCorrectionFactor: Double = 1.0
    ) {
        self.profile = profile
        self.today = today
        self.energy = energy
        self.weightTrend = weightTrend
        self.leanMassKg = leanMassKg
        self.eatenKcal = eatenKcal
        self.eatenProteinGrams = eatenProteinGrams
        self.wearableCorrectionFactor = wearableCorrectionFactor
    }
}

public struct DailyBalance: Sendable, Equatable {
    public let mode: GoalMode
    public let currentWeightKg: Double?
    public let formula: StartTDEE.Formula?
    public let tdee: TDEEEstimate?
    public let calorieTarget: CalorieTargetBreakdown?
    public let eatenKcal: Double
    /// Restbudget = Kalorienziel − gegessen (negativ = darüber).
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

        let tdee = StartTDEE.estimate(energy: input.energy, today: input.today, formula: formula, calendar: calendar)
        let target = tdee.flatMap {
            CalorieTargetCalculator.target(tdeeKcal: $0.kcal, mode: mode, tempo: profile.tempo, sex: profile.sex)
        }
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
            eatenKcal: input.eatenKcal,
            remainingKcal: target.map { $0.targetKcal - input.eatenKcal },
            protein: protein,
            eatenProteinGrams: input.eatenProteinGrams,
            energyToday: energyToday,
            energyTodayCorrectedKcal: energyToday.map { $0.totalKcal * input.wearableCorrectionFactor },
            wearableCorrectionFactor: input.wearableCorrectionFactor
        )
    }
}
