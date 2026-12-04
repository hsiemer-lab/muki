import Foundation
import Testing
@testable import MUKICore

@Suite("Datenexport")
struct DataExportTests {
    let utc = TimeZone(identifier: "UTC")!

    @Test("CSV mit Semikolon, Dezimalkomma, BOM und Kopfzeile")
    func foodCSV() {
        let row = DataExport.FoodRow(
            date: DayKey.at(0).date(hour: 18, minute: 5), meal: "Abend", name: "Glühwein", brand: nil, grams: 200,
            nutrients: Nutrients(kcal: 190, proteinGrams: 0, carbsGrams: 20, fatGrams: 0, alcoholGrams: 15.8), source: "Basisliste"
        )
        let csv = DataExport.foodCSV([row], timeZone: utc)
        #expect(csv.hasPrefix("\u{FEFF}Datum;Uhrzeit;Mahlzeit"))
        #expect(csv.contains("2026-11-01;18:05;Abend;Glühwein;;200;190;0,0;20,0;0,0;15,8;Basisliste\r\n"))
    }

    @Test("Felder mit Trenner/Anführungszeichen werden maskiert, Formeln entschärft")
    func escaping() {
        #expect(DataExport.escape("Quark; mager") == "\"Quark; mager\"")
        #expect(DataExport.escape("Der \"beste\" Skyr") == "\"Der \"\"beste\"\" Skyr\"")
        #expect(DataExport.escape("=HYPERLINK(1)") == "'=HYPERLINK(1)")
        #expect(DataExport.escape("-5") == "-5")
        #expect(DataExport.escape("Banane") == "Banane")
    }

    @Test("Körper, Sätze und Supplements")
    func otherCSVs() {
        let body = DataExport.bodyCSV([DataExport.BodyRow(day: .at(0), weightKg: nil, weightTrendKg: 85.123, bodyFatPercent: 21.04)])
        #expect(body.contains("2026-11-01;;85,12;21,0"))
        let sets = DataExport.setsCSV([DataExport.SetRow(
            date: DayKey.at(1).date(hour: 18), workout: "Ganzkörper A", exercise: "Beinpresse", machine: "gym80",
            setNumber: 2, weightKg: 102.5, reps: 10, reserve: nil
        )], timeZone: utc)
        #expect(sets.contains("2026-11-02;18:00;Ganzkörper A;Beinpresse;gym80;2;102,50;10;"))
        let supplements = DataExport.supplementsCSV([DataExport.SupplementRow(date: DayKey.at(0).date(hour: 8), name: "Vitamin D3", brand: "Fromed", servings: 1)], timeZone: utc)
        #expect(supplements.contains("2026-11-01;08:00;Vitamin D3;Fromed;1,0"))
    }

    @Test("JSON lässt sich wieder einlesen")
    func jsonRoundTrip() throws {
        let bundle = DataExport.Bundle(
            exportedAt: DayKey.at(0).date(hour: 12),
            food: [DataExport.FoodRow(date: DayKey.at(0).date(hour: 8), meal: "Früh", name: "Skyr", brand: "X", grams: 150, nutrients: Nutrients(kcal: 95, proteinGrams: 16.5, carbsGrams: 6, fatGrams: 0.3), source: "Barcode")],
            body: [], sets: [], supplements: []
        )
        let data = try DataExport.json(bundle)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        #expect(try decoder.decode(DataExport.Bundle.self, from: data) == bundle)
        #expect(String(decoding: data, as: UTF8.self).contains("\"app\" : \"MUKI\""))
    }
}

@Suite("Waagen-Erinnerung")
struct ScaleReminderTests {
    let calendar = TestCalendar.utc

    @Test("Erst ab 11 Uhr und nur ohne heutige Messung")
    func remind() {
        let morning = DayKey.at(0).date(hour: 9)
        let noon = DayKey.at(0).date(hour: 11, minute: 30)
        #expect(!ScaleReminder.shouldRemind(now: morning, latestMeasurement: nil, calendar: calendar))
        #expect(ScaleReminder.shouldRemind(now: noon, latestMeasurement: nil, calendar: calendar))
        #expect(ScaleReminder.shouldRemind(now: noon, latestMeasurement: DayKey.at(-1).date(hour: 7), calendar: calendar))
        #expect(!ScaleReminder.shouldRemind(now: noon, latestMeasurement: DayKey.at(0).date(hour: 7), calendar: calendar))
    }
}

@Suite("Widget-Daten")
struct WidgetSnapshotTests {
    let calendar = TestCalendar.utc

    @Test("Gleicher Tag: Rest = Ziel − gegessen; neuer Tag: von vorn")
    func display() {
        let snapshot = WidgetSnapshot(day: .at(0), targetKcal: 2100, eatenKcal: 1460, proteinGrams: 112, proteinTargetGrams: 160, isCalibrated: true, updatedAt: DayKey.at(0).date(hour: 14))
        let today = snapshot.display(at: DayKey.at(0).date(hour: 20), calendar: calendar)
        #expect(today.remainingKcal == 640)
        #expect(!today.isFromEarlierDay)
        #expect(today.proteinProgress == 0.7)
        let tomorrow = snapshot.display(at: DayKey.at(1).date(hour: 7), calendar: calendar)
        #expect(tomorrow.isFromEarlierDay)
        #expect(tomorrow.eatenKcal == 0)
        #expect(tomorrow.remainingKcal == 2100)
    }

    @Test("Speichern und Laden über UserDefaults")
    func roundTrip() throws {
        let defaults = try #require(UserDefaults(suiteName: "muki.tests.widget"))
        defaults.removeObject(forKey: WidgetSnapshot.defaultsKey)
        #expect(WidgetSnapshot.load(from: defaults) == nil)
        let snapshot = WidgetSnapshot(day: .at(0), targetKcal: nil, eatenKcal: 300, proteinGrams: 20, proteinTargetGrams: nil, isCalibrated: false, updatedAt: DayKey.at(0).date(hour: 9))
        snapshot.save(to: defaults)
        #expect(WidgetSnapshot.load(from: defaults) == snapshot)
        #expect(snapshot.display(at: DayKey.at(0).date(hour: 10), calendar: calendar).kcalProgress == nil)
    }
}

@Suite("Studio-Erinnerung")
struct GymCheckInTests {
    let calendar = TestCalendar.utc

    @Test("Einmal pro Tag, nicht wenn schon trainiert")
    func once() {
        let now = DayKey.at(1).date(hour: 18)
        #expect(GymCheckIn.shouldNotify(now: now, lastNotified: nil, hasWorkoutToday: false, calendar: calendar))
        #expect(GymCheckIn.shouldNotify(now: now, lastNotified: DayKey.at(0).date(hour: 18), hasWorkoutToday: false, calendar: calendar))
        #expect(!GymCheckIn.shouldNotify(now: now, lastNotified: DayKey.at(1).date(hour: 7), hasWorkoutToday: false, calendar: calendar))
        #expect(!GymCheckIn.shouldNotify(now: now, lastNotified: nil, hasWorkoutToday: true, calendar: calendar))
    }
}

@Suite("Mahlzeit nach Tageszeit (Plus-Button)")
struct MainMealTests {
    @Test("Nie Snack: Nachmittag → Mittag, spät abends und nachts → Abend")
    func mainMeal() {
        let windows = MealTimeWindows.standard
        #expect(windows.mainMeal(atMinute: 7 * 60) == .breakfast)
        #expect(windows.mainMeal(atMinute: 12 * 60) == .lunch)
        #expect(windows.mainMeal(atMinute: 15 * 60 + 30) == .lunch)
        #expect(windows.mainMeal(atMinute: 19 * 60) == .dinner)
        #expect(windows.mainMeal(atMinute: 22 * 60 + 30) == .dinner)
        #expect(windows.mainMeal(atMinute: 2 * 60) == .dinner)
        #expect(windows.meal(atMinute: 22 * 60 + 30) == .snack) // Zuordnung nachgetragener Einträge bleibt
    }
}
