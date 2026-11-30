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
    /// Wechselt um Mitternacht, damit „Heute“ neu aufgebaut wird.
    @State private var today = DayKey(.now, calendar: .current)

    var body: some View {
        TabView(selection: $selection) {
            Tab("Heute", systemImage: "sun.max", value: AppTab.today) {
                TodayView(profile: profile, health: health, day: today) { selection = .training }
                    .id(today)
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
        .task {
            ExerciseLibrary.seedIfNeeded(in: context)
            await SeasonalAppIcon.apply()
            await WeeklyRecapNotifier.reschedule(enabled: UserDefaults.standard.bool(forKey: PersonalSettings.recapNotifyKey))
            GymGeofence.shared.start(container: context.container)
            // Phase 2 braucht zusätzliche Berechtigungen (Ernährung schreiben, Workouts lesen).
            // Apple Health fragt nur nach, was noch nicht beantwortet wurde.
            try? await health.requestAuthorization()
            FoodJournal(context: context, health: health).syncPending()
            await WorkoutHealthSync(context: context, health: health).processFinishedSessions()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            today = DayKey(.now, calendar: .current)
            Task { await SeasonalAppIcon.apply() }
            Task { await WorkoutHealthSync(context: context, health: health).processFinishedSessions() }
        }
    }
}

#Preview {
    RootView()
        .modelContainer(PreviewData.container)
}
