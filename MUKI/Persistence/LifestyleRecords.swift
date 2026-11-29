import Foundation
import MUKICore
import SwiftData

/// Ein geplanter Genuss-Tag, z. B. „Samstag Weihnachtsmarkt, +800 kcal“.
/// Die übrigen Tage der Woche gleichen das still aus – ohne Kommentar.
@Model
final class PlannedTreat {
    var id: UUID = UUID()
    /// `DayKey.description`, z. B. „2026-12-05“.
    var dayKey: String = ""
    var extraKcal: Double = 0
    var note: String = ""
    var createdAt: Date = Date.now

    init(day: DayKey, extraKcal: Double, note: String) {
        self.dayKey = day.description
        self.extraKcal = extraKcal
        self.note = note
    }

    var day: DayKey? { DayKey(string: dayKey) }
}

extension DayKey {
    /// Aus „2026-12-05“.
    init?(string: String) {
        let parts = string.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }
}

// MARK: - Supplements

enum SupplementForm: String, CaseIterable, Identifiable {
    case capsule, tablet, powder, drops, liquid, other
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .capsule: String(localized: "Kapsel")
        case .tablet: String(localized: "Tablette")
        case .powder: String(localized: "Pulver")
        case .drops: String(localized: "Tropfen")
        case .liquid: String(localized: "Flüssig")
        case .other: String(localized: "Sonstiges")
        }
    }

    var systemImage: String {
        switch self {
        case .capsule: "capsule"
        case .tablet: "pills"
        case .powder: "takeoutbag.and.cup.and.straw"
        case .drops: "drop"
        case .liquid: "waterbottle"
        case .other: "cross.vial"
        }
    }
}

enum SupplementScheduleKind: String, CaseIterable, Identifiable {
    case daily, trainingDays, weekdays, asNeeded
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .daily: String(localized: "Täglich")
        case .trainingDays: String(localized: "An Trainingstagen")
        case .weekdays: String(localized: "Bestimmte Wochentage")
        case .asNeeded: String(localized: "Bei Bedarf")
        }
    }
}

enum SupplementTime: String, CaseIterable, Identifiable {
    case morning, noon, evening, beforeTraining, afterTraining, anytime
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .morning: String(localized: "Morgens")
        case .noon: String(localized: "Mittags")
        case .evening: String(localized: "Abends")
        case .beforeTraining: String(localized: "Vor dem Training")
        case .afterTraining: String(localized: "Nach dem Training")
        case .anytime: String(localized: "Egal wann")
        }
    }

    var meal: MealType {
        switch self {
        case .morning: .breakfast
        case .noon: .lunch
        case .evening: .dinner
        case .beforeTraining, .afterTraining, .anytime: .snack
        }
    }
}

/// Ein Supplement, das du selbst pflegst (z. B. von Fromed: Vitamin D3, Magnesium, Proteinpulver).
@Model
final class Supplement {
    var id: UUID = UUID()
    var name: String = ""
    /// Hersteller oder Shop, z. B. „Fromed“.
    var brand: String?
    var formRaw: String = SupplementForm.capsule.rawValue
    /// Menge pro Einnahme, z. B. 2 (Kapseln) oder 30 (g Pulver).
    var servingAmount: Double = 1
    /// Einheit als Text, z. B. „Kapseln“, „g“, „Tropfen“.
    var servingUnit: String = ""
    /// Inhaltsstoffe pro Einnahme, frei formuliert (z. B. „Vitamin D3 2000 IE, K2 100 µg“).
    var ingredients: String = ""
    var scheduleRaw: String = SupplementScheduleKind.daily.rawValue
    /// 1 = Montag … 7 = Sonntag (nur bei „Bestimmte Wochentage“).
    var weekdays: [Int] = []
    var timeRaw: String = SupplementTime.morning.rawValue
    /// Zählt zum Essen (z. B. Proteinpulver): dann Nährwerte pro Einnahme.
    var countsAsFood: Bool = false
    var servingGrams: Double?
    var kcalPerServing: Double?
    var proteinPerServing: Double?
    var carbsPerServing: Double?
    var fatPerServing: Double?
    /// Vorrat in Einnahmen (optional) – MUKI erinnert, wenn er knapp wird.
    var stockServings: Double?
    var barcode: String?
    var note: String = ""
    var position: Int = 0
    var isArchived: Bool = false
    var createdAt: Date = Date.now
    /// Verstecktes Lebensmittel für die Nährwerte (nur bei `countsAsFood`).
    var foodItem: FoodItem?

    @Relationship(deleteRule: .cascade, inverse: \SupplementIntake.supplement)
    var intakes: [SupplementIntake] = []

    init(name: String, brand: String? = nil, form: SupplementForm = .capsule) {
        self.name = name
        self.brand = brand
        self.formRaw = form.rawValue
        self.servingUnit = form == .powder ? "g" : ""
    }

    var form: SupplementForm {
        get { SupplementForm(rawValue: formRaw) ?? .other }
        set { formRaw = newValue.rawValue }
    }

    var scheduleKind: SupplementScheduleKind {
        get { SupplementScheduleKind(rawValue: scheduleRaw) ?? .daily }
        set { scheduleRaw = newValue.rawValue }
    }

    var time: SupplementTime {
        get { SupplementTime(rawValue: timeRaw) ?? .anytime }
        set { timeRaw = newValue.rawValue }
    }

    var schedule: SupplementSchedule {
        switch scheduleKind {
        case .daily: .daily
        case .trainingDays: .trainingDays
        case .weekdays: .weekdays(Set(weekdays))
        case .asNeeded: .asNeeded
        }
    }

    /// Nährwerte einer Einnahme (nur wenn sie zum Essen zählt und Werte da sind).
    var nutrientsPerServing: Nutrients? {
        guard countsAsFood, let kcalPerServing else { return nil }
        return Nutrients(
            kcal: kcalPerServing, proteinGrams: proteinPerServing ?? 0,
            carbsGrams: carbsPerServing ?? 0, fatGrams: fatPerServing ?? 0
        )
    }

    var servingText: String {
        let amount = Fmt.number(servingAmount, decimals: servingAmount.rounded() == servingAmount ? 0 : 1)
        let unit = servingUnit.isEmpty ? form.displayName : servingUnit
        return "\(amount) \(unit)"
    }

    var displayName: String {
        guard let brand, !brand.isEmpty else { return name }
        return "\(name) · \(brand)"
    }

    func intakeRecords(on day: DayKey) -> [SupplementIntake] {
        let key = day.description
        return intakes.filter { $0.dayKey == key }
    }
}

/// Eine Einnahme (abgehakt).
@Model
final class SupplementIntake {
    var id: UUID = UUID()
    var supplement: Supplement?
    var date: Date = Date.now
    var dayKey: String = ""
    var servings: Double = 1
    /// Erzeugter Essens-Eintrag (bei Supplements mit Nährwerten), zum Entfernen beim Rückgängigmachen.
    var foodEntryID: UUID?

    init(supplement: Supplement, date: Date, servings: Double, calendar: Calendar = .current) {
        self.supplement = supplement
        self.date = date
        self.dayKey = DayKey(date, calendar: calendar).description
        self.servings = servings
    }
}
