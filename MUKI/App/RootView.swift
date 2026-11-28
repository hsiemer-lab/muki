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

struct MainTabView: View {
    let profile: UserProfile
    @Environment(\.healthService) private var health

    var body: some View {
        TabView {
            Tab("Heute", systemImage: "sun.max") {
                TodayView(profile: profile, health: health)
            }
            Tab("Essen", systemImage: "fork.knife") {
                ComingLaterView(title: "Essen", systemImage: "fork.knife", phase: "Phase 2")
            }
            Tab("Training", systemImage: "dumbbell") {
                ComingLaterView(title: "Training", systemImage: "dumbbell", phase: "Phase 2")
            }
            Tab("Körper", systemImage: "figure") {
                ComingLaterView(title: "Körper", systemImage: "figure", phase: "Phase 3")
            }
        }
    }
}

#Preview {
    RootView()
        .modelContainer(PreviewData.container)
}
