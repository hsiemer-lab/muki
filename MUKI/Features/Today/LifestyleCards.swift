import MUKICore
import SwiftData
import SwiftUI

/// Die Woche auf einen Blick: Mo–So, Ziel je Tag, gegessen an vergangenen Tagen.
struct WeekStrip: View {
    let plan: WeeklyBudget.Plan
    let eatenToday: Double
    var calendar: Calendar = .current

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(plan.days, id: \.day) { day in
                    dayColumn(day)
                }
            }
            .frame(height: 64)
            Text(summary)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Wochenbudget")
        .accessibilityValue(summary)
    }

    private var maxValue: Double {
        let values = plan.days.map { max($0.targetKcal, $0.isToday ? eatenToday : ($0.eatenKcal ?? 0)) }
        return max(values.max() ?? 1, 1)
    }

    private func dayColumn(_ day: WeeklyBudget.DayPlan) -> some View {
        let eaten = day.isToday ? eatenToday : day.eatenKcal
        return VStack(spacing: 4) {
            ZStack(alignment: .bottom) {
                Capsule()
                    .fill(Theme.accent.opacity(0.15))
                    .frame(height: 44 * day.targetKcal / maxValue)
                if let eaten, day.isPast || day.isToday, !day.countedAsPlanned {
                    Capsule()
                        .fill(eaten > day.targetKcal ? Theme.over : Theme.accent)
                        .frame(height: max(3, 44 * min(eaten, maxValue) / maxValue))
                }
                if day.plannedExtraKcal > 0 {
                    Image(systemName: "sparkles")
                        .font(.caption2)
                        .foregroundStyle(Theme.accent)
                        .offset(y: -48 * day.targetKcal / maxValue)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: 48, alignment: .bottom)
            Text(weekdayLetter(day.day))
                .font(.caption2.weight(day.isToday ? .bold : .regular))
                .foregroundStyle(day.isToday ? .primary : .secondary)
        }
    }

    private func weekdayLetter(_ day: DayKey) -> String {
        day.startDate(in: calendar).formatted(.dateTime.weekday(.narrow).locale(Fmt.locale))
    }

    private var summary: String {
        let shift = plan.todayShiftKcal ?? 0
        let extra = plan.today?.plannedExtraKcal ?? 0
        if extra > 0 {
            return String(localized: "Heute ist Genuss eingeplant: \(Fmt.kcal(extra)) extra. Viel Spaß!")
        }
        if abs(shift) < 25 {
            return String(localized: "Die Woche läuft wie geplant.")
        }
        if shift < 0 {
            return String(localized: "Heute \(Fmt.kcal(-shift)) weniger als sonst – so gleicht sich die Woche ganz nebenbei aus.")
        }
        return String(localized: "Heute \(Fmt.kcal(shift)) mehr drin, weil du die Tage davor weniger gegessen hast.")
    }
}

/// Erfolge zuerst, dann freundliche Tipps. Keine Tagesurteile.
struct InsightsCard: View {
    let insights: [Insight]

    var body: some View {
        if !insights.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Für dich", systemImage: "hand.thumbsup")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ForEach(Array(insights.prefix(3).enumerated()), id: \.offset) { _, insight in
                        let text = InsightText(insight)
                        Label {
                            Text(text.message).font(.callout).fixedSize(horizontal: false, vertical: true)
                        } icon: {
                            Image(systemName: text.systemImage).foregroundStyle(text.isWin ? Theme.accent : .secondary)
                        }
                    }
                }
            }
        }
    }
}

/// Formulierung der Hinweise – locker, ehrlich, ohne Zeigefinger.
struct InsightText {
    let message: String
    let systemImage: String
    let isWin: Bool

    init(_ insight: Insight) {
        switch insight {
        case let .trendOnTrack(weeks, change):
            message = String(localized: "Dein Gewichtstrend geht seit \(weeks) Wochen in die richtige Richtung (\(Fmt.signedKg(change))). Genau so funktioniert's.")
            systemImage = "chart.line.downtrend.xyaxis"
            isWin = true
        case let .trainingsThisWeek(count):
            message = count == 1
                ? String(localized: "1 Training diese Woche – stark!")
                : String(localized: "\(count) Trainings diese Woche – stark!")
            systemImage = "dumbbell.fill"
            isWin = true
        case let .proteinStreak(days):
            message = String(localized: "Eiweißziel an \(days) der letzten 7 Tage erreicht. Deine Muskeln sagen danke.")
            systemImage = "checkmark.seal"
            isWin = true
        case let .losingFast(fraction, threshold):
            message = String(localized: "Du nimmst gerade schneller ab als nötig (\(Fmt.percent(fraction: fraction)) pro Woche, empfohlen bis \(Fmt.percent(fraction: threshold, decimals: 2))). Ein bisschen mehr essen schützt deine Muskeln – und macht's entspannter.")
            systemImage = "tortoise"
            isWin = false
        case let .gainingFast(fraction, threshold):
            message = String(localized: "Dein Gewicht steigt schneller als für reinen Muskelaufbau nötig (\(Fmt.percent(fraction: fraction)) pro Woche, sinnvoll bis \(Fmt.percent(fraction: threshold))). Etwas weniger reicht völlig.")
            systemImage = "gauge.with.dots.needle.50percent"
            isWin = false
        case let .maintainDrift(change):
            message = String(localized: "Dein Trend hat sich in 4 Wochen um \(Fmt.signedKg(change)) bewegt. Falls du halten möchtest, passt MUKI das Ziel mit der Kalibrierung von selbst an.")
            systemImage = "arrow.left.and.right"
            isWin = false
        case .proteinLowStreak:
            message = String(localized: "Eiweiß war die letzten 3 Tage etwas knapp. Ein Skyr, Quark oder Shake zwischendurch hilft schon.")
            systemImage = "lightbulb"
            isWin = false
        }
    }
}

/// Genuss vorausplanen: Tag wählen, Extra-kcal, Notiz. Die restliche Woche gleicht still aus.
struct TreatPlannerSheet: View {
    let today: DayKey
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \PlannedTreat.dayKey) private var treats: [PlannedTreat]
    @State private var date = Date.now
    @State private var extra: Double = 600
    @State private var note = ""

    private var calendar: Calendar { .current }
    private var upcoming: [PlannedTreat] {
        treats.filter { ($0.day ?? today) >= today }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Wann", selection: $date, in: today.startDate(in: calendar)..., displayedComponents: .date)
                    TextField("Anlass, z. B. Weihnachtsmarkt", text: $note)
                    VStack(alignment: .leading, spacing: 8) {
                        LabeledContent("Extra", value: Fmt.kcal(extra))
                            .monospacedDigit()
                        Slider(value: $extra, in: 200...2000, step: 50)
                            .accessibilityLabel("Extra-Kalorien")
                            .accessibilityValue(Fmt.kcal(extra))
                    }
                    HStack {
                        ForEach(TreatPreset.all) { preset in
                            Button(preset.title) {
                                extra = preset.kcal
                                if note.isEmpty { note = preset.title }
                            }
                            .buttonStyle(.bordered)
                            .font(.caption)
                        }
                    }
                } header: {
                    Text("Genuss einplanen")
                } footer: {
                    Text("Zur Orientierung: 2 Tassen Glühwein ≈ 380 kcal, gebrannte Mandeln (100 g) ≈ 510 kcal, Pizza ≈ 860 kcal. Die übrigen Tage der Woche bekommen dafür ein wenig weniger – höchstens 200 kcal pro Tag.")
                }
                if !upcoming.isEmpty {
                    Section("Geplant") {
                        ForEach(upcoming) { treat in
                            LabeledContent {
                                Text("+\(Fmt.kcal(treat.extraKcal))").monospacedDigit()
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(treat.note.isEmpty ? String(localized: "Genuss") : treat.note)
                                    if let day = treat.day {
                                        Text(Fmt.weekday(day.startDate(in: calendar))).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets { context.delete(upcoming[index]) }
                            try? context.save()
                        }
                    }
                }
            }
            .navigationTitle("Genuss")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Einplanen") {
                        context.insert(PlannedTreat(day: DayKey(date, calendar: calendar), extraKcal: extra, note: note))
                        try? context.save()
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.large])
    }
}

private struct TreatPreset: Identifiable {
    let title: String
    let kcal: Double
    var id: String { title }

    static let all = [
        TreatPreset(title: String(localized: "Weihnachtsmarkt"), kcal: 900),
        TreatPreset(title: String(localized: "Essen gehen"), kcal: 700),
        TreatPreset(title: String(localized: "Party"), kcal: 1200),
    ]
}


/// Legende unter den Ringen: außen Essen, innen Aktivität.
struct RingLegend: View {
    let eaten: Double
    let target: Double
    let active: Double?
    let activityGoal: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            row(color: Theme.accent, title: String(localized: "Gegessen"), value: eaten, goal: target)
            if let activityGoal {
                row(color: Theme.activity, title: String(localized: "Aktiv"), value: active ?? 0, goal: activityGoal)
            }
        }
        .font(.footnote)
        .monospacedDigit()
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Zeigt, wie das Aktivitätsziel bestimmt wird")
    }

    private func row(color: Color, title: String, value: Double, goal: Double) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text("\(Fmt.number(value)) / \(Fmt.kcal(goal))")
        }
        .frame(maxWidth: 240)
    }
}
