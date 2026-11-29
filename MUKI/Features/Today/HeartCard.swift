import Charts
import MUKICore
import SwiftUI

/// Herz auf einen Blick: Ruhepuls groß, Verlauf, HRV und Puls heute.
struct HeartCard: View {
    let heart: HeartSummary
    let today: DayKey
    let onTap: () -> Void

    private var restingSeries: [(day: DayKey, bpm: Double)] {
        heart.restingByDay.sorted { $0.key < $1.key }.suffix(14).map { ($0.key, $0.value) }
    }

    var body: some View {
        Card(action: onTap) {
            VStack(alignment: .leading, spacing: 10) {
                CardHeader(title: String(localized: "Herz"), systemImage: "heart")
                if heart.isEmpty {
                    Text("Keine Pulsdaten in Apple Health. Viele Tracker übertragen den Puls nur während des Trainings.")
                        .font(.callout).foregroundStyle(.secondary)
                } else {
                    HStack(alignment: .center, spacing: Theme.spacing) {
                        mainValue
                        if restingSeries.count >= 3 {
                            Chart(restingSeries, id: \.day) { point in
                                LineMark(x: .value("Tag", point.day.startDate(in: .current), unit: .day), y: .value("Ruhepuls", point.bpm))
                                    .foregroundStyle(.pink)
                                    .interpolationMethod(.monotone)
                            }
                            .chartXAxis(.hidden)
                            .chartYAxis(.hidden)
                            .chartYScale(domain: .automatic(includesZero: false))
                            .frame(height: 50)
                            .accessibilityLabel("Ruhepuls der letzten \(restingSeries.count) Tage")
                        }
                    }
                    if heart.todayHourly.count >= 2 {
                        HeartDayChart(heart: heart).frame(height: 120)
                    }
                    details
                    if let note = trendNote {
                        Text(note).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var mainValue: some View {
        if let resting = heart.latestResting {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "heart.fill").foregroundStyle(.pink).symbolEffect(.pulse)
                Text(Fmt.number(resting.bpm)).font(.title.weight(.semibold)).monospacedDigit()
                Text("Ruhepuls").font(.footnote).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        } else if let average = heart.todayAverage {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "heart.fill").foregroundStyle(.pink)
                Text(Fmt.number(average)).font(.title.weight(.semibold)).monospacedDigit()
                Text("Ø heute").font(.footnote).foregroundStyle(.secondary)
            }
        } else if let workout = heart.lastWorkoutAverage {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "heart.fill").foregroundStyle(.pink)
                Text(Fmt.number(workout)).font(.title.weight(.semibold)).monospacedDigit()
                Text("Ø letztes Training").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private var details: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { detailItems }
            VStack(alignment: .leading, spacing: 4) { detailItems }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .monospacedDigit()
    }

    @ViewBuilder
    private var detailItems: some View {
        if let hrv = heart.latestHRV {
            Label("HRV \(Fmt.number(hrv.ms)) ms", systemImage: "waveform.path.ecg")
        }
        if let low = heart.todayMin, let high = heart.todayMax {
            Label("Heute \(Fmt.number(low))–\(Fmt.number(high)) · Ø \(Fmt.number(heart.todayAverage ?? 0))", systemImage: "arrow.up.arrow.down")
        }
        if let workout = heart.lastWorkoutAverage, heart.latestResting != nil {
            Label("Training Ø \(Fmt.number(workout))", systemImage: "figure.strengthtraining.traditional")
        }
    }

    private var trendNote: String? {
        switch HeartTrend.resting(heart.restingByDay, today: today, calendar: .current) {
        case .restingElevated(let by):
            String(localized: "Ruhepuls gerade \(Fmt.number(by)) Schläge höher als sonst – das kommt oft nach kurzen Nächten, Alkohol, Stress oder einem beginnenden Infekt. Ein ruhigerer Tag tut gut.")
        case .restingLower(let by):
            String(localized: "Ruhepuls \(Fmt.number(by)) Schläge niedriger als sonst – oft ein Zeichen guter Erholung.")
        case .normal, .notEnoughData:
            nil
        }
    }

    static func explanation(_ heart: HeartSummary) -> Explanation {
        var rows: [Explanation.Row] = []
        if let resting = heart.latestResting {
            rows.append(.init(label: String(localized: "Ruhepuls (\(Fmt.date(resting.day.startDate(in: .current))))"), value: "\(Fmt.number(resting.bpm)) bpm", emphasized: true))
        }
        if let hrv = heart.latestHRV {
            rows.append(.init(label: String(localized: "HRV (SDNN)"), value: "\(Fmt.number(hrv.ms)) ms"))
        }
        if let low = heart.todayMin, let average = heart.todayAverage, let high = heart.todayMax {
            rows.append(.init(label: String(localized: "Puls heute (min/Ø/max)"), value: "\(Fmt.number(low)) / \(Fmt.number(average)) / \(Fmt.number(high))"))
        }
        if let workout = heart.lastWorkoutAverage {
            rows.append(.init(label: String(localized: "Ø letztes Training"), value: "\(Fmt.number(workout)) bpm"))
        }
        return Explanation(
            title: String(localized: "Herz"),
            summary: String(localized: "Werte aus Apple Health. Was angezeigt wird, hängt davon ab, was dein Tracker überträgt."),
            rows: rows,
            notes: [
                String(localized: "Ruhepuls: MUKI vergleicht die letzten 3 Tage mit deinem eigenen Mittel der 30 Tage davor. Ab 5 Schlägen mehr gibt es einen freundlichen Hinweis – das ist kein Befund, nur ein Blick auf deinen Trend."),
                String(localized: "HRV (Herzfrequenzvariabilität) schwankt stark von Tag zu Tag und zwischen Menschen. Aussagekräftig ist nur dein eigener Verlauf."),
                String(localized: "Polar überträgt je nach Gerät den Puls oft nur während des Trainings. Dann fehlen Ruhepuls und HRV."),
                String(localized: "MUKI stellt keine Diagnose. Bei Beschwerden bitte ärztlich abklären lassen."),
            ],
            source: String(localized: "Apple Health (\(AppSettings.tracker.displayName))")
        )
    }
}

/// Waagen-Hinweis: erst als Popup, dann zoomt er zu einem kleinen Symbol neben dem Zahnrad.
struct ScaleReminderPopup: View {
    let onOpenWithings: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "scalemass.fill")
                .font(.title2)
                .foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 6) {
                Text("Heute noch keine Waagen-Messung").font(.headline)
                Text("Schon gewogen? Kurz die Withings-App öffnen, dann hat MUKI den Wert.")
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Button("Withings öffnen", action: onOpenWithings).buttonStyle(.borderedProminent).controlSize(.small)
                    Button("Später", action: onDismiss).buttonStyle(.bordered).controlSize(.small)
                }
            }
        }
        .padding()
        .background(.regularMaterial, in: .rect(cornerRadius: Theme.cardCornerRadius))
        .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
        .padding(.horizontal)
        .accessibilityElement(children: .contain)
    }
}


/// Puls heute: Stunden-Durchschnitt als Fläche, Tagesschnitt als Linie, Spitzen als Punkte.
struct HeartDayChart: View {
    let heart: HeartSummary

    var body: some View {
        let peaks = heart.peaks()
        let upper = max((heart.todayHourly.map(\.max).max() ?? 100) + 15, 100)
        Chart {
            ForEach(heart.todayHourly, id: \.hour) { point in
                AreaMark(
                    x: .value("Uhrzeit", point.hour, unit: .hour),
                    yStart: .value("Basis", 40),
                    yEnd: .value("Ø Puls", point.average)
                )
                .foregroundStyle(.linearGradient(colors: [.pink.opacity(0.35), .pink.opacity(0.05)], startPoint: .top, endPoint: .bottom))
                .interpolationMethod(.monotone)
                LineMark(x: .value("Uhrzeit", point.hour, unit: .hour), y: .value("Ø Puls", point.average))
                    .foregroundStyle(.pink)
                    .interpolationMethod(.monotone)
            }
            if let average = heart.todayAverage {
                RuleMark(y: .value("Tagesschnitt", average))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(.secondary)
                    .annotation(position: .top, alignment: .leading) {
                        Text("Ø \(Fmt.number(average))").font(.caption2).foregroundStyle(.secondary)
                    }
            }
            ForEach(peaks, id: \.hour) { peak in
                PointMark(x: .value("Uhrzeit", peak.hour, unit: .hour), y: .value("Spitze", peak.max))
                    .foregroundStyle(.pink)
                    .symbolSize(36)
                    .annotation(position: .top) {
                        Text(Fmt.number(peak.max)).font(.caption2.weight(.semibold)).monospacedDigit()
                    }
            }
        }
        .chartYScale(domain: 40...upper)
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour, count: 6)) { _ in
                AxisValueLabel(format: .dateTime.hour())
            }
        }
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) }
        .accessibilityLabel("Puls heute")
        .accessibilityValue(accessibilityText(peaks))
    }

    private func accessibilityText(_ peaks: [HourlyHeartRate]) -> String {
        var parts: [String] = []
        if let average = heart.todayAverage { parts.append(String(localized: "Durchschnitt \(Fmt.number(average)) Schläge pro Minute")) }
        if let top = peaks.first {
            parts.append(String(localized: "Spitze \(Fmt.number(top.max)) um \(Fmt.time(top.hour))"))
        }
        return parts.joined(separator: ", ")
    }
}
