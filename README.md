# MUKI

Persönliche iPhone-App für Energiebilanz, Ernährung und Krafttraining (Polar Loop 2 + Withings über Apple Health).
Spezifikation und Arbeitsweise: [`CLAUDE.md`](CLAUDE.md). Recherche und Quellen: [`docs/RESEARCH.md`](docs/RESEARCH.md).

## Voraussetzungen

- Mac mit **Xcode 27** (iOS-27-SDK; die Foto-KI nutzt `Attachment` aus Foundation Models). Läuft weiterhin ab iOS 26.
- Für Foto/Text-KI: iPhone mit Apple Intelligence (ab iPhone 15 Pro), Apple Intelligence eingeschaltet. Ohne läuft alles andere normal.
- iPhone mit iOS 26, Fitness-Tracker (z. B. Polar, WHOOP, Apple Watch, Garmin) und Waage (Withings) mit Apple Health verbunden

## Auf dem iPhone starten

1. `MUKI.xcodeproj` in Xcode öffnen.
2. Target **MUKI** → *Signing & Capabilities* → dein Team wählen. Bei Bedarf die Bundle-ID `de.muki.app` ändern.
3. Prüfen, dass unter *Capabilities* **HealthKit** mit *Background Delivery* aktiv ist. Die Entitlements-Datei liegt bei, Xcode muss sie aber beim Signieren registrieren.
4. iPhone anschließen, als Ziel wählen und mit ⌘R starten.
5. Im Onboarding den Zugriff auf Apple Health erlauben. Beim ersten Start nach dem Update auf Phase 2 fragt Apple Health zusätzlich nach Schreibzugriff (Ernährung, Training) und Lesezugriff auf Trainings und Puls.
6. Für den Barcode-Scan die Kamera erlauben.

## Phase 3 testen

- **Suche:** Im Essen-Sheet „Mandarine“ tippen → Treffer aus der Basisliste. „Suchen“ drücken → Produkte von Open Food Facts. Ohne Treffer → „mit KI schätzen“.
- **Foto / Text:** „Foto der Mahlzeit“ oder „Text / Diktat“ → Vorschläge prüfen (Menge, löschen, hinzufügen) → „Übernehmen“.
- **Nährwerttabelle:** „Selbst eintragen“ → „Foto aufnehmen“ → Werte werden ausgefüllt.
- **Getränke:** Leiste „Getränke“ (Glühwein, Wein, Bier …).
- **Wochenbudget & Genuss:** Heute → Wochenleiste antippen für die Erklärung, „Genuss einplanen“.
- **Supplements:** Einstellungen → Meine Supplements, abhaken auf Heute.
- **Kalibrierung:** sichtbar ab 14 Tagen mit ≥ 10 vollständig erfassten Tagen und ≥ 8 Wiegungen (Badge „Kalibriert seit …“, Körper-Tab).

## Phase 4 einrichten & testen

- **Signing:** In Xcode bei *beiden* Targets (**MUKI** und **MUKIWidgets**) dein Team wählen. Die App Group `group.de.muki.app` legt Xcode beim automatischen Signieren selbst an. Falls Xcode meldet, dass die Gruppe vergeben ist: in beiden `.entitlements`-Dateien und in `WidgetSnapshot.appGroup` einen eigenen Namen eintragen, z. B. `group.<deinname>.muki`.
- **Widget:** Sperrbildschirm lange drücken → Anpassen → Widgets → MUKI „Restbudget & Eiweiß“. Es aktualisiert sich, sobald du in MUKI etwas erfasst.
- **Live Activity:** Training starten, Satz abhaken → Countdown auf dem Sperrbildschirm und in der Dynamic Island.
- **Waagen-Erinnerung:** Ab 11 Uhr ohne Messung erscheint eine Karte auf Heute. Die Mitteilung schaltest du in den Einstellungen ein.
- **Studio-Erinnerung:** Einstellungen → Studio-Erinnerung → im Studio „Ich bin gerade im Studio“ tippen, dann einschalten (Standort „Immer“ erlauben).
- **Export:** Einstellungen → Datenexport → CSV oder JSON → Teilen.

Im **Simulator** nutzt die App automatisch synthetische Daten (`MockHealthService`). Der Barcode-Scanner braucht ein echtes iPhone; im Simulator kann die Barcode-Nummer eingetippt werden (Open Food Facts wird echt abgefragt).

## Tests (Domain-Logik)

Alle Berechnungen liegen im lokalen Swift Package `Packages/MUKICore` und haben keine Abhängigkeit zu UI oder HealthKit.

```bash
cd Packages/MUKICore && swift test
```

In Xcode: Schema **MUKICore** wählen und mit ⌘U testen.

## Struktur

```
MUKIWidgets/          Widget-Extension: Sperrbildschirm-Widget, Live Activity (Pausen-Timer)
MUKI/                 App (SwiftUI)
  App/                Einstieg, Tab-Bar, Preview-Daten
  Services/           HealthKit, Open Food Facts, KI auf dem Gerät, Texterkennung (+ Mocks)
  Persistence/        SwiftData (Profil, Essen, Training, Geräte), Übungsbibliothek
  Features/           Today, Food, Training, Body, Supplements, Onboarding, Settings
  Shared/             Design-System, Formatierung, Erklärungen
Packages/MUKICore/    Domain: Trend, TDEE (adaptiv), Energiedichte, Wochenbudget, Prognose, Ziele, Nährwerte,
                      Basisliste, Etikett-Leser, Progression, Geräte-Last, Verknüpfung, Supplements (+ Tests)
docs/                 Recherche
```
