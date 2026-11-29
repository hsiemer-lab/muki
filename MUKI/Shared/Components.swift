import SwiftUI

/// Karte im Heute-Screen. Antippbar, wenn eine Erklärung hinterlegt ist.
struct Card<Content: View>: View {
    var action: (() -> Void)?
    @ViewBuilder var content: Content

    var body: some View {
        if let action {
            Button(action: action) { cardBody }
                .buttonStyle(.plain)
                .accessibilityHint("Zeigt, wie der Wert berechnet wird")
        } else {
            cardBody
        }
    }

    private var cardBody: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.spacing)
            .background(.background.secondary, in: .rect(cornerRadius: Theme.cardCornerRadius))
            .contentShape(.rect(cornerRadius: Theme.cardCornerRadius))
    }
}

/// Kopfzeile einer Karte: Symbol, Titel, optional Status-Badge.
struct CardHeader: View {
    let title: String
    let systemImage: String
    var badge: StatusBadge?

    var body: some View {
        HStack(spacing: 8) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            if let badge { badge }
            Image(systemName: "info.circle")
                .font(.footnote)
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
    }
}

/// Kleines Etikett für Konfidenz/Status, z. B. „Schätzung“.
struct StatusBadge: View {
    enum Kind { case estimate, calibrated, warning }

    let text: String
    let kind: Kind

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(foreground)
            .background(foreground.opacity(0.15), in: .capsule)
    }

    private var foreground: Color {
        switch kind {
        case .estimate: Theme.neutralEstimate
        case .calibrated: Theme.accent
        case .warning: Theme.over
        }
    }
}

/// Großer Wert mit Einheit und Untertitel.
struct BigValue: View {
    let value: String
    var caption: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
            if let caption {
                Text(caption)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Kalorienring: gegessen vs. Ziel. Mehr als geplant wird orange dargestellt – ohne Wertung,
/// das Wochenbudget gleicht es sanft aus.
struct CalorieRing: View {
    let eaten: Double
    let target: Double
    var lineWidth: CGFloat = 18
    /// Zweiter, innerer Ring: aktive Kalorien im Verhältnis zum Aktivitätsziel (0…, über 1 = Ziel übertroffen).
    var activityProgress: Double?

    private var progress: Double { target > 0 ? eaten / target : 0 }
    private var remaining: Double { target - eaten }
    private var innerInset: CGFloat { lineWidth + 6 }

    var body: some View {
        ZStack {
            if let activityProgress {
                Group {
                    Circle()
                        .stroke(Theme.activity.opacity(0.15), lineWidth: lineWidth * 0.75)
                    Circle()
                        .trim(from: 0, to: min(activityProgress, 1))
                        .stroke(Theme.activity, style: StrokeStyle(lineWidth: lineWidth * 0.75, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    if activityProgress > 1 {
                        // Zweite Runde etwas kräftiger, wie bei den Aktivitätsringen der Apple Watch.
                        Circle()
                            .trim(from: 0, to: min(activityProgress - 1, 1))
                            .stroke(Theme.activity.opacity(0.7), style: StrokeStyle(lineWidth: lineWidth * 0.75, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                }
                .padding(innerInset)
            }
            Circle()
                .stroke(Theme.accent.opacity(0.15), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(progress, 1))
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if progress > 1 {
                Circle()
                    .trim(from: 0, to: min(progress - 1, 1))
                    .stroke(Theme.over, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 2) {
                Text(remaining >= 0 ? "Noch" : "Mehr gegönnt")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(Fmt.number(abs(remaining)))
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text("kcal")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(activityProgress == nil ? lineWidth * 1.5 : lineWidth * 1.5 + innerInset)
        }
        .animation(.smooth, value: eaten)
        .animation(.smooth, value: activityProgress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Kalorien")
        .accessibilityValue(
            remaining >= 0
                ? "Noch \(Fmt.number(remaining)) Kilokalorien von \(Fmt.number(target))"
                : "\(Fmt.number(-remaining)) Kilokalorien mehr als das heutige Ziel von \(Fmt.number(target))"
        )
    }
}

/// Horizontaler Fortschrittsbalken (z. B. Eiweiß „112 / 160 g“).
struct NutrientBar: View {
    let title: String
    let current: Double
    let target: Double
    let unit: String
    var tint: Color = Theme.accent
    var large = false

    private var progress: Double { target > 0 ? min(current / target, 1) : 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(large ? .headline : .subheadline)
                Spacer()
                Text("\(Fmt.number(current)) / \(Fmt.number(target)) \(unit)")
                    .font(large ? .title3.weight(.semibold) : .subheadline)
                    .monospacedDigit()
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(tint.opacity(0.15))
                    Capsule().fill(tint).frame(width: proxy.size.width * progress)
                }
            }
            .frame(height: large ? 14 : 8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue("\(Fmt.number(current)) von \(Fmt.number(target)) \(unit == "g" ? "Gramm" : unit)")
    }
}
