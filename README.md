# MUKI

Persönliche iPhone-App für Energiebilanz, Ernährung und Krafttraining (Polar Loop 2 + Withings über Apple Health).
Spezifikation und Arbeitsweise: [`CLAUDE.md`](CLAUDE.md). Recherche und Quellen: [`docs/RESEARCH.md`](docs/RESEARCH.md).

## Voraussetzungen

- Mac mit **Xcode 26** (iOS-26-SDK)
- iPhone mit iOS 26, Polar Flow und Withings mit Apple Health verbunden

## Auf dem iPhone starten

1. `MUKI.xcodeproj` in Xcode öffnen.
2. Target **MUKI** → *Signing & Capabilities* → dein Team wählen. Bei Bedarf die Bundle-ID `de.muki.app` ändern.
3. Prüfen, dass unter *Capabilities* **HealthKit** mit *Background Delivery* aktiv ist. Die Entitlements-Datei liegt bei, Xcode muss sie aber beim Signieren registrieren.
4. iPhone anschließen, als Ziel wählen und mit ⌘R starten.
5. Im Onboarding den Zugriff auf Apple Health erlauben.

Im **Simulator** nutzt die App automatisch synthetische Daten (`MockHealthService`).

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
  Services/           HealthKit (+ Mock)
  Persistence/        SwiftData
  Features/           Today, Onboarding, Settings, … (Platzhalter für spätere Phasen)
  Shared/             Design-System, Formatierung, Erklärungen
Packages/MUKICore/    Domain: Trend, TDEE, Ziele (+ Swift-Testing-Tests)
docs/                 Recherche
```
