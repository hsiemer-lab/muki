import Foundation

// MARK: - Nährwerte

/// Nährwerte einer Menge (oder pro 100 g). Alle Angaben in kcal bzw. Gramm.
public struct Nutrients: Sendable, Equatable, Codable, Hashable {
    public var kcal: Double
    public var proteinGrams: Double
    public var carbsGrams: Double
    public var fatGrams: Double
    /// Ballaststoffe; optional, weil viele Datenbankeinträge sie nicht angeben.
    public var fiberGrams: Double?
    /// Alkohol (7 kcal/g) – in `kcal` bereits enthalten, aber kein Makronährstoff.
    public var alcoholGrams: Double?

    public init(kcal: Double, proteinGrams: Double, carbsGrams: Double, fatGrams: Double, fiberGrams: Double? = nil, alcoholGrams: Double? = nil) {
        self.kcal = kcal
        self.proteinGrams = proteinGrams
        self.carbsGrams = carbsGrams
        self.fatGrams = fatGrams
        self.fiberGrams = fiberGrams
        self.alcoholGrams = alcoholGrams
    }

    public static let zero = Nutrients(kcal: 0, proteinGrams: 0, carbsGrams: 0, fatGrams: 0)

    /// Nährwerte multipliziert mit `factor` (z. B. 2,5 für 250 g bei Werten pro 100 g).
    public func scaled(by factor: Double) -> Nutrients {
        Nutrients(
            kcal: kcal * factor,
            proteinGrams: proteinGrams * factor,
            carbsGrams: carbsGrams * factor,
            fatGrams: fatGrams * factor,
            fiberGrams: fiberGrams.map { $0 * factor },
            alcoholGrams: alcoholGrams.map { $0 * factor }
        )
    }

    public static func + (lhs: Nutrients, rhs: Nutrients) -> Nutrients {
        let fiber: Double? = switch (lhs.fiberGrams, rhs.fiberGrams) {
        case (nil, nil): nil
        case let (left, right): (left ?? 0) + (right ?? 0)
        }
        let alcohol: Double? = switch (lhs.alcoholGrams, rhs.alcoholGrams) {
        case (nil, nil): nil
        case let (left, right): (left ?? 0) + (right ?? 0)
        }
        return Nutrients(
            kcal: lhs.kcal + rhs.kcal,
            proteinGrams: lhs.proteinGrams + rhs.proteinGrams,
            carbsGrams: lhs.carbsGrams + rhs.carbsGrams,
            fatGrams: lhs.fatGrams + rhs.fatGrams,
            fiberGrams: fiber,
            alcoholGrams: alcohol
        )
    }
}

/// Nährwerte für eine Portion aus Werten pro 100 g.
public enum PortionCalculator {
    public static func nutrients(per100g: Nutrients, grams: Double) -> Nutrients {
        per100g.scaled(by: max(grams, 0) / 100)
    }
}

// MARK: - Mahlzeiten

public enum MealType: String, Codable, Sendable, CaseIterable, Hashable {
    case breakfast
    case lunch
    case dinner
    case snack
}

/// Uhrzeit als Minuten seit Mitternacht (0…1439).
public typealias MinuteOfDay = Int

/// Zeitfenster für die automatische Mahlzeiten-Zuordnung.
/// Alles außerhalb der drei Fenster ist ein Snack.
public struct MealTimeWindows: Sendable, Equatable, Codable {
    public var breakfast: Range<MinuteOfDay>
    public var lunch: Range<MinuteOfDay>
    public var dinner: Range<MinuteOfDay>

    public init(breakfast: Range<MinuteOfDay>, lunch: Range<MinuteOfDay>, dinner: Range<MinuteOfDay>) {
        self.breakfast = breakfast
        self.lunch = lunch
        self.dinner = dinner
    }

    /// Standard: Frühstück 4:00–10:30, Mittag 10:30–14:30, Abend 17:00–21:30.
    public static let standard = MealTimeWindows(
        breakfast: (4 * 60)..<(10 * 60 + 30),
        lunch: (10 * 60 + 30)..<(14 * 60 + 30),
        dinner: (17 * 60)..<(21 * 60 + 30)
    )

    public func meal(atMinute minute: MinuteOfDay) -> MealType {
        if breakfast.contains(minute) { return .breakfast }
        if lunch.contains(minute) { return .lunch }
        if dinner.contains(minute) { return .dinner }
        return .snack
    }

    /// Hauptmahlzeit für „+“: nie Snack, sondern die Mahlzeit, deren Zeit zuletzt begonnen hat.
    /// Nachmittags (nach dem Mittag) → Mittag, abends und nachts (vor dem Frühstück) → Abend.
    public func mainMeal(atMinute minute: MinuteOfDay) -> MealType {
        if minute < breakfast.lowerBound { return .dinner }
        if minute < lunch.lowerBound { return .breakfast }
        if minute < dinner.lowerBound { return .lunch }
        return .dinner
    }

    public func mainMeal(at date: Date, calendar: Calendar) -> MealType {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return mainMeal(atMinute: (components.hour ?? 0) * 60 + (components.minute ?? 0))
    }

    public func meal(at date: Date, calendar: Calendar) -> MealType {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return meal(atMinute: (components.hour ?? 0) * 60 + (components.minute ?? 0))
    }

    /// `true`, wenn sich die Fenster nicht überschneiden und in der Reihenfolge Frühstück < Mittag < Abend liegen.
    public var isValid: Bool {
        !breakfast.isEmpty && !lunch.isEmpty && !dinner.isEmpty
            && breakfast.upperBound <= lunch.lowerBound
            && lunch.upperBound <= dinner.lowerBound
            && breakfast.lowerBound >= 0 && dinner.upperBound <= 24 * 60
    }

    /// Typische Uhrzeit einer Mahlzeit (Mitte des Fensters; Snack 15:30) – z. B. für nachgetragene Einträge.
    public func typicalMinute(for meal: MealType) -> MinuteOfDay {
        switch meal {
        case .breakfast: (breakfast.lowerBound + breakfast.upperBound) / 2
        case .lunch: (lunch.lowerBound + lunch.upperBound) / 2
        case .dinner: (dinner.lowerBound + dinner.upperBound) / 2
        case .snack: 15 * 60 + 30
        }
    }
}

// MARK: - Plausibilität

/// Prüft Nährwertangaben (z. B. aus Open Food Facts) mit den Atwater-Faktoren.
///
/// Erwartete Energie = 4·Eiweiß + 4·Kohlenhydrate + 9·Fett (+ 2·Ballaststoffe, EU-Kennzeichnung, + 7·Alkohol).
/// Weicht die angegebene Energie um mehr als 15 % ab, wird der Eintrag markiert.
/// Kleine absolute Abweichungen (≤ 15 kcal/100 g) gelten immer als plausibel, damit
/// sehr energiearme Lebensmittel (Gemüse, Getränke) nicht ständig auffallen.
/// Alkohol wird mitgerechnet, wenn er angegeben ist; Zuckeralkohole fehlen in den Daten – solche Produkte können auffallen.
public enum NutritionPlausibility {
    public static let relativeTolerance = 0.15
    public static let absoluteToleranceKcal = 15.0

    public enum Issue: Sendable, Equatable {
        /// Angegebene Energie weicht von der Atwater-Rechnung ab.
        case energyMismatch(statedKcal: Double, expectedKcal: Double)
        /// Summe der Makronährstoffe pro 100 g über 100 g.
        case macrosExceedWeight(totalGrams: Double)
        /// Negative Werte.
        case negativeValue
    }

    public struct Result: Sendable, Equatable {
        public let expectedKcal: Double
        /// Relative Abweichung der angegebenen von der erwarteten Energie (0,2 = 20 %).
        public let deviation: Double
        public let issues: [Issue]

        public var isPlausible: Bool { issues.isEmpty }
    }

    public static func expectedKcal(_ nutrients: Nutrients) -> Double {
        4 * nutrients.proteinGrams + 4 * nutrients.carbsGrams + 9 * nutrients.fatGrams + 2 * (nutrients.fiberGrams ?? 0)
            + 7 * (nutrients.alcoholGrams ?? 0)
    }

    /// Prüft Werte **pro 100 g**.
    public static func check(per100g nutrients: Nutrients) -> Result {
        var issues: [Issue] = []
        let values: [Double] = [nutrients.kcal, nutrients.proteinGrams, nutrients.carbsGrams, nutrients.fatGrams, nutrients.fiberGrams ?? 0, nutrients.alcoholGrams ?? 0]
        if values.contains(where: { $0 < 0 }) { issues.append(.negativeValue) }

        let macroGrams = nutrients.proteinGrams + nutrients.carbsGrams + nutrients.fatGrams + (nutrients.fiberGrams ?? 0)
            + (nutrients.alcoholGrams ?? 0)
        // Kleine Toleranz für Rundungen auf Etiketten.
        if macroGrams > 102 { issues.append(.macrosExceedWeight(totalGrams: macroGrams)) }

        let expected = expectedKcal(nutrients)
        let difference = abs(nutrients.kcal - expected)
        let reference = max(expected, nutrients.kcal)
        let deviation = reference > 0 ? difference / reference : 0
        if difference > absoluteToleranceKcal && deviation > relativeTolerance {
            issues.append(.energyMismatch(statedKcal: nutrients.kcal, expectedKcal: expected))
        }
        return Result(expectedKcal: expected, deviation: deviation, issues: issues)
    }
}

// MARK: - Tageszusammenfassung

/// Ein erfasster Eintrag, wie ihn die Berechnungen brauchen (unabhängig von SwiftData).
public struct IntakeItem: Sendable, Equatable {
    public let date: Date
    public let meal: MealType
    public let grams: Double
    public let per100g: Nutrients

    public init(date: Date, meal: MealType, grams: Double, per100g: Nutrients) {
        self.date = date
        self.meal = meal
        self.grams = grams
        self.per100g = per100g
    }

    public var nutrients: Nutrients { PortionCalculator.nutrients(per100g: per100g, grams: grams) }
}

public struct DayIntake: Sendable, Equatable {
    public let day: DayKey
    public let total: Nutrients
    public let byMeal: [MealType: Nutrients]
    public let entryCount: Int
    public let markedIncomplete: Bool

    /// Ob der Tag in Auswertungen (z. B. adaptiver TDEE, Phase 3) einfließen darf.
    public var isComplete: Bool {
        DayCompleteness.isComplete(totalKcal: total.kcal, markedIncomplete: markedIncomplete)
    }

    public var completeness: DayCompleteness.Status {
        DayCompleteness.status(totalKcal: total.kcal, markedIncomplete: markedIncomplete)
    }
}

/// Wann ein Tag als vollständig erfasst gilt.
public enum DayCompleteness {
    /// Unter dieser Menge gilt ein Tag als unvollständig erfasst.
    public static let minimumKcal = 800.0

    public enum Status: Sendable, Equatable {
        case complete
        case markedIncomplete
        case belowMinimum
    }

    public static func status(totalKcal: Double, markedIncomplete: Bool) -> Status {
        if markedIncomplete { return .markedIncomplete }
        if totalKcal < minimumKcal { return .belowMinimum }
        return .complete
    }

    public static func isComplete(totalKcal: Double, markedIncomplete: Bool) -> Bool {
        status(totalKcal: totalKcal, markedIncomplete: markedIncomplete) == .complete
    }
}

public enum IntakeSummary {
    /// Fasst die Einträge eines Tages zusammen. Einträge anderer Tage werden ignoriert.
    public static func day(_ day: DayKey, items: [IntakeItem], markedIncomplete: Bool = false, calendar: Calendar) -> DayIntake {
        let ofDay = items.filter { DayKey($0.date, calendar: calendar) == day }
        var byMeal: [MealType: Nutrients] = [:]
        var total = Nutrients.zero
        for item in ofDay {
            let nutrients = item.nutrients
            byMeal[item.meal, default: .zero] = byMeal[item.meal, default: .zero] + nutrients
            total = total + nutrients
        }
        return DayIntake(day: day, total: total, byMeal: byMeal, entryCount: ofDay.count, markedIncomplete: markedIncomplete)
    }
}

// MARK: - Wiederholen & Zuletzt

public enum MealRepeat {
    /// Verschiebt einen Zeitpunkt auf einen anderen Kalendertag, Uhrzeit bleibt gleich
    /// (z. B. „Gestern wiederholen“: 7:42 gestern → 7:42 heute).
    public static func move(_ date: Date, to day: DayKey, calendar: Calendar) -> Date {
        let time = calendar.dateComponents([.hour, .minute, .second], from: date)
        let start = day.startDate(in: calendar)
        return calendar.date(
            bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: time.second ?? 0, of: start
        ) ?? start
    }

    /// Zeitpunkt für einen kopierten Eintrag: dieselbe Uhrzeit am Zieltag, aber nie in der Zukunft.
    public static func copiedDate(_ date: Date, to day: DayKey, now: Date, calendar: Calendar) -> Date {
        min(move(date, to: day, calendar: calendar), max(now, day.startDate(in: calendar)))
    }
}

public enum RecentFoods {
    /// Eindeutige IDs, zuletzt genutzte zuerst.
    public static func rank<ID: Hashable>(_ uses: [(id: ID, date: Date)], limit: Int) -> [ID] {
        var latest: [ID: Date] = [:]
        for use in uses where (latest[use.id] ?? .distantPast) < use.date {
            latest[use.id] = use.date
        }
        return latest.sorted { $0.value > $1.value }.prefix(limit).map(\.key)
    }
}
