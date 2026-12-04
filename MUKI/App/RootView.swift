import MUKICore
import SwiftData
import SwiftUI

/// Onboarding beim ersten Start, danach die Tab-Bar.
struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.healthService) private var health
    @Query(sort: \ProfileRecord.createdAt) private var records: [ProfileRecord]

    var body: some View {
        if let profile = records.first?.profile {
            MainTabView(profile: profile)
        } else {
            OnboardingView(health: health) { profile in
                context.insert(ProfileRecord(profile: profile))
                try? context.save()
            }
        }
    }
}

enum AppTab: Hashable {
    case today, food, training, body
}

struct MainTabView: View {
    let profile: UserProfile
    @Environment(\.healthService) private var health
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection: AppTab = .today
    @State private var cardioRecorder = CardioRecorder.shared
    /// Wechselt um Mitternacht, damit „Heute“ neu aufgebaut wird.
    @State private var today = DayKey(.now, calendar: .current)
    /// Auf „Heute“ angezeigter Tag (wischen: gestern, vorgestern …).
    @State private var shownDay = DayKey(.now, calendar: .current)
    @State private var dayEdge: Edge = .leading

    var body: some View {
        TabView(selection: $selection) {
            Tab("Heute", systemImage: "sun.max", value: AppTab.today) {
                TodayView(profile: profile, health: health, day: shownDay, onOpenTraining: { selection = .training }, onShowDay: show)
                    .id(shownDay)
                    .transition(.push(from: dayEdge))
            }
            Tab("Essen", systemImage: "fork.knife", value: AppTab.food) {
                FoodDiaryView()
            }
            Tab("Training", systemImage: "dumbbell", value: AppTab.training) {
                TrainingView()
            }
            Tab("Körper", systemImage: "figure", value: AppTab.body) {
                BodyView(profile: profile, health: health)
            }
        }
        .seasonalOverlay()
        // „Hey Siri, starte Laufen“: direkt zum Training-Tab mit Live-Ansicht.
        .onChange(of: cardioRecorder.requestsLiveView, initial: true) { _, requested in
            if requested { selection = .training }
        }
        .task {
            ExerciseLibrary.seedIfNeeded(in: context)
            await SeasonalAppIcon.apply()
            // Siri kennt deine Getränke-Namen („Kaffee in MUKI“).
            MUKIShortcuts.updateAppShortcutParameters()
            await WeeklyRecapNotifier.reschedule(enabled: UserDefaults.standard.bool(forKey: PersonalSettings.recapNotifyKey))
            GymGeofence.shared.start(container: context.container)
            // Phase 2 braucht zusätzliche Berechtigungen (Ernährung schreiben, Workouts lesen).
            // Apple Health fragt nur nach, was noch nicht beantwortet wurde.
            try? await health.requestAuthorization()
            FoodJournal(context: context, health: health).syncPending()
            await WorkoutHealthSync(context: context, health: health).processFinishedSessions()
            await CardioHealthSync(context: context, health: health).processFinished()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            let now = DayKey(.now, calendar: .current)
            if shownDay == today || shownDay > now { shownDay = now }
            today = now
            Task { await SeasonalAppIcon.apply() }
            Task {
                await WorkoutHealthSync(context: context, health: health).processFinishedSessions()
                await CardioHealthSync(context: context, health: health).processFinished()
            }
        }
    }
}

extension MainTabView {
    /// Wechsel mit Schiebe-Animation: zurück in der Zeit von links, vorwärts von rechts.
    func show(_ day: DayKey) {
        let latest = DayKey(.now, calendar: .current)
        let target = min(day, latest)
        guard target != shownDay else { return }
        dayEdge = target < shownDay ? .leading : .trailing
        withAnimation(.snappy(duration: 0.35)) { shownDay = target }
    }
}

#Preview {
    RootView()
        .modelContainer(PreviewData.container)
}
