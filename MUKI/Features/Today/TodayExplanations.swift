import Foundation
import MUKICore

/// Baut die „So berechnet“-Erklärungen für den Heute-Screen.
enum TodayExplanations {
    static func calorieTarget(_ balance: DailyBalance) -> Explanation {
        guard let target = balance.calorieTarget, let tdee = balance.tdee else {
            return Explanation(
                title: String(localized: "Kalorienziel"),
                summary: balance.mode == .overview
                    ? "Im Modus „Nur Überblick“ gibt es kein Kalorienziel."
                    : "Noch keine Berechnung möglich: Es fehlen Verbrauchsdaten von \(AppSettings.tracker.displayName) und ein Gewicht aus Apple Health."
            )
        }
        var notes = [
            String(localized: "Das Ziel basiert auf deinem geglätteten Tagesbedarf, nicht auf dem Live-Verbrauch von heute – so springt es tagsüber nicht."),
        ]
        if target.raisedToMinimum {
            notes.append(String(localized: "Das rechnerische Ziel lag unter \(Fmt.kcal(target.minimumKcal)) und wurde auf diese Untergrenze angehoben."))
        }
        notes.append(tdeeConfidenceNote(tdee))
        var rows: [Explanation.Row] = [
            .init(label: String(localized: "Tagesbedarf (TDEE)"), value: Fmt.kcal(tdee.kcal)),
            .init(label: String(localized: "Zielanpassung (\(balance.mode.displayName))"), value: Fmt.signedKcal(target.goalAdjustmentKcal)),
            .init(label: String(localized: "Grund-Tagesziel"), value: Fmt.kcal(target.targetKcal), emphasized: balance.weekPlan == nil),
        ]
        if balance.trainingDayAdjustmentKcal != 0 {
            rows.append(.init(
                label: balance.trainingDayAdjustmentKcal > 0 ? String(localized: "Trainingstag") : String(localized: "Ruhetag"),
                value: Fmt.signedKcal(balance.trainingDayAdjustmentKcal)
            ))
            notes.append(String(localized: "Trainingstag-Logik: An deinen Trainingstagen gibt es 150 kcal mehr (am besten aus Kohlenhydraten), an Ruhetagen entsprechend weniger – der Wochenschnitt bleibt gleich."))
        }
        if let plan = balance.weekPlan, let shift = plan.todayShiftKcal {
            rows.append(.init(label: String(localized: "Ausgleich Woche / Genuss"), value: Fmt.signedKcal(shift - balance.trainingDayAdjustmentKcal)))
            rows.append(.init(label: String(localized: "Ziel heute"), value: Fmt.kcal(balance.todayTargetKcal ?? target.targetKcal), emphasized: true))
            notes.append(String(localized: "Wochenbudget: Mehr oder weniger an anderen Tagen verteilt sich sanft auf die restliche Woche (höchstens ± 200 kcal pro Tag). Tippe auf die Wochenleiste für Details."))
        }
        rows.append(.init(label: String(localized: "Gegessen"), value: Fmt.kcal(balance.eatenKcal)))
        rows.append(.init(label: String(localized: "Rest"), value: Fmt.kcal(balance.remainingKcal ?? 0), emphasized: true))
        return Explanation(
            title: String(localized: "Kalorienziel"),
            summary: String(localized: "Rest = Ziel heute − gegessen."),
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
                title: String(localized: "Tagesbedarf"),
                summary: String(localized: "Noch keine Schätzung möglich. Es braucht entweder 3 vollständige Tage mit Daten von \(AppSettings.tracker.displayName) oder ein Gewicht für die Formel.")
            )
        }
        switch tdee.source {
        case .wearable(let daysUsed):
            var notes = [
                String(localized: "Heute zählt nicht mit, weil der Tag noch nicht vorbei ist."),
                String(localized: "Ein Tag gilt als vollständig, wenn der Gesamtverbrauch mindestens 80 % des Formel-Grundumsatzes erreicht (sonst wurde das Gerät vermutlich nicht durchgehend getragen)."),
                String(localized: "Wearables schätzen den Verbrauch je nach Aktivität oft mit 10–25 % Abweichung. Sobald 14 Tage Essen und Gewicht vorliegen (mind. 10 Tage Essen, 8 Wiegungen), kalibriert MUKI den Wert mit deiner tatsächlichen Gewichtsentwicklung."),
            ]
            if !tdee.excludedDays.isEmpty {
                notes.insert(String(localized: "\(tdee.excludedDays.count) unvollständige(r) Tag(e) wurde(n) ausgeschlossen."), at: 1)
            }
            return Explanation(
                title: String(localized: "Tagesbedarf"),
                summary: String(localized: "Mittelwert deines Gesamtverbrauchs (Grundumsatz + aktiv) der letzten \(StartTDEE.windowDays) Tage."),
                rows: [
                    .init(label: String(localized: "Verwendete Tage"), value: "\(daysUsed) von \(StartTDEE.windowDays)"),
                    .init(label: String(localized: "Tagesbedarf"), value: Fmt.kcal(tdee.kcal), emphasized: true),
                ],
                formula: String(localized: "TDEE = Ø (Grundumsatz + aktiver Verbrauch)"),
                notes: notes,
                source: String(localized: "\(AppSettings.tracker.displayName) → \(AppSettings.tracker.companionApp) → Apple Health")
            )
        case .formula(let bmr, let factor):
            return Explanation(
                title: String(localized: "Tagesbedarf"),
                summary: String(localized: "Noch zu wenige vollständige Tage mit \(AppSettings.tracker.displayName)-Daten (mindestens \(StartTDEE.minimumValidDays)). Bis dahin nutzt MUKI eine Formel."),
                rows: [
                    .init(label: String(localized: "Grundumsatz (Mifflin-St-Jeor)"), value: Fmt.kcal(bmr)),
                    .init(label: String(localized: "Aktivitätsfaktor"), value: Fmt.number(factor, decimals: 2)),
                    .init(label: String(localized: "Tagesbedarf"), value: Fmt.kcal(tdee.kcal), emphasized: true),
                ],
                formula: String(localized: "Grundumsatz = 10 × kg + 6,25 × cm − 5 × Alter + 5 (♂) bzw. − 161 (♀)\nTDEE = Grundumsatz × Aktivitätsfaktor"),
                notes: [
                    String(localized: "Das Gewicht ist dein aktueller Trendwert."),
                    String(localized: "Der Aktivitätsfaktor ergibt sich aus deinen Trainingstagen pro Woche."),
                    String(localized: "Formeln liegen individuell oft ± 10 % daneben – das ist eine erste Schätzung."),
                ],
                source: String(localized: "Mifflin MD et al., Am J Clin Nutr 1990")
            )
        case let .calibrated(wearable, factor, days):
            return Explanation(
                title: String(localized: "Tagesbedarf"),
                summary: String(localized: "Kalibriert: der Durchschnitt von \(AppSettings.tracker.displayName), korrigiert mit dem, was dein Gewicht tatsächlich macht."),
                rows: [
                    .init(label: String(localized: "Ø \(AppSettings.tracker.displayName) (7 Tage)"), value: Fmt.kcal(wearable)),
                    .init(label: String(localized: "Korrekturfaktor"), value: Fmt.number(factor, decimals: 2)),
                    .init(label: String(localized: "Tagesbedarf"), value: Fmt.kcal(tdee.kcal), emphasized: true),
                    .init(label: String(localized: "Kalibriert seit"), value: "\(days) Tagen"),
                ],
                formula: String(localized: "Beobachtet = Ø Zufuhr − Gewichtsänderung/Tag × Energiedichte\nk = Beobachtet ÷ Ø Tracker (0,75–1,25, max. ± 0,02/Tag)\nTDEE = Ø Tracker × k"),
                notes: calibrationNotes,
                source: String(localized: "Energiedichte: Forbes 1987, Hall 2007/2008 · eigene Daten aus Apple Health und MUKI")
            )
        case let .observed(days):
            return Explanation(
                title: String(localized: "Tagesbedarf"),
                summary: String(localized: "Kalibriert aus deiner Zufuhr und deinem Gewichtsverlauf (ohne Tracker-Daten)."),
                rows: [
                    .init(label: String(localized: "Tagesbedarf (geglättet)"), value: Fmt.kcal(tdee.kcal), emphasized: true),
                    .init(label: String(localized: "Kalibriert seit"), value: "\(days) Tagen"),
                ],
                formula: String(localized: "Beobachtet = Ø Zufuhr − Gewichtsänderung/Tag × Energiedichte\nTDEE folgt langsam (max. ± 40 kcal/Tag)"),
                notes: calibrationNotes,
                source: String(localized: "Energiedichte: Forbes 1987, Hall 2007/2008")
            )
        }
    }

    /// Erklärung des Wochenbudgets.
    static func week(_ balance: DailyBalance) -> Explanation {
        guard let plan = balance.weekPlan else {
            return Explanation(title: String(localized: "Wochenbudget"), summary: String(localized: "Das Wochenbudget ist ausgeschaltet (Einstellungen → Essen)."))
        }
        var rows: [Explanation.Row] = [
            .init(label: String(localized: "Grund-Tagesziel"), value: Fmt.kcal(plan.baseTargetKcal)),
            .init(label: String(localized: "Budget Mo–So"), value: Fmt.kcal(plan.weeklyBudgetKcal)),
            .init(label: String(localized: "Bisher verbraucht (bis gestern)"), value: Fmt.kcal(plan.usedBeforeTodayKcal)),
            .init(label: String(localized: "Ziel heute"), value: Fmt.kcal(plan.todayTargetKcal ?? plan.baseTargetKcal), emphasized: true),
        ]
        let extras = plan.days.filter { $0.plannedExtraKcal > 0 }
        for day in extras {
            rows.append(.init(label: String(localized: "Genuss \(Fmt.weekday(day.day.startDate(in: .current)))"), value: "+\(Fmt.kcal(day.plannedExtraKcal))"))
        }
        var notes = [
            String(localized: "Ein Abend mit Wein oder Pizza ist kein Fehltag, sondern Teil der Woche. Die restlichen Tage gleichen sanft aus – höchstens 200 kcal weniger pro Tag, nie unter die Mindestzufuhr."),
            String(localized: "Heute zählt erst morgen mit. Dein Ziel springt also nicht, während du isst."),
            String(localized: "Tage ohne vollständige Erfassung zählen so, als hättest du nach Plan gegessen."),
        ]
        if plan.unabsorbedKcal > 50 {
            notes.append(String(localized: "\(Fmt.kcal(plan.unabsorbedKcal)) lassen sich diese Woche nicht sanft ausgleichen – kein Problem: Das zeigt sich einfach ein bisschen im Trend, und die neue Woche startet frisch."))
        }
        return Explanation(
            title: String(localized: "Wochenbudget"),
            summary: String(localized: "Statt jeden Tag ein starres Limit zu treffen, zählt die Woche."),
            rows: rows,
            formula: String(localized: "Rest der Woche = 7 × Grundziel − bisher gegessen − Genuss-Tage\nZiel heute = Rest ÷ verbleibende Tage (± 200 kcal)"),
            notes: notes
        )
    }

    static let calibrationNotes = [
        String(localized: "Gewichtsänderung: robuste Steigung aus deinen Wiegungen der letzten 21 Tage – einzelne Ausreißer (Wasser, Salz) kippen sie nicht."),
        String(localized: "Energiedichte: Wie viel kcal 1 kg Gewichtsänderung entspricht, hängt von deinem Körperfett ab (Forbes/Hall). Mit Waagen-Körperfett genauer, sonst aus BMI geschätzt. Die alte Faustregel 7700 kcal/kg stimmt erst bei viel Körperfett."),
        String(localized: "Tage, die als „nicht vollständig“ markiert sind oder unter 800 kcal liegen, zählen nicht."),
        String(localized: "Der Faktor ändert sich höchstens um 0,02 pro Tag – dein Ziel bleibt dadurch ruhig."),
    ]

    static func activity(_ snapshot: TodaySnapshot) -> Explanation {
        guard let goal = snapshot.activityGoalKcal else {
            return Explanation(
                title: String(localized: "Aktivität"),
                summary: String(localized: "Für den Aktivitätsring braucht MUKI mindestens 3 Tage mit aktivem Verbrauch von \(AppSettings.tracker.displayName) – oder ein festes Ziel in den Einstellungen.")
            )
        }
        let active = snapshot.activeTodayKcal ?? 0
        return Explanation(
            title: String(localized: "Aktivität"),
            summary: String(localized: "Der innere Ring zeigt deine aktiven Kalorien heute (Bewegung und Training, ohne Grundumsatz) im Verhältnis zu deinem Aktivitätsziel."),
            rows: [
                .init(label: String(localized: "Aktiv bisher"), value: Fmt.kcal(active), emphasized: true),
                .init(label: snapshot.activityGoalIsAutomatic ? String(localized: "Ziel (automatisch)") : String(localized: "Ziel (fest)"), value: Fmt.kcal(goal)),
                .init(label: String(localized: "Erreicht"), value: Fmt.percent(fraction: goal > 0 ? active / goal : 0, decimals: 0)),
            ],
            notes: [
                snapshot.activityGoalIsAutomatic
                    ? String(localized: "Automatisch: dein üblicher aktiver Verbrauch (Median der letzten 14 Tage), mit dem Korrekturfaktor der Kalibrierung. So ist das Ziel ein normaler Tag für dich – nicht mehr und nicht weniger.")
                    : String(localized: "Fest eingestellt in den Einstellungen."),
                String(localized: "Der Aktivitätsring ändert dein Kalorienziel nicht: Das basiert auf deinem geglätteten Tagesbedarf, damit es tagsüber nicht springt."),
            ],
            source: String(localized: "\(AppSettings.tracker.displayName) → Apple Health (aktive Energie)")
        )
    }

    static func protein(_ balance: DailyBalance) -> Explanation {
        guard let protein = balance.protein else {
            return Explanation(title: String(localized: "Eiweißziel"), summary: String(localized: "Für das Eiweißziel wird ein Gewicht aus Apple Health benötigt."))
        }
        var notes = [
            String(localized: "Im Kaloriendefizit mit Krafttraining hilft mehr Eiweiß, Muskelmasse zu erhalten. Deshalb liegt der Standard beim Abnehmen und bei der Rekomposition höher (2,0 g/kg)."),
        ]
        if protein.fellBackToBodyMass {
            notes.insert(String(localized: "Du hast Magermasse als Bezug gewählt, aber es liegen keine Körperfett-Werte vor. Bis dahin wird das Körpergewicht verwendet."), at: 0)
        }
        return Explanation(
            title: String(localized: "Eiweißziel"),
            summary: String(localized: "Eiweißziel = Bezugsgewicht × Faktor."),
            rows: [
                .init(label: String(localized: "Bezug"), value: protein.basis.displayName),
                .init(label: protein.basis == .leanMass ? String(localized: "Magermasse (Trend)") : String(localized: "Gewicht (Trend)"), value: Fmt.kg(protein.referenceKg)),
                .init(label: String(localized: "Faktor"), value: "\(Fmt.number(protein.gramsPerKg, decimals: 1)) g/kg"),
                .init(label: String(localized: "Eiweißziel"), value: Fmt.grams(protein.grams), emphasized: true),
                .init(label: String(localized: "Gegessen"), value: Fmt.grams(balance.eatenProteinGrams)),
            ],
            notes: notes,
            source: String(localized: "Refalo, Trexler & Helms 2025 (Meta-Regression); Helms et al. 2014")
        )
    }

    static func energyToday(_ snapshot: TodaySnapshot) -> Explanation {
        guard let energy = snapshot.balance.energyToday else {
            return Explanation(title: String(localized: "Verbrauch heute"), summary: String(localized: "Heute sind noch keine Verbrauchsdaten von \(AppSettings.tracker.displayName) in Apple Health angekommen."))
        }
        return Explanation(
            title: String(localized: "Verbrauch heute"),
            summary: String(localized: "Bisheriger Verbrauch heute bis \(Fmt.time(snapshot.loadedAt)). Er steigt im Laufe des Tages und beeinflusst dein Kalorienziel nicht."),
            rows: [
                .init(label: String(localized: "Grundumsatz bisher"), value: Fmt.kcal(energy.basalKcal)),
                .init(label: String(localized: "Aktiv bisher"), value: Fmt.kcal(energy.activeKcal)),
                .init(label: String(localized: "Korrekturfaktor"), value: Fmt.number(snapshot.balance.wearableCorrectionFactor, decimals: 2)),
                .init(label: String(localized: "Verbrauch bisher"), value: Fmt.kcal(snapshot.balance.energyTodayCorrectedKcal ?? 0), emphasized: true),
            ],
            formula: String(localized: "Verbrauch = (Grundumsatz + aktiv) × Korrekturfaktor"),
            notes: [
                snapshot.balance.tdee?.source.isCalibrated == true
                    ? "Der Korrekturfaktor stammt aus der Kalibrierung mit deiner Zufuhr und deinem Gewichtsverlauf."
                    : "Der Korrekturfaktor bleibt 1,00, bis genug eigene Daten für die Kalibrierung vorliegen (14 Tage).",
            ],
            source: String(localized: "\(AppSettings.tracker.displayName) → \(AppSettings.tracker.companionApp) → Apple Health")
        )
    }

    static func weight(_ snapshot: TodaySnapshot) -> Explanation {
        guard let trend = snapshot.weightTrend.last else {
            return Explanation(title: String(localized: "Gewichtstrend"), summary: String(localized: "Noch keine Gewichtsmessung in Apple Health. Öffne kurz die Withings-App, damit sie synchronisiert."))
        }
        var rows: [Explanation.Row] = []
        if let latest = snapshot.latestWeight {
            rows.append(.init(label: String(localized: "Letzte Messung (\(Fmt.date(latest.date)))"), value: Fmt.kg(latest.value)))
        }
        rows.append(.init(label: String(localized: "Trendgewicht"), value: Fmt.kg(trend.trend), emphasized: true))
        if let change = snapshot.weightChange7Days {
            rows.append(.init(label: String(localized: "Trend 7 Tage"), value: Fmt.signedKg(change, decimals: 2)))
        }
        if let fat = snapshot.bodyFatTrend {
            rows.append(.init(label: String(localized: "Körperfett (Trend)"), value: Fmt.percent(fraction: fat)))
        }
        if let lean = snapshot.leanMassTrend {
            rows.append(.init(label: String(localized: "Magermasse (Trend)"), value: Fmt.kg(lean)))
        }
        return Explanation(
            title: String(localized: "Gewichtstrend"),
            summary: String(localized: "Das Tagesgewicht schwankt durch Wasser, Salz und Darminhalt um bis zu 1–2 kg. Der Trend glättet das, damit du die echte Entwicklung siehst."),
            rows: rows,
            formula: String(localized: "Trend_heute = Trend_gestern + 0,1 × (Messung − Trend_gestern)"),
            notes: [
                String(localized: "Pro Tag zählt die früheste Messung – am besten morgens nach dem Toilettengang, vor dem Essen."),
                String(localized: "Tage ohne Messung: Der Trend bleibt stehen (keine Interpolation)."),
                String(localized: "Körperfett von Waagen (Bioimpedanz) schwankt stark mit dem Wasserhaushalt. Aussagekräftig ist nur der Trend."),
            ],
            source: String(localized: "Withings-Waage → Withings-App → Apple Health")
        )
    }

    static func steps(_ snapshot: TodaySnapshot) -> Explanation {
        Explanation(
            title: String(localized: "Schritte"),
            summary: String(localized: "Schritte heute laut Apple Health (\(AppSettings.tracker.displayName)). Sie fließen bereits in den aktiven Verbrauch ein und werden nicht zusätzlich gezählt."),
            rows: [.init(label: String(localized: "Schritte heute"), value: Fmt.number(snapshot.stepsToday ?? 0), emphasized: true)],
            source: String(localized: "\(AppSettings.tracker.displayName) → \(AppSettings.tracker.companionApp) → Apple Health")
        )
    }

    // MARK: - Hilfen

    static func tdeeConfidenceNote(_ tdee: TDEEEstimate) -> String {
        switch tdee.source {
        case .wearable: String(localized: "Status: Schätzung aus den Daten von \(AppSettings.tracker.displayName). Die Kalibrierung anhand deiner Gewichtsentwicklung folgt, sobald genug Daten vorliegen (14 Tage).")
        case .formula: String(localized: "Status: Schätzung per Formel, bis 3 vollständige Tage mit \(AppSettings.tracker.displayName)-Daten vorliegen.")
        case .calibrated(_, _, let days), .observed(let days): String(localized: "Status: kalibriert seit \(days) Tagen mit deiner echten Zufuhr und Gewichtsentwicklung.")
        }
    }

    static func tdeeSource(_ tdee: TDEEEstimate) -> String {
        switch tdee.source {
        case .wearable(let days): String(localized: "\(AppSettings.tracker.displayName) (Ø \(days) Tage) über Apple Health")
        case .formula: String(localized: "Mifflin-St-Jeor × Aktivitätsfaktor")
        case .calibrated: String(localized: "\(AppSettings.tracker.displayName) × Korrekturfaktor aus deinen Daten")
        case .observed: String(localized: "Deine Zufuhr und dein Gewichtsverlauf")
        }
    }
}
