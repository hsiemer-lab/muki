import ActivityKit
import MUKICore
import SwiftUI
import UIKit
import WidgetKit

@main
struct MUKIWidgetsBundle: WidgetBundle {
    var body: some Widget {
        BudgetWidget()
        SleepWidget()
        DrinksWidget()
        TipWidget()
        WeekWidget()
        RestTimerLiveActivity()
        CardioLiveActivity()
    }
}

/// Akzentfarbe wie in der App (hell #0B7F45, dunkel #3DD68C).
enum WidgetTheme {
    static let accent = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0x3D / 255, green: 0xD6 / 255, blue: 0x8C / 255, alpha: 1)
            : UIColor(red: 0x0B / 255, green: 0x7F / 255, blue: 0x45 / 255, alpha: 1)
    })
    static let over = Color.orange

    static func kcal(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0)))
    }
}

// MARK: - Restbudget + Eiweiß

struct BudgetEntry: TimelineEntry {
    let date: Date
    let display: WidgetSnapshot.Display?
}

struct BudgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> BudgetEntry {
        BudgetEntry(date: .now, display: Self.sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (BudgetEntry) -> Void) {
        completion(entry(at: .now) ?? BudgetEntry(date: .now, display: Self.sample))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BudgetEntry>) -> Void) {
        let now = Date.now
        var entries = [entry(at: now) ?? BudgetEntry(date: now, display: nil)]
        // Um Mitternacht beginnt der neue Tag – auch ohne dass die App geöffnet wird.
        let calendar = Calendar.current
        if let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) {
            entries.append(entry(at: midnight) ?? BudgetEntry(date: midnight, display: nil))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(at date: Date) -> BudgetEntry? {
        guard let snapshot = WidgetSnapshot.load(from: UserDefaults(suiteName: WidgetSnapshot.appGroup)) else { return nil }
        return BudgetEntry(date: date, display: snapshot.display(at: date, calendar: .current))
    }

    static let sample = WidgetSnapshot.Display(
        remainingKcal: 640, targetKcal: 2100, eatenKcal: 1460, proteinGrams: 112, proteinTargetGrams: 160, isFromEarlierDay: false
    )
}

struct BudgetWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "muki.budget", provider: BudgetProvider()) { entry in
            BudgetWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Restbudget & Eiweiß")
        .description("Wie viel heute noch drin ist und wie weit du beim Eiweiß bist.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline, .systemSmall])
    }
}

struct BudgetWidgetView: View {
    let entry: BudgetEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let display = entry.display {
            switch family {
            case .accessoryCircular: circular(display)
            case .accessoryInline: inline(display)
            case .accessoryRectangular: rectangular(display)
            default: small(display)
            }
        } else {
            VStack(alignment: .leading, spacing: 2) {
                Text("MUKI").font(.headline)
                Text("Einmal öffnen, dann erscheinen hier deine Werte.").font(.caption)
            }
        }
    }

    private func remainingText(_ display: WidgetSnapshot.Display) -> String {
        guard let remaining = display.remainingKcal else { return "–" }
        return WidgetTheme.kcal(abs(remaining))
    }

    private func remainingCaption(_ display: WidgetSnapshot.Display) -> String {
        guard let remaining = display.remainingKcal else { return String(localized: "kein Ziel") }
        return remaining >= 0 ? String(localized: "noch kcal") : String(localized: "kcal gegönnt")
    }

    private func circular(_ display: WidgetSnapshot.Display) -> some View {
        Gauge(value: display.kcalProgress ?? 0) {
            Text("kcal")
        } currentValueLabel: {
            Text(remainingText(display)).monospacedDigit().minimumScaleFactor(0.5)
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .accessibilityLabel("Restbudget \(remainingText(display)) \(remainingCaption(display))")
    }

    private func inline(_ display: WidgetSnapshot.Display) -> some View {
        Text("\(remainingText(display)) \(remainingCaption(display)) · \(WidgetTheme.kcal(display.proteinGrams)) g Eiweiß")
            .monospacedDigit()
    }

    private func rectangular(_ display: WidgetSnapshot.Display) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(remainingText(display)).font(.headline).monospacedDigit()
                Text(remainingCaption(display)).font(.caption)
            }
            if let target = display.proteinTargetGrams {
                Gauge(value: display.proteinProgress ?? 0) {
                    Text("Eiweiß \(WidgetTheme.kcal(display.proteinGrams)) / \(WidgetTheme.kcal(target)) g").font(.caption2)
                }
                .gaugeStyle(.accessoryLinearCapacity)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func small(_ display: WidgetSnapshot.Display) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Heute", systemImage: "flame").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 0) {
                Text(remainingText(display))
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle((display.remainingKcal ?? 0) >= 0 ? WidgetTheme.accent : WidgetTheme.over)
                Text(remainingCaption(display)).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if let target = display.proteinTargetGrams {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Eiweiß \(WidgetTheme.kcal(display.proteinGrams)) / \(WidgetTheme.kcal(target)) g")
                        .font(.caption2).monospacedDigit()
                    ProgressView(value: display.proteinProgress ?? 0).tint(WidgetTheme.accent)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Pausen-Timer (Live Activity)

struct RestTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RestTimerAttributes.self) { context in
            // Sperrbildschirm
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Pause").font(.subheadline).foregroundStyle(.secondary)
                    Text(timerInterval: context.state.startedAt...context.state.endsAt, countsDown: true)
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .monospacedDigit()
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(context.attributes.workoutName).font(.headline).lineLimit(1)
                    Text("Danach: \(context.state.nextUp)").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            .padding()
            .activityBackgroundTint(Color(.systemBackground).opacity(0.6))
            .activitySystemActionForegroundColor(WidgetTheme.accent)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("Pause", systemImage: "timer").font(.caption)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: context.state.startedAt...context.state.endsAt, countsDown: true)
                        .font(.title2.weight(.bold)).monospacedDigit()
                        .frame(maxWidth: 80)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("Danach: \(context.state.nextUp)").font(.caption).lineLimit(1)
                }
            } compactLeading: {
                Image(systemName: "timer").foregroundStyle(WidgetTheme.accent)
            } compactTrailing: {
                Text(timerInterval: context.state.startedAt...context.state.endsAt, countsDown: true)
                    .monospacedDigit()
                    .frame(maxWidth: 44)
            } minimal: {
                Image(systemName: "timer").foregroundStyle(WidgetTheme.accent)
            }
        }
    }
}

#Preview(as: .accessoryRectangular, widget: { BudgetWidget() }, timeline: {
    BudgetEntry(date: .now, display: BudgetProvider.sample)
})
