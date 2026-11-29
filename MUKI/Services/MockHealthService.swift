import Foundation
import MUKICore

/// Synthetische Daten für Previews und den Simulator (ohne echte Geräte).
struct MockHealthService: HealthService {
    enum Scenario: Sendable {
        /// 60 Tage Polar + Withings: Gewicht fällt langsam, Körperfett leicht rückläufig.
        case typical
        /// Keine Daten in Apple Health.
        case empty
    }

    var scenario: Scenario = .typical
    var now: Date = .now

    var isAvailable: Bool { true }

    func requestAuthorization() async throws {}

    func dailyEnergy(from: DayKey, to: DayKey, calendar: Calendar) async throws -> [DailyEnergy] {
        guard scenario == .typical else { return [] }
        let today = DayKey(now, calendar: calendar)
        return days(from: from, to: to, calendar: calendar).map { day in
            let offset = today.days(until: day, calendar: calendar)
            if day == today {
                // Heute ist noch nicht vorbei: anteilig bis jetzt.
                let fraction = now.timeIntervalSince(day.startDate(in: calendar)) / 86_400
                return DailyEnergy(day: day, basalKcal: 1_860 * fraction, activeKcal: 620 * fraction)
            }
            let active = 520 + Double(abs(offset * 37) % 380)
            return DailyEnergy(day: day, basalKcal: 1_860, activeKcal: active)
        }
    }

    func dailySteps(from: DayKey, to: DayKey, calendar: Calendar) async throws -> [DayKey: Double] {
        guard scenario == .typical else { return [:] }
        var result: [DayKey: Double] = [:]
        for (index, day) in days(from: from, to: to, calendar: calendar).enumerated() {
            result[day] = 6_500 + Double((index * 1_337) % 5_000)
        }
        return result
    }

    func bodyMeasurements(_ metric: BodyMetric, from: Date, to: Date) async throws -> [MeasuredValue] {
        guard scenario == .typical else { return [] }
        let calendar = Calendar.current
        let today = DayKey(now, calendar: calendar)
        var result: [MeasuredValue] = []
        for offset in stride(from: -60, through: 0, by: 1) {
            // Nicht jeden Tag gewogen (realistisch: ca. 5 von 7 Tagen).
            if offset % 7 == -3 || offset % 7 == -6 { continue }
            let day = today.adding(days: offset, calendar: calendar)
            let date = day.startDate(in: calendar).addingTimeInterval(7 * 3_600)
            guard date >= from, date <= to else { continue }
            let progress = Double(offset + 60)
            let noise = sin(progress * 1.7) * 0.45
            let weight = 86.0 - progress * 0.045 + noise
            let fat = 0.235 - progress * 0.0004 + sin(progress * 2.3) * 0.006
            let value: Double = switch metric {
            case .bodyMass: weight
            case .bodyFatFraction: fat
            case .leanBodyMass: weight * (1 - fat)
            }
            result.append(MeasuredValue(date: date, value: value))
        }
        return result
    }

    /// Polar-ähnliche Krafttrainings: Mo/Mi/Fr 18:00–19:05 sowie heute ab einer Stunde vor jetzt.
    func workouts(from: Date, to: Date) async throws -> [ExternalWorkout] {
        guard scenario == .typical else { return [] }
        let calendar = Calendar.current
        var result: [ExternalWorkout] = []
        var day = DayKey(from, calendar: calendar)
        let last = DayKey(to, calendar: calendar)
        while day <= last {
            let start = day.startDate(in: calendar)
            let weekday = calendar.component(.weekday, from: start)
            if [2, 4, 6].contains(weekday) {
                let begin = start.addingTimeInterval(18 * 3_600)
                result.append(ExternalWorkout(
                    id: UUID(), start: begin, end: begin.addingTimeInterval(65 * 60),
                    activeKcal: 310, averageHeartRate: 112, sourceName: "Polar Flow"
                ))
            }
            day = day.adding(days: 1, calendar: calendar)
        }
        let recent = now.addingTimeInterval(-3_600)
        result.append(ExternalWorkout(
            id: UUID(), start: recent, end: now, activeKcal: 280, averageHeartRate: 108, sourceName: "Polar Flow"
        ))
        return result.filter { $0.end >= from && $0.start <= to }
    }

    func saveFood(_ sample: FoodHealthSample) async throws -> [UUID] {
        [UUID(), UUID(), UUID(), UUID()]
    }

    func deleteFoodSamples(_ uuids: [UUID]) async throws {}

    func saveStrengthWorkout(start: Date, end: Date, sessionID: UUID) async throws -> UUID {
        UUID()
    }

    func changes() -> AsyncStream<Void> {
        AsyncStream { _ in }
    }

    private func days(from: DayKey, to: DayKey, calendar: Calendar) -> [DayKey] {
        var result: [DayKey] = []
        var day = from
        while day <= to {
            result.append(day)
            day = day.adding(days: 1, calendar: calendar)
        }
        return result
    }
}
