import MUKICore
import SwiftUI

// MARK: - Körperfigur

/// Silhouette aus den Proportionen (Höhe 200 Einheiten, symmetrisch). Glatte Kontur über Mittelpunkt-Kurven.
struct BodyOutline: Shape {
    let proportions: BodyFigure.Proportions
    /// Arme liegen an dieser Kontur an (die Magermasse nutzt die Außenkontur, damit die Arme übereinanderliegen).
    var armAnchor: BodyFigure.Proportions?

    func path(in rect: CGRect) -> Path {
        let scale = rect.height / 200
        let p = proportions
        func point(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: rect.midX + x * scale, y: rect.minY + y * scale)
        }
        var path = Path()

        // Kopf
        path.addEllipse(in: CGRect(x: rect.midX - 10.5 * scale, y: rect.minY, width: 21 * scale, height: 25 * scale))

        // Rumpf und Beine (rechte Hälfte, dann gespiegelt)
        let legCenter = p.hips - p.thigh
        let innerThigh = max(legCenter - p.thigh * 0.85, 0.4)
        let right: [(Double, Double)] = [
            (p.neck, 24), (p.neck, 31),
            (p.shoulders * 0.75, 35), (p.shoulders, 41),
            (p.chest, 56), (p.waist, 84), (p.hips, 102),
            (legCenter + p.thigh, 118), (legCenter + p.calf * 1.05, 150),
            (legCenter + p.calf * 1.1, 163), (legCenter + p.calf * 0.5, 189), (legCenter + p.calf * 0.75, 198),
            (legCenter - p.calf * 0.35, 198), (legCenter - p.calf * 0.4, 189),
            (legCenter - p.calf * 0.75, 163), (legCenter - p.calf * 0.7, 150),
            (innerThigh, 122), (0, 112),
        ]
        let left = right.reversed().map { (-$0.0, $0.1) }
        addSmooth(&path, (right + left.dropFirst()).map { point($0.0, $0.1) })

        // Arme: liegen außen am Körper an (bei mehr Bauch weiter außen)
        let a = armAnchor ?? p
        for side in [1.0, -1.0] {
            let shoulderX = max(a.shoulders - a.upperArm * 0.4, a.chest + a.upperArm + 0.5)
            let elbowX = max(shoulderX + 1.5, a.waist + a.upperArm * 0.9 + 0.5)
            let wristX = max(elbowX + 1, a.hips + a.forearm + 0.8)
            let arm: [(Double, Double)] = [
                (shoulderX - p.upperArm * 0.6, 38), (shoulderX + p.upperArm, 44),
                (elbowX + p.upperArm * 0.85, 82), (wristX + p.forearm, 110), (wristX + p.forearm * 0.9, 124),
                (wristX - p.forearm * 0.6, 126), (wristX - p.forearm, 110),
                (elbowX - p.upperArm * 0.8, 82), (shoulderX - p.upperArm, 52),
            ]
            addSmooth(&path, arm.map { point($0.0 * side, $0.1) })
        }
        return path
    }

    private func addSmooth(_ path: inout Path, _ points: [CGPoint]) {
        guard points.count > 2 else { return }
        func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        path.move(to: mid(points[points.count - 1], points[0]))
        for index in points.indices {
            let next = points[(index + 1) % points.count]
            path.addQuadCurve(to: mid(points[index], next), control: points[index])
        }
        path.closeSubpath()
    }
}

/// Figur mit Magermasse (kräftig) und Fettmasse (hell), gestrichelt der Stand vor 30 Tagen.
struct BodyFigureView: View {
    let current: BodyFigure.Proportions
    let lean: BodyFigure.Proportions
    let previous: BodyFigure.Proportions?

    var body: some View {
        ZStack {
            BodyOutline(proportions: current)
                .fill(Theme.accent.opacity(0.22))
            BodyOutline(proportions: lean, armAnchor: current)
                .fill(Theme.accent.gradient)
            if let previous {
                BodyOutline(proportions: previous)
                    .stroke(.secondary, style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
            }
        }
        .aspectRatio(0.62, contentMode: .fit)
        .animation(.spring(duration: 0.8), value: current)
        .accessibilityHidden(true)
    }
}

// MARK: - Herz auf einen Blick

/// Waagerechte Skala mit Markierung – ohne Ampelfarben, mit eingefärbtem „üblichen Bereich“.
struct ScaleBar: View {
    let range: ClosedRange<Double>
    /// Hervorgehobener Bereich (z. B. dein üblicher Bereich oder 25.–75. Perzentil).
    let band: ClosedRange<Double>?
    let value: Double
    var ticks: [Double] = []

    private func position(_ x: Double, width: CGFloat) -> CGFloat {
        let clamped = min(max(x, range.lowerBound), range.upperBound)
        return CGFloat((clamped - range.lowerBound) / (range.upperBound - range.lowerBound)) * width
    }

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary).frame(height: 8)
                if let band {
                    Capsule().fill(Theme.accent.opacity(0.35))
                        .frame(width: max(position(band.upperBound, width: width) - position(band.lowerBound, width: width), 4), height: 8)
                        .offset(x: position(band.lowerBound, width: width))
                }
                ForEach(ticks, id: \.self) { tick in
                    Rectangle().fill(.secondary).frame(width: 1, height: 12)
                        .offset(x: position(tick, width: width))
                }
                Circle()
                    .fill(Theme.accent)
                    .overlay(Circle().stroke(.background, lineWidth: 2))
                    .frame(width: 16, height: 16)
                    .offset(x: position(value, width: width) - 8)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 18)
        .accessibilityHidden(true)
    }
}

/// Kopf der Herzgesundheits-Karte: Ruhepuls, HRV und Fitness (VO₂max) als einfache Skalen.
struct HeartAtAGlance: View {
    let data: HeartHealthData
    let today: DayKey
    let age: Int
    let sex: Sex
    let onExplain: (Explanation) -> Void

    private var calendar: Calendar { .current }

    private func recentMean(_ byDay: [DayKey: Double], days: Int = 7) -> Double? {
        let start = today.adding(days: -(days - 1), calendar: calendar)
        let values = byDay.filter { $0.key >= start && $0.key <= today }.map(\.value)
        return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    var body: some View {
        // Ø 7 Tage, sonst der letzte vorhandene Wert.
        let resting = recentMean(data.restingByDay) ?? data.restingByDay.max(by: { $0.key < $1.key })?.value
        let hrv = recentMean(data.hrvByDay) ?? data.hrvByDay.max(by: { $0.key < $1.key })?.value
        let hrvRange = HeartHealth.personalRange(Array(data.hrvByDay.values))
        let vo2 = data.vo2max.max(by: { $0.date < $1.date })?.value
        VStack(alignment: .leading, spacing: 16) {
            if let resting {
                Button { onExplain(Self.restingExplanation(resting)) } label: {
                    row(
                        title: String(localized: "Ruhepuls"), systemImage: "heart", value: "\(Fmt.number(resting)) bpm",
                        caption: String(localized: "Niedriger ist meist besser · üblich 50–80"),
                        bar: ScaleBar(range: 40...100, band: 50...80, value: resting, ticks: [60])
                    )
                }
                .buttonStyle(.plain)
            } else {
                placeholder(String(localized: "Ruhepuls"), systemImage: "heart")
            }
            if let hrv {
                Button { onExplain(Self.hrvExplanation(hrv, range: hrvRange)) } label: {
                    row(
                        title: String(localized: "HRV"), systemImage: "waveform.path.ecg", value: "\(Fmt.number(hrv)) ms",
                        caption: hrvRange == nil
                            ? String(localized: "Dein Bereich zeigt sich nach ein paar Tagen")
                            : String(localized: "Im Vergleich zu deinem eigenen Bereich"),
                        bar: ScaleBar(
                            range: max(0, (hrvRange?.low ?? hrv) * 0.6)...max((hrvRange?.high ?? hrv) * 1.4, hrv + 1),
                            band: hrvRange.map { $0.low...$0.high }, value: hrv,
                            ticks: hrvRange.map { [$0.median] } ?? []
                        )
                    )
                }
                .buttonStyle(.plain)
            } else {
                placeholder(String(localized: "HRV"), systemImage: "waveform.path.ecg")
            }
            if let vo2 {
                let percentiles = HeartHealth.vo2maxPercentiles(age: age, sex: sex)
                let percentile = HeartHealth.vo2maxPercentile(vo2, age: age, sex: sex)
                Button { onExplain(Self.vo2Explanation(vo2, percentile: percentile, percentiles: percentiles, age: age)) } label: {
                    row(
                        title: String(localized: "Fitness (VO₂max)"), systemImage: "lungs", value: Fmt.number(vo2, decimals: 1),
                        caption: String(localized: "Besser als etwa \(Fmt.number(percentile)) % deiner Altersgruppe"),
                        bar: ScaleBar(
                            range: (percentiles.p10 * 0.8)...(percentiles.p90 * 1.1),
                            band: percentiles.p25...percentiles.p75, value: vo2, ticks: [percentiles.p50]
                        )
                    )
                }
                .buttonStyle(.plain)
            } else {
                placeholder(String(localized: "Fitness (VO₂max)"), systemImage: "lungs")
            }
        }
    }

    /// Fehlender Wert: Skala grau, mit Hinweis, woher er kommen kann.
    private func placeholder(_ title: String, systemImage: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(title, systemImage: systemImage).font(.subheadline.weight(.medium))
                Spacer()
                Text("–").font(.title3.weight(.semibold)).foregroundStyle(.tertiary)
            }
            Capsule().fill(.quaternary).frame(height: 8)
            Text("Noch kein Wert in Apple Health – z. B. Apple Watch, Garmin oder WHOOP liefern ihn.")
                .font(.caption).foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func row(title: String, systemImage: String, value: String, caption: String, bar: ScaleBar) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Label(title, systemImage: systemImage).font(.subheadline.weight(.medium))
                Spacer()
                Text(value).font(.title3.weight(.semibold)).monospacedDigit()
            }
            bar
            Text(caption).font(.caption).foregroundStyle(.secondary)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityValue(caption)
    }

    static func restingExplanation(_ bpm: Double) -> Explanation {
        Explanation(
            title: String(localized: "Ruhepuls"),
            summary: String(localized: "Ø der letzten 7 Tage: \(Fmt.number(bpm)) Schläge pro Minute. Innerhalb des Normbereichs gehen niedrigere Werte meist mit besserer Fitness einher. Der Punkt zeigt deinen Wert, das grüne Band den üblichen Bereich."),
            notes: [String(localized: "Orientierung, keine Diagnose. Werte über 100 in Ruhe oder Beschwerden bitte ärztlich abklären.")],
            source: "Zhang et al. 2016, CMAJ; ESC"
        )
    }

    static func hrvExplanation(_ ms: Double, range: (low: Double, median: Double, high: Double)?) -> Explanation {
        var rows: [Explanation.Row] = [Explanation.Row(label: String(localized: "Ø 7 Tage"), value: "\(Fmt.number(ms)) ms", emphasized: true)]
        if let range {
            rows.append(Explanation.Row(label: String(localized: "Dein üblicher Bereich"), value: "\(Fmt.number(range.low))–\(Fmt.number(range.high)) ms"))
        }
        return Explanation(
            title: String(localized: "Herzfrequenzvariabilität (HRV)"),
            summary: String(localized: "Die HRV ist sehr individuell – Vergleiche mit anderen sagen wenig. Darum zeigt MUKI deinen eigenen Bereich (10.–90. Perzentil deiner Tageswerte der letzten 60 Tage). Liegt der Wert länger darunter, kann mehr Erholung guttun."),
            rows: rows,
            source: "Plews et al. 2013, Sports Med; Shaffer & Ginsberg 2017, Front Public Health"
        )
    }

    static func vo2Explanation(_ value: Double, percentile: Double, percentiles: HeartHealth.VO2maxPercentiles, age: Int) -> Explanation {
        Explanation(
            title: String(localized: "Fitness (VO₂max)"),
            summary: String(localized: "Die maximale Sauerstoffaufnahme ist einer der stärksten Gesundheitsmarker. Verglichen wird mit Laufband-Messungen gesunder Menschen deines Alters und Geschlechts. Uhren schätzen die VO₂max nur – der Trend ist aussagekräftiger als der Einzelwert."),
            rows: [
                Explanation.Row(label: String(localized: "Dein Wert"), value: "\(Fmt.number(value, decimals: 1)) ml/kg/min", emphasized: true),
                Explanation.Row(label: String(localized: "Mitte deiner Altersgruppe"), value: Fmt.number(percentiles.p50, decimals: 1)),
                Explanation.Row(label: String(localized: "25.–75. Perzentil"), value: "\(Fmt.number(percentiles.p25, decimals: 1))–\(Fmt.number(percentiles.p75, decimals: 1))"),
                Explanation.Row(label: String(localized: "Ungefähres Perzentil"), value: "\(Fmt.number(percentile))"),
            ],
            notes: [String(localized: "Jede Stufe mehr Fitness (+3,5 ml/kg/min = 1 MET) ging in Studien mit etwa 13 % geringerer Sterblichkeit einher (Kodama et al. 2009).")],
            source: "Kaminsky et al. 2015, Mayo Clin Proc (FRIEND-Register)"
        )
    }
}
