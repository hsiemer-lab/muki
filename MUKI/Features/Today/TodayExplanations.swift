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
        var rows: [Explanation.Row] = [
            .init(label: "Tagesbedarf (TDEE)", value: Fmt.kcal(tdee.kcal)),
            .init(label: "Zielanpassung (\(balance.mode.displayName))", value: Fmt.signedKcal(target.goalAdjustmentKcal)),
            .init(label: "Grund-Tagesziel", value: Fmt.kcal(target.targetKcal), emphasized: balance.weekPlan == nil),
        ]
        if balance.trainingDayAdjustmentKcal != 0 {
            rows.append(.init(
                label: balance.trainingDayAdjustmentKcal > 0 ? "Trainingstag" : "Ruhetag",
                value: Fmt.signedKcal(balance.trainingDayAdjustmentKcal)
            ))
            notes.append("Trainingstag-Logik: An deinen Trainingstagen gibt es 150 kcal mehr (am besten aus Kohlenhydraten), an Ruhetagen entsprechend weniger – der Wochenschnitt bleibt gleich.")
        }
        if let plan = balance.weekPlan, let shift = plan.todayShiftKcal {
            rows.append(.init(label: "Ausgleich Woche / Genuss", value: Fmt.signedKcal(shift - balance.trainingDayAdjustmentKcal)))
            rows.append(.init(label: "Ziel heute", value: Fmt.kcal(balance.todayTargetKcal ?? target.targetKcal), emphasized: true))
            notes.append("Wochenbudget: Mehr oder weniger an anderen Tagen verteilt sich sanft auf die restliche Woche (höchstens ± 200 kcal pro Tag). Tippe auf die Wochenleiste für Details.")
        }
        rows.append(.init(label: "Gegessen", value: Fmt.kcal(balance.eatenKcal)))
        rows.append(.init(label: "Rest", value: Fmt.kcal(balance.remainingKcal ?? 0), emphasized: true))
        return Explanation(
            title: "Kalorienziel",
            summary: "Rest = Ziel heute − gegessen.",
            rows: rows,
            formula: balance.weekPlan == nil
                ? "Ziel = TDEE + Zielanpassung\nRest = Ziel − gegessen"
                : "Grundziel = TDEE + Zielanpassung\nZiel heute = Grundziel + Wochenausgleich\nRest = Ziel heute − gegessen",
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
                "Wearables schätzen den Verbrauch je nach Aktivität oft mit 10–25 % Abweichung. Sobald 14 Tage Essen und Gewicht vorliegen (mind. 10 Tage Essen, 8 Wiegungen), kalibriert MUKI den Wert mit deiner tatsächlichen Gewichtsentwicklung.",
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
        case let .calibrated(wearable, factor, days):
            return Explanation(
                title: "Tagesbedarf",
                summary: "Kalibriert: der Durchschnitt von \(AppSettings.tracker.displayName), korrigiert mit dem, was dein Gewicht tatsächlich macht.",
                rows: [
                    .init(label: "Ø \(AppSettings.tracker.displayName) (7 Tage)", value: Fmt.kcal(wearable)),
                    .init(label: "Korrekturfaktor", value: Fmt.number(factor, decimals: 2)),
                    .init(label: "Tagesbedarf", value: Fmt.kcal(tdee.kcal), emphasized: true),
                    .init(label: "Kalibriert seit", value: "\(days) Tagen"),
                ],
                formula: "Beobachtet = Ø Zufuhr − Gewichtsänderung/Tag × Energiedichte\nk = Beobachtet ÷ Ø Tracker (0,75–1,25, max. ± 0,02/Tag)\nTDEE = Ø Tracker × k",
                notes: calibrationNotes,
                source: "Energiedichte: Forbes 1987, Hall 2007/2008 · eigene Daten aus Apple Health und MUKI"
            )
        case let .observed(days):
            return Explanation(
                title: "Tagesbedarf",
                summary: "Kalibriert aus deiner Zufuhr und deinem Gewichtsverlauf (ohne Tracker-Daten).",
                rows: [
                    .init(label: "Tagesbedarf (geglättet)", value: Fmt.kcal(tdee.kcal), emphasized: true),
                    .init(label: "Kalibriert seit", value: "\(days) Tagen"),
                ],
                formula: "Beobachtet = Ø Zufuhr − Gewichtsänderung/Tag × Energiedichte\nTDEE folgt langsam (max. ± 40 kcal/Tag)",
                notes: calibrationNotes,
                source: "Energiedichte: Forbes 1987, Hall 2007/2008"
            )
        }
    }

    /// Erklärung des Wochenbudgets.
    static func week(_ balance: DailyBalance) -> Explanation {
        guard let plan = balance.weekPlan else {
            return Explanation(title: "Wochenbudget", summary: "Das Wochenbudget ist ausgeschaltet (Einstellungen → Essen).")
        }
        var rows: [Explanation.Row] = [
            .init(label: "Grund-Tagesziel", value: Fmt.kcal(plan.baseTargetKcal)),
            .init(label: "Budget Mo–So", value: Fmt.kcal(plan.weeklyBudgetKcal)),
            .init(label: "Bisher verbraucht (bis gestern)", value: Fmt.kcal(plan.usedBeforeTodayKcal)),
            .init(label: "Ziel heute", value: Fmt.kcal(plan.todayTargetKcal ?? plan.baseTargetKcal), emphasized: true),
        ]
        let extras = plan.days.filter { $0.plannedExtraKcal > 0 }
        for day in extras {
            rows.append(.init(label: "Genuss \(Fmt.weekday(day.day.startDate(in: .current)))", value: "+\(Fmt.kcal(day.plannedExtraKcal))"))
        }
        var notes = [
            "Ein Abend mit Wein oder Pizza ist kein Fehltag, sondern Teil der Woche. Die restlichen Tage gleichen sanft aus – höchstens 200 kcal weniger pro Tag, nie unter die Mindestzufuhr.",
            "Heute zählt erst morgen mit. Dein Ziel springt also nicht, während du isst.",
            "Tage ohne vollständige Erfassung zählen so, als hättest du nach Plan gegessen.",
        ]
        if plan.unabsorbedKcal > 50 {
            notes.append("\(Fmt.kcal(plan.unabsorbedKcal)) lassen sich diese Woche nicht sanft ausgleichen – kein Problem: Das zeigt sich einfach ein bisschen im Trend, und die neue Woche startet frisch.")
        }
        return Explanation(
            title: "Wochenbudget",
            summary: "Statt jeden Tag ein starres Limit zu treffen, zählt die Woche.",
            rows: rows,
            formula: "Rest der Woche = 7 × Grundziel − bisher gegessen − Genuss-Tage\nZiel heute = Rest ÷ verbleibende Tage (± 200 kcal)",
            notes: notes
        )
    }

    static let calibrationNotes = [
        "Gewichtsänderung: robuste Steigung aus deinen Wiegungen der letzten 21 Tage – einzelne Ausreißer (Wasser, Salz) kippen sie nicht.",
        "Energiedichte: Wie viel kcal 1 kg Gewichtsänderung entspricht, hängt von deinem Körperfett ab (Forbes/Hall). Mit Waagen-Körperfett genauer, sonst aus BMI geschätzt. Die alte Faustregel 7700 kcal/kg stimmt erst bei viel Körperfett.",
        "Tage, die als „nicht vollständig“ markiert sind oder unter 800 kcal liegen, zählen nicht.",
        "Der Faktor ändert sich höchstens um 0,02 pro Tag – dein Ziel bleibt dadurch ruhig.",
    ]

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
            notes: [
                snapshot.balance.tdee?.source.isCalibrated == true
                    ? "Der Korrekturfaktor stammt aus der Kalibrierung mit deiner Zufuhr und deinem Gewichtsverlauf."
                    : "Der Korrekturfaktor bleibt 1,00, bis genug eigene Daten für die Kalibrierung vorliegen (14 Tage).",
            ],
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
        case .wearable: "Status: Schätzung aus den Daten von \(AppSettings.tracker.displayName). Die Kalibrierung anhand deiner Gewichtsentwicklung folgt, sobald genug Daten vorliegen (14 Tage)."
        case .formula: "Status: Schätzung per Formel, bis 3 vollständige Tage mit \(AppSettings.tracker.displayName)-Daten vorliegen."
        case .calibrated(_, _, let days), .observed(let days): "Status: kalibriert seit \(days) Tagen mit deiner echten Zufuhr und Gewichtsentwicklung."
        }
    }

    static func tdeeSource(_ tdee: TDEEEstimate) -> String {
        switch tdee.source {
        case .wearable(let days): "\(AppSettings.tracker.displayName) (Ø \(days) Tage) über Apple Health"
        case .formula: "Mifflin-St-Jeor × Aktivitätsfaktor"
        case .calibrated: "\(AppSettings.tracker.displayName) × Korrekturfaktor aus deinen Daten"
        case .observed: "Deine Zufuhr und dein Gewichtsverlauf"
        }
    }
}
