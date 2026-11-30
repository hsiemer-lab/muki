import Charts
import MUKICore
import SwiftUI

extension HeartHealth.Rating {
    var title: String {
        switch self {
        case .good: String(localized: "Gut")
        case .okay: String(localized: "Im üblichen Bereich")
        case .attention: String(localized: "Im Blick behalten")
        case .checkWithDoctor: String(localized: "Ärztlich abklären")
        }
    }

    var tint: Color {
        switch self {
        case .good: Theme.accent
        case .okay: Theme.neutralEstimate
        case .attention: .orange
        case .checkWithDoctor: .orange
        }
    }

    var systemImage: String {
        switch self {
        case .good: "checkmark.circle.fill"
        case .okay: "circle.fill"
        case .attention: "exclamationmark.circle"
        case .checkWithDoctor: "stethoscope"
        }
    }
}

/// Eine Zeile der Herzgesundheit.
struct HeartMetric: Identifiable {
    let id: String
    let title: String
    let systemImage: String
    let value: String
    let detail: String?
    let rating: HeartHealth.Rating?
    let series: [(date: Date, value: Double)]
    let explanation: Explanation
}

/// Baut die Kennzahlen aus den Daten – nur, was dein Gerät liefert.
enum HeartHealthBuilder {
    static func metrics(_ data: HeartHealthData, today: DayKey, calendar: Calendar = .current) -> (shown: [HeartMetric], missing: [String]) {
        var shown: [HeartMetric] = []
        var missing: [String] = []
        let weekAgo = today.adding(days: -7, calendar: calendar).startDate(in: calendar)

        func daySeries(_ byDay: [DayKey: Double]) -> [(date: Date, value: Double)] {
            byDay.sorted { $0.key < $1.key }.suffix(60).map { ($0.key.startDate(in: calendar), $0.value) }
        }
        func trendText(_ byDay: [DayKey: Double], higherIsBetter: Bool) -> String? {
            switch HeartHealth.personalTrend(byDay, today: today, calendar: calendar) {
            case .higher(let percent):
                higherIsBetter
                    ? String(localized: "\(Fmt.number(percent)) % höher als dein Schnitt – gut erholt")
                    : String(localized: "\(Fmt.number(percent)) % höher als dein Schnitt")
            case .lower(let percent):
                higherIsBetter
                    ? String(localized: "\(Fmt.number(percent)) % niedriger als dein Schnitt – vielleicht etwas mehr Erholung")
                    : String(localized: "\(Fmt.number(percent)) % niedriger als dein Schnitt – gute Entwicklung")
            case .stable: String(localized: "Stabil gegenüber deinem Schnitt")
            case .notEnoughData: nil
            }
        }

        // Ruhepuls
        if let latest = data.restingByDay.max(by: { $0.key < $1.key }) {
            shown.append(HeartMetric(
                id: "resting", title: String(localized: "Ruhepuls"), systemImage: "heart",
                value: "\(Fmt.number(latest.value)) bpm",
                detail: trendText(data.restingByDay, higherIsBetter: false),
                rating: HeartHealth.restingRating(latest.value),
                series: daySeries(data.restingByDay),
                explanation: Explanation(
                    title: String(localized: "Ruhepuls"),
                    summary: String(localized: "Puls in völliger Ruhe, meist nachts oder morgens gemessen. Ein niedriger Ruhepuls spricht oft für ein trainiertes Herz."),
                    notes: [
                        String(localized: "Normbereich für Erwachsene: 60–100 Schläge pro Minute; bei Trainierten oft darunter."),
                        String(localized: "Eine Meta-Analyse mit über 1,2 Mio. Menschen fand je 10 Schläge mehr ein etwa 9 % höheres Sterberisiko (Zhang et al. 2016). Ausdauertraining senkt den Ruhepuls."),
                        String(localized: "Kurzfristig steigt er nach wenig Schlaf, Alkohol, Stress oder bei Infekten – deshalb zählt dein Trend."),
                        String(localized: "Über 100 in Ruhe oder unter 40 mit Schwindel: bitte ärztlich abklären lassen."),
                    ],
                    source: String(localized: "Zhang D. et al., CMAJ 2016")
                )
            ))
        } else { missing.append(String(localized: "Ruhepuls")) }

        // HRV
        if let latest = data.hrvByDay.max(by: { $0.key < $1.key }) {
            shown.append(HeartMetric(
                id: "hrv", title: String(localized: "Herzfrequenzvariabilität"), systemImage: "waveform.path.ecg",
                value: "\(Fmt.number(latest.value)) ms",
                detail: trendText(data.hrvByDay, higherIsBetter: true),
                rating: nil,
                series: daySeries(data.hrvByDay),
                explanation: Explanation(
                    title: String(localized: "Herzfrequenzvariabilität (HRV)"),
                    summary: String(localized: "Wie stark die Abstände zwischen den Herzschlägen schwanken. Mehr Variabilität bedeutet meist ein gut erholtes, anpassungsfähiges Nervensystem."),
                    notes: [
                        String(localized: "HRV ist sehr individuell und hängt stark von Alter und Gerät ab. Allgemeine Grenzwerte gibt es nicht – MUKI vergleicht nur mit deinem eigenen Schnitt der letzten Wochen."),
                        String(localized: "Niedrige HRV hängt in Studien mit höherem Herz-Kreislauf-Risiko zusammen; kurzfristig sinkt sie nach hartem Training, Alkohol, wenig Schlaf oder Stress."),
                        String(localized: "Apple Health speichert SDNN aus kurzen Messungen – Werte anderer Apps (RMSSD) sind nicht direkt vergleichbar."),
                    ],
                    source: String(localized: "Hillebrand S. et al., Europace 2013")
                )
            ))
        } else { missing.append(String(localized: "Herzfrequenzvariabilität")) }

        // VO2max
        if let latest = data.vo2max.last {
            let mets = HeartHealth.mets(vo2max: latest.value)
            var detail = String(localized: "≈ \(Fmt.number(mets, decimals: 1)) MET")
            if let first = data.vo2max.first, data.vo2max.count >= 2 {
                detail += " · " + String(localized: "\(Fmt.number(latest.value - first.value, decimals: 1)) seit \(Fmt.date(first.date))")
            }
            shown.append(HeartMetric(
                id: "vo2", title: String(localized: "Cardio-Fitness (VO₂max)"), systemImage: "lungs",
                value: "\(Fmt.number(latest.value, decimals: 1)) ml/kg/min",
                detail: detail, rating: nil,
                series: data.vo2max.map { ($0.date, $0.value) },
                explanation: Explanation(
                    title: String(localized: "Cardio-Fitness (VO₂max)"),
                    summary: String(localized: "Wie viel Sauerstoff dein Körper bei voller Belastung aufnehmen kann – einer der stärksten Gesundheitsmarker überhaupt."),
                    notes: [
                        String(localized: "Je 1 MET mehr (3,5 ml/kg/min) war in einer großen Meta-Analyse mit etwa 13 % weniger Sterblichkeit und 15 % weniger Herz-Kreislauf-Erkrankungen verbunden (Kodama et al. 2009)."),
                        String(localized: "Die Uhr schätzt den Wert aus Puls und Tempo beim Gehen, Laufen oder Wandern draußen – kein Labortest, aber gut für den Verlauf."),
                        String(localized: "Steigern lässt er sich am besten mit Ausdauer, auch mit kurzen intensiven Intervallen."),
                    ],
                    source: String(localized: "Kodama S. et al., JAMA 2009")
                )
            ))
        } else { missing.append(String(localized: "Cardio-Fitness (VO₂max)")) }

        // Blutdruck
        let readings = data.bloodPressure.map { (date: $0.date, systolic: $0.systolic, diastolic: $0.diastolic) }
        if let average = HeartHealth.averageBloodPressure(readings, since: weekAgo) ?? HeartHealth.averageBloodPressure(readings, since: .distantPast) {
            let category = HeartHealth.bloodPressureCategory(systolic: average.systolic, diastolic: average.diastolic)
            let (rating, label): (HeartHealth.Rating, String) = switch category {
            case .nonElevated: (.good, String(localized: "Nicht erhöht"))
            case .elevated: (.attention, String(localized: "Erhöht (120–139 / 70–89)"))
            case .hypertension: (.checkWithDoctor, String(localized: "Bluthochdruck-Bereich (≥ 140 / 90)"))
            }
            shown.append(HeartMetric(
                id: "bp", title: String(localized: "Blutdruck"), systemImage: "gauge.with.dots.needle.33percent",
                value: "\(Fmt.number(average.systolic)) / \(Fmt.number(average.diastolic)) mmHg",
                detail: String(localized: "\(label) · Ø aus \(average.count) Messungen"),
                rating: rating,
                series: data.bloodPressure.map { ($0.date, $0.systolic) },
                explanation: Explanation(
                    title: String(localized: "Blutdruck"),
                    summary: String(localized: "Einteilung nach den Leitlinien der Europäischen Kardiologen (ESC 2024)."),
                    rows: [
                        .init(label: String(localized: "Nicht erhöht"), value: "< 120 / 70"),
                        .init(label: String(localized: "Erhöht"), value: "120–139 / 70–89"),
                        .init(label: String(localized: "Bluthochdruck"), value: "≥ 140 / 90"),
                    ],
                    notes: [
                        String(localized: "Maßgeblich ist der Mittelwert mehrerer Messungen zu Hause, nicht ein Einzelwert. Am besten morgens und abends, nach 5 Minuten Ruhe im Sitzen."),
                        String(localized: "Bei Werten im Bluthochdruck-Bereich oder dauerhaft „erhöht“ bitte mit der Hausärztin oder dem Hausarzt sprechen."),
                        String(localized: "Bewegung, weniger Salz und Alkohol sowie Gewichtsabnahme senken den Blutdruck messbar."),
                    ],
                    source: String(localized: "ESC Guidelines for Elevated Blood Pressure and Hypertension 2024")
                )
            ))
        } else { missing.append(String(localized: "Blutdruck")) }

        // Gehpuls
        if let latest = data.walkingByDay.max(by: { $0.key < $1.key }) {
            shown.append(HeartMetric(
                id: "walking", title: String(localized: "Ø Puls beim Gehen"), systemImage: "figure.walk",
                value: "\(Fmt.number(latest.value)) bpm",
                detail: trendText(data.walkingByDay, higherIsBetter: false), rating: nil,
                series: daySeries(data.walkingByDay),
                explanation: Explanation(
                    title: String(localized: "Ø Puls beim Gehen"),
                    summary: String(localized: "Dein Puls bei normalem Gehtempo. Sinkt er über Wochen, ist dein Herz-Kreislauf-System fitter geworden."),
                    notes: [String(localized: "Es gibt keine festen Normwerte – aussagekräftig ist dein eigener Verlauf.")]
                )
            ))
        } else { missing.append(String(localized: "Ø Puls beim Gehen")) }

        // Erholung
        if let latest = data.recovery.last {
            shown.append(HeartMetric(
                id: "recovery", title: String(localized: "Puls-Erholung (1 Min.)"), systemImage: "arrow.down.heart",
                value: String(localized: "−\(Fmt.number(latest.value)) bpm"),
                detail: String(localized: "nach dem Training am \(Fmt.date(latest.date))"),
                rating: HeartHealth.recoveryRating(dropBpm: latest.value),
                series: data.recovery.map { ($0.date, $0.value) },
                explanation: Explanation(
                    title: String(localized: "Puls-Erholung"),
                    summary: String(localized: "Wie schnell der Puls in der ersten Minute nach Belastung fällt. Ein schneller Abfall zeigt ein gut reguliertes Herz."),
                    notes: [
                        String(localized: "In einer großen Studie war ein Abfall von 12 Schlägen oder weniger mit einem etwa doppelten Sterberisiko verbunden (Cole et al. 1999)."),
                        String(localized: "Uhren messen ohne standardisiertes Auslaufen – einzelne Werte schwanken. Achte auf den Verlauf über mehrere Trainings."),
                    ],
                    source: String(localized: "Cole C. R. et al., NEJM 1999")
                )
            ))
        } else { missing.append(String(localized: "Puls-Erholung")) }

        // Sauerstoff
        let recentOxygen = data.oxygen.filter { $0.date >= weekAgo }
        if !recentOxygen.isEmpty {
            let average = recentOxygen.map(\.value).reduce(0, +) / Double(recentOxygen.count) * 100
            shown.append(HeartMetric(
                id: "spo2", title: String(localized: "Sauerstoffsättigung"), systemImage: "drop.degreesign",
                value: "\(Fmt.number(average)) %", detail: String(localized: "Ø 7 Tage"),
                rating: HeartHealth.oxygenRating(percent: average),
                series: data.oxygen.map { ($0.date, $0.value * 100) },
                explanation: Explanation(
                    title: String(localized: "Sauerstoffsättigung (SpO₂)"),
                    summary: String(localized: "Anteil des Blutfarbstoffs, der Sauerstoff transportiert."),
                    notes: [
                        String(localized: "95–100 % sind normal. Im Schlaf und in großer Höhe sind etwas niedrigere Werte möglich; Messungen am Handgelenk sind ungenauer als beim Arzt."),
                        String(localized: "Wiederholt unter 90 % oder Atemnot: bitte ärztlich abklären lassen."),
                    ]
                )
            ))
        } else { missing.append(String(localized: "Sauerstoffsättigung")) }

        // Atemfrequenz
        if let latest = data.respiratoryByDay.max(by: { $0.key < $1.key }) {
            shown.append(HeartMetric(
                id: "resp", title: String(localized: "Atemfrequenz"), systemImage: "wind",
                value: String(localized: "\(Fmt.number(latest.value, decimals: 1)) / Min."),
                detail: trendText(data.respiratoryByDay, higherIsBetter: false),
                rating: HeartHealth.respiratoryRating(perMinute: latest.value),
                series: daySeries(data.respiratoryByDay),
                explanation: Explanation(
                    title: String(localized: "Atemfrequenz"),
                    summary: String(localized: "Atemzüge pro Minute, meist im Schlaf gemessen. Üblich sind 12–20."),
                    notes: [String(localized: "Ein deutlicher Anstieg gegenüber deinem Schnitt kann ein frühes Zeichen für einen Infekt sein.")]
                )
            ))
        } else { missing.append(String(localized: "Atemfrequenz")) }

        // Unregelmäßiger Herzrhythmus
        let recentEvents = data.irregularRhythmEvents.filter { $0 >= today.adding(days: -30, calendar: calendar).startDate(in: calendar) }
        if !recentEvents.isEmpty {
            shown.append(HeartMetric(
                id: "irregular", title: String(localized: "Unregelmäßiger Herzrhythmus"), systemImage: "bolt.heart",
                value: String(localized: "\(recentEvents.count) Mitteilung(en)"), detail: String(localized: "letzte 30 Tage"),
                rating: .checkWithDoctor, series: [],
                explanation: Explanation(
                    title: String(localized: "Unregelmäßiger Herzrhythmus"),
                    summary: String(localized: "Deine Uhr hat Hinweise auf einen unregelmäßigen Rhythmus erkannt, der auf Vorhofflimmern deuten kann."),
                    notes: [String(localized: "Das ist keine Diagnose. Bitte zeig die Mitteilungen deiner Ärztin oder deinem Arzt – Vorhofflimmern ist gut behandelbar, wenn es erkannt wird.")]
                )
            ))
        }

        return (shown, missing)
    }
}

/// Herzgesundheit im Körper-Tab.
struct HeartHealthCard: View {
    let data: HeartHealthData
    let activeMinutes: HeartHealth.ActiveMinutes?
    let today: DayKey
    var age: Int = 40
    var sex: Sex = .male
    let onExplain: (Explanation) -> Void

    var body: some View {
        let result = HeartHealthBuilder.metrics(data, today: today)
        Card {
            VStack(alignment: .leading, spacing: 14) {
                Label("Herzgesundheit", systemImage: "heart.text.square")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                HeartAtAGlance(data: data, today: today, age: age, sex: sex, onExplain: onExplain)
                if let activeMinutes {
                    Button { onExplain(Self.activeMinutesExplanation(activeMinutes)) } label: {
                        ActiveMinutesRow(minutes: activeMinutes)
                    }
                    .buttonStyle(.plain)
                }
                ForEach(result.shown) { metric in
                    Button { onExplain(metric.explanation) } label: { HeartMetricRow(metric: metric) }
                        .buttonStyle(.plain)
                    if metric.id != result.shown.last?.id { Divider() }
                }
                if !result.missing.isEmpty {
                    Text("Nicht in Apple Health: \(result.missing.joined(separator: ", ")). Diese Werte liefern z. B. Apple Watch oder ein Withings-Blutdruckmessgerät.")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("Orientierung nach aktuellen Studien und Leitlinien – keine Diagnose.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    static func activeMinutesExplanation(_ minutes: HeartHealth.ActiveMinutes) -> Explanation {
        Explanation(
            title: String(localized: "Aktive Herzminuten"),
            summary: String(localized: "Minuten der letzten 7 Tage, in denen dein Puls im moderaten oder intensiven Bereich lag – aus allen Pulsmessungen, auch außerhalb von Trainings."),
            rows: [
                .init(label: String(localized: "Moderat (40–59 % der Puls-Reserve)"), value: "\(Fmt.number(minutes.moderate)) Min."),
                .init(label: String(localized: "Intensiv (ab 60 %)"), value: "\(Fmt.number(minutes.vigorous)) Min."),
                .init(label: String(localized: "WHO-Äquivalent"), value: "\(Fmt.number(minutes.equivalent)) / 150 Min.", emphasized: true),
            ],
            formula: String(localized: "Puls-Reserve = (Puls − Ruhepuls) ÷ (Maximalpuls − Ruhepuls)\nÄquivalent = moderat + 2 × intensiv"),
            notes: [
                String(localized: "Die WHO empfiehlt Erwachsenen 150–300 Minuten moderate oder 75–150 Minuten intensive Bewegung pro Woche (oder eine Mischung). Jede Minute zählt – auch kurze Einheiten."),
                String(localized: "Maximalpuls geschätzt nach Tanaka (208 − 0,7 × Alter). Krafttraining zählt hier nur, soweit der Puls steigt – die WHO empfiehlt es zusätzlich an 2 Tagen pro Woche."),
            ],
            source: String(localized: "WHO Guidelines on Physical Activity 2020 · ACSM")
        )
    }
}

private struct ActiveMinutesRow: View {
    let minutes: HeartHealth.ActiveMinutes

    var body: some View {
        HStack(spacing: Theme.spacing) {
            ZStack {
                Circle().stroke(Color.pink.opacity(0.15), lineWidth: 10)
                Circle()
                    .trim(from: 0, to: min(minutes.progress, 1))
                    .stroke(Color.pink, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: "heart.fill").foregroundStyle(.pink)
            }
            .frame(width: 64, height: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Fmt.number(minutes.equivalent)) von 150 Min.")
                    .font(.headline).monospacedDigit()
                Text("Aktive Herzminuten diese Woche (WHO)")
                    .font(.caption).foregroundStyle(.secondary)
                Text(minutes.progress >= 1
                    ? String(localized: "Wochenempfehlung erreicht – stark!")
                    : String(localized: "Noch \(Fmt.number(max(0, 150 - minutes.equivalent))) Min. bis zur Empfehlung – zügiges Gehen zählt schon."))
                    .font(.caption)
                    .foregroundStyle(minutes.progress >= 1 ? Theme.accent : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct HeartMetricRow: View {
    let metric: HeartMetric

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Label(metric.title, systemImage: metric.systemImage)
                    .font(.subheadline)
                Spacer(minLength: 8)
                Text(metric.value).font(.subheadline.weight(.semibold)).monospacedDigit()
            }
            HStack(alignment: .center, spacing: 8) {
                if let rating = metric.rating {
                    Label(rating.title, systemImage: rating.systemImage)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(rating.tint)
                }
                if let detail = metric.detail {
                    Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 0)
                if metric.series.count >= 3 {
                    Chart(Array(metric.series.enumerated()), id: \.offset) { item in
                        LineMark(x: .value("Zeit", item.element.date), y: .value("Wert", item.element.value))
                            .foregroundStyle(.pink)
                            .interpolationMethod(.monotone)
                    }
                    .chartXAxis(.hidden)
                    .chartYAxis(.hidden)
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(width: 70, height: 24)
                    .accessibilityHidden(true)
                }
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Zeigt Einordnung und Quellen")
    }
}
