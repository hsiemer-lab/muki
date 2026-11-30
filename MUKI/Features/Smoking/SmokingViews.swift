import Charts
import MUKICore
import SwiftData
import SwiftUI

/// Ein Eintrag im Rauch-Zähler (1 Zigarette, 1 Stick oder 1 Vape-Session).
@Model
final class SmokingEntry {
    var id: UUID = UUID()
    var date: Date = Date.now
    var kindRaw: String = SmokingKind.cigarette.rawValue
    var count: Int = 1

    init(kind: SmokingKind, date: Date = .now, count: Int = 1) {
        self.kindRaw = kind.rawValue
        self.date = date
        self.count = count
    }

    var kind: SmokingKind { SmokingKind(rawValue: kindRaw) ?? .cigarette }
    var event: SmokingEvent { SmokingEvent(date: date, kind: kind, count: count) }
}

extension SmokingKind {
    var title: String {
        switch self {
        case .cigarette: String(localized: "Zigarette")
        case .heatedTobacco: String(localized: "Tabak-Stick")
        case .vape: String(localized: "Vape")
        }
    }

    var plural: String {
        switch self {
        case .cigarette: String(localized: "Zigaretten")
        case .heatedTobacco: String(localized: "Sticks")
        case .vape: String(localized: "Vape-Sessions")
        }
    }

    var systemImage: String {
        switch self {
        case .cigarette: "smoke"
        case .heatedTobacco: "flame"
        case .vape: "cloud"
        }
    }

    var color: Color {
        switch self {
        case .cigarette: .brown
        case .heatedTobacco: .orange
        case .vape: .teal
        }
    }
}

enum SmokingSettings {
    static let enabledKey = "smoking.enabled"
    static let sinceKey = "smoking.since"

    /// Seit wann gezählt wird (beim ersten Einschalten gesetzt).
    static var trackingSince: DayKey? {
        UserDefaults.standard.string(forKey: sinceKey).flatMap(DayKey.init(string:))
    }

    static func markStarted() {
        if UserDefaults.standard.string(forKey: sinceKey) == nil {
            UserDefaults.standard.set(DayKey(.now, calendar: .current).description, forKey: sinceKey)
        }
    }
}

/// Positive, wertungsfreie Formulierung.
enum SmokingTexts {
    static func headline(_ summary: SmokingStats.Summary) -> String {
        if summary.todayTotal == 0 {
            if let since = summary.sinceLast, since >= 3600 {
                return String(localized: "Heute noch nichts – seit \(Fmt.duration(since)).")
            }
            return String(localized: "Heute noch nichts.")
        }
        if let less = summary.lessThanAverage {
            if less >= 1 {
                return String(localized: "Heute \(Fmt.number(less)) weniger als dein Schnitt. Stark!")
            }
            if less > -1 { return String(localized: "Heute ungefähr wie dein Schnitt.") }
            return String(localized: "Heute etwas mehr als sonst – passiert. Morgen ist ein neuer Tag.")
        }
        return String(localized: "MUKI zählt erst ein paar Tage – dann gibt es Vergleiche.")
    }

    static func freeDays(_ summary: SmokingStats.Summary) -> String? {
        guard summary.freeDaysLastWeek > 0 else { return nil }
        return summary.freeDaysLastWeek == 1
            ? String(localized: "1 rauchfreier Tag in der letzten Woche.")
            : String(localized: "\(summary.freeDaysLastWeek) rauchfreie Tage in der letzten Woche.")
    }
}

/// Karte auf „Heute“: je Art ein Zähler mit +1.
struct SmokingCard: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \SmokingEntry.date) private var entries: [SmokingEntry]
    @State private var showsDetail = false
    @State private var added = 0

    /// Immer mit der aktuellen Uhrzeit rechnen – sonst fallen gerade hinzugefügte Einträge
    /// (Zeitpunkt nach dem letzten Aufbau der Ansicht) aus der Zählung.
    private func summary(now: Date) -> SmokingStats.Summary {
        SmokingStats.summary(events: entries.map(\.event), trackingSince: SmokingSettings.trackingSince, now: now, calendar: .current)
    }

    /// Nur die Arten aus „Dein Alltag“ (in fester Reihenfolge).
    @AppStorage(PersonalSettings.smokingKindsKey) private var kindsRaw: String?

    private var shownKinds: [SmokingKind] {
        let chosen = PersonalSettings.decodeKinds(kindsRaw)
        return SmokingKind.allCases.filter { chosen.isEmpty || chosen.contains($0) }
    }

    var body: some View {
        let summary = summary(now: .now)
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Button { showsDetail = true } label: {
                    HStack {
                        Label("Rauch-Zähler", systemImage: "lungs")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)
                HStack(spacing: 8) {
                    ForEach(shownKinds, id: \.self) { kind in
                        counter(kind, count: summary.today[kind] ?? 0)
                    }
                }
                Text(SmokingTexts.headline(summary))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: added)
        .sheet(isPresented: $showsDetail) {
            NavigationStack { SmokingDetailView() }
        }
    }

    private func counter(_ kind: SmokingKind, count: Int) -> some View {
        Button {
            SmokingSettings.markStarted()
            context.insert(SmokingEntry(kind: kind))
            try? context.save()
            added += 1
        } label: {
            VStack(spacing: 2) {
                Image(systemName: kind.systemImage).foregroundStyle(kind.color)
                Text("\(count)").font(.title3.weight(.semibold)).monospacedDigit()
                Text(kind.plural).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.bordered)
        .contextMenu {
            Button("Letzten Eintrag löschen", systemImage: "arrow.uturn.backward", role: .destructive) { undoLast(kind) }
        }
        .accessibilityLabel("\(kind.plural): \(count) heute")
        .accessibilityHint("Tippen zählt eins dazu. Lange drücken zum Rückgängigmachen.")
    }

    private func undoLast(_ kind: SmokingKind) {
        let start = Calendar.current.startOfDay(for: .now)
        guard let last = entries.last(where: { $0.kind == kind && $0.date >= start }) else { return }
        context.delete(last)
        try? context.save()
    }
}

/// Verlauf der letzten 14 Tage, getrennt nach Art.
struct SmokingDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \SmokingEntry.date, order: .reverse) private var entries: [SmokingEntry]

    private var summary: SmokingStats.Summary {
        SmokingStats.summary(events: entries.map(\.event), trackingSince: SmokingSettings.trackingSince, now: .now, calendar: .current)
    }

    var body: some View {
        let summary = summary
        List {
            Section {
                Text(SmokingTexts.headline(summary)).font(.headline)
                if let free = SmokingTexts.freeDays(summary) {
                    Label(free, systemImage: "leaf").foregroundStyle(Theme.accent)
                }
                ForEach(SmokingKind.allCases, id: \.self) { kind in
                    LabeledContent(kind.plural) {
                        Text("heute \(summary.today[kind] ?? 0) · Ø \(Fmt.number(summary.averagePerDay[kind] ?? 0, decimals: 1))/Tag")
                            .monospacedDigit()
                    }
                }
            }
            Section("Letzte 14 Tage") {
                Chart {
                    ForEach(summary.lastDays, id: \.day) { entry in
                        ForEach(SmokingKind.allCases, id: \.self) { kind in
                            BarMark(
                                x: .value("Tag", entry.day.startDate(in: .current), unit: .day),
                                y: .value("Anzahl", entry.counts[kind] ?? 0)
                            )
                            .foregroundStyle(by: .value("Art", kind.plural))
                        }
                    }
                }
                .chartForegroundStyleScale(domain: SmokingKind.allCases.map(\.plural), range: SmokingKind.allCases.map(\.color))
                .frame(height: 180)
                .accessibilityLabel("Verlauf der letzten 14 Tage")
            }
            Section("Einträge") {
                ForEach(entries.prefix(50)) { entry in
                    LabeledContent {
                        Text(entry.date.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Fmt.locale)))
                            .monospacedDigit()
                    } label: {
                        Label(entry.kind.title, systemImage: entry.kind.systemImage)
                    }
                }
                .onDelete { offsets in
                    let list = Array(entries.prefix(50))
                    for index in offsets { context.delete(list[index]) }
                    try? context.save()
                }
            }
            Section {
                Text("Getrennt gezählt, weil Zigaretten, Tabakerhitzer und E-Zigaretten unterschiedliche Stoffe abgeben. Bei Vapes zählt eine Session, nicht jeder Zug. MUKI vergleicht nur mit deinem eigenen Schnitt – ohne Bewertung.")
                    .font(.footnote).foregroundStyle(.secondary)
                Text("Unterstützung beim Aufhören: Rauchfrei-Telefon der BIÖG 0800 8 31 31 31 (kostenlos).")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Rauch-Zähler")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Fertig", systemImage: "checkmark") { dismiss() }.labelStyle(.iconOnly) }
        }
    }
}
