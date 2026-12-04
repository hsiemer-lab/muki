# Projekt: MUKI – persönliche Gesundheits- & Trainings-App (iPhone)

> Diese Datei ist das Projektprotokoll für den KI-Coding-Assistenten (Claude Code liest `CLAUDE.md`, OpenAI Codex liest `AGENTS.md` – Datei ggf. umbenennen/kopieren).
> Arbeite die Phasen der Reihe nach ab. Beginne jede Phase mit einem kurzen Plan, warte auf mein OK, dann umsetzen, testen, committen.

---

## 1. Ziel der App

Eine native iPhone-App **nur für mich (Einzelnutzer, kein App Store, kein Login, kein eigener Server in v1)**, die:

1. meinen **Kalorienverbrauch** (Polar Loop 2) und meine **Körperwerte** (Withings-Waage) aus Apple Health liest,
2. mein **Essen** per Barcode, Foto (KI) und Schnelleingabe erfasst,
3. mein **Krafttraining im Fitnessstudio** (EasyFitness) mit Sätzen/Wiederholungen/Gewicht protokolliert,
4. alles zu einer **genauen, sich selbst kalibrierenden Energiebilanz** zusammenführt,
5. sich an ein **frei wählbares Ziel** anpasst (bei mir: Abnehmen + Muskelaufbau).

Leitlinien: **intuitiv, logisch, genau.** Jede Zahl muss nachvollziehbar sein (Tippen auf einen Wert zeigt, woher er kommt).

---

## 2. Datenquellen & Datenfluss

```
Polar Loop 2 ──► Polar Flow App ──┐
                                  ├──► Apple Health (HealthKit) ◄──► MUKI     
Withings-Waage ─► Withings App ───┘                                    │
                                                                       ├──► Open Food Facts (Barcode)
                                                                       └──► KI-Vision-API (Foto)
```

**Apple Health ist die einzige Quelle für Geräte-Daten.** Keine direkte Polar-/Withings-API in v1.

### HealthKit – lesen
| Typ | Quelle | Verwendung |
|---|---|---|
| `activeEnergyBurned` | Polar | Aktiver Verbrauch |
| `basalEnergyBurned` | Polar | Grundumsatz |
| `stepCount` | Polar | Schritte |
| `heartRate` | Polar (nur während Training) | Trainingspuls |
| `HKWorkout` | Polar | Trainingseinheiten (Typ, Dauer, kcal) |
| `sleepAnalysis` | Polar | Schlafdauer (Kontext/Erholung) |
| `bodyMass` | Withings | Gewicht |
| `bodyFatPercentage` | Withings | Körperfett |
| `leanBodyMass` | Withings (falls vorhanden) | Magermasse |

### HealthKit – schreiben
- `dietaryEnergyConsumed`, `dietaryProtein`, `dietaryCarbohydrates`, `dietaryFatTotal` (pro Mahlzeit als Sample, mit Metadaten `mealType`)
- Optional: `HKWorkout` Typ `traditionalStrengthTraining` **nur** wenn kein Polar-Workout im selben Zeitraum existiert (Duplikate vermeiden!)

### Bekannte Einschränkungen (im UI berücksichtigen)
- Withings synchronisiert nach Apple Health oft erst, wenn die Withings-App geöffnet wird → Hinweis-Karte „Heute noch keine Waagen-Messung – Withings-App kurz öffnen“ mit Deep-Link, falls bis 11 Uhr kein Gewicht da ist.
- Polar überträgt keine durchgehende Herzfrequenz → keine Ruhepuls-Analysen in v1.
- HealthKit-Daten können verspätet kommen → `HKObserverQuery` + Background Delivery nutzen, Tageswerte bei Änderungen neu berechnen.

---

## 3. Tech-Stack & Regeln

- **Swift 6**, **SwiftUI**, Ziel: aktuelle iOS-Version (Minimum iOS 26), nur iPhone, Hochformat
- **SwiftData** für lokale Daten (Essen, Training, Ziele, Einstellungen)
- **HealthKit**, **Swift Charts**, **AVFoundation/VisionKit** (`DataScannerViewController`) für Barcode
- **WidgetKit** + **ActivityKit** (Phase 4)
- Architektur: **MVVM mit `@Observable`**, Services als Protokolle (`HealthService`, `FoodLookupService`, `FoodVisionService`) → mockbar für Tests und Previews
- Keine Drittanbieter-Abhängigkeiten ohne Rückfrage
- API-Keys **nur im Keychain**, Eingabe über Einstellungen – niemals im Code oder Repo
- Sprache der App: **Deutsch**, Einheiten metrisch (kg, g, kcal), Code/Bezeichner auf Englisch
- Dark Mode + Dynamic Type + VoiceOver-Labels von Anfang an
- Jede Berechnung als reine Funktion in `Packages/MUKICore` mit **Unit-Tests** (Swift Testing)
- SwiftUI-Previews mit Mock-Daten für jeden Screen
- Kleine Commits, aussagekräftige Messages, nach jeder Phase lauffähig auf echtem iPhone

### Projektstruktur
```
MUKI/
  App/            (App-Einstieg, Navigation, Preview-Daten)
  Services/       (HealthKit, OpenFoodFacts, Vision-API, Keychain)
  Persistence/    (SwiftData-Modelle)
  Features/
    Today/  Food/  Training/  Body/  Onboarding/  Settings/
  Shared/         (Design-System: Farben, Typo, Komponenten)
Packages/MUKICore/  (= „Domain“: Modelle, Berechnungen – kein UI, kein HealthKit;
                     lokales Swift Package inkl. Tests, läuft auch per `swift test`)
docs/RESEARCH.md    (Recherche, Quellen, begründete Abweichungen)
```

---

## 4. Ziele (frei wählbar)

Beim Onboarding und jederzeit in den Einstellungen änderbar. Kombination erlaubt.

| Ziel | Kalorienziel | Hauptkennzahl | Warnungen |
|---|---|---|---|
| Abnehmen | TDEE − 300 … − 700 kcal (Tempo wählbar) | Kalorien | Verlust > 1 %/Woche |
| Muskelaufbau | TDEE + 200 … + 300 kcal | Eiweiß, Trainingsfortschritt | Zunahme > 0,5 %/Woche |
| **Abnehmen + Muskelaufbau (Rekomposition)** | TDEE − 300 … − 500 kcal | **Eiweiß + Kalorien gleichrangig** | Verlust > 0,75 %/Woche, Eiweiß < Ziel an 3 Tagen in Folge |
| Gewicht halten | TDEE ± 0 | Kalorien | Trend ± 1 kg |
| Ausdauer | TDEE ± 0, mehr Kohlenhydrate | Trainingsumfang | – |
| Nur Überblick | keins | – | – |

**Eiweißziel:** Standard 1,8 g/kg Körpergewicht (einstellbar 1,6–2,2). Bei Körperfett-Wert vorhanden: optional auf Magermasse beziehen (2,2–2,5 g/kg Magermasse).

**Trainingstag-Logik (optional, Schalter):** Trainingstage +150 kcal (aus Kohlenhydraten), Ruhetage entsprechend weniger, sodass der Wochenschnitt gleich bleibt.

Onboarding fragt ab: Ziel(e), Größe, Geburtsjahr, Geschlecht (für Start-Schätzung), Zielgewicht oder Ziel-Körperfett, Tempo, Trainingstage/Woche, Eiweißfaktor. Gewicht kommt aus HealthKit.

---

## 5. Kernlogik (Domain)

### 5.1 Gewichtstrend
- Exponentiell geglätteter Mittelwert (EMA, α = 0,1) über tägliche Gewichtswerte (bei mehreren Messungen/Tag: früheste Messung am Morgen).
- Fehlende Tage: Trend fortschreiben, nicht interpolieren.
- Genauso für Körperfett % und Fettmasse (Gewicht × KF %).

### 5.2 Adaptiver Tagesbedarf (TDEE) – das Herzstück für Genauigkeit
1. **Start (Tag 0–13):** TDEE = Polar (`basal` + `active`) als 7-Tage-Mittel. Fallback ohne Polar-Daten: Mifflin-St-Jeor × Aktivitätsfaktor.
2. **Ab 14 Tagen mit ≥ 10 Tagen Essens- und ≥ 8 Tagen Gewichtsdaten im Fenster:**
   `TDEE_beobachtet = Ø Zufuhr (kcal/Tag) − (ΔTrendgewicht_kg × 7700) / Tage` über die letzten 21 Tage
3. **Korrekturfaktor Polar:** `k = TDEE_beobachtet / Ø Polar-Verbrauch`, begrenzt auf 0,75–1,25, langsam angepasst (max. ± 0,02 pro Tag).
4. **Angezeigter Verbrauch heute** = Polar-Werte heute × k.
5. Unvollständig erfasste Tage (Nutzer markiert „Tag nicht vollständig“ oder < 800 kcal erfasst) werden aus der Berechnung ausgeschlossen.
6. UI zeigt Konfidenz: „Schätzung“ (grau) → „Kalibriert seit X Tagen“ (grün).

Unit-Tests mit synthetischen Datenreihen (konstantes Defizit muss korrekten TDEE ± 3 % ergeben, Ausreißer-Tage dürfen nicht kippen).

### 5.3 Tagesbilanz
`Restbudget = Kalorienziel_heute − gegessen`
`Kalorienziel_heute = TDEE (+ Trainingstag-Anpassung) + Zielanpassung`
Hinweis: Kalorienziel basiert auf **TDEE (geglättet)**, nicht auf dem Live-Verbrauch des Tages, damit es tagsüber nicht springt. Live-Verbrauch wird separat als Info gezeigt.

### 5.4 Prognose
Zieldatum aus Trend-Steigung der letzten 28 Tage; nur anzeigen, wenn Trend in Zielrichtung zeigt.

---

## 6. Essen erfassen

### 6.1 Barcode
- `DataScannerViewController` (EAN-13/EAN-8)
- Lookup: `GET https://world.openfoodfacts.org/api/v2/product/{barcode}.json` (eigener User-Agent `MUKI/1.0 (privat)`)
- Werte pro 100 g übernehmen, Portionsauswahl: Gramm-Regler, „1 Portion“ (falls angegeben), zuletzt genutzte Menge
- Produkt lokal cachen; nicht gefunden → manuell anlegen (Nährwerttabelle optional per Foto/Texterkennung, Phase 3)

### 6.2 Foto (KI)
- Foto aufnehmen → verkleinern (max. 1024 px, JPEG) → an Vision-API (Anbieter in Einstellungen wählbar, Key im Keychain)
- Prompt verlangt **strukturiertes JSON**: Liste von `{name, estimated_grams, kcal, protein_g, carbs_g, fat_g, confidence}`
- Ergebnis **immer als Vorschlag**: Nutzer sieht jede Komponente, kann Gramm per Regler anpassen, Einträge löschen/hinzufügen, dann „Übernehmen“
- Konfidenz < 0,6 → gelb markieren
- Foto optional lokal speichern (Einstellung), nie in der Cloud ablegen

### 6.3 Schnelleingabe
- Freitext / Diktat („200 g Magerquark, eine Banane“) → per KI-API in Einträge zerlegen → gleiche Bestätigungsansicht
- **Favoriten**, **Zuletzt gegessen**, **„Gestern wiederholen“**, **eigene Mahlzeiten** (Kombination mehrerer Lebensmittel)

### 6.4 Datenmodell (SwiftData)
`FoodItem` (Name, Marke, Barcode?, kcal/P/K/F pro 100 g, Quelle) · `FoodEntry` (Item, Gramm, Mahlzeit, Zeitpunkt, Quelle: barcode/photo/text/manual, healthKitUUIDs) · `MealTemplate`

---

## 7. Krafttraining (EasyFitness)

Polar misst Puls/kcal, aber **keine Sätze/Wdh./Gewichte** → eigener Logger.

- **Übungsbibliothek** (vorbefüllt mit gängigen Geräte- und Freihantelübungen, eigene ergänzbar; Feld „Gerät/Studio-Notiz“)
- **Trainingspläne** (z. B. Ganzkörper A/B, Ober/Unter) mit Übungsreihenfolge, Ziel-Sätze, Wdh.-Bereich (z. B. 3 × 8–12)
- **Live-Training:**
  - Letzte Werte vorausgefüllt, große Buttons `+2,5 kg` / `−2,5 kg` / `+1 Wdh.`, Satz abhaken mit einem Tipp
  - Pausen-Timer startet automatisch nach Satz (Standard 90 s), sichtbar als Live Activity / Sperrbildschirm (Phase 4)
  - Optional RIR/RPE pro Satz
- **Progression (Double Progression):** Wenn alle Sätze das obere Ende des Wdh.-Bereichs erreichen → nächstes Mal Gewicht +2,5 kg (Oberkörper) / +5 kg (Unterkörper) vorschlagen. 3 Einheiten ohne Steigerung → Hinweis „Stillstand“.
- **Kennzahlen:** geschätztes 1RM (Epley), Volumen pro Muskelgruppe/Woche, Bestleistungen
- **Verknüpfung mit Polar:** Polar-`HKWorkout`, das zeitlich ≥ 50 % mit dem Log überlappt, wird verknüpft (kcal, Ø-Puls anzeigen)
- Optional Phase 4: Geofence ums Studio → Benachrichtigung „Heute: Ganzkörper B starten?“

Datenmodell: `Exercise` · `WorkoutPlan` · `PlannedExercise` · `WorkoutSession` (Start/Ende, linkedHKWorkoutUUID?) · `SetEntry` (Übung, Gewicht, Wdh., RIR?, erledigt)

---

## 8. Screens (Tab-Bar mit 4 Tabs + Einstellungen)

### Heute
- Großer Ring: **gegessen vs. Kalorienziel**, Mitte „Noch 640 kcal“
- Direkt daneben/darunter gleich groß (im Rekompositions-Modus): **Eiweiß-Balken** „112 / 160 g“
- Kohlenhydrate/Fett kleiner
- Karten: Verbrauch heute (Polar, kalibriert), Schritte, heutiges Training (geplant/erledigt), Gewichtstrend-Mini-Chart, Schlaf letzte Nacht
- Schwebender **Kamera-Button** → Sheet mit „Foto / Barcode / Text / Favoriten“
- Reihenfolge der Karten richtet sich nach dem Ziel

### Essen
- Tagebuch nach Frühstück / Mittag / Abend / Snacks, Datumswechsel per Wischgeste
- Tagessummen, „Tag nicht vollständig“-Schalter

### Training
- Nächstes geplantes Training groß mit „Starten“
- Verlauf, Übungsdetails mit Fortschritts-Chart, Wochenvolumen

### Körper
- Gewicht: Tageswerte als Punkte, Trend als Linie (7/30/90 Tage/1 Jahr)
- Fettmasse & Magermasse als getrennte Trends
- TDEE-Verlauf + Kalibrierungsstatus, Prognose zum Ziel
- Wochenrückblick: Ø Zufuhr, Ø Eiweiß, Trainings, Trendänderung

### Einstellungen
Ziele, Eiweißfaktor, Trainingstag-Logik, API-Keys, HealthKit-Status, Datenexport (CSV/JSON), Mahlzeiten-Zeitfenster

**Design:** native iOS-Optik, SF Symbols, eine Akzentfarbe, viel Weißraum, Zahlen in `.monospacedDigit()`, Haptik bei Satz abhaken/Eintrag speichern. Jede Kennzahl antippbar → Erklärung „So berechnet“.

---

## 9. Phasen & Abnahmekriterien

### Phase 1 – Fundament & Tagesbilanz
- Xcode-Projekt, Struktur, Design-System-Grundlagen
- HealthKit-Berechtigungen (inkl. `NSHealthShareUsageDescription` / `NSHealthUpdateUsageDescription` auf Deutsch)
- Onboarding mit Zielauswahl
- Heute-Screen mit Polar-Verbrauch, Withings-Gewicht, Gewichtstrend (EMA), Start-TDEE
- ✅ Auf meinem iPhone sehe ich echte Polar- und Withings-Werte von heute; Unit-Tests für EMA & TDEE-Start grün

### Phase 2 – Essen (Barcode + Schnelleingabe) & Trainings-Logger
- Barcode-Scan mit Open Food Facts, manuelle Eingabe, Favoriten, „Gestern wiederholen“
- Schreiben nach HealthKit
- Trainings-Logger komplett (Pläne, Live-Training, Progressionsvorschlag, Polar-Verknüpfung)
- ✅ Ich kann ein Studiotraining komplett am Handy loggen und einen Tag Essen in < 2 Min/Mahlzeit erfassen

### Phase 3 – KI & Kalibrierung
- Foto-Erkennung und Freitext über Vision-/Text-API mit Bestätigungsansicht
- Adaptiver TDEE + Polar-Korrekturfaktor + Konfidenzanzeige
- Körper-Tab mit Fett-/Magermasse-Trends und Prognose
- ✅ Unit-Tests mit synthetischen Daten für adaptiven TDEE grün; Foto einer Mahlzeit ergibt editierbare Einträge

### Phase 4 – Komfort
- Widgets (Sperrbildschirm: Restbudget + Eiweiß), Live Activity für Pausen-Timer
- Withings-Erinnerung, Studio-Geofence, Datenexport
- Optional später: direkte Polar AccessLink / Withings API über kleinen Server

---

## 10. Arbeitsweise für den Assistenten

1. Vor jeder Phase: kurzen Umsetzungsplan + offene Fragen nennen, auf mein OK warten.
2. Keine Features außerhalb der aktuellen Phase bauen.
3. Unklare Annahmen nicht raten, sondern nachfragen.
4. Nach jeder Phase: was gebaut wurde, wie ich es teste, bekannte Lücken.
5. Gesundheitsbezogene Texte sachlich halten, keine medizinischen Versprechen.

---

## 11. Entscheidungen (Stand Phase 1)

Abgestimmt mit mir bzw. begründet in `docs/RESEARCH.md`. Diese Punkte gelten vor älteren Angaben oben.

- **Name:** MUKI. Bundle-ID vorläufig `de.muki.app` (änderbar in Xcode).
- **Geschlecht** ist Pflichtfeld im Onboarding (männlich/weiblich), kein Standardwert.
- **Rekomposition:** Standard-Tempo „Moderat“ = TDEE − 400 kcal (Sanft −300, Zügig −500).
- **Start-TDEE:** Fenster = 7 Tage **vor** heute (heute ist unvollständig). Tag gilt als vollständig, wenn Grundumsatz > 0 und Gesamt ≥ 80 % des Formel-Grundumsatzes. Mindestens 3 vollständige Tage, sonst Mifflin-St-Jeor × Aktivitätsfaktor.
- **Aktivitätsfaktor** aus Trainingstagen/Woche: 0–1 → 1,4 · 2–3 → 1,55 · 4–5 → 1,7 · 6–7 → 1,85.
- **Formel-Gewicht** = aktueller Trendwert (nicht Einzelmessung).
- **Mindestzufuhr:** Kalorienziel nie unter 1500 kcal (♂) / 1200 kcal (♀); im UI erklärt.
- **Eiweiß (forschungsbasiert angepasst):** Standard 2,0 g/kg im Defizit (Abnehmen, Rekomposition), sonst 1,8 g/kg. Bereich 1,6–2,4 g/kg Körpergewicht bzw. 2,2–3,1 g/kg Magermasse (Standard 2,6).
- **Zielkombination:** Mehrfachauswahl; „Nur Überblick“ und „Gewicht halten“ schließen Abnehmen/Muskelaufbau aus; Abnehmen + Muskelaufbau = Rekomposition.
- **Akzentfarbe:** Grün (#0B7F45 hell, #3DD68C dunkel; Kontrast 5,1 : 1 bzw. 9 : 1). Über dem Ziel: Orange statt Rot. Zustände nie nur über Farbe.
- **Einheit Energiedichte (Phase 3):** 7700 kcal/kg nicht starr verwenden, siehe RESEARCH.md §3.

## 12. Entscheidungen (Stand Phase 2)

- **Tracker offen:** Nicht nur Polar. Jedes Gerät, das Verbrauch und Workouts nach Apple Health schreibt (Polar, WHOOP, Apple Watch, Garmin, Fitbit, Oura …), funktioniert. Auswahl „Mein Fitness-Tracker“ in Onboarding/Einstellungen steuert Texte und welche Quelle bei doppelt aufgezeichneten Trainings bevorzugt wird. Weiterhin keine direkten Hersteller-APIs.
- **Geräte im Studio:** Hersteller (Liste: Matrix, Technogym, Life Fitness, Hammer Strength, gym80, eGym …) + eigener Gerätename + Bauart (Steckgewicht, Scheiben, Kabelzug, Multipresse). Kabelzug mit Übersetzung 1:1 / 2:1 / 4:1, optional Gewichtsstufe und Leergewicht. Keine fest hinterlegten Modell-Kataloge.
- **Verlauf & Progression je Übung + Gerät** (Gewichte verschiedener Geräte sind nicht vergleichbar). Protokolliert wird immer das angezeigte Gewicht. Steigerungsschritt richtet sich nach der Gerätestufe.
- **Geräte-Einstellungen** (Sitz, Polster …) je Übung und Gerät, im Live-Training sichtbar.
- **Bedienung für Einsteiger:** wenige Pflichtfelder, Standardwerte, Alltagssprache; RIR heißt „Reserve“ und ist standardmäßig aus.
- **Mahlzeiten-Zeitfenster:** Frühstück 4:00–10:30, Mittag 10:30–14:30, Abend 17:00–21:30, sonst Snack (einstellbar).
- **Krafttraining nach Apple Health schreiben:** standardmäßig aus; wenn an, erst 2 h nach Trainingsende und nur ohne überlappendes Tracker-Workout.
- **Verknüpfung mit Tracker-Workout:** Überlappung ≥ 50 % der kürzeren Dauer, Workouts < 5 Min. ignoriert.
- **Supersätze:** zwei (oder mehr) aufeinanderfolgende Übungen gruppiert, abwechselnd, Pause nach der Runde.
- **Barcode nicht gefunden:** manuell anlegen, mit Barcode lokal gespeichert.

## 13. Entscheidungen (Stand Phase 3)

- **Haltung „Genuss ohne Zeigefinger“:** Die App feiert, was gut läuft, und zeigt Trends statt Tagesurteilen. Es gibt kein Rot und keine Wörter wie „Fehltag“, „Sünde“ oder „überschritten“. Alkohol wird neutral erfasst, ohne Kommentar und ohne Ermunterung. Die Zahlen bleiben ehrlich. Sicherheitsgrenzen bleiben bestehen, werden aber als freundliche Tipps formuliert.
- **Wochenbudget** (Standard an, abschaltbar): Die Woche läuft Mo–So, das Budget ist 7 × Grund-Tagesziel. Abweichungen und geplante Genuss-Tage verteilen sich auf die restlichen Tage, höchstens ± 200 kcal pro Tag und nie unter die Mindestzufuhr. Heute zählt erst ab morgen mit. Was sich nicht ausgleichen lässt, fließt in den Trend.
- **KI = Apple Foundation Models auf dem Gerät** (kein API-Key, keine Kosten, keine Cloud). Text funktioniert ab iOS 26, Fotos direkt ab iOS 27 (Xcode 27 nötig). Ohne Apple Intelligence gibt es Fallbacks: Vision-Bilderkennung mit Basisliste und Etikett-Texterkennung. Fotos werden nicht gespeichert.
- **Lebensmittelsuche:** Reihenfolge eigene Lebensmittel → Basisliste (Richtwerte, offline) → Open Food Facts (Volltext, beim Abschicken) → KI-Schätzung (gekennzeichnet).
- **Energiedichte:** Forbes/Hall aus der Fettmasse (Waage, sonst BMI-Schätzung). Steigung per wiederholtem Median über die Wiegungen, siehe RESEARCH.md §3.
- **Supplements:** selbst pflegbar (Name, Marke/Shop z. B. Fromed, Form, Menge, Inhaltsstoffe als Text, Plan, Tageszeit, Vorrat). Auf Wunsch zählt ein Supplement zum Essen, z. B. Proteinpulver. Es gibt keine fest hinterlegten Shop-Daten.
- **Mehrsprachig:** Entwicklungssprache bleibt Deutsch. Texte werden lokalisierbar geschrieben und Zahlen/Datumsformate folgen der iPhone-Region. Der String-Katalog und die Übersetzungen folgen nach dem ersten Xcode-Build (Xcode extrahiert die Texte).

## 14. Entscheidungen (Stand Phase 4)

- **Export:** CSV mit 4 Dateien (Essen, Körper, Training, Supplements), Semikolon und Dezimalkomma, UTF-8 mit BOM, Schutz vor Formel-Injektion. Dazu ein JSON-Gesamtexport. Geteilt wird über das Teilen-Menü, MUKI lädt nichts selbst hoch.
- **Waagen-Erinnerung:** Ab 11 Uhr ohne Messung erscheint eine Karte mit Link zur Withings-App (Fallback App Store). Eine Mitteilung gibt es optional, Standard aus. Sie wird bei jedem App-Start neu geplant.
- **Widgets:** Target `MUKIWidgets`, App Group `group.de.muki.app`. Die App legt einen `WidgetSnapshot` ab (Ziel heute, gegessen, Eiweiß). Um Mitternacht beginnt das Widget von selbst bei 0.
- **Live Activity:** Pausen-Timer mit `Text(timerInterval:)`, der Countdown läuft ohne Hintergrund-Updates. Es gibt immer nur eine Activity.
- **Studio-Geofence:** `CLMonitor` mit 150 m Radius. Die Mitteilung kommt höchstens einmal pro Tag und nicht, wenn heute schon trainiert wird. Der Ort bleibt lokal.

## 15. Entscheidungen (nach Phase 4, Feedback zum Heute-Screen)

- **Reihenfolge Heute (fest, nicht mehr je Ziel):** Kalorien-Block → Schlaf → Training → Herz → Schritte → Verbrauch → Supplements → Hinweise („Für dich“) → Gewichtstrend ganz unten.
- **Schlaf als Ring** (Ziel 8 h = Mitte von 7–9 h), daneben Bewertung, Zeiten, Effizienz und Phasen.
- **Herz-Karte:** Ruhepuls groß mit 14-Tage-Verlauf, dazu HRV, Puls heute (min–max) und Ø letztes Training. Hinweis nur bei deutlicher Abweichung vom eigenen Mittel (≥ 5 bpm über die 30 Tage davor), freundlich und ohne Befund.
- **Waagen-Hinweis:** keine Karte mehr. Er erscheint einmal am Tag als Popup, zoomt nach 5 s (oder bei „Später“) zu einem Waagen-Symbol neben dem Zahnrad und verschwindet, sobald eine Messung da ist. Antippen des Symbols öffnet das Popup wieder.
- **Trainingstag-Logik (Phase 5):** Feste Trainings-Wochentage in den Einstellungen. An Trainingstagen gibt es +150 kcal, an Ruhetagen −150 · n/(7−n). Das Wochenbudget behält dieses Tagesprofil bei, nie unter die Mindestzufuhr. Keine Tage gewählt = aus.
- **Rauch-Zähler (Phase 5):** Zigaretten, Tabak-Sticks und Vape-Sessions werden getrennt gezählt (+1 per Tipp, lange drücken zum Rückgängigmachen). Verglichen wird nur mit dem eigenen 7-Tage-Schnitt, ohne Bewertung, und rauchfreie Tage werden hervorgehoben. Standard an, abschaltbar.
- **Englisch (Phase 5):** String-Kataloge `MUKI/Localizable.xcstrings`, `MUKIWidgets/Localizable.xcstrings` und `MUKI/InfoPlist.xcstrings` (Berechtigungstexte), Quellsprache Deutsch. Texte in Code, die als `String` laufen (Erklärungen, Anzeigenamen), stehen in `String(localized:)`. Neue Texte trägt Xcode beim Build selbst in den Katalog ein. Englische Übersetzungen kommen dann nach.
- **Aktivitätsring:** Innerer zweiter Ring in der Tagesbilanz zeigt die aktiven kcal heute (× Korrekturfaktor) im Verhältnis zum Aktivitätsziel. Das Ziel ist automatisch der Median der letzten 14 Tage (Tage < 50 kcal aktiv zählen nicht, mind. 150 kcal) oder fest in den Einstellungen. Der Ring ändert das Kalorienziel nicht. Farbe Cyan.
- **Puls heute:** echter Verlauf in 5-Minuten-Schritten aus Minutenwerten (Apple-Health-Statistik, zerlegt Serien-Samples z. B. von Polar). Die Skala richtet sich nach den eigenen Werten, ohne feste Untergrenze. Tagesschnitt gestrichelt, bis zu 3 Spitzen (≥ 15 bpm über dem Schnitt, ≥ 1 h auseinander) als Punkte. Ohne Minutenwerte dienen die Stundenwerte als Ersatz.
- **Getränkezähler:** Bis zu 3 eigene Getränke (Name, Symbol, Portion in ml, Nährwerte pro Portion, zählt zur Trinkmenge ja/nein). Vorbelegt sind Wasser 250 ml, Kaffee 200 ml und Cola Zero 330 ml. Ein Tipp legt einen normalen Essen-Eintrag an (Quelle `drink`), die Kalorien zählen also in der Tagesbilanz mit. Lange drücken = letzte Portion löschen. Die Trinkmenge umfasst die Zähler-Getränke plus alkoholfreie Getränke der Basisliste. Orientierung: rund 1,5 l (DGE), ohne Wertung. Beim Anlegen eines Getränks schlägt der Editor passende Getränke vor (Basisliste mit Getränken zuerst → eigene Lebensmittel → Open Food Facts → KI-Schätzung). Ein Tipp füllt die Nährwerte pro Portion aus, rechnet sie bei Portionsänderung mit und setzt Symbol und Trinkmenge passend.
- **Herz-Karte (überarbeitet):** Groß stehen Ø Puls heute und Cardio Load heute. Der Cardio Load ist TRIMP nach Banister (♂ 0,64·e^(1,92·HRR), ♀ 0,86·e^(1,67·HRR)), ohne Mindestschwelle (jede Minute über dem Ruhepuls zählt, auf Wunsch), Messlücken werden auf 5 Min. begrenzt, Maximalpuls nach Tanaka (208 − 0,7 × Alter), Ruhepuls aus Apple Health. Eingeordnet wird er gegen den eigenen Ø der 7 Tage davor. Darunter Tagesverlauf, Ruhepuls und HRV klein. Den Ø-Puls des letzten Trainings gibt es nicht mehr.
- **Logo/App-Icon:** Zwei Ringe (außen Essen, innen Aktivität, wie in der Tagesbilanz) mit einem „M“ als Pulslinie in der Mitte. Varianten Hell (Grünverlauf), Dunkel und Eingefärbt. Die Quellen als SVG liegen in `docs/logo/`.
- **Herzgesundheit (Körper-Tab):** Aktive Herzminuten (WHO 150), Ruhepuls, HRV, VO₂max, Blutdruck (ESC 2024), Gehpuls, Puls-Erholung, SpO₂, Atemfrequenz und Mitteilungen zu unregelmäßigem Rhythmus. Angezeigt wird nur, was Apple Health liefert, fehlende Werte werden benannt. Jede Zeile ist antippbar und zeigt Einordnung und Quellen. Details in RESEARCH.md §15.
- **Sportarten-Pläne (Training-Tab, „Mein Sport“):** Mehrfachauswahl aus Fitness, Basketball, Fußball, Golf, Tennis/Padel, Laufen, Radfahren, Schwimmen, Ski alpin, Wandern. Je Sport gibt es Plan A (Kraft & Basis) und B (Schnellkraft & Stabilität) mit Begründung und Quellen, die sich mit einem Tipp in die Trainingspläne übernehmen lassen. Die Programme liegen in `MUKICore/SportPrograms.swift`, ein Test prüft, dass alle Übungen in der Bibliothek existieren. Neue Bibliotheksübungen: Sprünge, Nordic Curl, Copenhagen, Pallof, Holzhacker, Medizinball-Rotationswurf, Außenrotation, einbeinige Übungen.
- **Andere Sportart per KI:** Für Sportarten ohne fertiges Programm schlägt die On-Device-KI zwei Pläne vor. Erlaubt sind nur Übungen aus der Bibliothek, `AIPlanValidator` verwirft unbekannte und doppelte Übungen und begrenzt 1–6 Sätze und 1–30 Wdh. Der Vorschlag ist klar als KI-Vorschlag gekennzeichnet. Die KI hat keinen Internetzugang und kennt keine tagesaktuellen Studien, das steht auch so in der App.
- **Bedienung:** Statt „Fertig“ steht überall ein Haken (✓), das VoiceOver-Label bleibt „Fertig“. Das „+“ wählt die Hauptmahlzeit nach Uhrzeit (`MealTimeWindows.mainMeal`, nie Snack: nachmittags → Mittag, abends und nachts → Abend). Snacks wählt man nur von Hand. Der Tipp auf eine Mahlzeit im Tagebuch öffnet direkt diese Mahlzeit (`sheet(item:)`).

## 16. Entscheidungen (Guten Morgen & Jahreszeiten)

- **Guten-Morgen-Gruß:** Einmal am Morgen (4–12 Uhr) als Vollbild im Look der Jahreszeit. Er zeigt die Schlafdauer der letzten Nacht (≥ 7 h „erholsam“, 6–7 h „solide“, darunter „knapp“, freundlich formuliert), das Wetter mit lockeren Tipps (Schirm, warm anziehen, Glätte, Sonnencreme …), das Kalorienziel, einen Trainingstag und einen wechselnden positiven Satz. Den Wecker erkennt iOS nicht. Signal ist das Ende der Nacht in Apple Health, ohne Schlafdaten oder ab 9 Uhr das erste Öffnen.
- **Mitteilung (Standard aus):** Ein HKObserverQuery auf Schlaf (Background Delivery) schickt einmal pro Morgen eine leise Mitteilung, höchstens 3 h nach dem Aufwachen und nicht, wenn der Gruß schon in der App kam.
- **Wetter (Standard aus, opt-in):** Open-Meteo ohne Schlüssel statt WeatherKit (das braucht ein bezahltes Entwicklerkonto). Der Ort wird auf 0,1° (ca. 10 km) gerundet, lokal gespeichert und nur im Vordergrund neu bestimmt. Die Vorhersage wird pro Tag zwischengespeichert. Ausschalten löscht Ort und Cache.
- **Jahreszeiten-Optik:** Meteorologische Jahreszeiten, Winter beginnt aber schon mit dem ersten Advent. Dezenter Schnee, Blätter oder Blüten über der ganzen App (im Sommer nichts). Stillstand bei „Bewegung reduzieren“ und im Stromsparmodus. Abschaltbar.
- **App-Symbol mit Weihnachtsmütze:** Alternatives Icon `AppIcon-Winter` (Hell, Dunkel, Eingefärbt) vom ersten Advent bis 26. Dezember, danach automatisch zurück. iOS zeigt bei jedem Wechsel einen kurzen Hinweis. Abschaltbar. Quellen in `docs/logo/icon-winter-*.svg`.

## 17. Entscheidungen (Persönlich, Wochenrückblick, Körper bildlich)

- **Dein Alltag** (neuer Onboarding-Schritt, für Bestandsnutzer einmalig als Sheet auf „Heute“, sonst in den Einstellungen): Vor- oder Spitzname (freiwillig, nur lokal), Rauchen (Zigaretten, Tabak-Sticks, Vape, Mehrfachauswahl, nichts = Nichtraucher:in) und Alkohol ja/nein. Nichtraucher:innen sehen keinen Rauch-Zähler, Raucher:innen nur die gewählten Arten. Ohne Alkohol gibt es keine alkoholischen Getränkevorschläge und keine Alkohol-Tipps, und „Genuss einplanen“ zeigt ein neutrales Symbol. Eintragen lässt sich trotzdem alles.
- **Persönliche Ansprache:** „Guten Morgen, ‹Name›!“ in Gruß und Mitteilung, „Deine Woche, ‹Name›“ im Rückblick.
- **Tipp des Tages:** feste, geprüfte Liste (31 Tipps, `MUKICore/DailyTips.swift`, Texte in `TipTexts`), jeder mit Quelle, keine KI-Texte. Die Auswahl richtet sich nach Ziel, Trainings- oder Ruhetag, kurzer Nacht (< 6,5 h), wenig Eiweiß gestern (< 80 %) und Jahreszeit. Passende Tipps haben Vorrang. Am selben Tag bleibt es der gleiche Tipp, Wiederholung frühestens nach 14 Tagen. Alkohol- und Rauch-Tipps kommen nur, wenn zutreffend, und höchstens einmal in 7 Tagen. Der Tipp steht im Morgengruß und auf „Heute“ über „Für dich“, antippbar mit Quelle.
- **Wochenrückblick:** Sonntag ab 19 Uhr (bis Montag 12 Uhr) einmal als Vollbild im Look der Jahreszeit. Inhalt:
  - Highlights: Bestleistung (geschätztes 1RM je Übung und Gerät), Trainings, Trend in Zielrichtung, Eiweißziel an ≥ 4 Tagen (≥ 95 %), Ø Schlaf ≥ 7 h, rauchfreie Tage (erst ab Beginn der Zählung), weniger geraucht als in der Vorwoche, Essen an allen 7 Tagen erfasst
  - Zahlen
  - Ausblick auf Trainingstage und den nächsten Plan

  Dazu gibt es eine Mitteilung sonntags um 19 Uhr, ohne Zahlen auf dem Sperrbildschirm und abschaltbar. Im Körper-Tab lassen sich „Diese Woche“ und „Letzte Woche“ jederzeit öffnen.
- **Körperfigur (realistisch, ohne Wertung):** Die Silhouette verändert sich mit dem Körperfett, bei Männern vor allem am Bauch, bei Frauen an Hüfte und Oberschenkeln. Mit mehr Magermasse (FFMI) werden Schultern, Brust und Arme kräftiger. Die Magermasse ist kräftig gefüllt, die Fettmasse hell darum. Gestrichelt ist der Stand vor 30 Tagen. Die Logik liegt in `MUKICore/BodyFigure.swift`.
- **Herzgesundheits-Karte (bildlich):** oben ein großes Herz mit einem freundlichen Satz („Dein Herz sieht gut aus“ / „Ein Wert ist markiert“), dann der Ring für die Aktiven Herzminuten, dann drei Skalen. Fehlt ein Wert, steht eine graue Skala mit Hinweis, woher er kommen kann. Weitere Werte (Blutdruck, Gehpuls, Erholung, SpO₂, Atmung, Rhythmus) stehen als Kacheln im 2er-Raster. Ruhepuls, HRV und VO₂max werden nicht doppelt gelistet.
- **Herz auf einen Blick:** Skalen ohne Ampelfarben:
  - Ruhepuls (Ø 7 Tage, Band 50–80)
  - HRV gegen den eigenen Bereich (10.–90. Perzentil der letzten 60 Tage)
  - VO₂max gegen das FRIEND-Register (Kaminsky et al. 2015) nach Alter und Geschlecht, mit ungefährem Perzentil

## 18. Entscheidungen (Tage wechseln, Monat, Ausdauer)

- **Schließen = X:** Reine Ansichten (Erklärungen, Listen, Verlauf, Einstellungen) schließen mit einem X oben links. Der Haken ✓ bleibt nur dort, wo etwas bestätigt wird.
- **Tage wechseln auf „Heute“:** Nach rechts wischen zeigt den Tag davor, nach links den Tag danach (höchstens bis heute), mit Schiebe-Animation. Der Titel zeigt „Gestern“ bzw. das Datum, „Zu heute“ springt zurück. Vergangene Tage werden zum Tagesende dieses Tages berechnet (Bilanz, Schlaf, Herz, Schritte, Verbrauch „Tagessumme“). Gruß, Rückblick, Tipp, „Für dich“ und der Getränkezähler gibt es nur heute.
- **Monatsübersicht** (Kalender-Knopf oben links auf „Heute“):
  - Kalender ab Montag. Je Tag ein Ring „gegessen ÷ Ziel“: grün bis 105 %, darüber orange, unvollständige Tage grau gestrichelt. Ein Punkt markiert Training (Kraft, Ausdauer, Tracker-Workouts ≥ 5 Min.).
  - Monatswerte: Ø kcal und Ø Eiweiß (nur vollständige, vergangene Tage), erfasste Tage, Trainingstage, Ø Schlaf, Trendänderung.
  - Vergangene Tagesziele werden nicht gespeichert, deshalb vergleichen die Ringe mit dem heutigen Grund-Tagesziel. Das ist in der Erklärung offen gesagt.
  - Tippen auf einen Tag öffnet ihn auf „Heute“. Den Monat wechselt man mit Pfeilen oder Wischen.
- **Ausdauer (Training-Tab):**
  - **Aktivitäten:** Laufen, Gehen, Radfahren, Wandern, Crosstrainer, Laufband, Rudern, Ergometer, Schwimmen, Sonstiges.
  - **Live-Ansicht:** Zeit mit Pause. Draußen optional mit GPS-Strecke (Karte, Distanz, Ø Pace bzw. km/h beim Rad, Höhenmeter). Läuft auch bei gesperrtem iPhone (`UIBackgroundModes: location`, `CLBackgroundActivitySession`).
  - **GPS-Filter:** Genauigkeit ≤ 25 m, keine unmöglichen Geschwindigkeiten. Pausen trennen Abschnitte.
  - **kcal:** Vom Tracker, wenn sein Workout überlappt (Verknüpfung wie beim Krafttraining). Sonst MET-Schätzung nach Compendium (aus Tempo, sonst aus der gewählten Intensität), nur zur Info. Die Tagesbilanz bleibt bei Apple Health.
  - **Apple Health** (Standard an): nach 2 h und nur ohne Tracker-Workout als HKWorkout mit Distanz und Route, ohne Energie-Samples (sonst doppelt).
  - Kraft und Ausdauer stehen gemeinsam im Verlauf. Ausdauer zählt auch im Wochenrückblick und im Monat als Training.

## 19. Entscheidungen (Sperrbildschirm, Widgets, Lücken)

- **Ausdauer als Live Activity:**
  - **Inhalt:** Sperrbildschirm und Dynamic Island zeigen Aktivität, Zeit (läuft im System per `Text(timerInterval:)`), Strecke und Ø Pace bzw. km/h. Es gibt einen Knopf Pause/Weiter.
  - **Updates:** höchstens alle 10 s sowie sofort bei Pause/Weiter. Nach dem Ende bleibt die Activity 15 Min. sichtbar. Es gibt immer nur eine Ausdauer-Activity.
- **Sprachansage:** Standard aus, schaltbar im Startbildschirm (nur mit Strecke). Laufen und Gehen jeden Kilometer, Rad alle 5 km. Angesagt werden Zeit und Pace bzw. km/h, die Musik wird dabei leiser. Dafür braucht es `UIBackgroundModes: audio`.
- **Knöpfe in Widget und Live Activity:** `LiveActivityIntent` im Ordner `MUKIShared/` (gehört zu App und Widget). iOS führt `perform()` im App-Prozess aus, und die App registriert beim Start `SharedIntentHandlers`. So schreibt „+1“ im Getränke-Widget direkt ins Tagebuch, und die Datenbank musste nicht in die App Group umziehen (bewusst, kein Risiko für bestehende Daten).
- **Neue Widgets** (Daten als `HomeWidgetSnapshot` in der App Group, um Mitternacht automatisch zurückgesetzt):
  - **Schlaf:** Ring gegen 8 h, auch für den Sperrbildschirm.
  - **Getränke:** die ersten 3 Zähler-Getränke mit +1 und Liter heute.
  - **Tipp des Tages.**
  - **Woche:** Balken Mo–So, Ziel gegen gegessen.
- **Lücken geschlossen:**
  - Schritte vom Vortag für den Schritte-Tipp
  - WHO-Herzminuten im Wochenrückblick (aus allen Pulsmessungen der Woche)
  - Ausdauer-Einheiten in der Trainingskarte auf „Heute“ und als Trainingstag

## 20. Entscheidungen (Datensicherung, Essen smarter, Training smarter)

- **Datensicherung ohne bezahltes Konto:** Echter iCloud-Sync (CloudKit) braucht das Apple Developer Program, deshalb vorerst nicht.
  - **Ordner-Backup:** in einen selbst gewählten Ordner (Security-Scoped Bookmark, z. B. iCloud Drive in der Dateien-App).
  - **Ablauf:** einmal täglich beim Start, bevor die Datenbank geöffnet wird. Gesichert werden die SQLite-Dateien inkl. WAL/SHM und die Einstellungen (`settings.plist`, ohne `backup.*`). Ordner heißen `MUKI-Backup-JJJJ-MM-TT`, die letzten 14 bleiben, fremde Ordner werden nie gelöscht.
  - **„Jetzt sichern“** speichert vorher den Kontext.
  - **Wiederherstellen:** Die Sicherung wird vorgemerkt und beim nächsten Start eingesetzt. Der bisherige Stand bleibt in `MUKI-vor-Wiederherstellung-…` erhalten.
  - **Device-Backup:** Das iCloud-Backup des iPhones enthält MUKIs Daten ohnehin.
- **Rezepte:** Zutaten (roh, aus eigenen Lebensmitteln oder der Basisliste), Portionen und optional das Gewicht fertig gekocht. Daraus ergeben sich die Werte pro 100 g fertiges Gericht und pro Portion. Ohne Kochgewicht gilt die Summe der Zutaten. Ergebnis ist ein normales `FoodItem` (Quelle `recipe`).
- **„Was passt heute noch?“** (Knopf in der Tagesbilanz und Abschnitt in „Essen hinzufügen“):
  - **Kandidaten:** Favoriten, Zuletzt, Rezepte, Basisliste (mit Portion, ohne Getränke). Keine KI-Vorschläge.
  - **Zielportion:** Restbudget, höchstens 650 kcal. Portionen über Rest + 50 kcal fallen raus.
  - **Sortierung:** Eiweißdichte und -deckung (stärker gewichtet ab 15 g Lücke), Passung zur Zielportion, Vertrautheit.
  - **Kennzeichen:** eiweißreich, passt ins Budget, leicht, isst du oft.
- **Auswärts / Restaurant:** Freitext an die On-Device-KI mit dem Hinweis „typische Restaurantportion inkl. Öl, Butter, Soßen“, danach die gleiche Bestätigungsansicht.
- **Übungsanleitungen:** für alle Bibliotheksübungen Einrichten, 3 Schritte und 2 häufige Fehler, dazu ein allgemeiner Atmungshinweis und ein SF-Symbol, auf Deutsch und Englisch (`ExerciseGuides.swift`). Keine fremden Fotos oder Videos. Im Live-Training per ⓘ, eigene Übungen zeigen die Notiz.
- **Aufwärmen:** 50 % × 8, 70 % × 4, 85 % × 2 des ersten Arbeitsgewichts (unter 30 kg nur der erste Satz, unter 10 kg keiner), gerundet auf die Gerätestufe. Das gilt nur vor der ersten Übung je Muskelgruppe und bis zum ersten erledigten Satz. Die Sätze stehen als Abhakliste da und werden **nicht** gespeichert, zählen also nicht zu Volumen oder Bestleistungen.
- **Leichtere Woche (Deload):**
  - **Vorschlag:** nach ≥ 6 Wochen am Stück mit ≥ 2 Trainings oder wenn ≥ 2 Übungen (≥ 50 % der verfolgten) stagnieren.
  - **Annehmen:** gilt bis Sonntag, mit gleichen Gewichten und Sätzen × 0,6 (mind. 1).
  - **„Nicht jetzt“:** 14 Tage Ruhe. Abschaltbar.
  - Quelle: Bell et al. 2023 (Delphi-Konsens).
- **Stillstand-Hinweis:** Konkrete Ideen sind leichter neu aufbauen, ein anderer Wiederholungsbereich oder eine ähnliche Übung tauschen, dazu Schlaf und Eiweiß.

## 21. Entscheidungen (Siri, Zusammenhänge, Apple Watch)

- **Siri & Kurzbefehle** (`MUKI/Services/SiriIntents.swift`, `AppShortcutsProvider`, laufen im App-Prozess):
  - „‹Getränk› in MUKI“ trägt eine Portion ein; die Getränke sind eine `AppEntity`, die Parameter werden beim Start aktualisiert.
  - „Wie viel kann ich in MUKI noch essen“ beantwortet mit Restbudget und Eiweiß aus dem `WidgetSnapshot`.
  - „Starte ‹Aktivität› in MUKI“ öffnet die App, startet die Aufzeichnung (Strecke nach letzter Einstellung) und zeigt die Live-Ansicht im Training-Tab.
  - „‹Zigarette/Stick/Vape› in MUKI“ zählt im Rauch-Zähler.
- **Zusammenhänge** (Körper-Tab, das deutlichste Muster auch im Wochenrückblick als „Gut zu wissen“):
  - **Datenbasis:** die letzten 90 Tage.
  - **Vergleiche:** kurze Nacht (< 6,5 h) gegen ≥ 7 h bei den kcal am Tag danach. Trainings- gegen Ruhetage bei Eiweiß und kcal. Wochenende gegen Werktage bei kcal. Alkohol (≥ 10 g) gegen keinen beim Schlaf danach, nur wenn Alkohol in „Dein Alltag“ an ist. ≥ 8000 gegen < 5000 Schritte beim Schlaf danach.
  - **Schwellen:** nur bei ≥ 5 Tagen je Gruppe, einem spürbaren Unterschied (150 kcal, 10 g, 20 Min.) und Welch-|t| ≥ 2.
  - **Ton:** wertungsfrei, mit dem Hinweis „Zusammenhang ≠ Ursache“.
- **Apple-Watch-App** (Target `MUKIWatch`, watchOS 26, Bundle `de.muki.app.watchkitapp`, eingebettet in die iPhone-App):
  - **Seiten:** Training (nur bei laufendem Krafttraining: Übung, Satz x/y, Gewicht × Wdh., „Satz erledigt“, Pausen-Countdown mit Antippen am Ende), Restbudget-Ring mit Eiweiß, Getränke +1.
  - **Datenweg:** WatchConnectivity. Das iPhone schickt `updateApplicationContext` (JSON `WatchPayload`) bei Änderungen an Widgets und Training. Die Uhr schickt Aktionen per `sendMessage`, ohne Verbindung per `transferUserInfo` (kommt später an).
  - **Aktionen:** Getränk und Satz laufen auf dem iPhone durch die gleiche Logik (Pause, Supersatz-Reihenfolge, Live Activity).
  - **Ohne MUKICore** auf der Uhr: nur Foundation/SwiftUI. Werte von einem anderen Tag werden nicht gezeigt.
- **Puls je Tracker:** `FitnessTracker.pulseSharing` hält fest, was ein Gerät an Apple Health gibt: durchgehend (Apple Watch, Garmin, Withings), nur Training (Polar; WHOOP zusätzlich Schlaf), teilweise (Oura) oder gar nicht (Fitbit, Samsung). Fehlt heute der Puls, erklärt die Herz-Karte das passend zum Gerät. Den Hinweis auf fehlenden Lesezugriff zeigt sie nur bei Geräten mit durchgehendem Puls oder unbekanntem Gerät. Puls-Änderungen laden „Heute“ im Vordergrund neu. Details in RESEARCH.md §22.

## 22. Entscheidungen (Polar AccessLink)

- **Warum:** Polar Flow gibt an Apple Health nur Trainingspuls weiter. Über Polar AccessLink holt MUKI deshalb den Tagespuls (5-Minuten-Werte) und Nightly Recharge. Das ist die erste direkte Hersteller-Schnittstelle und liegt bewusst neben Apple Health, nicht an dessen Stelle.
- **Anmeldedienst (Cloudflare Worker, `server/polar-worker/`):**
  - Der Worker ist die einzige Redirect-URL bei Polar (`…/polar/callback`). Er leitet den Code an `muki://polar-callback` weiter, bei `state` „cli-…“ an `http://localhost:8765/callback` (Mac-Skript).
  - `POST /polar/token` tauscht den Code gegen den Schlüssel. Nur der Worker kennt das Client Secret (Cloudflare-Secret). Er speichert nichts und sieht keine Gesundheitsdaten.
  - In der App stehen `MUKIPolarService` (Worker-Adresse) und `MUKIPolarClientID` (öffentlich) in `Info.plist`, das Secret nie.
- **In der App:** Ohne Verbindung zeigt Einstellungen → Polar nur „Mit Polar anmelden“ (`webAuthenticationSession`, ephemeral, State-Prüfung, ohne `redirect_uri`). Mit Verbindung gibt es Status, „Daten jetzt abrufen“ und „Polar trennen“. Automatisch trennt MUKI nur, wenn Polar mit 401 antwortet und auch das Nutzerprofil (`GET /v3/users/{id}`) mit 401 abgelehnt wird. 403 (keine Berechtigung für einzelne Daten) und Netzfehler trennen nie.
- **Eigenes iPhone ohne Anmeldung:** `python3 scripts/polar_connect.py` holt den Schlüssel am Mac (Client-Daten in `.polar-client.plist`) und schreibt ihn in `MUKI/PolarSecrets.plist`. Beides steht in `.gitignore`. Nur Debug-Builds lesen die Datei, TestFlight und App Store nie. Der Schlüssel liegt danach im Keychain und übersteht Updates. Vor einem Archiv für TestFlight die Datei löschen, sonst läge sie lesbar im App-Paket. `--check` testet, `--disconnect` widerruft.
- **Zusammenführen** (`PolarAugmentedHealthService` umhüllt `HealthKitService`, Logik in `MUKICore/PolarAccessLink.swift`):
  - Polar-Puls füllt Lücken im Apple-Health-Puls, Apple Health hat im 5-Minuten-Fenster Vorrang.
  - Ruhepuls (Ø Puls der Nacht) und Atemfrequenz füllen nur Tage ohne Apple-Health-Wert.
  - HRV (RMSSD) kommt nur, wenn Apple Health gar keine HRV hat, und ist als „RMSSD, Polar“ gekennzeichnet.
- **Abruf:** Beim Laden von „Heute“ und bei Änderungen in Apple Health. Heute und gestern höchstens alle 2 Min., ältere Tage alle 6 h, Nightly Recharge alle 30 Min. Zwischengespeichert wird nur im Speicher. Es gibt keine Webhooks, der Worker dient nur der Anmeldung.
- **Trennen:** in der App oder per Skript (`--disconnect`), jeweils mit Widerruf bei Polar. Polar wird als Quelle genannt (Lizenz §3.1.5).

## 23. Entscheidungen (Hilfe, Konto)

- **Hilfe & häufige Fragen** (Einstellungen, `HelpView.swift`): aufklappbare Fragen in fünf Themen: Erste Schritte, Apple Health, Polar verbinden, Andere Tracker, Daten & Datenschutz. Sachlich, ohne medizinische Versprechen. Neue Funktionen bekommen hier ihren Eintrag.
- **Kein MUKI-Konto, kein Passwort:** Alle Daten bleiben auf dem iPhone. Der einzige Login ist der bei Polar, den Polar selbst verwaltet. Ein eigenes Konto würde einen Server für Nutzerdaten, eine Datenschutz-Folgenabschätzung und laut App-Store-Regel 5.1.1(v) eine Kontolöschung in der App verlangen. Bewusst nicht gebaut.
