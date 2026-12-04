import MUKICore
import SwiftUI
import UserNotifications

/// Hinweis-Karte: bis 11 Uhr keine Messung → Withings-App kurz öffnen (sie synchronisiert oft erst dann).
struct ScaleReminderCard: View {
    @Environment(\.openURL) private var openURL

    /// Withings Health Mate. Klappt der App-Link nicht, öffnet sich der App Store.
    static let withingsApp = URL(string: "withings-healthmate://")
    static let withingsAppStore = URL(string: "https://apps.apple.com/app/id542701020")

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 8) {
                Label("Heute noch keine Waagen-Messung", systemImage: "scalemass")
                    .font(.headline)
                Text("Falls du dich schon gewogen hast: Öffne kurz die Withings-App, dann landet der Wert in Apple Health. Kein Stress, wenn du heute nicht wiegst – der Trend läuft einfach weiter.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Withings-App öffnen", systemImage: "arrow.up.forward.app") {
                    guard let app = Self.withingsApp else { return }
                    openURL(app) { accepted in
                        if !accepted, let store = Self.withingsAppStore { openURL(store) }
                    }
                }
                .buttonStyle(.bordered)
            }
        }
    }
}

/// Lokale Mitteilung um 11 Uhr, nur an Tagen ohne Messung (wird bei jedem App-Start neu geplant).
enum ScaleReminderNotifier {
    static let identifier = "muki.scale-reminder"

    /// Plant die nächste Erinnerung: heute 11 Uhr (wenn noch nicht gewogen und noch vor 11), sonst morgen 11 Uhr.
    static func reschedule(latestMeasurement: Date?, enabled: Bool, now: Date = .now, calendar: Calendar = .current) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard enabled else { return }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }

        let weighedToday = latestMeasurement.map { calendar.isDate($0, inSameDayAs: now) } ?? false
        let hour = ScaleReminder.defaultHour
        guard let todayAtHour = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: now) else { return }
        let fireDate: Date
        if !weighedToday && now < todayAtHour {
            fireDate = todayAtHour
        } else {
            guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: todayAtHour) else { return }
            fireDate = tomorrow
        }

        let content = UNMutableNotificationContent()
        content.title = String(localized: "Waage schon synchronisiert?")
        content.body = String(localized: "Falls du dich gewogen hast: kurz die Withings-App öffnen, dann hat MUKI den Wert.")
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let request = UNNotificationRequest(
            identifier: identifier, content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        )
        try? await center.add(request)
    }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }
}
