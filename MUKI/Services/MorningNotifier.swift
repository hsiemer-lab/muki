import Foundation
import MUKICore
import UserNotifications

/// Schickt einmal pro Morgen eine Guten-Morgen-Mitteilung, sobald Apple Health das Ende der Nacht kennt.
/// Den Wecker selbst kann keine App erkennen – das Ende der Nacht (vom Tracker) ist das Signal.
enum MorningNotifier {
    static let identifier = "muki.morning"

    static func handleSleepUpdate(health: any HealthService, now: Date = .now, calendar: Calendar = .current) async {
        let defaults = UserDefaults.standard
        let today = DayKey(now, calendar: calendar)
        guard defaults.bool(forKey: MorningSettings.notifyKey),
              defaults.string(forKey: MorningSettings.notifiedDayKey) != today.description,
              MorningSettings.lastGreetedDay != today else { return }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }

        let segments = (try? await health.sleepSegments(from: now.addingTimeInterval(-20 * 3600), to: now)) ?? []
        let night = SleepAnalysis.nights(from: segments, calendar: calendar).last { $0.day == today }
        // Nur eine frische Nacht (bis 3 h nach dem Aufwachen), sonst wäre es kein Morgengruß mehr.
        guard let night, night.end <= now, now.timeIntervalSince(night.end) < 3 * 3600,
              MorningGreeting.shouldGreet(now: now, lastGreetedDay: nil, lastNightEnd: night.end, calendar: calendar)
        else { return }

        defaults.set(today.description, forKey: MorningSettings.notifiedDayKey)
        let weather = await WeatherService.today(refreshLocation: false)
        let content = UNMutableNotificationContent()
        content.title = MorningTexts.title(PersonalSettings.nickname)
        if Season.isChristmasTime(now, calendar: calendar) {
            content.subtitle = String(localized: "Schöne Adventszeit!")
        }
        content.body = MorningTexts.notificationBody(night: night, weather: weather)
        content.interruptionLevel = .passive
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }
}
