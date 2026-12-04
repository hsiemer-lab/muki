import SwiftUI

/// Einstellungen → Hilfe & häufige Fragen. Kurze, sachliche Antworten zu Einrichtung, Datenquellen und Datenschutz.
struct HelpView: View {
    struct Topic: Identifiable {
        let id: String
        let title: String
        let systemImage: String
        let items: [Item]
    }

    struct Item: Identifiable {
        let id = UUID()
        let question: String
        let answer: String
    }

    var body: some View {
        List {
            ForEach(Self.topics) { topic in
                Section {
                    ForEach(topic.items) { item in
                        DisclosureGroup {
                            Text(item.answer)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.vertical, 4)
                        } label: {
                            Text(item.question).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } header: {
                    Label(topic.title, systemImage: topic.systemImage)
                }
            }
            Section {
                Text("MUKI ersetzt keine ärztliche oder ernährungsmedizinische Beratung.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Hilfe & häufige Fragen")
        .navigationBarTitleDisplayMode(.inline)
    }

    static let topics: [Topic] = [
        Topic(id: "start", title: String(localized: "Erste Schritte"), systemImage: "flag", items: [
            Item(question: String(localized: "Brauche ich ein Konto für MUKI?"),
                 answer: String(localized: "Nein. MUKI hat kein eigenes Konto und kein Passwort. Deine Daten liegen nur auf deinem iPhone. Ein Login gibt es nur bei Polar, und den verwaltet Polar selbst.")),
            Item(question: String(localized: "Woher kommen Verbrauch, Gewicht und Schlaf?"),
                 answer: String(localized: "Aus Apple Health. Dein Fitness-Tracker und deine Waage schreiben ihre Werte über ihre eigenen Apps dorthin, MUKI liest sie aus. Polar-Nutzer können zusätzlich Polar direkt verbinden.")),
            Item(question: String(localized: "Wie wird mein Kalorienziel berechnet?"),
                 answer: String(localized: "Am Anfang aus dem Verbrauch deines Trackers (Mittel der letzten 7 Tage) bzw. aus Größe, Gewicht, Alter und Trainingstagen. Nach etwa zwei Wochen mit Essen und Wiegen vergleicht MUKI deine Zufuhr mit deinem Gewichtstrend und kalibriert den Bedarf selbst. Tippe auf eine Zahl, um zu sehen, woher sie kommt.")),
        ]),
        Topic(id: "health", title: String(localized: "Apple Health"), systemImage: "heart.text.square", items: [
            Item(question: String(localized: "Es fehlen Werte. Was kann ich tun?"),
                 answer: String(localized: "Prüfe den Lesezugriff: iPhone-Einstellungen → Apps → Health → Datenzugriff & Geräte → MUKI → „Alle aktivieren“. iOS sagt MUKI nicht, welche Werte du ausgeschaltet hast. Danach MUKI einmal ganz schließen und neu öffnen. Unter Einstellungen → „Daten heute prüfen“ siehst du, welche Quelle was geliefert hat.")),
            Item(question: String(localized: "Meine Werte kommen verspätet."),
                 answer: String(localized: "Viele Tracker und Waagen übertragen erst, wenn ihre eigene App geöffnet wird. Öffne kurz die App deines Trackers bzw. die Withings-App, dann lädt MUKI von selbst neu.")),
            Item(question: String(localized: "Was schreibt MUKI in Apple Health?"),
                 answer: String(localized: "Deine Mahlzeiten (Kalorien, Eiweiß, Kohlenhydrate, Fett). Kraft- und Ausdauertrainings nur, wenn du es einschaltest und kein Tracker-Training im selben Zeitraum existiert, damit nichts doppelt zählt.")),
        ]),
        Topic(id: "polar", title: String(localized: "Polar verbinden"), systemImage: "waveform.path.ecg", items: [
            Item(question: String(localized: "Warum Polar extra verbinden?"),
                 answer: String(localized: "Polar Flow gibt an Apple Health nur den Puls aus Trainings weiter. Über die Polar-Verbindung holt MUKI zusätzlich deinen Puls über den ganzen Tag (alle 5 Minuten) und Nightly Recharge (HRV, Ø Puls und Atmung der Nacht).")),
            Item(question: String(localized: "Wie verbinde ich Polar?"),
                 answer: String(localized: "Einstellungen → Polar → „Mit Polar anmelden“. Melde dich mit deinem Polar-Konto an und bestätige mit „OK“. Das ist nur einmal nötig, die Verbindung bleibt bestehen, auch wenn du MUKI schließt.")),
            Item(question: String(localized: "Sieht MUKI mein Polar-Passwort?"),
                 answer: String(localized: "Nein. Du meldest dich direkt bei Polar an. MUKI erhält nur einen Zugangsschlüssel, der im Schlüsselbund deines iPhones liegt. Ein kleiner MUKI-Anmeldedienst tauscht dabei nur den Anmelde-Code gegen diesen Schlüssel. Er speichert nichts und sieht keine Gesundheitsdaten – die gehen direkt von Polar auf dein iPhone.")),
            Item(question: String(localized: "Neue Polar-Werte fehlen noch."),
                 answer: String(localized: "Polar hat neue Werte erst, wenn deine Polar-Flow-App synchronisiert hat. Öffne kurz Polar Flow, dann MUKI. Unter Einstellungen → Polar → „Daten jetzt abrufen“ siehst du, was angekommen ist.")),
            Item(question: String(localized: "Wie trenne ich Polar wieder?"),
                 answer: String(localized: "Einstellungen → Polar → „Polar trennen“. Das widerruft den Zugang bei Polar und löscht den Schlüssel vom iPhone. Du kannst den Zugang auch in Polar Flow unter den verbundenen Diensten entfernen.")),
        ]),
        Topic(id: "trackers", title: String(localized: "Andere Tracker"), systemImage: "applewatch", items: [
            Item(question: String(localized: "Welche Tracker funktionieren?"),
                 answer: String(localized: "Jeder, der Verbrauch und Trainings in Apple Health schreibt: Apple Watch, Garmin, Polar, WHOOP, Oura, Withings und andere. Wähle deinen unter „Mein Fitness-Tracker“, damit Texte und Hinweise passen.")),
            Item(question: String(localized: "Warum sehe ich keinen Pulsverlauf über den Tag?"),
                 answer: String(localized: "Nicht jeder Tracker gibt den Tagespuls an Apple Health weiter. Apple Watch und Garmin tun es, Polar und WHOOP nur bei Trainings, Fitbit gar nicht direkt. Die Herz-Karte erklärt, was für deinen Tracker gilt.")),
        ]),
        Topic(id: "privacy", title: String(localized: "Daten & Datenschutz"), systemImage: "lock", items: [
            Item(question: String(localized: "Wo liegen meine Daten?"),
                 answer: String(localized: "Nur auf deinem iPhone und, falls du es nutzt, im iCloud-Backup deines iPhones. MUKI hat keinen eigenen Server für deine Daten. Die KI-Funktionen laufen auf dem Gerät.")),
            Item(question: String(localized: "Wie sichere ich meine Daten?"),
                 answer: String(localized: "Einstellungen → Datensicherung: Wähle einen Ordner, z. B. in iCloud Drive. MUKI sichert dann einmal am Tag und behält die letzten 14 Sicherungen. Zusätzlich gibt es den Export als CSV oder JSON.")),
            Item(question: String(localized: "Wie lösche ich alles?"),
                 answer: String(localized: "Trenne zuerst Polar (Einstellungen → Polar), dann lösche die App. Damit sind alle Daten von MUKI auf dem iPhone entfernt. Was MUKI in Apple Health geschrieben hat, löschst du in der Health-App unter „Datenquellen & -zugriff“ → MUKI.")),
        ]),
    ]
}

#Preview {
    NavigationStack { HelpView() }
}
