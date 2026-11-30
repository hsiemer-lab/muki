import MUKICore
import SwiftUI

/// Name, Lebensstil, Tipp-Verlauf und Wochenrückblick (nur auf dem iPhone, kein Konto).
enum PersonalSettings {
    static let nicknameKey = "profile.nickname"
    static let lifestyleAskedKey = "lifestyle.asked"
    static let drinksAlcoholKey = "lifestyle.alcohol"
    static let smokingKindsKey = "smoking.kinds"
    static let tipHistoryKey = "tips.history"
    static let recapShownWeekKey = "recap.shownWeek"
    static let recapNotifyKey = "recap.notify"

    static func registerDefaults(in defaults: UserDefaults = .standard) {
        defaults.register(defaults: [
            lifestyleAskedKey: false,
            drinksAlcoholKey: true,
            recapNotifyKey: true,
        ])
    }

    /// Vorname oder Spitzname, leer = keiner.
    static var nickname: String? {
        let value = UserDefaults.standard.string(forKey: nicknameKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? nil : value
    }

    /// Gespeichert als Text („cigarette,vape“), damit Ansichten per `@AppStorage` mitbekommen, wenn sich etwas ändert.
    static var smokingKinds: Set<SmokingKind> {
        get { decodeKinds(UserDefaults.standard.string(forKey: smokingKindsKey)) }
        set {
            UserDefaults.standard.set(encodeKinds(newValue), forKey: smokingKindsKey)
            UserDefaults.standard.set(!newValue.isEmpty, forKey: SmokingSettings.enabledKey)
        }
    }

    static func encodeKinds(_ kinds: Set<SmokingKind>) -> String {
        SmokingKind.allCases.filter(kinds.contains).map(\.rawValue).joined(separator: ",")
    }

    /// `nil` (noch nie gewählt): Wer den Zähler schon benutzt hat, behält alle Arten, sonst keine.
    static func decodeKinds(_ raw: String?) -> Set<SmokingKind> {
        guard let raw else {
            return SmokingSettings.trackingSince != nil ? Set(SmokingKind.allCases) : []
        }
        return Set(raw.split(separator: ",").compactMap { SmokingKind(rawValue: String($0)) })
    }

    static var lifestyle: Lifestyle {
        Lifestyle(smokingKinds: smokingKinds, drinksAlcohol: UserDefaults.standard.bool(forKey: drinksAlcoholKey))
    }

    // MARK: Tipp-Verlauf

    static var tipHistory: [String: DayKey] {
        get {
            let raw = UserDefaults.standard.dictionary(forKey: tipHistoryKey) as? [String: String] ?? [:]
            return raw.compactMapValues(DayKey.init(string:))
        }
        set {
            UserDefaults.standard.set(newValue.mapValues(\.description), forKey: tipHistoryKey)
        }
    }

    /// Tipp für heute (wird gemerkt, damit er den Tag über gleich bleibt).
    static func tipOfTheDay(context: DailyTips.Context, today: DayKey, calendar: Calendar = .current) -> DailyTips.Tip? {
        var history = tipHistory
        guard let tip = DailyTips.pick(context: context, history: history, today: today, calendar: calendar) else { return nil }
        if history[tip.id] != today {
            // Verlauf schlank halten: nur die letzten 60 Tage.
            let cutoff = today.adding(days: -60, calendar: calendar)
            history = history.filter { $0.value > cutoff }
            history[tip.id] = today
            tipHistory = history
        }
        return tip
    }

    static var recapShownWeek: DayKey? {
        get { UserDefaults.standard.string(forKey: recapShownWeekKey).flatMap(DayKey.init(string:)) }
        set { UserDefaults.standard.set(newValue?.description, forKey: recapShownWeekKey) }
    }
}

/// „Dein Alltag“: Name, Rauchen, Alkohol – im Onboarding, einmalig auf „Heute“ und in den Einstellungen.
struct LifestyleForm: View {
    @AppStorage(PersonalSettings.nicknameKey) private var nickname = ""
    @AppStorage(PersonalSettings.drinksAlcoholKey) private var drinksAlcohol = true
    @State private var smokingKinds = PersonalSettings.smokingKinds

    var body: some View {
        Section {
            TextField("Vorname oder Spitzname", text: $nickname)
                .textContentType(.nickname)
                .autocorrectionDisabled()
        } header: {
            Text("Wie soll MUKI dich nennen?")
        } footer: {
            Text("Freiwillig. Bleibt nur auf deinem iPhone.")
        }
        Section {
            ForEach(SmokingKind.allCases, id: \.self) { kind in
                Toggle(isOn: Binding(
                    get: { smokingKinds.contains(kind) },
                    set: { on in
                        if on { smokingKinds.insert(kind) } else { smokingKinds.remove(kind) }
                        PersonalSettings.smokingKinds = smokingKinds
                    }
                )) {
                    Label(kind.plural, systemImage: kind.systemImage)
                }
            }
        } header: {
            Text("Rauchst du?")
        } footer: {
            Text(smokingKinds.isEmpty
                 ? "Nichts gewählt = Nichtraucher:in. Dann gibt es keinen Rauch-Zähler und keine Tipps dazu."
                 : "Der Zähler auf „Heute“ zeigt nur, was du gewählt hast – ohne Bewertung.")
        }
        Section {
            Toggle("Ich trinke Alkohol (auch nur ab und zu)", isOn: $drinksAlcohol)
        } footer: {
            Text("Aus: keine alkoholischen Vorschläge bei Getränken und keine Tipps dazu. Eintragen kannst du trotzdem alles.")
        }
        // Auswahl sofort festschreiben, damit Zähler und Einstellung zusammenpassen.
        .onAppear { PersonalSettings.smokingKinds = smokingKinds }
    }
}

/// Fragt die Alltags-Einstellungen einmalig ab (für alle, die das Onboarding schon vorher gemacht haben).
struct LifestyleQuestionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(PersonalSettings.lifestyleAskedKey) private var asked = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Damit MUKI nur zeigt, was zu dir passt. Du kannst alles später in den Einstellungen ändern.")
                        .foregroundStyle(.secondary)
                }
                LifestyleForm()
            }
            .navigationTitle("Kurz zu dir")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig", systemImage: "checkmark") {
                        asked = true
                        dismiss()
                    }
                    .labelStyle(.iconOnly)
                }
            }
        }
        .interactiveDismissDisabled()
    }
}

// MARK: - Tipp des Tages

enum TipTexts {
    static func text(_ id: String) -> String {
        switch id {
        case "protein.distribution": String(localized: "Eiweiß lieber auf 3–4 Mahlzeiten verteilen (je etwa eine Handvoll Quark, Ei, Fisch oder Linsen) als alles auf einmal – das nutzt den Muskeln mehr.")
        case "protein.satiety": String(localized: "Eiweiß sättigt am längsten. Ein eiweißreiches Frühstück macht den restlichen Tag oft leichter.")
        case "protein.evening": String(localized: "Trainingstag: Ein Quark oder Skyr am Abend versorgt die Muskeln über Nacht mit Eiweiß.")
        case "protein.lowYesterday": String(localized: "Gestern war's etwas weniger Eiweiß – heute einfach eine Portion Skyr, Eier oder Hülsenfrüchte extra einplanen.")
        case "nutrition.volume": String(localized: "Gemüse, Obst und Vollkorn bringen viel Volumen und Ballaststoffe für wenige Kalorien – du wirst satt und hast mehr auf dem Teller.")
        case "nutrition.slow": String(localized: "Langsam essen lohnt sich: Das Sättigungsgefühl braucht rund 20 Minuten, bis es ankommt.")
        case "nutrition.trend": String(localized: "Ein Abend mit mehr ist kein Rückschritt. Was zählt, ist der Trend über Wochen – nicht ein einzelner Tag.")
        case "nutrition.fluctuation": String(localized: "Das Gewicht schwankt täglich um 1–2 kg durch Wasser und Salz. Darum zeigt MUKI den Trend statt der Tageszahl.")
        case "training.overload": String(localized: "Heute ein bisschen mehr als letztes Mal – eine Wiederholung oder 2,5 kg reichen. Kleine Schritte bringen den Fortschritt.")
        case "training.reserve": String(localized: "Du musst nicht bis zum Muskelversagen gehen: 1–3 Wiederholungen „in Reserve“ wirken für den Muskelaufbau fast genauso gut.")
        case "training.volume": String(localized: "Für Muskelaufbau sind etwa 10 oder mehr Sätze pro Muskel und Woche ein guter Bereich – verteilt auf 2 Einheiten.")
        case "training.restDay": String(localized: "Ruhetag! Muskeln wachsen in der Erholung. Ein Spaziergang tut trotzdem gut.")
        case "training.who": String(localized: "Die WHO empfiehlt Krafttraining an mindestens 2 Tagen pro Woche – für alle Erwachsenen, nicht nur für Sportler.")
        case "training.creatine": String(localized: "Kreatin (3–5 g täglich) gehört zu den am besten untersuchten Supplements für Kraft und Muskelaufbau.")
        case "activity.walkAfterMeal": String(localized: "10–15 Minuten Spaziergang nach dem Essen glätten den Blutzuckeranstieg – und tun einfach gut.")
        case "activity.steps": String(localized: "Gestern waren es eher wenige Schritte. Schon rund 7.000 am Tag bringen viel für die Gesundheit – heute vielleicht ein kleiner Umweg?")
        case "sleep.shortAppetite": String(localized: "Kurze Nacht? Dann ist der Appetit oft größer. Ein eiweißreiches Frühstück hilft, gut durch den Tag zu kommen.")
        case "sleep.deficitMuscle": String(localized: "Wenig Schlaf im Kaloriendefizit kostet eher Muskeln. Heute Abend vielleicht etwas früher ins Bett?")
        case "sleep.caffeine": String(localized: "Koffein wirkt lange nach: Den letzten Kaffee am besten etwa 8 Stunden vor dem Schlafengehen.")
        case "sleep.regular": String(localized: "Regelmäßige Schlafenszeiten – auch am Wochenende – sind für die Erholung fast so wichtig wie die Dauer.")
        case "sleep.morningLight": String(localized: "Tageslicht am Morgen stellt die innere Uhr und hilft abends beim Einschlafen.")
        case "hydration.mealGlass": String(localized: "Einfacher Trick: Zu jeder Mahlzeit ein Glas Wasser.")
        case "hydration.summer": String(localized: "Warme Tage: Über den Tag verteilt trinken, nicht erst bei Durst.")
        case "season.vitaminD": String(localized: "Von Oktober bis März reicht die Sonne in Deutschland kaum für Vitamin D. Ob du etwas brauchst, zeigt ein Bluttest beim Arzt.")
        case "season.winterWalk": String(localized: "Auch im Winter raus: Ein Spaziergang mittags bringt Licht, Bewegung und gute Laune.")
        case "season.cookies": String(localized: "Plätzchen, Glühwein, Weihnachtsessen – gehört dazu. Das Wochenbudget gleicht es über die Tage aus.")
        case "alcohol.sleep": String(localized: "Gut zu wissen: Alkohol macht zwar müde, die zweite Nachthälfte wird aber oft unruhiger. Ein Glas Wasser dazu hilft.")
        case "alcohol.freeDays": String(localized: "Ein paar alkoholfreie Tage pro Woche sind eine einfache, gute Gewohnheit.")
        case "smoking.twentyMinutes": String(localized: "Schon 20 Minuten nach einer Zigarette sinken Puls und Blutdruck wieder – jede Pause zählt.")
        case "smoking.help": String(localized: "Wenn du mal aufhören möchtest: Das Rauchfrei-Telefon 0800 8 31 31 31 hilft kostenlos.")
        case "mindset.habits": String(localized: "Neue Gewohnheiten brauchen im Schnitt gut zwei Monate. Ein ausgelassener Tag wirft dich dabei nicht zurück.")
        default: ""
        }
    }

    static func explanation(_ tip: DailyTips.Tip) -> Explanation {
        Explanation(
            title: String(localized: "Tipp des Tages"),
            summary: text(tip.id),
            notes: [String(localized: "MUKI wählt jeden Tag einen Tipp aus einer geprüften Liste – passend zu deinem Ziel, deiner Nacht, Trainings- oder Ruhetag und der Jahreszeit. Ein Tipp kommt frühestens nach 14 Tagen wieder.")],
            source: tip.source
        )
    }
}

/// Karte „Tipp des Tages“ auf „Heute“.
struct TipOfTheDayCard: View {
    let tip: DailyTips.Tip
    let onTap: () -> Void

    var body: some View {
        Card(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                CardHeader(title: String(localized: "Tipp des Tages"), systemImage: "lightbulb")
                Text(TipTexts.text(tip.id))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
