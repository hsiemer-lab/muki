import Foundation

/// Was das iPhone schickt. Gleiche Struktur wie `WatchPayload` in `MUKI/Services/WatchBridge.swift`.
struct WatchPayload: Codable, Equatable {
    struct Drink: Codable, Equatable, Identifiable {
        var id: String
        var name: String
        var symbol: String
        var count: Int
    }

    struct Workout: Codable, Equatable {
        var name: String
        var exercise: String
        var setNumber: Int
        var setCount: Int
        var weightKg: Double
        var reps: Int
        var restEndsAt: Double?
        var doneSets: Int
        var totalSets: Int
    }

    var day: String
    var remainingKcal: Double?
    var targetKcal: Double?
    var eatenKcal: Double = 0
    var proteinGrams: Double = 0
    var proteinTargetGrams: Double?
    var drinks: [Drink] = []
    var fluidLiters: Double = 0
    var workout: Workout?

    /// Heute? Sonst zeigt die Uhr „Öffne MUKI“ statt veralteter Werte.
    var isToday: Bool {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.calendar = Calendar(identifier: .gregorian)
        return day == formatter.string(from: .now)
    }
}
