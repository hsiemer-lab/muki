import Foundation
import MUKICore

/// Baut die „So berechnet“-Erklärungen für den Heute-Screen.
enum TodayExplanations {
    static func calorieTarget(_ balance: DailyBalance) -> Explanation {
        guard let target = balance.calorieTarget, let tdee = balance.tdee else {
            return Explanation(
                title: "Kalorienziel",
                summary: balance.mode == .overview
                    ? "Im Modus „Nur Überblick“ gibt es kein Kalorienziel."
                    : "Noch keine Berechnung möglich: Es fehlen Verbrauchsdaten von \(AppSettings.tracker.displayName) und ein Gewicht aus Apple Health."
            )
        }
        var notes = [
            "Das Ziel basiert auf deinem geglätteten Tagesbedarf, nicht auf dem Live-Verbrauch von heute – so springt es tagsüber nicht.",
        ]
        if target.raisedToMinimum {
            notes.append("Das rechnerische Ziel lag unter \(Fmt.kcal(target.minimumKcal)) und wurde auf diese Untergrenze angehoben.")
        }
        notes.append(tdeeConfidenceNote(tdee))
        return Explanation(
            title: "Kalorienziel",
            summary: "Restbudget = Kalorienziel − gegessen.",
            rows: [
                .init(label: "Tagesbedarf (TDEE)", value: Fmt.kcal(tdee.kcal)),
                .init(label: "Zielanpassung (\(balance.mode.displayName))", value: Fmt.signedKcal(target.goalAdjustmentKcal)),
                .init(label: "Kalorienziel", value: Fmt.kcal(target.targetKcal), emphasized: true),
                .init(label: "Gegessen", value: Fmt.kcal(balance.eatenKcal)),
                .init(label: "Restbudget", value: Fmt.kcal(balance.remainingKcal ?? 0), emphasized: true),
            ],
            formula: "Ziel = TDEE + Zielanpassung\nRest = Ziel − gegessen",
            notes: notes,
            source: tdeeSource(tdee)
        )
    }

    static func tdee(_ balance: DailyBalance) -> Explanation {
        guard let tdee = balance.tdee else {
            return Explanation(
                title: "Tagesbedarf",
                summary: "Noch keine Schätzung möglich. Es braucht entweder 3 vollständige Tage mit Daten von \(AppSettings.tracker.displayName) oder ein Gewicht für die Formel."
            )
        }
        switch tdee.source {
        case .wearable(let daysUsed):
            var notes = [
                "Heute zählt nicht mit, weil der Tag noch nicht vorbei ist.",
                "Ein Tag gilt als vollständig, wenn der Gesamtverbrauch mindestens 80 % des Formel-Grundumsatzes erreicht (sonst wurde das Gerät vermutlich nicht durchgehend getragen).",
                "Wearables schätzen den Verbrauch je nach Aktivität oft mit 10–25 % Abweichung. Ab Phase 3 kalibriert MUKI den Wert anhand deiner tatsächlichen Gewichtsentwicklung.",
            ]
            if !tdee.excludedDays.isEmpty {
                notes.insert("\(tdee.excludedDays.count) unvollständige(r) Tag(e) wurde(n) ausgeschlossen.", at: 1)
            }
            return Explanation(
                title: "Tagesbedarf",
                summary: "Mittelwert deines Gesamtverbrauchs (Grundumsatz + aktiv) der letzten \(StartTDEE.windowDays) Tage.",
                rows: [
                    .init(label: "Verwendete Tage", value: "\(daysUsed) von \(StartTDEE.windowDays)"),
                    .init(label: "Tagesbedarf", value: Fmt.kcal(tdee.kcal), emphasized: true),
                ],
                formula: "TDEE = Ø (Grundumsatz + aktiver Verbrauch)",
                notes: notes,
                source: "\(AppSettings.tracker.displayName) → \(AppSettings.tracker.companionApp) → Apple Health"
            )
        case .formula(let bmr, let factor):
            return Explanation(
                title: "Tagesbedarf",
                summary: "Noch zu wenige vollständige Tage mit \(AppSettings.tracker.displayName)-Daten (mindestens \(StartTDEE.minimumValidDays)). Bis dahin nutzt MUKI eine Formel.",
                rows: [
                    .init(label: "Grundumsatz (Mifflin-St-Jeor)", value: Fmt.kcal(bmr)),
                    .init(label: "Aktivitätsfaktor", value: Fmt.number(factor, decimals: 2)),
                    .init(label: "Tagesbedarf", value: Fmt.kcal(tdee.kcal), emphasized: true),
                ],
                formula: "Grundumsatz = 10 × kg + 6,25 × cm − 5 × Alter + 5 (♂) bzw. − 161 (♀)\nTDEE = Grundumsatz × Aktivitätsfaktor",
                notes: [
                    "Das Gewicht ist dein aktueller Trendwert.",
                    "Der Aktivitätsfaktor ergibt sich aus deinen Trainingstagen pro Woche.",
                    "Formeln liegen individuell oft ± 10 % daneben – das ist eine erste Schätzung.",
                ],
                source: "Mifflin MD et al., Am J Clin Nutr 1990"
            )
        }
    }

    static func protein(_ balance: DailyBalance) -> Explanation {
        guard let protein = balance.protein else {
            return Explanation(title: "Eiweißziel", summary: "Für das Eiweißziel wird ein Gewicht aus Apple Health benötigt.")
        }
        var notes = [
            "Im Kaloriendefizit mit Krafttraining hilft mehr Eiweiß, Muskelmasse zu erhalten. Deshalb liegt der Standard beim Abnehmen und bei der Rekomposition höher (2,0 g/kg).",
        ]
        if protein.fellBackToBodyMass {
            notes.insert("Du hast Magermasse als Bezug gewählt, aber es liegen keine Körperfett-Werte vor. Bis dahin wird das Körpergewicht verwendet.", at: 0)
        }
        return Explanation(
            title: "Eiweißziel",
            summary: "Eiweißziel = Bezugsgewicht × Faktor.",
            rows: [
                .init(label: "Bezug", value: protein.basis.displayName),
                .init(label: protein.basis == .leanMass ? "Magermasse (Trend)" : "Gewicht (Trend)", value: Fmt.kg(protein.referenceKg)),
                .init(label: "Faktor", value: "\(Fmt.number(protein.gramsPerKg, decimals: 1)) g/kg"),
                .init(label: "Eiweißziel", value: Fmt.grams(protein.grams), emphasized: true),
                .init(label: "Gegessen", value: Fmt.grams(balance.eatenProteinGrams)),
            ],
            notes: notes,
            source: "Refalo, Trexler & Helms 2025 (Meta-Regression); Helms et al. 2014"
        )
    }

    static func energyToday(_ snapshot: TodaySnapshot) -> Explanation {
        guard let energy = snapshot.balance.energyToday else {
            return Explanation(title: "Verbrauch heute", summary: "Heute sind noch keine Verbrauchsdaten von \(AppSettings.tracker.displayName) in Apple Health angekommen.")
        }
        return Explanation(
            title: "Verbrauch heute",
            summary: "Bisheriger Verbrauch heute bis \(Fmt.time(snapshot.loadedAt)). Er steigt im Laufe des Tages und beeinflusst dein Kalorienziel nicht.",
            rows: [
                .init(label: "Grundumsatz bisher", value: Fmt.kcal(energy.basalKcal)),
                .init(label: "Aktiv bisher", value: Fmt.kcal(energy.activeKcal)),
                .init(label: "Korrekturfaktor", value: Fmt.number(snapshot.balance.wearableCorrectionFactor, decimals: 2)),
                .init(label: "Verbrauch bisher", value: Fmt.kcal(snapshot.balance.energyTodayCorrectedKcal ?? 0), emphasized: true),
            ],
            formula: "Verbrauch = (Grundumsatz + aktiv) × Korrekturfaktor",
            notes: ["Der Korrekturfaktor ist bis zur Kalibrierung (Phase 3) 1,00."],
            source: "\(AppSettings.tracker.displayName) → \(AppSettings.tracker.companionApp) → Apple Health"
        )
    }

    static func weight(_ snapshot: TodaySnapshot) -> Explanation {
        guard let trend = snapshot.weightTrend.last else {
            return Explanation(title: "Gewichtstrend", summary: "Noch keine Gewichtsmessung in Apple Health. Öffne kurz die Withings-App, damit sie synchronisiert.")
        }
        var rows: [Explanation.Row] = []
        if let latest = snapshot.latestWeight {
            rows.append(.init(label: "Letzte Messung (\(Fmt.date(latest.date)))", value: Fmt.kg(latest.value)))
        }
        rows.append(.init(label: "Trendgewicht", value: Fmt.kg(trend.trend), emphasized: true))
        if let change = snapshot.weightChange7Days {
            rows.append(.init(label: "Trend 7 Tage", value: Fmt.signedKg(change, decimals: 2)))
        }
        if let fat = snapshot.bodyFatTrend {
            rows.append(.init(label: "Körperfett (Trend)", value: Fmt.percent(fraction: fat)))
        }
        if let lean = snapshot.leanMassTrend {
            rows.append(.init(label: "Magermasse (Trend)", value: Fmt.kg(lean)))
        }
        return Explanation(
            title: "Gewichtstrend",
            summary: "Das Tagesgewicht schwankt durch Wasser, Salz und Darminhalt um bis zu 1–2 kg. Der Trend glättet das, damit du die echte Entwicklung siehst.",
            rows: rows,
            formula: "Trend_heute = Trend_gestern + 0,1 × (Messung − Trend_gestern)",
            notes: [
                "Pro Tag zählt die früheste Messung – am besten morgens nach dem Toilettengang, vor dem Essen.",
                "Tage ohne Messung: Der Trend bleibt stehen (keine Interpolation).",
                "Körperfett von Waagen (Bioimpedanz) schwankt stark mit dem Wasserhaushalt. Aussagekräftig ist nur der Trend.",
            ],
            source: "Withings-Waage → Withings-App → Apple Health"
        )
    }

    static func steps(_ snapshot: TodaySnapshot) -> Explanation {
        Explanation(
            title: "Schritte",
            summary: "Schritte heute laut Apple Health (\(AppSettings.tracker.displayName)). Sie fließen bereits in den aktiven Verbrauch ein und werden nicht zusätzlich gezählt.",
            rows: [.init(label: "Schritte heute", value: Fmt.number(snapshot.stepsToday ?? 0), emphasized: true)],
            source: "\(AppSettings.tracker.displayName) → \(AppSettings.tracker.companionApp) → Apple Health"
        )
    }

    // MARK: - Hilfen

    static func tdeeConfidenceNote(_ tdee: TDEEEstimate) -> String {
        switch tdee.source {
        case .wearable: "Status: Schätzung aus den Daten von \(AppSettings.tracker.displayName). Die Kalibrierung anhand deiner Gewichtsentwicklung folgt, sobald genug Daten vorliegen."
        case .formula: "Status: Schätzung per Formel, bis 3 vollständige Tage mit \(AppSettings.tracker.displayName)-Daten vorliegen."
        }
    }

    static func tdeeSource(_ tdee: TDEEEstimate) -> String {
        switch tdee.source {
        case .wearable(let days): "\(AppSettings.tracker.displayName) (Ø \(days) Tage) über Apple Health"
        case .formula: "Mifflin-St-Jeor × Aktivitätsfaktor"
        }
    }
}
