import Charts
import MUKICore
import SwiftUI

extension SleepAnalysis.Rating {
    var title: String {
        switch self {
        case .good: String(localized: "Gut")
        case .okay: String(localized: "Okay")
        case .low: String(localized: "Ausbaufähig")
        }
    }

    var systemImage: String {
        switch self {
        case .good: "moon.stars.fill"
        case .okay: "moon.fill"
        case .low: "moon.zzz"
        }
    }

    /// Kein Rot – „ausbaufähig“ ist neutral grau.
    var tint: Color {
        switch self {
        case .good: Theme.accent
        case .okay: Theme.neutralEstimate
        case .low: .secondary
        }
    }
}

extension SleepSegment.Stage {
    var title: String {
        switch self {
        case .deep: String(localized: "Tief")
        case .core: String(localized: "Leicht")
        case .rem: String(localized: "REM")
        case .awake: String(localized: "Wach")
        case .asleep: String(localized: "Schlaf")
        case .inBed: String(localized: "Im Bett")
        }
    }

    var color: Color {
        switch self {
        case .deep: .indigo
        case .core: .blue
        case .rem: .teal
        case .awake: .orange.opacity(0.7)
        case .asleep, .inBed: .blue
        }
    }
}

enum SleepTexts {
    static func headline(_ evaluation: SleepAnalysis.Evaluation) -> String {
        switch evaluation.overall {
        case .good: String(localized: "Gut geschlafen – beste Voraussetzung für Training und Erholung.")
        case .okay: String(localized: "Ganz ordentlich geschlafen.")
        case .low:
            if evaluation.duration == .low {
                String(localized: "Etwas kurze Nacht. Kurze Nächte machen oft mehr Hunger – sei heute nachsichtig mit dir, und vielleicht klappt es heute Abend etwas früher.")
            } else if evaluation.regularity == .low {
                String(localized: "Deine Schlafzeiten schwanken gerade stark. Ähnliche Zeiten – auch am Wochenende – helfen deinem Körper.")
            } else {
                String(localized: "Die Nacht war etwas unruhig.")
            }
        }
    }

    static func hours(_ interval: TimeInterval) -> String {
        let minutes = Int((interval / 60).rounded())
        return String(localized: "\(minutes / 60):\(String(format: "%02d", minutes % 60)) h")
    }

    static func explanation(nights: [SleepNight], evaluation: SleepAnalysis.Evaluation?) -> Explanation {
        guard let last = nights.last, let evaluation else {
            return Explanation(
                title: String(localized: "Schlaf"),
                summary: String(localized: "Noch keine Schlafdaten in Apple Health. Polar Flow (oder dein Tracker) muss Schlaf an Apple Health übertragen, und MUKI braucht Lesezugriff (Health-App → Profil → Apps → MUKI → Schlaf).")
            )
        }
        var rows: [Explanation.Row] = [
            .init(label: String(localized: "Geschlafen"), value: hours(last.asleep), emphasized: true),
            .init(label: String(localized: "Im Bett"), value: hours(last.inBed)),
        ]
        if let efficiency = last.efficiency {
            rows.append(.init(label: String(localized: "Effizienz"), value: Fmt.percent(fraction: efficiency, decimals: 0)))
        }
        if let average = evaluation.averageAsleep {
            rows.append(.init(label: String(localized: "Ø letzte \(min(nights.count, 7)) Nächte"), value: hours(average)))
        }
        if let sri = evaluation.sleepRegularityIndex {
            rows.append(.init(label: String(localized: "Regelmäßigkeit (SRI)"), value: Fmt.number(sri)))
        }
        return Explanation(
            title: String(localized: "Schlaf"),
            summary: String(localized: "Nacht auf \(Fmt.weekday(last.day.startDate(in: .current))): \(Fmt.time(last.start))–\(Fmt.time(last.end)). Bewertet werden Dauer, Effizienz und Regelmäßigkeit – die schwächste zählt fürs Gesamtbild."),
            rows: rows,
            formula: String(localized: "Effizienz = geschlafen ÷ im Bett\nSRI = −100 + 200 × Anteil gleicher Zustände (Schlaf/Wach) im Abstand von 24 h"),
            notes: [
                String(localized: "Dauer: Für Erwachsene werden 7–9 Stunden empfohlen (ab 65: 7–8). Unter 7 Stunden gilt als zu kurz, wenn es öfter vorkommt."),
                String(localized: "Effizienz: Ab etwa 85 % gilt die Zeit im Bett als gut genutzt."),
                String(localized: "Regelmäßigkeit: In einer großen Studie (UK Biobank) hing regelmäßiger Schlaf stärker mit Gesundheit zusammen als die reine Dauer. Werte ab ca. 80 sind regelmäßig – das ist eine Orientierung, kein Grenzwert."),
                String(localized: "Schlafphasen von Fitness-Trackern sind Schätzungen aus Bewegung und Puls, nicht so genau wie im Schlaflabor."),
                String(localized: "MUKI stellt keine Diagnose. Bei anhaltenden Schlafproblemen ist ärztlicher Rat die richtige Adresse."),
            ],
            source: String(localized: "Watson et al. 2015 (AASM/SRS) · Hirshkowitz et al. 2015 (NSF) · Phillips et al. 2017 · Windred et al. 2024")
        )
    }
}

/// Schlafring: geschlafen vs. Schlafziel (8 h), wie der Kalorienring.
struct SleepRing: View {
    let asleep: TimeInterval
    var goalHours: Double = SleepGoal.defaultHours
    var lineWidth: CGFloat = 12

    private var progress: Double { SleepGoal.progress(asleep: asleep, goalHours: goalHours) }

    var body: some View {
        ZStack {
            Circle().stroke(Color.indigo.opacity(0.15), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(progress, 1))
                .stroke(Color.indigo, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Image(systemName: "moon.fill").font(.caption).foregroundStyle(.indigo)
                Text(SleepTexts.hours(asleep))
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text("von \(Fmt.number(goalHours)) h").font(.caption2).foregroundStyle(.secondary)
            }
            .padding(lineWidth)
        }
        .animation(.smooth, value: asleep)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Schlaf")
        .accessibilityValue("\(SleepTexts.hours(asleep)) von \(Fmt.number(goalHours)) Stunden")
    }
}

/// Schlaf-Karte auf „Heute“: Ring links, Details rechts.
struct SleepTodayCard: View {
    let nights: [SleepNight]
    let evaluation: SleepAnalysis.Evaluation?
    let onTap: () -> Void

    var body: some View {
        Card(action: onTap) {
            VStack(alignment: .leading, spacing: 10) {
                CardHeader(title: String(localized: "Schlaf"), systemImage: "bed.double")
                if let last = nights.last, let evaluation {
                    HStack(spacing: Theme.spacing) {
                        SleepRing(asleep: last.asleep)
                            .frame(width: 120, height: 120)
                        VStack(alignment: .leading, spacing: 6) {
                            Label(evaluation.overall.title, systemImage: evaluation.overall.systemImage)
                                .font(.headline)
                                .foregroundStyle(evaluation.overall.tint)
                            Text(caption(last))
                                .font(.footnote).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            if let efficiency = last.efficiency {
                                Text("Effizienz \(Fmt.percent(fraction: efficiency, decimals: 0))")
                                    .font(.footnote).monospacedDigit()
                            }
                            if last.hasStages { StageBar(night: last).frame(height: 8) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    Text("Noch keine Schlafdaten in Apple Health").foregroundStyle(.secondary)
                }
            }
        }
    }

    private func caption(_ night: SleepNight) -> String {
        let isLastNight = night.day == DayKey(.now, calendar: .current)
        let when = isLastNight ? String(localized: "Letzte Nacht") : String(localized: "Nacht auf \(Fmt.date(night.day.startDate(in: .current)))")
        return "\(when) · \(Fmt.time(night.start))–\(Fmt.time(night.end))"
    }
}

/// Große Karte im Körper-Tab.
struct SleepBodyCard: View {
    let nights: [SleepNight]
    let evaluation: SleepAnalysis.Evaluation?
    let rangeDays: Int
    let onTap: () -> Void

    private var shown: [SleepNight] { Array(nights.suffix(min(rangeDays, 30))) }

    var body: some View {
        Card(action: onTap) {
            VStack(alignment: .leading, spacing: 12) {
                CardHeader(title: String(localized: "Schlaf"), systemImage: "bed.double")
                if let last = nights.last, let evaluation {
                    HStack(spacing: Theme.spacing) {
                        SleepRing(asleep: last.asleep).frame(width: 130, height: 130)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Letzte Nacht").font(.subheadline).foregroundStyle(.secondary)
                            Text("\(Fmt.time(last.start))–\(Fmt.time(last.end))").font(.headline).monospacedDigit()
                            if let average = evaluation.averageAsleep {
                                Text("Ø 7 Nächte: \(SleepTexts.hours(average))").font(.subheadline).monospacedDigit()
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Text(SleepTexts.headline(evaluation))
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { chips(evaluation) }
                        VStack(alignment: .leading, spacing: 6) { chips(evaluation) }
                    }
                    if last.hasStages {
                        StageBar(night: last).frame(height: 12)
                        StageLegend(night: last)
                    }
                    SleepChart(nights: shown).frame(height: 140)
                    Text("Linie bei 7 Stunden – darüber ist für Erwachsene der empfohlene Bereich.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Noch keine Schlafdaten. Prüfe, ob Polar Flow Schlaf an Apple Health überträgt und MUKI Lesezugriff auf „Schlaf“ hat.")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private func chips(_ evaluation: SleepAnalysis.Evaluation) -> some View {
        chip(String(localized: "Dauer"), evaluation.duration)
        if let efficiency = evaluation.efficiency { chip(String(localized: "Effizienz"), efficiency) }
        if let regularity = evaluation.regularity { chip(String(localized: "Regelmäßig"), regularity) }
    }

    private func chip(_ title: String, _ rating: SleepAnalysis.Rating) -> some View {
        Label("\(title): \(rating.title)", systemImage: rating.systemImage)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .foregroundStyle(rating.tint)
            .background(rating.tint.opacity(0.12), in: .capsule)
    }
}

/// Anteile der Schlafphasen als Balken.
struct StageBar: View {
    let night: SleepNight
    private let order: [SleepSegment.Stage] = [.deep, .core, .rem, .awake]

    var body: some View {
        let total = order.compactMap { night.stages[$0] }.reduce(0, +)
        GeometryReader { proxy in
            HStack(spacing: 2) {
                ForEach(order, id: \.self) { stage in
                    if let value = night.stages[stage], total > 0 {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(stage.color)
                            .frame(width: max(2, (proxy.size.width - 6) * value / total))
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Schlafphasen")
        .accessibilityValue(order.compactMap { stage in
            night.stages[stage].map { "\(stage.title) \(SleepTexts.hours($0))" }
        }.joined(separator: ", "))
    }
}

struct StageLegend: View {
    let night: SleepNight

    var body: some View {
        HStack(spacing: 12) {
            ForEach([SleepSegment.Stage.deep, .core, .rem, .awake], id: \.self) { stage in
                if let value = night.stages[stage] {
                    HStack(spacing: 4) {
                        Circle().fill(stage.color).frame(width: 8, height: 8)
                        Text("\(stage.title) \(SleepTexts.hours(value))").font(.caption2).monospacedDigit()
                    }
                }
            }
        }
        .foregroundStyle(.secondary)
    }
}

/// Schlafdauer je Nacht mit Linie bei 7 Stunden.
struct SleepChart: View {
    let nights: [SleepNight]

    var body: some View {
        Chart {
            ForEach(nights, id: \.day) { night in
                BarMark(
                    x: .value("Nacht", night.day.startDate(in: .current), unit: .day),
                    y: .value("Stunden", night.asleep / 3600)
                )
                .foregroundStyle(night.asleep >= 7 * 3600 ? Theme.accent : Theme.neutralEstimate)
                .cornerRadius(3)
            }
            RuleMark(y: .value("Empfehlung", 7))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .foregroundStyle(.secondary)
        }
        .chartYScale(domain: 0...max(10, (nights.map(\.asleep).max() ?? 0) / 3600 + 0.5))
        .chartYAxis { AxisMarks(position: .trailing, values: [0, 5, 7, 9]) }
        .accessibilityLabel("Schlafdauer der letzten \(nights.count) Nächte")
    }
}
