import Charts
import MUKICore
import SwiftData
import SwiftUI

struct TodayView: View {
    let profile: UserProfile
    let day: DayKey
    var onOpenTraining: () -> Void = {}
    /// Anderen Tag zeigen (wischen, Kalender, „Heute“).
    var onShowDay: (DayKey) -> Void = { _ in }
    @State private var showsMonth = false
    @State private var model: TodayViewModel
    @State private var explanation: Explanation?
    @State private var showsSettings = false
    @State private var showsAddFood = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context
    @Environment(\.healthService) private var healthService
    @AppStorage(AppSettings.Key.weeklyBudget) private var weeklyBudget = true
    @AppStorage(AppSettings.Key.scaleReminder) private var scaleReminder = false
    @AppStorage(SmokingSettings.enabledKey) private var smokingEnabled = false
    @State private var showsTreatPlanner = false
    @State private var scalePopupVisible = false
    @State private var scaleIconBounce = 0
    @AppStorage("reminder.scale.popupDay") private var scalePopupShownDay = ""
    @Environment(\.openURL) private var openURL
    @State private var showsSupplements = false
    @State private var morningContent: MorningContent?
    @AppStorage(MorningSettings.greetingKey) private var morningGreeting = true
    @AppStorage(PersonalSettings.lifestyleAskedKey) private var lifestyleAsked = false
    @AppStorage(PersonalSettings.drinksAlcoholKey) private var drinksAlcohol = true
    @State private var showsLifestyleQuestion = false
    @State private var todaysTip: DailyTips.Tip?
    @State private var recap: WeeklyRecapContent?
    @Query(sort: \SmokingEntry.date) private var smokingEntries: [SmokingEntry]
    @Query(sort: \CardioSession.startedAt) private var cardioSessions: [CardioSession]
    @Query private var entries: [FoodEntry]
    @Query(filter: #Predicate<Supplement> { !$0.isArchived }) private var supplements: [Supplement]
    @Query private var supplementIntakes: [SupplementIntake]
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @Query(filter: #Predicate<WorkoutPlan> { !$0.isArchived }, sort: \WorkoutPlan.position) private var plans: [WorkoutPlan]

    init(profile: UserProfile, health: any HealthService, day: DayKey = DayKey(.now, calendar: .current), onOpenTraining: @escaping () -> Void = {}, onShowDay: @escaping (DayKey) -> Void = { _ in }) {
        self.profile = profile
        self.day = day
        self.onOpenTraining = onOpenTraining
        self.onShowDay = onShowDay
        // Vergangene Tage: alles wird zum Tagesende dieses Tages berechnet.
        let endOfDay = day.endDate(in: .current).addingTimeInterval(-1)
        let isPast = day < DayKey(.now, calendar: .current)
        _model = State(initialValue: TodayViewModel(health: health, now: { isPast ? endOfDay : .now }))
        let start = day.startDate(in: .current)
        let end = day.endDate(in: .current)
        _entries = Query(filter: #Predicate<FoodEntry> { $0.date >= start && $0.date < end }, sort: \FoodEntry.date)
    }

    private var intake: Nutrients {
        entries.reduce(Nutrients.zero) { $0 + $1.nutrients }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                content
                    .padding(.horizontal)
                    .padding(.bottom, 96)
            }
            .fullScreenCover(item: $recap) { content in
                WeeklyRecapView(content: content) { recap = nil }
            }
            .overlay(alignment: .bottomTrailing) {
                AddFoodButton { showsAddFood = true }
                    .padding()
            }
            .overlay(alignment: .top) {
                if scalePopupVisible {
                    ScaleReminderPopup(onOpenWithings: openWithings, onDismiss: collapseScalePopup)
                        .padding(.top, 4)
                        .transition(.asymmetric(
                            insertion: .move(edge: .top).combined(with: .opacity),
                            // „Zoomt“ nach oben rechts zum Symbol neben dem Zahnrad.
                            removal: .scale(scale: 0.05, anchor: .topTrailing).combined(with: .opacity)
                        ))
                }
            }
            .sheet(isPresented: $showsAddFood) {
                let balance = model.snapshot?.withIntake(intake).balance
                AddFoodSheet(
                    day: day,
                    remainingKcal: balance?.remainingKcal,
                    proteinGapGrams: balance?.protein.map { max(0, $0.grams - intake.proteinGrams) }
                )
            }
            .navigationTitle(dayTitle)
            .simultaneousGesture(daySwipe)
            .sheet(isPresented: $showsMonth) {
                MonthOverviewView(
                    profile: profile, today: DayKey(.now, calendar: .current), shownDay: day,
                    targetKcal: model.snapshot?.balance.calorieTarget?.targetKcal,
                    onPick: { picked in
                        showsMonth = false
                        onShowDay(picked)
                    }
                )
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Monatsübersicht", systemImage: "calendar") { showsMonth = true }
                }
                if !isToday {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Zu heute") { onShowDay(DayKey(.now, calendar: .current)) }
                    }
                }
                if needsScale && !scalePopupVisible {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            withAnimation(.spring(duration: 0.4)) { scalePopupVisible = true }
                        } label: {
                            Image(systemName: "scalemass")
                                .symbolEffect(.bounce, value: scaleIconBounce)
                        }
                        .accessibilityLabel("Heute noch keine Waagen-Messung")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Einstellungen", systemImage: "gearshape") { showsSettings = true }
                }
            }
            .refreshable { await reload() }
            .sheet(item: $explanation) { ExplanationSheet(explanation: $0) }
            .sheet(isPresented: $showsSettings, onDismiss: { Task { await reload() } }) { SettingsView() }
        }
        .onChange(of: model.snapshot?.loadedAt) { _, _ in
            updateTip()
            showMorningGreetingIfNeeded()
            showWeeklyRecapIfNeeded()
            askLifestyleIfNeeded()
            showScalePopupIfNeeded()
        }
        .sheet(isPresented: $showsLifestyleQuestion, onDismiss: { Task { await reload() } }) {
            LifestyleQuestionSheet()
        }
        .fullScreenCover(item: $morningContent) { content in
            MorningGreetingView(content: content) { morningContent = nil }
        }
        .onChange(of: widgetToken, initial: true) { _, _ in
            guard let snapshot = model.snapshot, day == DayKey(.now, calendar: .current) else { return }
            WidgetBridge.update(balance: snapshot.withIntake(intake).balance, day: day)
            HomeWidgetBridge.update(snapshot: snapshot.withIntake(intake), eatenToday: intake.kcal, tip: todaysTip, context: context, day: day)
        }
        .task(id: profile) { await reload() }
        .task(id: profile) { await model.observeHealthChanges(profile: profile, local: localHistory) }
        .onAppear { Task { await reload() } }
        .onChange(of: weeklyBudget) { _, _ in Task { await reload() } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await reload() } }
        }
        .sheet(isPresented: $showsTreatPlanner, onDismiss: { Task { await reload() } }) {
            TreatPlannerSheet(today: day)
        }
        .sheet(isPresented: $showsSupplements) {
            NavigationStack {
                SupplementCheckList(day: day)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { showsSupplements = false }.labelStyle(.iconOnly) } }
            }
        }
    }

    // MARK: - Tage wechseln

    private var isToday: Bool { day == DayKey(.now, calendar: .current) }

    private var dayTitle: String {
        let calendar = Calendar.current
        let today = DayKey(.now, calendar: calendar)
        if day == today { return String(localized: "Heute") }
        if day == today.adding(days: -1, calendar: calendar) { return String(localized: "Gestern") }
        return day.startDate(in: calendar).formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Fmt.locale))
    }

    /// Nach rechts wischen = Tag davor, nach links = Tag danach (höchstens bis heute).
    private var daySwipe: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { value in
                let dx = value.translation.width, dy = value.translation.height
                guard abs(dx) > 80, abs(dx) > abs(dy) * 1.8 else { return }
                let calendar = Calendar.current
                if dx > 0 {
                    onShowDay(day.adding(days: -1, calendar: calendar))
                } else if !isToday {
                    onShowDay(day.adding(days: 1, calendar: calendar))
                }
            }
    }

    // MARK: - Guten Morgen

    /// Einmal am Morgen, sobald die Nacht vorbei ist (oder ohne Schlafdaten beim ersten Öffnen).
    private func showMorningGreetingIfNeeded() {
        guard morningGreeting, morningContent == nil, let snapshot = model.snapshot,
              day == DayKey(.now, calendar: .current) else { return }
        let calendar = Calendar.current
        let lastNight = snapshot.sleepNights.last { $0.day == day }
        // Mit Tracker warten, bis die Nacht in Apple Health ist – ab 9 Uhr kommt der Gruß aber auf jeden Fall.
        let waitForNight = lastNight == nil && !snapshot.sleepNights.isEmpty && calendar.component(.hour, from: .now) < 9
        guard !waitForNight, MorningGreeting.shouldGreet(
            now: .now, lastGreetedDay: MorningSettings.lastGreetedDay,
            lastNightEnd: lastNight?.end, calendar: calendar
        ) else { return }
        MorningSettings.markGreeted(day)
        Task {
            let weather = await WeatherService.today(refreshLocation: true)
            morningContent = MorningContent(
                day: day,
                nickname: PersonalSettings.nickname,
                tip: todaysTip,
                season: Season.look(.now, calendar: calendar),
                isChristmasTime: Season.isChristmasTime(.now, calendar: calendar),
                lastNight: lastNight,
                weather: weather,
                calorieTargetKcal: snapshot.withIntake(intake).balance.todayTargetKcal,
                trainingToday: plannedTrainingToday
            )
        }
    }

    // MARK: - Tipp, Alltag, Wochenrückblick

    private var isTrainingDayToday: Bool {
        let weekday = Calendar.current.component(.weekday, from: .now)
        let isoWeekday = (weekday + 5) % 7 + 1
        return AppSettings.trainingWeekdays.contains(isoWeekday)
            || sessions.contains { DayKey($0.startedAt, calendar: .current) == day }
            || cardioSessions.contains { DayKey($0.startedAt, calendar: .current) == day }
    }

    private func updateTip() {
        guard let snapshot = model.snapshot, day == DayKey(.now, calendar: .current) else { return }
        let calendar = Calendar.current
        let yesterday = day.adding(days: -1, calendar: calendar)
        let yesterdayIntake = IntakeHistory.records(from: yesterday, through: yesterday, context: context, calendar: calendar).first
        let proteinTarget = snapshot.withIntake(intake).balance.protein?.grams
        let ratio: Double? = if let yesterdayIntake, yesterdayIntake.isComplete, let proteinTarget, proteinTarget > 0 {
            yesterdayIntake.proteinGrams / proteinTarget
        } else {
            nil
        }
        let tipContext = DailyTips.Context(
            mode: profile.mode,
            isTrainingDay: isTrainingDayToday,
            lastNightAsleep: snapshot.sleepNights.last { $0.day == day }?.asleep,
            proteinYesterdayRatio: ratio,
            stepsYesterday: snapshot.stepsYesterday,
            season: Season.look(.now, calendar: calendar),
            lifestyle: PersonalSettings.lifestyle
        )
        todaysTip = PersonalSettings.tipOfTheDay(context: tipContext, today: day, calendar: calendar)
    }

    /// Wer MUKI schon vor dieser Version eingerichtet hat, wird einmal nach Name, Rauchen und Alkohol gefragt.
    private func askLifestyleIfNeeded() {
        guard !lifestyleAsked, morningContent == nil, recap == nil else { return }
        showsLifestyleQuestion = true
    }

    private func showWeeklyRecapIfNeeded() {
        guard isToday, morningContent == nil, recap == nil, let snapshot = model.snapshot,
              let week = WeeklyRecap.due(now: .now, lastShownWeek: PersonalSettings.recapShownWeek, calendar: .current)
        else { return }
        PersonalSettings.recapShownWeek = week
        let current = snapshot.withIntake(intake)
        Task {
            recap = await WeeklyRecapLoader.content(
                week: week, profile: profile, snapshot: current,
                sessions: sessions, smokingEntries: smokingEntries, context: context, health: healthService
            )
        }
    }

    /// Name des nächsten Plans, wenn heute ein fester Trainingstag ist.
    private var plannedTrainingToday: String? {
        let weekday = Calendar.current.component(.weekday, from: .now)
        let isoWeekday = (weekday + 5) % 7 + 1
        guard AppSettings.trainingWeekdays.contains(isoWeekday) else { return nil }
        let lastPlanID = sessions.first { !$0.isRunning && $0.plan != nil }?.plan?.id
        let nextID = PlanRotation.next(orderedPlans: plans.map(\.id), lastCompleted: lastPlanID)
        return plans.first { $0.id == nextID }?.name
    }

    // MARK: - Waagen-Hinweis

    /// Heute (ab 11 Uhr) noch keine Messung.
    private var needsScale: Bool {
        guard let snapshot = model.snapshot, day == DayKey(.now, calendar: .current) else { return false }
        return ScaleReminder.shouldRemind(now: .now, latestMeasurement: snapshot.latestWeight?.date, calendar: .current)
    }

    /// Einmal am Tag als Popup, danach nur noch als Symbol.
    private func showScalePopupIfNeeded() {
        guard morningContent == nil else { return }
        guard needsScale else {
            scalePopupVisible = false
            return
        }
        guard scalePopupShownDay != day.description else { return }
        scalePopupShownDay = day.description
        withAnimation(.spring(duration: 0.5)) { scalePopupVisible = true }
        Task {
            try? await Task.sleep(for: .seconds(5))
            collapseScalePopup()
        }
    }

    private func collapseScalePopup() {
        guard scalePopupVisible else { return }
        withAnimation(.easeIn(duration: 0.45)) { scalePopupVisible = false }
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            scaleIconBounce += 1
        }
    }

    private func openWithings() {
        collapseScalePopup()
        guard let app = ScaleReminderCard.withingsApp else { return }
        openURL(app) { accepted in
            if !accepted, let store = ScaleReminderCard.withingsAppStore { openURL(store) }
        }
    }

    /// Ändert sich, sobald Essen erfasst oder neu geladen wurde → Widget aktualisieren.
    private var widgetToken: String {
        "\(Int(intake.kcal))-\(Int(intake.proteinGrams))-\(entries.count)-\(todaysTip?.id ?? "")-\(model.snapshot?.loadedAt.timeIntervalSince1970 ?? 0)"
    }

    private func reload() async {
        await model.load(profile: profile, local: localHistory())
        await ScaleReminderNotifier.reschedule(latestMeasurement: model.snapshot?.latestWeight?.date, enabled: scaleReminder)
    }

    /// Zufuhr der letzten 120 Tage (ohne heute), Genuss-Plan, Wochenbudget an/aus.
    private func localHistory() -> LocalHistory {
        let calendar = Calendar.current
        let start = day.adding(days: -TodayViewModel.bodyHistoryDays, calendar: calendar)
        let yesterday = day.adding(days: -1, calendar: calendar)
        let weekStart = WeeklyBudget.weekStart(of: day, calendar: calendar)
        return LocalHistory(
            intake: IntakeHistory.records(from: start, through: yesterday, context: context, calendar: calendar),
            plannedExtras: IntakeHistory.plannedExtras(from: weekStart, context: context),
            weeklyBudget: weeklyBudget,
            trainingWeekdays: AppSettings.trainingWeekdays,
            manualActivityGoal: AppSettings.manualActivityGoal
        )
    }

    @ViewBuilder
    private var content: some View {
        switch (model.state, model.snapshot) {
        case (_, .some(let snapshot)):
            loaded(snapshot.withIntake(intake))
        case (.failed(let message), nil):
            ContentUnavailableView("Daten konnten nicht geladen werden", systemImage: "exclamationmark.triangle", description: Text(message))
        default:
            ProgressView("Lade Daten aus Apple Health …")
                .frame(maxWidth: .infinity, minHeight: 300)
        }
    }

    private func loaded(_ snapshot: TodaySnapshot) -> some View {
        let balance = snapshot.balance
        return VStack(spacing: Theme.spacing) {
            if balance.energyToday == nil && snapshot.latestWeight == nil {
                MissingDataCard()
            }
            budgetCard(balance, snapshot: snapshot)
            ForEach(Self.cardOrder, id: \.self) { kind in
                switch kind {
                case .sleep:
                    SleepTodayCard(nights: snapshot.sleepNights, evaluation: snapshot.sleepEvaluation) {
                        explanation = SleepTexts.explanation(nights: snapshot.sleepNights, evaluation: snapshot.sleepEvaluation)
                    }
                case .training: trainingCard
                case .heart:
                    HeartCard(heart: snapshot.heart, today: day, cardioLoad: snapshot.cardioLoadToday, cardioLoadAverage7: snapshot.cardioLoadAverage7) {
                        explanation = HeartCard.explanation(
                            snapshot.heart, cardioLoad: snapshot.cardioLoadToday, cardioLoadAverage7: snapshot.cardioLoadAverage7,
                            pulseMinutes: snapshot.pulseMinutesToday, minutesAboveThreshold: snapshot.pulseMinutesAboveThreshold,
                            thresholdBpm: snapshot.cardioLoadThresholdBpm
                        )
                    }
                case .steps: stepsCard(snapshot)
                case .energy: energyCard(snapshot)
                case .drinks: if isToday { DrinkCounterCard(day: day) }
                case .supplements: if !supplements.isEmpty { supplementsCard }
                case .smoking: if smokingEnabled && day == DayKey(.now, calendar: .current) { SmokingCard() }
                case .insights:
                    if isToday {
                        if let tip = todaysTip {
                            TipOfTheDayCard(tip: tip) { explanation = TipTexts.explanation(tip) }
                        }
                        InsightsCard(insights: insights(snapshot))
                    }
                case .weight: weightCard(snapshot)
                }
            }
        }
    }

    // MARK: - Karten

    private func budgetCard(_ balance: DailyBalance, snapshot: TodaySnapshot) -> some View {
        Card(action: { explanation = TodayExplanations.calorieTarget(balance) }) {
            VStack(alignment: .leading, spacing: Theme.spacing) {
                CardHeader(title: String(localized: "Tagesbilanz"), systemImage: "flame", badge: tdeeBadge(balance.tdee))
                if let todayTarget = balance.todayTargetKcal {
                    CalorieRing(
                        eaten: balance.eatenKcal, target: todayTarget,
                        activityProgress: activityProgress(snapshot)
                    )
                    .frame(maxWidth: 240)
                    .frame(maxWidth: .infinity)
                    RingLegend(
                        eaten: balance.eatenKcal, target: todayTarget,
                        active: snapshot.activeTodayKcal, activityGoal: snapshot.activityGoalKcal
                    )
                    .onTapGesture { explanation = TodayExplanations.activity(snapshot) }
                    if isToday, (balance.remainingKcal ?? 0) > 60 {
                        Button {
                            showsAddFood = true
                        } label: {
                            Label("Was passt heute noch?", systemImage: "sparkle.magnifyingglass")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    if let plan = balance.weekPlan {
                        Button { explanation = TodayExplanations.week(balance) } label: {
                            WeekStrip(plan: plan, eatenToday: balance.eatenKcal)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Zeigt, wie das Wochenbudget funktioniert")
                        Button {
                            showsTreatPlanner = true
                        } label: {
                            Label("Genuss einplanen", systemImage: drinksAlcohol ? "wineglass" : "sparkles")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                } else {
                    Text(balance.mode == .overview ? "Kein Kalorienziel (Nur Überblick)" : "Noch nicht genug Daten für ein Kalorienziel")
                        .foregroundStyle(.secondary)
                }
                if let protein = balance.protein {
                    Button { explanation = TodayExplanations.protein(balance) } label: {
                        NutrientBar(
                            title: String(localized: "Eiweiß"),
                            current: balance.eatenProteinGrams,
                            target: protein.grams,
                            unit: "g",
                            large: balance.mode == .recomposition || balance.mode == .buildMuscle
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Zeigt, wie das Eiweißziel berechnet wird")
                }
                HStack {
                    smallNutrient("Kohlenhydrate", grams: intake.carbsGrams)
                    Spacer()
                    smallNutrient("Fett", grams: intake.fatGrams)
                }
            }
        }
    }

    private func energyCard(_ snapshot: TodaySnapshot) -> some View {
        Card(action: { explanation = TodayExplanations.energyToday(snapshot) }) {
            VStack(alignment: .leading, spacing: 10) {
                CardHeader(title: String(localized: "Verbrauch heute"), systemImage: "bolt.heart")
                if let kcal = snapshot.balance.energyTodayCorrectedKcal {
                    BigValue(value: Fmt.kcal(kcal), caption: isToday ? String(localized: "bisher, Stand \(Fmt.time(snapshot.loadedAt))") : String(localized: "Tagessumme"))
                } else {
                    Text("Noch keine Daten von \(AppSettings.tracker.displayName) für heute").foregroundStyle(.secondary)
                }
                if let tdee = snapshot.balance.tdee {
                    Button { explanation = TodayExplanations.tdee(snapshot.balance) } label: {
                        LabeledContent("Tagesbedarf (Ø)", value: Fmt.kcal(tdee.kcal))
                            .font(.subheadline)
                            .monospacedDigit()
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func stepsCard(_ snapshot: TodaySnapshot) -> some View {
        Card(action: { explanation = TodayExplanations.steps(snapshot) }) {
            VStack(alignment: .leading, spacing: 10) {
                CardHeader(title: String(localized: "Schritte"), systemImage: "figure.walk")
                BigValue(value: snapshot.stepsToday.map { Fmt.number($0) } ?? "–")
            }
        }
    }

    private func weightCard(_ snapshot: TodaySnapshot) -> some View {
        Card(action: { explanation = TodayExplanations.weight(snapshot) }) {
            VStack(alignment: .leading, spacing: 10) {
                CardHeader(title: String(localized: "Gewichtstrend"), systemImage: "scalemass")
                if let trend = snapshot.weightTrend.last {
                    HStack(alignment: .firstTextBaseline) {
                        BigValue(value: Fmt.kg(trend.trend), caption: weightCaption(snapshot))
                        Spacer()
                        if let change = snapshot.weightChange7Days {
                            Text("\(Fmt.signedKg(change)) / 7 T.")
                                .font(.subheadline.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                    WeightMiniChart(points: snapshot.weightTrend)
                        .frame(height: 90)
                } else {
                    Text("Noch keine Waagen-Messung in Apple Health").foregroundStyle(.secondary)
                }
            }
        }
    }

    private var trainingCard: some View {
        let todays = sessions.filter { DayKey($0.startedAt, calendar: .current) == day }
        let running = sessions.first { $0.isRunning }
        let lastPlanID = sessions.first { !$0.isRunning && $0.plan != nil }?.plan?.id
        let nextID = PlanRotation.next(orderedPlans: plans.map(\.id), lastCompleted: lastPlanID)
        let next = plans.first { $0.id == nextID }
        return Card(action: onOpenTraining) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Training", systemImage: "dumbbell")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                }
                if let running {
                    BigValue(value: running.planName, caption: String(localized: "Läuft gerade – tippen zum Fortsetzen"))
                } else if let done = todays.first(where: { !$0.isRunning }) {
                    BigValue(
                        value: "Erledigt: \(done.planName)",
                        caption: String(localized: "\(done.completedSets.count) Sätze · \(Fmt.duration(done.duration))")
                    )
                } else if let next {
                    BigValue(value: next.name, caption: String(localized: "Als Nächstes dran"))
                } else {
                    Text("Noch kein Trainingsplan").foregroundStyle(.secondary)
                }
                // Ausdauer von heute (läuft oder erledigt).
                ForEach(cardioSessions.filter { DayKey($0.startedAt, calendar: .current) == day }) { cardio in
                    Label {
                        Text(cardioLine(cardio)).monospacedDigit()
                    } icon: {
                        Image(systemName: cardio.activity.systemImage).foregroundStyle(Theme.accent)
                    }
                    .font(.subheadline)
                }
            }
        }
        .accessibilityHint("Öffnet den Training-Tab")
    }

    private func cardioLine(_ cardio: CardioSession) -> String {
        if cardio.isRunning { return String(localized: "\(cardio.activity.title) läuft gerade") }
        var parts = [cardio.activity.title, CardioFormat.time(cardio.movingSeconds)]
        if cardio.distanceMeters > 0 { parts.insert(CardioFormat.distance(cardio.distanceMeters), at: 1) }
        return parts.joined(separator: " · ")
    }

    // MARK: - Hilfen

    private func smallNutrient(_ title: String, grams: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(Fmt.grams(grams)).font(.subheadline.weight(.medium)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private func weightCaption(_ snapshot: TodaySnapshot) -> String {
        guard let latest = snapshot.latestWeight else { return "Trend" }
        return "Trend · zuletzt gewogen \(Fmt.kg(latest.value)) am \(Fmt.date(latest.date))"
    }

    private func tdeeBadge(_ tdee: TDEEEstimate?) -> StatusBadge? {
        guard let tdee else { return nil }
        switch tdee.source {
        case .calibrated(_, _, let days), .observed(let days):
            return StatusBadge(text: String(localized: "Kalibriert seit \(days) Tagen"), kind: .calibrated)
        case .wearable, .formula:
            return StatusBadge(text: String(localized: "Schätzung"), kind: .estimate)
        }
    }

    private func activityProgress(_ snapshot: TodaySnapshot) -> Double? {
        guard let goal = snapshot.activityGoalKcal, goal > 0 else { return nil }
        return (snapshot.activeTodayKcal ?? 0) / goal
    }

    private var supplementsCard: some View {
        let calendar = Calendar.current
        let hasTraining = sessions.contains { DayKey($0.startedAt, calendar: calendar) == day }
        let due = supplements.filter { $0.schedule.isDue(on: day, hasTraining: hasTraining, calendar: calendar) }
        let key = day.description
        let takenIDs = Set(supplementIntakes.filter { $0.dayKey == key }.compactMap { $0.supplement?.id })
        let taken = due.filter { takenIDs.contains($0.id) }.count
        return Card(action: { showsSupplements = true }) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Supplements", systemImage: "pills")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                }
                if due.isEmpty {
                    Text("Heute nichts fällig").foregroundStyle(.secondary)
                } else {
                    BigValue(
                        value: "\(taken) / \(due.count)",
                        caption: taken == due.count ? String(localized: "Alles genommen") : String(localized: "Tippen zum Abhaken")
                    )
                }
            }
        }
        .accessibilityHint("Öffnet die Supplement-Liste")
    }

    private func insights(_ snapshot: TodaySnapshot) -> [Insight] {
        let calendar = Calendar.current
        let weekStart = WeeklyBudget.weekStart(of: day, calendar: calendar)
        let trainings = sessions.filter { !$0.isRunning && DayKey($0.startedAt, calendar: calendar) >= weekStart }.count
        let recent = localRecentIntake()
        return InsightCalculator.insights(InsightCalculator.Input(
            mode: snapshot.balance.mode,
            weightTrend: snapshot.weightTrend,
            recentIntake: recent,
            proteinTargetGrams: snapshot.balance.protein?.grams,
            trainingsThisWeek: trainings
        ))
    }

    /// Letzte 7 Tage (ohne heute) für Eiweiß-Hinweise.
    private func localRecentIntake() -> [DailyIntakeRecord] {
        let calendar = Calendar.current
        return IntakeHistory.records(
            from: day.adding(days: -7, calendar: calendar), through: day.adding(days: -1, calendar: calendar),
            context: context, calendar: calendar
        )
    }

    enum CardKind: Hashable { case sleep, training, heart, steps, energy, drinks, supplements, smoking, insights, weight }

    /// Feste Reihenfolge unter dem Kalorien-Block: Schlaf, Training, Herz, Schritte, Verbrauch, …, Gewichtstrend ganz unten.
    static let cardOrder: [CardKind] = [.sleep, .training, .heart, .steps, .energy, .drinks, .supplements, .smoking, .insights, .weight]
}

/// Hinweis, wenn Apple Health (noch) keine Daten liefert.
private struct MissingDataCard: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Label("Noch keine Daten aus Apple Health", systemImage: "heart.text.square")
                    .font(.headline)
                Text("Prüfe, ob \(AppSettings.tracker.companionApp) und Withings mit Apple Health verbunden sind und MUKI Lesezugriff hat (Health-App → Profil → Apps → MUKI).")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Health-App öffnen") {
                    if let url = URL(string: "x-apple-health://") { openURL(url) }
                }
                .buttonStyle(.bordered)
            }
        }
    }
}

/// Mini-Chart: Tageswerte als Punkte, Trend als Linie.
struct WeightMiniChart: View {
    let points: [TrendPoint]
    var calendar: Calendar = .current

    var body: some View {
        let values = points.flatMap { [$0.trend] + ($0.measured.map { [$0] } ?? []) }
        let lower = (values.min() ?? 0) - 0.5
        let upper = (values.max() ?? 1) + 0.5
        Chart {
            ForEach(points, id: \.day) { point in
                LineMark(
                    x: .value("Tag", point.day.startDate(in: calendar), unit: .day),
                    y: .value("Trend", point.trend)
                )
                .foregroundStyle(Theme.accent)
                .interpolationMethod(.monotone)
                if let measured = point.measured {
                    PointMark(
                        x: .value("Tag", point.day.startDate(in: calendar), unit: .day),
                        y: .value("Messung", measured)
                    )
                    .symbolSize(14)
                    .foregroundStyle(.secondary)
                }
            }
        }
        .chartYScale(domain: lower...upper)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3))
        }
        .accessibilityLabel("Gewichtsverlauf der letzten \(points.count) Tage")
        .accessibilityValue(
            points.last.map { "Trend aktuell \(Fmt.kg($0.trend))" } ?? ""
        )
    }
}

#Preview("Typisch") {
    TodayView(profile: .preview, health: MockHealthService())
        .modelContainer(PreviewData.container)
}

#Preview("Keine Daten") {
    TodayView(profile: .preview, health: MockHealthService(scenario: .empty))
        .modelContainer(PreviewData.container)
}
