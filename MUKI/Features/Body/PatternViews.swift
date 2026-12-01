import MUKICore
import SwiftData
import SwiftUI

/// Sammelt die Tagesdaten der letzten 90 Tage und sucht belastbare Zusammenhänge.
enum PatternLoader {
    static let days = 90

    @MainActor
    static func load(context: ModelContext, health: any HealthService, calendar: Calendar = .current) async -> [PatternFinder.Pattern] {
        let today = DayKey(.now, calendar: calendar)
        let start = today.adding(days: -days, calendar: calendar)
        let yesterday = today.adding(days: -1, calendar: calendar)
        let startDate = start.startDate(in: calendar)

        let intake = Dictionary(
            IntakeHistory.records(from: start, through: yesterday, context: context, calendar: calendar).map { ($0.day, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        // Alkohol je Tag aus den Einträgen.
        let endDate = today.startDate(in: calendar)
        let entries = (try? context.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.date >= startDate && $0.date < endDate }))) ?? []
        var alcohol: [DayKey: Double] = [:]
        for entry in entries {
            alcohol[DayKey(entry.date, calendar: calendar), default: 0] += entry.nutrients.alcoholGrams ?? 0
        }
        // Training: Kraft, Ausdauer und Tracker-Workouts (≥ 5 Min.).
        var trained = Set<DayKey>()
        let sessions: [WorkoutSession] = (try? context.fetch(FetchDescriptor<WorkoutSession>())) ?? []
        trained.formUnion(sessions.filter { $0.endedAt != nil }.map { DayKey($0.startedAt, calendar: calendar) })
        let cardio: [CardioSession] = (try? context.fetch(FetchDescriptor<CardioSession>())) ?? []
        trained.formUnion(cardio.filter { $0.endedAt != nil }.map { DayKey($0.startedAt, calendar: calendar) })
        if let workouts = try? await health.workouts(from: startDate, to: .now) {
            trained.formUnion(workouts.filter { $0.end.timeIntervalSince($0.start) >= 300 }.map { DayKey($0.start, calendar: calendar) })
        }
        let segments = (try? await health.sleepSegments(from: startDate.addingTimeInterval(-86_400), to: .now)) ?? []
        let nights = Dictionary(SleepAnalysis.nights(from: segments, calendar: calendar).map { ($0.day, $0.asleep) }, uniquingKeysWith: { max($0, $1) })
        let steps = (try? await health.dailySteps(from: start, to: yesterday, calendar: calendar)) ?? [:]

        var data: [PatternFinder.DayData] = []
        var day = start
        while day <= yesterday {
            let record = intake[day]
            let complete = record?.isComplete ?? false
            data.append(PatternFinder.DayData(
                day: day,
                intakeKcal: complete ? record?.kcal : nil,
                proteinGrams: complete ? record?.proteinGrams : nil,
                sleepBefore: nights[day],
                sleepAfter: nights[day.adding(days: 1, calendar: calendar)],
                trained: trained.contains(day),
                alcoholGrams: alcohol[day] ?? 0,
                steps: steps[day]
            ))
            day = day.adding(days: 1, calendar: calendar)
        }
        return PatternFinder.find(data, includeAlcohol: PersonalSettings.lifestyle.drinksAlcohol, calendar: calendar)
    }
}

/// Freundliche, wertungsfreie Texte.
enum PatternTexts {
    private static func minutes(_ seconds: Double) -> String { Fmt.number(abs(seconds) / 60) }

    static func headline(_ pattern: PatternFinder.Pattern) -> String {
        let diff = pattern.difference
        switch pattern.kind {
        case .shortSleepIntake:
            return diff > 0
                ? String(localized: "Nach kurzen Nächten isst du im Schnitt \(Fmt.kcal(diff)) mehr.")
                : String(localized: "Nach kurzen Nächten isst du im Schnitt \(Fmt.kcal(-diff)) weniger.")
        case .trainingProtein:
            return diff > 0
                ? String(localized: "An Trainingstagen isst du \(Fmt.grams(diff)) mehr Eiweiß – stark.")
                : String(localized: "An Trainingstagen isst du \(Fmt.grams(-diff)) weniger Eiweiß als an Ruhetagen.")
        case .trainingIntake:
            return diff > 0
                ? String(localized: "An Trainingstagen isst du im Schnitt \(Fmt.kcal(diff)) mehr.")
                : String(localized: "An Trainingstagen isst du im Schnitt \(Fmt.kcal(-diff)) weniger.")
        case .weekendIntake:
            return diff > 0
                ? String(localized: "Am Wochenende isst du im Schnitt \(Fmt.kcal(diff)) mehr pro Tag.")
                : String(localized: "Am Wochenende isst du im Schnitt \(Fmt.kcal(-diff)) weniger pro Tag.")
        case .alcoholSleep:
            return diff < 0
                ? String(localized: "Nach Tagen mit Alkohol schläfst du im Schnitt \(minutes(diff)) Minuten kürzer.")
                : String(localized: "Nach Tagen mit Alkohol schläfst du im Schnitt \(minutes(diff)) Minuten länger.")
        case .stepsSleep:
            return diff > 0
                ? String(localized: "Nach aktiven Tagen (≥ 8.000 Schritte) schläfst du \(minutes(diff)) Minuten länger.")
                : String(localized: "Nach aktiven Tagen (≥ 8.000 Schritte) schläfst du \(minutes(diff)) Minuten kürzer.")
        }
    }

    /// Ein kleiner, freundlicher Gedanke dazu (nicht bei jedem Muster).
    static func idea(_ pattern: PatternFinder.Pattern) -> String? {
        switch (pattern.kind, pattern.difference > 0) {
        case (.shortSleepIntake, true): String(localized: "Ganz normal – Schlafmangel macht hungrig. An solchen Tagen helfen eiweißreiche Mahlzeiten.")
        case (.trainingProtein, false): String(localized: "Gerade nach dem Training lohnt sich eine Portion Eiweiß extra.")
        case (.weekendIntake, true): String(localized: "Das Wochenbudget ist genau dafür da – das Wochenende darf mehr sein.")
        case (.stepsSleep, true): String(localized: "Bewegung tagsüber scheint dir beim Schlafen gutzutun.")
        default: nil
        }
    }

    static func groups(_ kind: PatternFinder.Kind) -> (String, String) {
        switch kind {
        case .shortSleepIntake: (String(localized: "nach Nächten unter 6,5 h"), String(localized: "nach Nächten ab 7 h"))
        case .trainingProtein, .trainingIntake: (String(localized: "Trainingstage"), String(localized: "Ruhetage"))
        case .weekendIntake: (String(localized: "Sa & So"), String(localized: "Mo–Fr"))
        case .alcoholSleep: (String(localized: "nach Tagen mit Alkohol"), String(localized: "nach Tagen ohne"))
        case .stepsSleep: (String(localized: "nach ≥ 8.000 Schritten"), String(localized: "nach < 5.000 Schritten"))
        }
    }

    static func value(_ kind: PatternFinder.Kind, _ value: Double) -> String {
        switch kind {
        case .shortSleepIntake, .trainingIntake, .weekendIntake: Fmt.kcal(value)
        case .trainingProtein: Fmt.grams(value)
        case .alcoholSleep, .stepsSleep: Fmt.duration(value)
        }
    }

    static func explanation(_ pattern: PatternFinder.Pattern) -> Explanation {
        let (a, b) = groups(pattern.kind)
        return Explanation(
            title: String(localized: "Zusammenhang"),
            summary: headline(pattern),
            rows: [
                Explanation.Row(label: "\(a) (\(pattern.countA))", value: value(pattern.kind, pattern.meanA), emphasized: true),
                Explanation.Row(label: "\(b) (\(pattern.countB))", value: value(pattern.kind, pattern.meanB)),
            ],
            notes: [
                String(localized: "Aus deinen letzten 90 Tagen. MUKI zeigt nur Unterschiede, die deutlich sind und mit hoher Wahrscheinlichkeit nicht zufällig (Welch-t-Test, mindestens 5 Tage je Gruppe)."),
                String(localized: "Ein Zusammenhang ist keine Ursache – er zeigt nur, was bei dir oft gemeinsam auftritt."),
            ]
        )
    }
}

/// Karte „Zusammenhänge“ im Körper-Tab.
struct PatternsCard: View {
    let patterns: [PatternFinder.Pattern]?
    let onExplain: (Explanation) -> Void

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                CardHeader(title: String(localized: "Zusammenhänge"), systemImage: "point.3.connected.trianglepath.dotted")
                if let patterns {
                    if patterns.isEmpty {
                        Text("Noch keine deutlichen Muster. Je länger du Essen, Schlaf und Training erfasst, desto eher zeigt MUKI hier, was bei dir zusammenhängt.")
                            .font(.footnote).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(patterns.prefix(4)) { pattern in
                        Button { onExplain(PatternTexts.explanation(pattern)) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(PatternTexts.headline(pattern)).font(.subheadline.weight(.medium))
                                    .fixedSize(horizontal: false, vertical: true)
                                if let idea = PatternTexts.idea(pattern) {
                                    Text(idea).font(.caption).foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        if pattern.id != patterns.prefix(4).last?.id { Divider() }
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
        }
    }
}
