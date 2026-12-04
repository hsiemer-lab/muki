import MUKICore
import SwiftData
import SwiftUI
import UserNotifications

/// Alles für den Wochenrückblick (Sonntag ab 19 Uhr).
struct WeeklyRecapContent: Identifiable, Equatable {
    let recap: WeeklyRecap
    let nickname: String?
    let season: Season
    let isChristmasTime: Bool
    /// Trainings-Wochentage (1 = Mo … 7 = So) für den Ausblick.
    let trainingWeekdays: [Int]
    let nextPlanName: String?
    /// Woche läuft noch (aus dem Körper-Tab geöffnet).
    var isRunningWeek = false
    /// Deutlichstes persönliches Muster („Gut zu wissen“).
    var pattern: PatternFinder.Pattern?

    var id: String { recap.weekStart.description }
}

enum WeeklyRecapLoader {
    @MainActor
    static func content(week: DayKey, profile: UserProfile, snapshot: TodaySnapshot, sessions: [WorkoutSession], smokingEntries: [SmokingEntry], context: ModelContext, health: any HealthService, calendar: Calendar = .current) async -> WeeklyRecapContent {
        let weekEnd = week.adding(days: 6, calendar: calendar)
        // WHO-Herzminuten der Woche aus allen Pulsmessungen (wie im Körper-Tab).
        let pulse = (try? await health.heartRateSamples(
            from: week.startDate(in: calendar), to: min(weekEnd.endDate(in: calendar), .now)
        )) ?? []
        let activeMinutes = pulse.isEmpty ? nil : HeartHealth.activeMinutes(
            samples: pulse, restingHR: snapshot.heart.latestResting?.bpm ?? 60,
            maxHR: CardioLoad.maxHeartRate(ageYears: profile.age(in: week.year))
        )
        let lifestyle = PersonalSettings.lifestyle
        let finished = sessions.filter { !$0.isRunning }

        // Rauchfrei zählt nur ab Beginn der Zählung und bis heute – sonst wären Tage ohne Zähler „rauchfrei“.
        var smokingByDay: [DayKey: Int]?
        var smokingPrevious: Int?
        if lifestyle.smokes, let since = SmokingSettings.trackingSince {
            let today = DayKey(.now, calendar: calendar)
            let previousStart = week.adding(days: -7, calendar: calendar)
            var byDay: [DayKey: Int] = [:]
            for offset in 0..<7 {
                let day = week.adding(days: offset, calendar: calendar)
                if day >= since && day <= today { byDay[day] = 0 }
            }
            var previous = 0
            for entry in smokingEntries {
                let entryDay = DayKey(entry.date, calendar: calendar)
                if byDay[entryDay] != nil { byDay[entryDay, default: 0] += entry.count }
                if entryDay >= previousStart && entryDay < week { previous += entry.count }
            }
            smokingByDay = byDay.isEmpty ? nil : byDay
            if since <= previousStart { smokingPrevious = previous }
        }

        let lifts: [WeeklyRecap.LiftRecord] = finished.flatMap { session -> [WeeklyRecap.LiftRecord] in
            let sessionDay = DayKey(session.startedAt, calendar: calendar)
            return session.sets.filter(\.isCompleted).compactMap { set in
                guard let oneRM = OneRepMax.epley(weightKg: set.weightKg, reps: set.reps) else { return nil }
                let name = set.exercise?.name ?? set.exerciseName
                return WeeklyRecap.LiftRecord(
                    key: "\(set.exercise?.id.uuidString ?? name)|\(set.machine?.id.uuidString ?? "-")",
                    exercise: name, day: sessionDay, oneRepMaxKg: oneRM
                )
            }
        }

        let input = WeeklyRecap.Input(
            weekStart: week,
            mode: profile.mode,
            intake: IntakeHistory.records(from: week, through: weekEnd, context: context, calendar: calendar),
            proteinTargetGrams: snapshot.balance.protein?.grams,
            trainingDays: finished.map { DayKey($0.startedAt, calendar: calendar) }
                + ((try? context.fetch(FetchDescriptor<CardioSession>(predicate: #Predicate { $0.endedAt != nil }))) ?? [])
                    .map { DayKey($0.startedAt, calendar: calendar) },
            sleepByDay: Dictionary(snapshot.sleepNights.map { ($0.day, $0.asleep) }, uniquingKeysWith: { max($0, $1) }),
            weightTrend: snapshot.weightTrend,
            smokingByDay: smokingByDay,
            smokingPreviousWeek: smokingPrevious,
            fluidMlByDay: HydrationHistory.millilitersByDay(from: week, through: weekEnd, context: context, calendar: calendar),
            activeMinutesEquivalent: activeMinutes?.equivalent,
            lifts: lifts
        )
        let plans = (try? context.fetch(FetchDescriptor<WorkoutPlan>(predicate: #Predicate { !$0.isArchived }, sortBy: [SortDescriptor(\.position)]))) ?? []
        let lastPlanID = finished.first { $0.plan != nil }?.plan?.id
        let nextID = PlanRotation.next(orderedPlans: plans.map(\.id), lastCompleted: lastPlanID)
        let now = Date.now
        let pattern = await PatternLoader.load(context: context, health: health, calendar: calendar).first
        return WeeklyRecapContent(
            recap: WeeklyRecap.build(input, calendar: calendar),
            nickname: PersonalSettings.nickname,
            season: Season.look(now, calendar: calendar),
            isChristmasTime: Season.isChristmasTime(now, calendar: calendar),
            trainingWeekdays: AppSettings.trainingWeekdays.sorted(),
            nextPlanName: plans.first { $0.id == nextID }?.name,
            isRunningWeek: weekEnd >= DayKey(now, calendar: calendar),
            pattern: pattern
        )
    }
}

/// Trinkmenge je Tag (Zähler-Getränke und alkoholfreie Getränke der Basisliste) – wie auf „Heute“.
enum HydrationHistory {
    @MainActor
    static func millilitersByDay(from start: DayKey, through end: DayKey, context: ModelContext, calendar: Calendar) -> [DayKey: Double] {
        let startDate = start.startDate(in: calendar)
        let endDate = end.endDate(in: calendar)
        let entries = (try? context.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.date >= startDate && $0.date < endDate }))) ?? []
        let drinks = (try? context.fetch(FetchDescriptor<TrackedDrink>())) ?? []
        let drinkItems = Dictionary(drinks.compactMap { drink in drink.foodItem.map { ($0.id, drink.countsAsFluid) } }, uniquingKeysWith: { first, _ in first })
        let catalogDrinkIDs = Set(FoodCatalog.drinks.filter { !$0.isAlcoholic }.map(\.id))
        var result: [DayKey: Double] = [:]
        for entry in entries {
            let counts: Bool
            if let id = entry.item?.id, let fluid = drinkItems[id] {
                counts = fluid
            } else if let catalogID = entry.item?.catalogID, catalogDrinkIDs.contains(catalogID) {
                counts = true
            } else {
                continue
            }
            if counts { result[DayKey(entry.date, calendar: calendar), default: 0] += entry.grams }
        }
        return result
    }
}

/// Erinnerung sonntags um 19 Uhr (ohne Zahlen auf dem Sperrbildschirm).
enum WeeklyRecapNotifier {
    static let identifier = "muki.weekly-recap"

    static func reschedule(enabled: Bool) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard enabled else { return }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        let content = UNMutableNotificationContent()
        if let name = PersonalSettings.nickname {
            content.title = String(localized: "Deine Woche, \(name)")
        } else {
            content.title = String(localized: "Deine Woche")
        }
        content.body = String(localized: "Dein Wochenrückblick ist da – schau, was gut lief.")
        var components = DateComponents()
        components.weekday = 1
        components.hour = WeeklyRecap.hour
        components.minute = 0
        let request = UNNotificationRequest(identifier: identifier, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true))
        try? await center.add(request)
    }
}

// MARK: - Ansicht

enum WeeklyRecapTexts {
    static func title(_ content: WeeklyRecapContent) -> String {
        if let name = content.nickname { return String(localized: "Deine Woche, \(name)") }
        return String(localized: "Deine Woche")
    }

    static func range(_ week: DayKey) -> String {
        let calendar = Calendar.current
        let start = week.startDate(in: calendar)
        let end = week.adding(days: 6, calendar: calendar).startDate(in: calendar)
        let style = Date.FormatStyle.dateTime.day().month(.abbreviated).locale(Fmt.locale)
        return "\(start.formatted(style)) – \(end.formatted(style))"
    }

    static func highlight(_ highlight: WeeklyRecap.Highlight) -> (text: String, symbol: String) {
        switch highlight {
        case .personalBest(let exercise, let kg):
            return (String(localized: "Neue Bestleistung: \(exercise) – geschätzt \(Fmt.kg(kg)) Maximalkraft."), "trophy.fill")
        case .trainings(let count):
            return (count == 1 ? String(localized: "1 Training geschafft.") : String(localized: "\(count) Trainings geschafft."), "dumbbell.fill")
        case .proteinDays(let days):
            return (String(localized: "An \(days) Tagen dein Eiweißziel erreicht."), "fish.fill")
        case .goodSleep(let hours):
            return (String(localized: "Im Schnitt \(Fmt.number(hours, decimals: 1)) Stunden geschlafen – erholsam."), "moon.stars.fill")
        case .trendOnTrack(let change):
            return (String(localized: "Dein Trend geht in die richtige Richtung: \(Fmt.signedKg(change))."), "chart.line.downtrend.xyaxis")
        case .smokeFreeDays(let days):
            return (days == 1 ? String(localized: "1 rauchfreier Tag.") : String(localized: "\(days) rauchfreie Tage."), "leaf.fill")
        case .lessSmoking(let percent):
            return (String(localized: "\(Fmt.number(percent)) % weniger geraucht als in der Woche davor."), "arrow.down.heart.fill")
        case .activeMinutesGoal:
            return (String(localized: "Die 150 aktiven Minuten der WHO geschafft."), "heart.fill")
        case .loggedEveryDay:
            return (String(localized: "Jeden Tag dein Essen erfasst – starke Routine."), "checkmark.seal.fill")
        }
    }

    static func closing(_ content: WeeklyRecapContent) -> String {
        if content.recap.highlights.isEmpty {
            return String(localized: "Jede Woche ist anders. Die nächste beginnt frisch – MUKI ist dabei.")
        }
        if content.isChristmasTime { return String(localized: "Genieß die Adventszeit – du machst das gut.") }
        return String(localized: "Richtig gut. Gönn dir einen entspannten Abend.")
    }

    static func weekdays(_ days: [Int]) -> String {
        let symbols = Calendar.current.shortWeekdaySymbols // beginnt mit Sonntag
        return days.map { symbols[$0 % 7] }.formatted(.list(type: .and))
    }
}

struct WeeklyRecapView: View {
    let content: WeeklyRecapContent
    var onDismiss: () -> Void
    @AppStorage(PersonalSettings.recapNotifyKey) private var notify = true
    @State private var appeared = false
    @State private var notificationsAllowed = true

    private var recap: WeeklyRecap { content.recap }

    var body: some View {
        ZStack {
            content.season.gradient.ignoresSafeArea()
            SeasonalParticles(season: content.season, count: 50).ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    highlights
                    numbers
                    if let pattern = content.pattern {
                        RecapCard {
                            Text("Gut zu wissen").font(.headline)
                            Text(PatternTexts.headline(pattern)).foregroundStyle(.white.opacity(0.9))
                            if let idea = PatternTexts.idea(pattern) {
                                Text(idea).font(.footnote).foregroundStyle(.white.opacity(0.75))
                            }
                        }
                    }
                    outlook
                    Text(WeeklyRecapTexts.closing(content))
                        .font(.title3.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                    Button(action: onDismiss) {
                        Text("Danke, MUKI").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.white)
                    .foregroundStyle(.black)
                    if !notificationsAllowed && notify {
                        Button("Sonntags um 19 Uhr erinnern") {
                            Task {
                                if await ScaleReminderNotifier.requestPermission() {
                                    notificationsAllowed = true
                                    await WeeklyRecapNotifier.reschedule(enabled: true)
                                }
                            }
                        }
                        .font(.footnote)
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(24)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 24)
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .onAppear { withAnimation(.spring(duration: 0.8)) { appeared = true } }
        .sensoryFeedback(.success, trigger: appeared)
        .task {
            let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
            notificationsAllowed = status == .authorized || status == .provisional
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 40))
                .symbolEffect(.bounce, value: appeared)
                .accessibilityHidden(true)
            Text(WeeklyRecapTexts.title(content)).font(.largeTitle.weight(.bold))
            Text(WeeklyRecapTexts.range(recap.weekStart) + (content.isRunningWeek ? " · " + String(localized: "bisher") : ""))
                .font(.title3).foregroundStyle(.white.opacity(0.85))
        }
        .padding(.top, 24)
    }

    @ViewBuilder
    private var highlights: some View {
        if !recap.highlights.isEmpty {
            RecapCard {
                Text("Das lief gut").font(.headline)
                ForEach(Array(recap.highlights.enumerated()), id: \.offset) { _, highlight in
                    let item = WeeklyRecapTexts.highlight(highlight)
                    Label(item.text, systemImage: item.symbol)
                        .symbolRenderingMode(.multicolor)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var numbers: some View {
        RecapCard {
            Text("In Zahlen").font(.headline)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 12) {
                stat(String(localized: "Trainings"), "\(recap.trainings)")
                stat(String(localized: "Tage erfasst"), "\(recap.loggedDays)/7")
                if let kcal = recap.averageKcal { stat(String(localized: "Ø pro Tag"), Fmt.kcal(kcal)) }
                if recap.proteinTargetDays > 0 { stat(String(localized: "Eiweißziel"), String(localized: "\(recap.proteinTargetDays) Tage")) }
                if let sleep = recap.averageSleep { stat(String(localized: "Ø Schlaf"), Fmt.duration(sleep)) }
                if let change = recap.trendChangeKg { stat(String(localized: "Trend"), Fmt.signedKg(change)) }
                if let liters = recap.fluidLitersPerDay { stat(String(localized: "Ø getrunken"), "\(Fmt.number(liters, decimals: 1)) l") }
                if let free = recap.smokeFreeDays { stat(String(localized: "Rauchfrei"), String(localized: "\(free) Tage")) }
            }
        }
    }

    @ViewBuilder
    private var outlook: some View {
        if !content.isRunningWeek {
            RecapCard {
                Text("Neue Woche").font(.headline)
                Text("Dein Wochenbudget startet frisch – was diese Woche war, ist im Trend schon drin.")
                    .foregroundStyle(.white.opacity(0.9))
                if !content.trainingWeekdays.isEmpty {
                    Label("Training: \(WeeklyRecapTexts.weekdays(content.trainingWeekdays))", systemImage: "calendar")
                }
                if let plan = content.nextPlanName {
                    Label("Als Nächstes: \(plan)", systemImage: "dumbbell")
                }
            }
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
            Text(title).font(.caption).foregroundStyle(.white.opacity(0.75))
        }
        .accessibilityElement(children: .combine)
    }
}

private struct RecapCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(.ultraThinMaterial, in: .rect(cornerRadius: Theme.cardCornerRadius))
    }
}
