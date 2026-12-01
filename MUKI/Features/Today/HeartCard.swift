import Charts
import MUKICore
import SwiftUI

/// Herz auf einen Blick: Ø Puls heute und Cardio Load groß, darunter Tagesverlauf, Ruhepuls und HRV.
struct HeartCard: View {
    let heart: HeartSummary
    let today: DayKey
    var cardioLoad: Double?
    var cardioLoadAverage7: Double?
    /// Echter Pulsverlauf heute (5-Minuten-Schritte).
    var pulseCurve: [MeasuredValue] = []
    /// Letzter Pulswert der letzten 7 Tage; `nil` = MUKI sieht gar keinen Puls.
    var lastPulseDate: Date?
    let onTap: () -> Void

    /// Erklärt je nach Tracker, warum kein Verlauf da ist: Gerät gibt keinen Tagespuls weiter,
    /// noch nicht synchronisiert oder kein Lesezugriff.
    private var missingPulseHint: some View {
        let tracker = AppSettings.tracker
        // Mit Polar AccessLink kommt der Tagespuls direkt von Polar.
        let sharing: FitnessTracker.PulseSharing = PolarSettings.isConnected ? .continuous : tracker.pulseSharing
        let lastText = lastPulseDate?.formatted(.dateTime.weekday(.abbreviated).hour().minute().locale(Fmt.locale))
        return Group {
            switch sharing {
            case .workoutsOnly:
                if tracker == .whoop {
                    Label("WHOOP gibt den Puls nur aus Trainings und Schlaf an Apple Health weiter, nicht den Tagesverlauf. Nach dem nächsten Training oder der nächsten Nacht erscheint er hier. Trägst du zusätzlich eine Apple Watch, liefert sie den Verlauf.", systemImage: "info.circle")
                } else {
                    Label("\(tracker.displayName) gibt den Puls nur aus Trainings an Apple Health weiter, nicht den Tagesverlauf. Nach deinem nächsten Training erscheint er hier. Trägst du zusätzlich eine Apple Watch, liefert sie den Verlauf.", systemImage: "info.circle")
                }
            case .partial:
                Label("\(tracker.displayName) gibt den Puls nur teilweise an Apple Health weiter, meist nachts. Der Tagesverlauf bleibt deshalb oft leer oder lückenhaft.", systemImage: "info.circle")
            case .none:
                Label("\(tracker.displayName) schreibt keinen Puls in Apple Health. Dafür braucht es eine Zusatz-App, die die Daten überträgt.", systemImage: "info.circle")
            case .continuous where tracker == .appleWatch:
                if let lastText {
                    Label("Heute noch kein Puls von der Apple Watch, der letzte ist von \(lastText). Sie misst ihn automatisch, sobald du sie trägst.", systemImage: "applewatch")
                } else {
                    noAccessHint
                }
            case .continuous, .unknown:
                if let lastText {
                    Label("Heute noch kein Puls in Apple Health, der letzte ist von \(lastText). Öffne kurz \(tracker.companionApp), dann synchronisiert dein Tracker.", systemImage: "arrow.triangle.2.circlepath")
                } else {
                    noAccessHint
                }
            }
        }
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var noAccessHint: some View {
        Label("MUKI sieht in den letzten 7 Tagen keinen Puls. Steht er in der Health-App, fehlt der Lesezugriff: iPhone-Einstellungen → Apps → Health → Datenzugriff & Geräte → MUKI → „Herzfrequenz“ einschalten.", systemImage: "lock.open")
    }

    var body: some View {
        Card(action: onTap) {
            VStack(alignment: .leading, spacing: 10) {
                CardHeader(title: String(localized: "Herz"), systemImage: "heart")
                if heart.isEmpty && cardioLoad == nil {
                    missingPulseHint.font(.callout)
                } else {
                    HStack(alignment: .top, spacing: Theme.spacing) {
                        averageValue.frame(maxWidth: .infinity, alignment: .leading)
                        loadValue.frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if pulseCurve.count >= 2 || heart.todayHourly.count >= 2 {
                        HeartDayChart(heart: heart, curve: pulseCurve).frame(height: 130)
                    } else if heart.todayAverage == nil {
                        missingPulseHint.font(.footnote)
                    }
                    details
                    if let note = trendNote {
                        Text(note).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var averageValue: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "heart.fill").foregroundStyle(.pink).symbolEffect(.pulse)
                Text(heart.todayAverage.map { Fmt.number($0) } ?? "–").font(.title.weight(.semibold)).monospacedDigit()
                Text("bpm").font(.footnote).foregroundStyle(.secondary)
            }
            Text("Ø Puls heute").font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var loadValue: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "bolt.heart.fill").foregroundStyle(.pink)
                Text(cardioLoad.map { Fmt.number($0) } ?? "–").font(.title.weight(.semibold)).monospacedDigit()
            }
            Text("Cardio Load").font(.caption).foregroundStyle(.secondary)
            if let cardioLoad, let levelText = Self.levelText(CardioLoad.level(today: cardioLoad, sevenDayAverage: cardioLoadAverage7)) {
                Text(levelText).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    static func levelText(_ level: CardioLoad.Level) -> String? {
        switch level {
        case .rest: String(localized: "Ruhiger Tag – gut für die Erholung")
        case .light: String(localized: "Leichter als dein Schnitt")
        case .usual: String(localized: "Wie dein Schnitt")
        case .high: String(localized: "Mehr als dein Schnitt – stark")
        case .noBaseline: nil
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
        if let low = heart.todayMin, let high = heart.todayMax {
            Label("Heute \(Fmt.number(low))–\(Fmt.number(high))", systemImage: "arrow.up.arrow.down")
        }
        if let resting = heart.latestResting {
            Label("Ruhepuls \(Fmt.number(resting.bpm))", systemImage: "bed.double")
        }
        if let hrv = heart.latestHRV {
            Label("HRV \(Fmt.number(hrv.ms)) ms", systemImage: "waveform.path.ecg")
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

    static func explanation(_ heart: HeartSummary, cardioLoad: Double? = nil, cardioLoadAverage7: Double? = nil, pulseMinutes: Int? = nil) -> Explanation {
        var rows: [Explanation.Row] = []
        if let resting = heart.latestResting {
            rows.append(.init(label: String(localized: "Ruhepuls (\(Fmt.date(resting.day.startDate(in: .current))))"), value: "\(Fmt.number(resting.bpm)) bpm", emphasized: true))
        }
        if let hrv = heart.latestHRV {
            rows.append(.init(label: heart.hrvIsRMSSD ? String(localized: "HRV (RMSSD, Polar)") : String(localized: "HRV (SDNN)"), value: "\(Fmt.number(hrv.ms)) ms"))
        }
        if let low = heart.todayMin, let average = heart.todayAverage, let high = heart.todayMax {
            rows.append(.init(label: String(localized: "Puls heute (min/Ø/max)"), value: "\(Fmt.number(low)) / \(Fmt.number(average)) / \(Fmt.number(high))"))
        }
        if let cardioLoad {
            rows.append(.init(label: String(localized: "Cardio Load heute"), value: Fmt.number(cardioLoad), emphasized: true))
        }
        if let cardioLoadAverage7 {
            rows.append(.init(label: String(localized: "Cardio Load Ø 7 Tage"), value: Fmt.number(cardioLoadAverage7)))
        }
        if let pulseMinutes {
            rows.append(.init(label: String(localized: "Minuten mit Pulsdaten heute"), value: String(pulseMinutes)))
        }
        return Explanation(
            title: String(localized: "Herz"),
            summary: String(localized: "Werte aus Apple Health. Was angezeigt wird, hängt davon ab, was dein Tracker überträgt."),
            rows: rows,
            notes: [
                String(localized: "Ruhepuls: MUKI vergleicht die letzten 3 Tage mit deinem eigenen Mittel der 30 Tage davor. Ab 5 Schlägen mehr gibt es einen freundlichen Hinweis – das ist kein Befund, nur ein Blick auf deinen Trend."),
                String(localized: "Cardio Load: Herz-Kreislauf-Belastung nach dem TRIMP-Verfahren (Banister), wie Polar es nutzt – Minuten × Anteil der Herzfrequenz-Reserve × Gewichtung, die mit dem Puls stark steigt. Jede Minute über deinem Ruhepuls zählt mit – je höher der Puls, desto stärker. Maximalpuls geschätzt mit 208 − 0,7 × Alter (Tanaka). MUKI rechnet selbst aus deinen Pulsdaten, deshalb können die Werte von der Polar-App abweichen."),
                String(localized: "HRV (Herzfrequenzvariabilität) schwankt stark von Tag zu Tag und zwischen Menschen. Aussagekräftig ist nur dein eigener Verlauf."),
                PolarSettings.isConnected
                    ? String(localized: "Mit Polar AccessLink ergänzt MUKI den Pulsverlauf um Polars 5-Minuten-Werte, wo Apple Health nichts hat. Fehlen Ruhepuls oder HRV in Apple Health, kommen sie aus Nightly Recharge (Ø Puls und HRV der Nacht).")
                    : String(localized: "Polar überträgt je nach Gerät den Puls oft nur während des Trainings. Dann fehlen Ruhepuls und HRV."),
                String(localized: "MUKI stellt keine Diagnose. Bei Beschwerden bitte ärztlich abklären lassen."),
            ],
            source: PolarSettings.isConnected
                ? String(localized: "Apple Health (\(AppSettings.tracker.displayName)) und Polar AccessLink (Polar Flow)")
                : String(localized: "Apple Health (\(AppSettings.tracker.displayName))")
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


/// Puls heute so, wie er war: 5-Minuten-Werte als Linie, Tagesschnitt gestrichelt, Spitzen als Punkte.
/// Die Skala richtet sich nach deinen Werten (keine feste Untergrenze).
/// Ohne Minutenwerte (ältere Daten) dienen die Stundenwerte als Ersatz.
struct HeartDayChart: View {
    let heart: HeartSummary
    var curve: [MeasuredValue] = []

    /// Kurve: echte Werte, sonst Stunden-Mittel.
    private var points: [MeasuredValue] {
        curve.count >= 2 ? curve : heart.todayHourly.map { MeasuredValue(date: $0.hour, value: $0.average) }
    }

    private var peakPoints: [MeasuredValue] {
        guard let average = heart.todayAverage else { return [] }
        if curve.count >= 2 { return PulseCurve.peaks(curve, average: average) }
        return heart.peaks().map { MeasuredValue(date: $0.hour, value: $0.max) }
    }

    var body: some View {
        let points = points
        let peaks = peakPoints
        let low = max((points.map(\.value).min() ?? 50) - 8, 30)
        let high = max(points.map(\.value).max() ?? 100, peaks.map(\.value).max() ?? 0) + 15
        Chart {
            ForEach(points, id: \.date) { point in
                AreaMark(
                    x: .value("Uhrzeit", point.date),
                    yStart: .value("Basis", low),
                    yEnd: .value("Puls", point.value)
                )
                .foregroundStyle(.linearGradient(colors: [.pink.opacity(0.3), .pink.opacity(0.03)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Uhrzeit", point.date), y: .value("Puls", point.value))
                    .foregroundStyle(.pink)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
            }
            if let average = heart.todayAverage {
                RuleMark(y: .value("Tagesschnitt", average))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundStyle(.secondary)
                    .annotation(position: .top, alignment: .leading) {
                        Text("Ø \(Fmt.number(average))").font(.caption2).foregroundStyle(.secondary)
                    }
            }
            ForEach(peaks, id: \.date) { peak in
                PointMark(x: .value("Uhrzeit", peak.date), y: .value("Spitze", peak.value))
                    .foregroundStyle(.pink)
                    .symbolSize(36)
                    .annotation(position: .top) {
                        Text(Fmt.number(peak.value)).font(.caption2.weight(.semibold)).monospacedDigit()
                    }
            }
        }
        .chartYScale(domain: low...high)
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour, count: 6)) { _ in
                AxisValueLabel(format: .dateTime.hour())
            }
        }
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) }
        .accessibilityLabel("Puls heute")
        .accessibilityValue(accessibilityText(peaks))
    }

    private func accessibilityText(_ peaks: [MeasuredValue]) -> String {
        var parts: [String] = []
        if let average = heart.todayAverage { parts.append(String(localized: "Durchschnitt \(Fmt.number(average)) Schläge pro Minute")) }
        if let top = peaks.max(by: { $0.value < $1.value }) {
            parts.append(String(localized: "Spitze \(Fmt.number(top.value)) um \(Fmt.time(top.date))"))
        }
        return parts.joined(separator: ", ")
    }
}
