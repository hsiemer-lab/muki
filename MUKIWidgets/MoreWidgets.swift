import ActivityKit
import AppIntents
import MUKICore
import SwiftUI
import WidgetKit

// MARK: - Ausdauer (Live Activity)

struct CardioLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CardioActivityAttributes.self) { context in
            CardioLockScreenView(attributes: context.attributes, state: context.state)
                .padding()
                .activityBackgroundTint(Color(.systemBackground).opacity(0.6))
                .activitySystemActionForegroundColor(WidgetTheme.accent)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.attributes.title, systemImage: context.attributes.systemImage)
                        .font(.caption)
                        .foregroundStyle(WidgetTheme.accent)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    CardioTimeText(state: context.state)
                        .font(.title2.weight(.bold))
                        .frame(maxWidth: 110, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        if context.attributes.usesRoute {
                            Text(CardioWidgetFormat.distance(context.state.distanceMeters)).monospacedDigit()
                            Text(CardioWidgetFormat.tempo(context.state, showsSpeed: context.attributes.showsSpeed))
                                .monospacedDigit().foregroundStyle(.secondary)
                        }
                        Spacer()
                        PauseButton(isPaused: context.state.isPaused)
                    }
                    .font(.subheadline)
                }
            } compactLeading: {
                Image(systemName: context.attributes.systemImage).foregroundStyle(WidgetTheme.accent)
            } compactTrailing: {
                if context.attributes.usesRoute {
                    Text(CardioWidgetFormat.distance(context.state.distanceMeters))
                        .monospacedDigit().frame(maxWidth: 64)
                } else {
                    CardioTimeText(state: context.state).frame(maxWidth: 56)
                }
            } minimal: {
                Image(systemName: context.attributes.systemImage).foregroundStyle(WidgetTheme.accent)
            }
        }
    }
}

private struct CardioLockScreenView: View {
    let attributes: CardioActivityAttributes
    let state: CardioActivityAttributes.ContentState

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: attributes.systemImage)
                .font(.title)
                .foregroundStyle(WidgetTheme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(state.isPaused ? String(localized: "\(attributes.title) · Pause") : attributes.title)
                    .font(.subheadline).foregroundStyle(.secondary)
                CardioTimeText(state: state)
                    .font(.system(.title, design: .rounded, weight: .bold))
                if attributes.usesRoute {
                    HStack(spacing: 10) {
                        Text(CardioWidgetFormat.distance(state.distanceMeters))
                        Text(CardioWidgetFormat.tempo(state, showsSpeed: attributes.showsSpeed)).foregroundStyle(.secondary)
                    }
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
                }
            }
            Spacer()
            PauseButton(isPaused: state.isPaused)
        }
    }
}

/// Laufende Uhr (vom System) oder feste Zeit in der Pause.
private struct CardioTimeText: View {
    let state: CardioActivityAttributes.ContentState

    var body: some View {
        if let paused = state.pausedMovingSeconds {
            Text(Duration.seconds(Int(paused)).formatted(.time(pattern: paused >= 3600 ? .hourMinuteSecond : .minuteSecond)))
                .monospacedDigit()
        } else {
            Text(timerInterval: state.timerStart...Date.distantFuture, countsDown: false)
                .monospacedDigit()
        }
    }
}

private struct PauseButton: View {
    let isPaused: Bool

    var body: some View {
        Button(intent: ToggleCardioPauseIntent()) {
            Image(systemName: isPaused ? "play.fill" : "pause.fill")
                .font(.title3)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.circle)
        .tint(WidgetTheme.accent)
        .accessibilityLabel(isPaused ? "Weiter" : "Pause")
    }
}

enum CardioWidgetFormat {
    static func distance(_ meters: Double) -> String {
        "\((meters / 1000).formatted(.number.precision(.fractionLength(2)))) km"
    }

    static func tempo(_ state: CardioActivityAttributes.ContentState, showsSpeed: Bool) -> String {
        if showsSpeed {
            guard let speed = state.speedKmh else { return "– km/h" }
            return "\(speed.formatted(.number.precision(.fractionLength(1)))) km/h"
        }
        guard let pace = state.paceSecondsPerKm, pace < 3600 else { return "–:– /km" }
        return "\(Duration.seconds(Int(pace)).formatted(.time(pattern: .minuteSecond))) /km"
    }
}

// MARK: - Homescreen-Widgets (Schlaf, Getränke, Tipp, Woche)

struct HomeEntry: TimelineEntry {
    let date: Date
    let snapshot: HomeWidgetSnapshot?
}

struct HomeProvider: TimelineProvider {
    func placeholder(in context: Context) -> HomeEntry {
        HomeEntry(date: .now, snapshot: Self.sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (HomeEntry) -> Void) {
        completion(entry(at: .now) ?? HomeEntry(date: .now, snapshot: Self.sample))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HomeEntry>) -> Void) {
        let now = Date.now
        var entries = [entry(at: now) ?? HomeEntry(date: now, snapshot: nil)]
        let calendar = Calendar.current
        if let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) {
            entries.append(entry(at: midnight) ?? HomeEntry(date: midnight, snapshot: nil))
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private func entry(at date: Date) -> HomeEntry? {
        guard let snapshot = HomeWidgetSnapshot.load(from: UserDefaults(suiteName: WidgetSnapshot.appGroup)) else { return nil }
        return HomeEntry(date: date, snapshot: snapshot.display(at: date, calendar: .current))
    }

    static let sample = HomeWidgetSnapshot(
        day: DayKey(.now, calendar: .current), sleepDay: DayKey(.now, calendar: .current), sleepAsleep: 7.4 * 3600,
        sleepStart: .now.addingTimeInterval(-9 * 3600), sleepEnd: .now.addingTimeInterval(-1.4 * 3600),
        drinks: [
            .init(id: "1", name: "Wasser", symbol: "drop.fill", servingMl: 250, countsAsFluid: true, countToday: 3),
            .init(id: "2", name: "Kaffee", symbol: "cup.and.saucer.fill", servingMl: 200, countsAsFluid: true, countToday: 2),
            .init(id: "3", name: "Cola Zero", symbol: "takeoutbag.and.cup.and.straw.fill", servingMl: 330, countsAsFluid: true, countToday: 1),
        ],
        tipText: "10–15 Minuten Spaziergang nach dem Essen glätten den Blutzuckeranstieg.",
        tipSource: "Buffey et al. 2022",
        updatedAt: .now
    )
}

private struct OpenAppHint: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("MUKI").font(.headline)
            Text("Einmal öffnen, dann erscheinen hier deine Werte.").font(.caption)
        }
    }
}

// Schlaf

struct SleepWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "muki.sleep", provider: HomeProvider()) { entry in
            SleepWidgetView(snapshot: entry.snapshot)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Schlaf")
        .description("Deine letzte Nacht als Ring – Ziel 8 Stunden.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

struct SleepWidgetView: View {
    let snapshot: HomeWidgetSnapshot?
    @Environment(\.widgetFamily) private var family

    private func hours(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        return "\(minutes / 60):\(String(format: "%02d", minutes % 60))"
    }

    var body: some View {
        if let snapshot, let asleep = snapshot.sleepAsleep {
            if family == .accessoryCircular {
                Gauge(value: snapshot.sleepProgress ?? 0) {
                    Image(systemName: "moon.zzz.fill")
                } currentValueLabel: {
                    Text(hours(asleep)).monospacedDigit()
                }
                .gaugeStyle(.accessoryCircularCapacity)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Schlaf", systemImage: "moon.zzz.fill").font(.caption.weight(.semibold)).foregroundStyle(.indigo)
                    ZStack {
                        Circle().stroke(Color.indigo.opacity(0.18), lineWidth: 10)
                        Circle()
                            .trim(from: 0, to: snapshot.sleepProgress ?? 0)
                            .stroke(Color.indigo, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: 0) {
                            Text(hours(asleep)).font(.title3.weight(.bold)).monospacedDigit()
                            Text("Std.").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if let start = snapshot.sleepStart, let end = snapshot.sleepEnd {
                        Text("\(start.formatted(date: .omitted, time: .shortened)) – \(end.formatted(date: .omitted, time: .shortened))")
                            .font(.caption2).foregroundStyle(.secondary).monospacedDigit()
                            .frame(maxWidth: .infinity)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Label("Schlaf", systemImage: "moon.zzz.fill").font(.caption.weight(.semibold)).foregroundStyle(.indigo)
                Text("Für letzte Nacht noch keine Daten.").font(.caption)
            }
        }
    }
}

// Getränke (interaktiv)

struct DrinksWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "muki.drinks", provider: HomeProvider()) { entry in
            DrinksWidgetView(snapshot: entry.snapshot)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Getränke")
        .description("Deine Getränke mit +1 direkt vom Homescreen – landet sofort im Tagebuch.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct DrinksWidgetView: View {
    let snapshot: HomeWidgetSnapshot?
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let snapshot, !snapshot.drinks.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Getränke", systemImage: "drop.fill").font(.caption.weight(.semibold)).foregroundStyle(.blue)
                    Spacer()
                    Text("\(snapshot.fluidLiters.formatted(.number.precision(.fractionLength(1)))) l")
                        .font(.caption.weight(.semibold)).monospacedDigit()
                }
                if family == .systemMedium {
                    HStack(spacing: 8) {
                        ForEach(snapshot.drinks) { drink in drinkButton(drink, compact: false) }
                    }
                } else {
                    VStack(spacing: 6) {
                        ForEach(snapshot.drinks) { drink in drinkButton(drink, compact: true) }
                    }
                }
            }
        } else {
            OpenAppHint()
        }
    }

    private func drinkButton(_ drink: HomeWidgetSnapshot.Drink, compact: Bool) -> some View {
        Button(intent: AddDrinkIntent(drinkID: drink.id)) {
            if compact {
                HStack(spacing: 6) {
                    Image(systemName: drink.symbol).frame(width: 18)
                    Text(drink.name).font(.caption).lineLimit(1)
                    Spacer(minLength: 2)
                    Text("\(drink.countToday)").font(.caption.weight(.bold)).monospacedDigit()
                    Image(systemName: "plus.circle.fill")
                }
            } else {
                VStack(spacing: 4) {
                    Image(systemName: drink.symbol).font(.title3)
                    Text("\(drink.countToday)").font(.title3.weight(.bold)).monospacedDigit()
                    Text(drink.name).font(.caption2).lineLimit(1)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .buttonStyle(.bordered)
        .tint(.blue)
        .accessibilityLabel("\(drink.name): \(String(drink.countToday)) heute, eins hinzufügen")
    }
}

// Tipp des Tages

struct TipWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "muki.tip", provider: HomeProvider()) { entry in
            TipWidgetView(snapshot: entry.snapshot)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Tipp des Tages")
        .description("Ein kurzer, geprüfter Tipp – passend zu deinem Tag.")
        .supportedFamilies([.systemMedium, .accessoryRectangular])
    }
}

struct TipWidgetView: View {
    let snapshot: HomeWidgetSnapshot?
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let text = snapshot?.tipText {
            VStack(alignment: .leading, spacing: 4) {
                if family != .accessoryRectangular {
                    Label("Tipp des Tages", systemImage: "lightbulb.fill").font(.caption.weight(.semibold)).foregroundStyle(.yellow)
                }
                Text(text)
                    .font(family == .accessoryRectangular ? .caption : .subheadline)
                    .minimumScaleFactor(0.8)
                if family != .accessoryRectangular, let source = snapshot?.tipSource {
                    Spacer(minLength: 0)
                    Text(source).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Label("Tipp des Tages", systemImage: "lightbulb.fill").font(.caption.weight(.semibold)).foregroundStyle(.yellow)
                Text("Öffne MUKI, dann gibt es den Tipp für heute.").font(.caption)
            }
        }
    }
}

// Woche

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "muki.week", provider: HomeProvider()) { entry in
            WeekWidgetView(snapshot: entry.snapshot, date: entry.date)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Woche")
        .description("Dein Wochenbudget Mo–So auf einen Blick.")
        .supportedFamilies([.systemMedium])
    }
}

struct WeekWidgetView: View {
    let snapshot: HomeWidgetSnapshot?
    let date: Date

    var body: some View {
        if let week = snapshot?.week, !week.isEmpty {
            let today = DayKey(date, calendar: .current)
            let maxValue = max(week.map { max($0.targetKcal ?? 0, $0.eatenKcal ?? 0) }.max() ?? 1, 1)
            VStack(alignment: .leading, spacing: 8) {
                Label("Woche", systemImage: "calendar").font(.caption.weight(.semibold)).foregroundStyle(WidgetTheme.accent)
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(week, id: \.day) { day in
                        VStack(spacing: 4) {
                            ZStack(alignment: .bottom) {
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(.quaternary)
                                    .frame(height: CGFloat((day.targetKcal ?? 0) / maxValue) * 60)
                                if let eaten = day.eatenKcal, eaten > 0 {
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(eaten > (day.targetKcal ?? .infinity) * 1.05 ? WidgetTheme.over : WidgetTheme.accent)
                                        .frame(height: CGFloat(eaten / maxValue) * 60)
                                }
                            }
                            .frame(maxWidth: .infinity, maxHeight: 60, alignment: .bottom)
                            Text(day.day.startDate(in: .current).formatted(.dateTime.weekday(.narrow)))
                                .font(.caption2.weight(day.day == today ? .bold : .regular))
                                .foregroundStyle(day.day == today ? .primary : .secondary)
                        }
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Wochenbudget")
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Label("Woche", systemImage: "calendar").font(.caption.weight(.semibold)).foregroundStyle(WidgetTheme.accent)
                Text("Mit Wochenbudget und Kalorienziel erscheint hier deine Woche.").font(.caption)
            }
        }
    }
}
