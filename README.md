# MUKI

Persönliche iPhone-App für Energiebilanz, Ernährung und Krafttraining (Polar Loop 2 + Withings über Apple Health).
Spezifikation und Arbeitsweise: [`CLAUDE.md`](CLAUDE.md). Recherche und Quellen: [`docs/RESEARCH.md`](docs/RESEARCH.md).

## Voraussetzungen

- Mac mit **Xcode 26** (iOS-26-SDK)
- iPhone mit iOS 26, Fitness-Tracker (z. B. Polar, WHOOP, Apple Watch, Garmin) und Waage (Withings) mit Apple Health verbunden

## Auf dem iPhone starten

1. `MUKI.xcodeproj` in Xcode öffnen.
2. Target **MUKI** → *Signing & Capabilities* → dein Team wählen. Bei Bedarf die Bundle-ID `de.muki.app` ändern.
3. Prüfen, dass unter *Capabilities* **HealthKit** mit *Background Delivery* aktiv ist. Die Entitlements-Datei liegt bei, Xcode muss sie aber beim Signieren registrieren.
4. iPhone anschließen, als Ziel wählen und mit ⌘R starten.
5. Im Onboarding den Zugriff auf Apple Health erlauben. Beim ersten Start nach dem Update auf Phase 2 fragt Apple Health zusätzlich nach Schreibzugriff (Ernährung, Training) und Lesezugriff auf Trainings und Puls.
6. Für den Barcode-Scan die Kamera erlauben.

Im **Simulator** nutzt die App automatisch synthetische Daten (`MockHealthService`). Der Barcode-Scanner braucht ein echtes iPhone; im Simulator kann die Barcode-Nummer eingetippt werden (Open Food Facts wird echt abgefragt).

## Tests (Domain-Logik)

Alle Berechnungen liegen im lokalen Swift Package `Packages/MUKICore` und haben keine Abhängigkeit zu UI oder HealthKit.

```bash
cd Packages/MUKICore && swift test
```

In Xcode: Schema **MUKICore** wählen und mit ⌘U testen.

## Struktur

```
MUKI/                 App (SwiftUI)
  App/                Einstieg, Tab-Bar, Preview-Daten
  Services/           HealthKit, Open Food Facts (+ Mocks)
  Persistence/        SwiftData (Profil, Essen, Training, Geräte), Übungsbibliothek
  Features/           Today, Food, Training, Onboarding, Settings (Körper folgt in Phase 3)
  Shared/             Design-System, Formatierung, Erklärungen
Packages/MUKICore/    Domain: Trend, TDEE, Ziele, Nährwerte, Progression, Geräte-Last, Verknüpfung (+ Tests)
docs/                 Recherche
```
