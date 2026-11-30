import MUKICore
import SwiftData
import SwiftUI

/// Monatsübersicht: je Tag ein kleiner Ring (gegessen vs. Ziel), Punkt für Training, Monatswerte.
/// Tippen auf einen Tag zeigt ihn auf „Heute“.
struct MonthOverviewView: View {
    let profile: UserProfile
    let today: DayKey
    let shownDay: DayKey
    /// Grund-Tagesziel (aktuell) – vergangene Ziele werden nicht gespeichert, siehe Erklärung.
    let targetKcal: Double?
    let onPick: (DayKey) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.healthService) private var health
    @Query(sort: \WorkoutSession.startedAt, order: .reverse) private var sessions: [WorkoutSession]
    @Query(sort: \CardioSession.startedAt, order: .reverse) private var cardio: [CardioSession]
    @State private var month: DayKey
    @State private var summary: MonthSummary?
    @State private var explanation: Explanation?

    init(profile: UserProfile, today: DayKey, shownDay: DayKey, targetKcal: Double?, onPick: @escaping (DayKey) -> Void) {
        self.profile = profile
        self.today = today
        self.shownDay = shownDay
        self.targetKcal = targetKcal
        self.onPick = onPick
        _month = State(initialValue: MonthSummary.monthStart(of: shownDay))
    }

    private var calendar: Calendar { .current }
    private var isCurrentMonth: Bool { month == MonthSummary.monthStart(of: today) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.spacing) {
                    monthHeader
                    Card { grid }
                    if let summary { statsCard(summary) }
                    Text("Ring = gegessen gegenüber deinem heutigen Grund-Tagesziel · Punkt = Training. Unvollständige Tage bleiben grau.")
                        .font(.caption).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal)
                .padding(.bottom, 32)
            }
            .navigationTitle("Monat")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly)
                }
            }
            .sheet(item: $explanation) { ExplanationSheet(explanation: $0) }
            .gesture(
                DragGesture(minimumDistance: 30).onEnded { value in
                    guard abs(value.translation.width) > 80, abs(value.translation.width) > abs(value.translation.height) * 1.8 else { return }
                    change(by: value.translation.width > 0 ? -1 : 1)
                }
            )
        }
        .task(id: month) { await load() }
    }

    private var monthHeader: some View {
        HStack {
            Button("Monat davor", systemImage: "chevron.left") { change(by: -1) }
                .labelStyle(.iconOnly)
            Spacer()
            Text(month.startDate(in: calendar).formatted(.dateTime.month(.wide).year().locale(Fmt.locale)))
                .font(.title2.weight(.semibold))
            Spacer()
            Button("Monat danach", systemImage: "chevron.right") { change(by: 1) }
                .labelStyle(.iconOnly)
                .disabled(isCurrentMonth)
        }
        .font(.title3)
        .padding(.top, 8)
    }

    private func change(by months: Int) {
        let next = MonthSummary.adding(months: months, to: month, calendar: calendar)
        guard next <= MonthSummary.monthStart(of: today) else { return }
        withAnimation(.snappy) {
            summary = nil
            month = next
        }
    }

    private var weekdayHeaders: [String] {
        // Montag zuerst; veryShortWeekdaySymbols beginnt mit Sonntag.
        let symbols = calendar.veryShortWeekdaySymbols
        return (1...7).map { symbols[$0 % 7] }
    }

    private var grid: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
        return LazyVGrid(columns: columns, spacing: 8) {
            ForEach(Array(weekdayHeaders.enumerated()), id: \.offset) { _, symbol in
                Text(symbol).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
            if let summary {
                ForEach(0..<summary.leadingBlanks, id: \.self) { _ in Color.clear.frame(height: 44) }
                ForEach(summary.days) { entry in
                    Button { onPick(entry.day) } label: { DayCell(entry: entry, isSelected: entry.day == shownDay, isToday: entry.day == today) }
                        .buttonStyle(.plain)
                        .disabled(entry.isFuture)
                }
            } else {
                ForEach(0..<35, id: \.self) { _ in
                    Circle().fill(.quaternary).frame(width: 30, height: 30).frame(height: 44)
                }
            }
        }
        .animation(.default, value: summary)
    }

    private func statsCard(_ summary: MonthSummary) -> some View {
        Card(action: { explanation = Self.explanation(summary, targetKcal: targetKcal) }) {
            VStack(alignment: .leading, spacing: 12) {
                CardHeader(title: String(localized: "Dein Monat"), systemImage: "calendar")
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 12) {
                    stat(String(localized: "Ø pro Tag"), summary.averageKcal.map { Fmt.kcal($0) } ?? "–")
                    stat(String(localized: "Ø Eiweiß"), summary.averageProtein.map { Fmt.grams($0) } ?? "–")
                    stat(String(localized: "Tage erfasst"), "\(summary.loggedDays)")
                    stat(String(localized: "Trainingstage"), "\(summary.trainingDays)")
                    stat(String(localized: "Ø Schlaf"), summary.averageSleep.map { Fmt.duration($0) } ?? "–")
                    stat(String(localized: "Trend"), summary.trendChangeKg.map { Fmt.signedKg($0) } ?? "–")
                }
            }
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    static func explanation(_ summary: MonthSummary, targetKcal: Double?) -> Explanation {
        Explanation(
            title: String(localized: "Monatsübersicht"),
            summary: String(localized: "Durchschnitte zählen nur vollständig erfasste, vergangene Tage – heute und als „nicht vollständig“ markierte Tage nicht. Der Trend ist die Änderung deines geglätteten Gewichts in diesem Monat."),
            rows: targetKcal.map { [Explanation.Row(label: String(localized: "Grund-Tagesziel (heute)"), value: Fmt.kcal($0))] } ?? [],
            notes: [String(localized: "MUKI speichert vergangene Tagesziele nicht. Die Ringe vergleichen deshalb mit deinem heutigen Grund-Tagesziel – als grobe Orientierung, nicht als Urteil.")]
        )
    }

    // MARK: - Daten

    private func load() async {
        let days = MonthSummary.days(in: month, calendar: calendar)
        guard let first = days.first, let last = days.last else { return }
        let startDate = first.startDate(in: calendar)
        let endDate = min(last.endDate(in: calendar), .now)
        let intake = IntakeHistory.records(from: first, through: min(last, today), context: context, calendar: calendar)

        var trained = Set(sessions.filter { !$0.isRunning }.map { DayKey($0.startedAt, calendar: calendar) })
        trained.formUnion(cardio.filter { $0.endedAt != nil }.map { DayKey($0.startedAt, calendar: calendar) })
        if let workouts = try? await health.workouts(from: startDate, to: endDate) {
            trained.formUnion(workouts.filter { $0.end.timeIntervalSince($0.start) >= 5 * 60 }.map { DayKey($0.start, calendar: calendar) })
        }
        let segments = (try? await health.sleepSegments(from: startDate.addingTimeInterval(-12 * 3600), to: endDate)) ?? []
        let sleep = Dictionary(SleepAnalysis.nights(from: segments, calendar: calendar).map { ($0.day, $0.asleep) }, uniquingKeysWith: { max($0, $1) })
        let weightStart = first.adding(days: -60, calendar: calendar).startDate(in: calendar)
        let weights = (try? await health.bodyMeasurements(.bodyMass, from: weightStart, to: endDate)) ?? []
        let trend = TrendCalculator.exponentialTrend(
            daily: TrendCalculator.firstMeasurementPerDay(weights, calendar: calendar),
            through: min(last, today), calendar: calendar
        )
        summary = MonthSummary.build(
            month: month, today: today, intake: intake, targetKcal: targetKcal,
            trainingDays: trained, sleepByDay: sleep, weightTrend: trend, calendar: calendar
        )
    }
}

/// Ein Tag im Kalender: Ring nach Zufuhr, Punkt für Training.
private struct DayCell: View {
    let entry: MonthSummary.Day
    let isSelected: Bool
    let isToday: Bool

    private var ringColor: Color {
        guard let progress = entry.progress else { return .gray.opacity(0.5) }
        return progress > 1.05 ? Theme.over : Theme.accent
    }

    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                Circle().stroke(.quaternary, lineWidth: 3)
                if let progress = entry.progress {
                    Circle()
                        .trim(from: 0, to: min(progress, 1))
                        .stroke(ringColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                } else if entry.kcal != nil {
                    Circle().stroke(Color.gray.opacity(0.5), style: StrokeStyle(lineWidth: 3, dash: [2, 2]))
                }
                Text("\(entry.day.day)")
                    .font(.caption.weight(isToday ? .bold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(entry.isFuture ? .tertiary : .primary)
            }
            .frame(width: 32, height: 32)
            .background(isSelected ? Theme.accent.opacity(0.15) : .clear, in: .circle)
            Circle()
                .fill(entry.trained ? Color.pink : .clear)
                .frame(width: 5, height: 5)
        }
        .frame(height: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        var parts = [entry.day.startDate(in: .current).formatted(.dateTime.day().month(.wide).locale(Fmt.locale))]
        if let kcal = entry.kcal { parts.append(Fmt.kcal(kcal)) }
        if entry.trained { parts.append(String(localized: "Training")) }
        return parts.joined(separator: ", ")
    }
}
