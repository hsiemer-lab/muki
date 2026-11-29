import MUKICore
import SwiftUI

/// Schwebender Button „Essen hinzufügen“.
struct AddFoodButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Essen hinzufügen", systemImage: "plus")
                .labelStyle(.iconOnly)
                .font(.title2.weight(.semibold))
                .frame(width: 60, height: 60)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.circle)
        .shadow(radius: 4, y: 2)
        .accessibilityLabel("Essen hinzufügen")
    }
}

/// Eine Schnellauswahl für die Menge.
struct PortionChoice: Identifiable, Hashable {
    let label: String
    let grams: Double
    var id: String { "\(label)-\(grams)" }
}

/// Mengeneingabe: große Zahl, −/+ Buttons, Schnellauswahl und Regler.
struct GramsInput: View {
    @Binding var grams: Double
    var choices: [PortionChoice] = []
    @FocusState private var focused: Bool

    private var sliderUpper: Double { max(500, (grams * 1.5 / 50).rounded(.up) * 50) }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                stepButton("−10", delta: -10)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    TextField("Menge", value: $grams, format: .number.precision(.fractionLength(0...1)).locale(Fmt.locale))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.center)
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .focused($focused)
                        .frame(minWidth: 90)
                        .accessibilityLabel("Menge in Gramm")
                    Text("g").font(.title2).foregroundStyle(.secondary)
                }
                stepButton("+10", delta: 10)
            }
            if !choices.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(choices) { choice in
                            Button(choice.label) {
                                grams = choice.grams
                                focused = false
                            }
                            .buttonStyle(.bordered)
                            .tint(grams == choice.grams ? Theme.accent : .secondary)
                        }
                    }
                }
            }
            Slider(value: $grams, in: 0...sliderUpper, step: 5) {
                Text("Menge")
            } minimumValueLabel: {
                Text("0").font(.caption)
            } maximumValueLabel: {
                Text(Fmt.number(sliderUpper)).font(.caption)
            }
            .accessibilityValue("\(Fmt.number(grams)) Gramm")
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Fertig", systemImage: "checkmark") { focused = false }.labelStyle(.iconOnly)
            }
        }
    }

    private func stepButton(_ title: String, delta: Double) -> some View {
        Button(title) { grams = max(0, grams + delta) }
            .font(.headline)
            .buttonStyle(.bordered)
            .controlSize(.large)
            .accessibilityLabel(delta > 0 ? "10 Gramm mehr" : "10 Gramm weniger")
    }
}

/// Kompakte Nährwertzeile: kcal groß, Makros klein.
struct NutrientSummary: View {
    let nutrients: Nutrients
    var large = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text(Fmt.number(nutrients.kcal))
                    .font(large ? .title.weight(.bold) : .headline)
                    .monospacedDigit()
                Text("kcal").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            macro("Eiweiß", nutrients.proteinGrams)
            macro("Kohlenh.", nutrients.carbsGrams)
            macro("Fett", nutrients.fatGrams)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(Fmt.number(nutrients.kcal)) Kilokalorien, \(Fmt.number(nutrients.proteinGrams)) Gramm Eiweiß, "
                + "\(Fmt.number(nutrients.carbsGrams)) Gramm Kohlenhydrate, \(Fmt.number(nutrients.fatGrams)) Gramm Fett"
        )
    }

    private func macro(_ title: String, _ grams: Double) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(Fmt.grams(grams)).font(large ? .headline : .subheadline).monospacedDigit()
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// Hinweis, wenn die Nährwerte nicht zusammenpassen (Atwater-Prüfung).
struct PlausibilityWarning: View {
    let result: NutritionPlausibility.Result
    var convertedFromKJ = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !result.isPlausible {
                Label("Werte bitte prüfen", systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.over)
                ForEach(Array(messages.enumerated()), id: \.offset) { _, message in
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
            }
            if convertedFromKJ {
                Label("Kalorien wurden aus Kilojoule umgerechnet.", systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var messages: [String] {
        result.issues.map { issue in
            switch issue {
            case let .energyMismatch(stated, expected):
                "Angegeben sind \(Fmt.kcal(stated)) pro 100 g, aus Eiweiß, Kohlenhydraten und Fett ergeben sich aber etwa \(Fmt.kcal(expected)). Vielleicht ein Tippfehler auf der Packung oder in der Datenbank."
            case let .macrosExceedWeight(total):
                "Eiweiß, Kohlenhydrate und Fett ergeben zusammen \(Fmt.grams(total)) – mehr als 100 g sind nicht möglich."
            case .negativeValue:
                "Ein Wert ist negativ."
            }
        }
    }
}

extension FoodItem {
    /// Schnellauswahl für die Menge: Portion, zuletzt, 100 g.
    var portionChoices: [PortionChoice] {
        var choices: [PortionChoice] = []
        if let serving = servingGrams, serving > 0 {
            choices.append(PortionChoice(label: "1 Portion (\(Fmt.grams(serving)))", grams: serving))
        }
        if let last = lastUsedGrams, last > 0, last != servingGrams {
            choices.append(PortionChoice(label: "Wie zuletzt (\(Fmt.grams(last)))", grams: last))
        }
        if !choices.contains(where: { $0.grams == 100 }) {
            choices.append(PortionChoice(label: "100 g", grams: 100))
        }
        return choices
    }

    var suggestedGrams: Double { lastUsedGrams ?? servingGrams ?? 100 }
}
