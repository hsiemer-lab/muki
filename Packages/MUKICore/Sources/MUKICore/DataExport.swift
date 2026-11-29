import Foundation

/// Datenexport (CSV und JSON). Reine Formatierung – die App liefert die Zeilen.
///
/// CSV: Semikolon als Trenner und Komma als Dezimalzeichen (öffnet sich in deutschem Excel/Numbers
/// direkt richtig), UTF-8 mit BOM. JSON: ISO-8601-Daten, Punkt als Dezimalzeichen (maschinenlesbar).
public enum DataExport {
    public struct FoodRow: Codable, Sendable, Equatable {
        public var date: Date
        public var meal: String
        public var name: String
        public var brand: String?
        public var grams: Double
        public var kcal: Double
        public var proteinGrams: Double
        public var carbsGrams: Double
        public var fatGrams: Double
        public var alcoholGrams: Double?
        public var source: String

        public init(date: Date, meal: String, name: String, brand: String?, grams: Double, nutrients: Nutrients, source: String) {
            self.date = date
            self.meal = meal
            self.name = name
            self.brand = brand
            self.grams = grams
            self.kcal = nutrients.kcal
            self.proteinGrams = nutrients.proteinGrams
            self.carbsGrams = nutrients.carbsGrams
            self.fatGrams = nutrients.fatGrams
            self.alcoholGrams = nutrients.alcoholGrams
            self.source = source
        }
    }

    public struct BodyRow: Codable, Sendable, Equatable {
        public var day: String
        public var weightKg: Double?
        public var weightTrendKg: Double
        public var bodyFatPercent: Double?

        public init(day: DayKey, weightKg: Double?, weightTrendKg: Double, bodyFatPercent: Double?) {
            self.day = day.description
            self.weightKg = weightKg
            self.weightTrendKg = weightTrendKg
            self.bodyFatPercent = bodyFatPercent
        }
    }

    public struct SetRow: Codable, Sendable, Equatable {
        public var date: Date
        public var workout: String
        public var exercise: String
        public var machine: String?
        public var setNumber: Int
        public var weightKg: Double
        public var reps: Int
        public var reserve: Int?

        public init(date: Date, workout: String, exercise: String, machine: String?, setNumber: Int, weightKg: Double, reps: Int, reserve: Int?) {
            self.date = date
            self.workout = workout
            self.exercise = exercise
            self.machine = machine
            self.setNumber = setNumber
            self.weightKg = weightKg
            self.reps = reps
            self.reserve = reserve
        }
    }

    public struct SupplementRow: Codable, Sendable, Equatable {
        public var date: Date
        public var name: String
        public var brand: String?
        public var servings: Double

        public init(date: Date, name: String, brand: String?, servings: Double) {
            self.date = date
            self.name = name
            self.brand = brand
            self.servings = servings
        }
    }

    /// Alles zusammen für den JSON-Export.
    public struct Bundle: Codable, Sendable, Equatable {
        public var exportedAt: Date
        public var app: String
        public var food: [FoodRow]
        public var body: [BodyRow]
        public var sets: [SetRow]
        public var supplements: [SupplementRow]

        public init(exportedAt: Date, food: [FoodRow], body: [BodyRow], sets: [SetRow], supplements: [SupplementRow]) {
            self.exportedAt = exportedAt
            self.app = "MUKI"
            self.food = food
            self.body = body
            self.sets = sets
            self.supplements = supplements
        }
    }

    // MARK: - CSV

    public static let separator = ";"
    static let byteOrderMark = "\u{FEFF}"

    public static func foodCSV(_ rows: [FoodRow], timeZone: TimeZone = .current) -> String {
        csv(
            header: ["Datum", "Uhrzeit", "Mahlzeit", "Lebensmittel", "Marke", "Menge g", "kcal", "Eiweiß g", "Kohlenhydrate g", "Fett g", "Alkohol g", "Quelle"],
            rows: rows.map { row in
                [
                    dateString(row.date, timeZone: timeZone), timeString(row.date, timeZone: timeZone), row.meal, row.name, row.brand ?? "",
                    number(row.grams, 0), number(row.kcal, 0), number(row.proteinGrams, 1), number(row.carbsGrams, 1),
                    number(row.fatGrams, 1), row.alcoholGrams.map { number($0, 1) } ?? "", row.source,
                ]
            }
        )
    }

    public static func bodyCSV(_ rows: [BodyRow]) -> String {
        csv(
            header: ["Datum", "Gewicht kg", "Trend kg", "Körperfett %"],
            rows: rows.map { row in
                [row.day, row.weightKg.map { number($0, 2) } ?? "", number(row.weightTrendKg, 2), row.bodyFatPercent.map { number($0, 1) } ?? ""]
            }
        )
    }

    public static func setsCSV(_ rows: [SetRow], timeZone: TimeZone = .current) -> String {
        csv(
            header: ["Datum", "Uhrzeit", "Training", "Übung", "Gerät", "Satz", "Gewicht kg", "Wdh.", "Reserve"],
            rows: rows.map { row in
                [
                    dateString(row.date, timeZone: timeZone), timeString(row.date, timeZone: timeZone), row.workout, row.exercise,
                    row.machine ?? "", String(row.setNumber), number(row.weightKg, 2), String(row.reps), row.reserve.map(String.init) ?? "",
                ]
            }
        )
    }

    public static func supplementsCSV(_ rows: [SupplementRow], timeZone: TimeZone = .current) -> String {
        csv(
            header: ["Datum", "Uhrzeit", "Supplement", "Marke", "Einnahmen"],
            rows: rows.map { row in
                [dateString(row.date, timeZone: timeZone), timeString(row.date, timeZone: timeZone), row.name, row.brand ?? "", number(row.servings, 1)]
            }
        )
    }

    public static func json(_ bundle: Bundle) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(bundle)
    }

    // MARK: - Hilfen

    static func csv(header: [String], rows: [[String]]) -> String {
        let lines = ([header] + rows).map { $0.map(escape).joined(separator: separator) }
        return byteOrderMark + lines.joined(separator: "\r\n") + "\r\n"
    }

    /// Felder mit Trenner, Anführungszeichen oder Zeilenumbruch kommen in Anführungszeichen.
    /// Felder, die mit =, +, − oder @ beginnen, bekommen ein Hochkomma (Schutz vor Formel-Injektion in Excel).
    static func escape(_ field: String) -> String {
        var value = field
        if let first = value.first, "=+-@".contains(first), Double(value.replacingOccurrences(of: ",", with: ".")) == nil {
            value = "'" + value
        }
        if value.contains(separator) || value.contains("\"") || value.contains("\n") || value.contains("\r") {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }

    static func number(_ value: Double, _ decimals: Int) -> String {
        String(format: "%.\(decimals)f", value).replacingOccurrences(of: ".", with: ",")
    }

    static func dateString(_ date: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return DayKey(date, calendar: calendar).description
    }

    static func timeString(_ date: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }
}

/// Wann MUKI an die Waage erinnert (Spezifikation 2: Withings synchronisiert oft erst,
/// wenn die Withings-App geöffnet wird).
public enum ScaleReminder {
    /// Ab dieser Uhrzeit (Stunde) ohne heutige Messung erscheint der Hinweis.
    public static let defaultHour = 11

    public static func shouldRemind(now: Date, latestMeasurement: Date?, hour: Int = defaultHour, calendar: Calendar) -> Bool {
        guard calendar.component(.hour, from: now) >= hour else { return false }
        guard let latestMeasurement else { return true }
        return !calendar.isDate(latestMeasurement, inSameDayAs: now)
    }
}

/// Studio-Erinnerung (Geofence): höchstens einmal pro Tag und nicht, wenn heute schon trainiert wird.
public enum GymCheckIn {
    public static let defaultRadiusMeters = 150.0

    public static func shouldNotify(now: Date, lastNotified: Date?, hasWorkoutToday: Bool, calendar: Calendar) -> Bool {
        if hasWorkoutToday { return false }
        if let lastNotified, calendar.isDate(lastNotified, inSameDayAs: now) { return false }
        return true
    }
}
