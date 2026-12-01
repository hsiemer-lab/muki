import ActivityKit
import Foundation
import MUKICore
import WidgetKit

/// Sperrbildschirm-Widget: Werte ablegen und neu laden lassen.
@MainActor
enum WidgetBridge {
    private static var lastSaved: WidgetSnapshot?

    static func update(balance: DailyBalance, day: DayKey, now: Date = .now) {
        let snapshot = WidgetSnapshot(
            day: day,
            targetKcal: balance.todayTargetKcal,
            eatenKcal: balance.eatenKcal,
            proteinGrams: balance.eatenProteinGrams,
            proteinTargetGrams: balance.protein?.grams,
            isCalibrated: balance.tdee?.source.isCalibrated ?? false,
            updatedAt: now
        )
        // Nur bei echten Änderungen neu laden (WidgetKit begrenzt die Anzahl der Reloads).
        var comparable = snapshot
        comparable.updatedAt = lastSaved?.updatedAt ?? now
        guard comparable != lastSaved else { return }
        snapshot.save(to: UserDefaults(suiteName: WidgetSnapshot.appGroup))
        lastSaved = snapshot
        WidgetCenter.shared.reloadAllTimelines()
        WatchBridge.shared.refresh()
    }
}

/// Live Activity für den Pausen-Timer.
@MainActor
enum RestTimerActivity {
    static func start(workout: String, endsAt: Date, nextUp: String, now: Date = .now) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = RestTimerAttributes.ContentState(endsAt: endsAt, startedAt: now, nextUp: nextUp)
        let content = ActivityContent(state: state, staleDate: endsAt.addingTimeInterval(60))
        Task {
            // Es gibt immer nur einen Pausen-Timer.
            for activity in Activity<RestTimerAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            _ = try? Activity.request(attributes: RestTimerAttributes(workoutName: workout), content: content)
        }
    }

    static func update(endsAt: Date, startedAt: Date, nextUp: String) {
        let state = RestTimerAttributes.ContentState(endsAt: endsAt, startedAt: startedAt, nextUp: nextUp)
        Task {
            for activity in Activity<RestTimerAttributes>.activities {
                await activity.update(ActivityContent(state: state, staleDate: endsAt.addingTimeInterval(60)))
            }
        }
    }

    static func stop() {
        Task {
            for activity in Activity<RestTimerAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
