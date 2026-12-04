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

    func heartSummary(today: DayKey, days: Int, calendar: Calendar) async throws -> HeartSummary {
        guard scenario == .typical else { return HeartSummary() }
        var resting: [DayKey: Double] = [:]
        var hrv: [DayKey: Double] = [:]
        for offset in -days...0 {
            let day = today.adding(days: offset, calendar: calendar)
            resting[day] = 56 + sin(Double(offset) * 0.9) * 2 + (offset > -3 ? 1 : 0)
            hrv[day] = 52 + cos(Double(offset) * 0.7) * 6
        }
        let start = today.startDate(in: calendar)
        let currentHour = calendar.component(.hour, from: now)
        let hourly = (0...max(currentHour, 0)).map { hour -> HourlyHeartRate in
            let workout = hour == 18 || hour == 7
            let average = (hour < 6 ? 56 : 70) + (workout ? 45 : Double(hour % 4) * 3)
            return HourlyHeartRate(hour: start.addingTimeInterval(Double(hour) * 3600), average: average, max: average + (workout ? 30 : 12))
        }
        return HeartSummary(
            restingByDay: resting, hrvByDay: hrv, todayMin: 54, todayAverage: 71, todayMax: 128,
            lastWorkoutAverage: 118, todayHourly: hourly
        )
    }

    func heartHealth(from: Date, to: Date, calendar: Calendar) async throws -> HeartHealthData {
        guard scenario == .typical else { return HeartHealthData() }
        let today = DayKey(now, calendar: calendar)
        var data = HeartHealthData()
        for offset in -60...0 {
            let day = today.adding(days: offset, calendar: calendar)
            let date = day.startDate(in: calendar).addingTimeInterval(7 * 3600)
            data.restingByDay[day] = 57 + sin(Double(offset) * 0.6) * 2 - Double(offset + 60) * 0.02
            data.hrvByDay[day] = 48 + cos(Double(offset) * 0.5) * 5
            data.walkingByDay[day] = 96 + sin(Double(offset)) * 3
            data.respiratoryByDay[day] = 14.5 + sin(Double(offset) * 0.3)
            data.oxygen.append(MeasuredValue(date: date, value: 0.965 + sin(Double(offset)) * 0.01))
            if offset % 7 == 0 {
                data.vo2max.append(MeasuredValue(date: date, value: 41 + Double(offset + 60) * 0.03))
                data.recovery.append(MeasuredValue(date: date.addingTimeInterval(11 * 3600), value: 24))
            }
            if offset % 3 == 0 {
                data.bloodPressure.append(BloodPressureReading(date: date, systolic: 124 + sin(Double(offset)) * 5, diastolic: 78 + cos(Double(offset)) * 3))
            }
        }
        return data
    }

    /// Puls alle 5 Minuten, mit einem Training um 18 Uhr (an Trainingstagen).
    func heartRateSamples(from: Date, to: Date) async throws -> [MeasuredValue] {
        guard scenario == .typical else { return [] }
        var result: [MeasuredValue] = []
        var time = from
        let calendar = Calendar.current
        while time <= min(to, now) {
            let hour = calendar.component(.hour, from: time)
            let dayIndex = calendar.ordinality(of: .day, in: .era, for: time) ?? 0
            let workout = hour == 18 && dayIndex % 2 == 0
            let bpm = (hour < 6 ? 56.0 : 72.0) + (workout ? 70 : 0) + Double(Int(time.timeIntervalSince1970 / 300) % 7)
            result.append(MeasuredValue(date: time, value: bpm))
            time = time.addingTimeInterval(300)
        }
        return result
    }

    /// Schlaf: ca. 23:15–6:50 mit Phasen, am Wochenende später; jede 5. Nacht kürzer.
    func sleepSegments(from: Date, to: Date) async throws -> [SleepSegment] {
        guard scenario == .typical else { return [] }
        let calendar = Calendar.current
        let today = DayKey(now, calendar: calendar)
        var result: [SleepSegment] = []
        for offset in stride(from: -30, through: 0, by: 1) {
            let day = today.adding(days: offset, calendar: calendar)
            let start = day.startDate(in: calendar)
            let weekend = offset % 7 == 0 || offset % 7 == -1
            let bed = (weekend ? 0.5 : -0.75) + Double(abs(offset) % 3) * 0.2
            let wake = (weekend ? 8.5 : 6.83) - (offset % 5 == 0 ? 1.2 : 0)
            let sleepStart = start.addingTimeInterval(bed * 3600)
            let sleepEnd = start.addingTimeInterval(wake * 3600)
            guard sleepStart >= from, sleepEnd <= to else { continue }
            result.append(SleepSegment(start: sleepStart.addingTimeInterval(-900), end: sleepEnd, stage: .inBed))
            let length = sleepEnd.timeIntervalSince(sleepStart)
            let pattern: [(SleepSegment.Stage, Double)] = [(.core, 0.25), (.deep, 0.15), (.core, 0.2), (.rem, 0.12), (.awake, 0.03), (.core, 0.13), (.rem, 0.12)]
            var cursor = sleepStart
            for (stage, share) in pattern {
                let end = cursor.addingTimeInterval(length * share)
                result.append(SleepSegment(start: cursor, end: end, stage: stage))
                cursor = end
            }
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

    func sourceDiagnostics(from: Date, to: Date) async -> [SourceDiagnostic] {
        [
            SourceDiagnostic(kind: .steps, source: "Polar Flow", count: 48, value: 7837, latest: .now),
            SourceDiagnostic(kind: .steps, source: "iPhone", count: 12, value: 385, latest: .now),
            SourceDiagnostic(kind: .heartRate, source: "Polar Flow", count: 230, value: 71, latest: .now),
        ]
    }

    func saveCardioWorkout(_ workout: CardioWorkoutSample) async throws -> UUID {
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
