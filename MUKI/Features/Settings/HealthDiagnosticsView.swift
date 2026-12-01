import MUKICore
import SwiftUI

/// Zeigt, welche Quelle heute was an Apple Health geliefert hat – hilft, wenn Werte fehlen oder zu niedrig sind.
struct HealthDiagnosticsView: View {
    @Environment(\.healthService) private var health
    @Environment(\.openURL) private var openURL
    @State private var rows: [SourceDiagnostic]?

    var body: some View {
        List {
            if let rows {
                ForEach(SourceDiagnostic.Kind.allCases, id: \.self) { kind in
                    let items = rows.filter { $0.kind == kind }.sorted { $0.value > $1.value }
                    Section(title(kind)) {
                        if items.isEmpty {
                            Label("Heute noch nichts angekommen", systemImage: "exclamationmark.circle")
                                .foregroundStyle(Theme.over)
                        }
                        ForEach(items) { item in
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(item.source).font(.headline)
                                    Spacer()
                                    Text(value(item)).monospacedDigit()
                                }
                                Text(detail(item)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section {
                    Text("Fehlt hier dein Tracker, öffne kurz seine App (z. B. Polar Flow) – erst dann landen die Daten in Apple Health. Liefern mehrere Quellen Schritte oder Kalorien, nimmt Apple Health die Quelle mit der höchsten Priorität: Health-App → Teilen/Daten → z. B. Schritte → Datenquellen & Zugriff → Bearbeiten, deinen Tracker nach oben ziehen.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Health-App öffnen") {
                        if let url = URL(string: "x-apple-health://") { openURL(url) }
                    }
                }
                Section {
                    Text("Siehst du Daten in der Health-App, aber hier nicht? Dann darf MUKI sie nicht lesen. iOS meldet das einer App nicht – es kommen einfach keine Daten. Prüfe: Einstellungen → Apps → Health → Datenzugriff & Geräte → MUKI → alle Kategorien einschalten (v. a. Herzfrequenz, Schritte, Aktive Energie, Ruheenergie, Schlaf).")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Einstellungen öffnen") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    Button("Zugriff erneut anfragen") {
                        Task {
                            try? await health.requestAuthorization()
                            await load()
                        }
                    }
                } header: {
                    Text("Daten fehlen?")
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Daten heute")
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        let start = Calendar.current.startOfDay(for: .now)
        rows = await health.sourceDiagnostics(from: start, to: .now)
    }

    private func title(_ kind: SourceDiagnostic.Kind) -> String {
        switch kind {
        case .steps: String(localized: "Schritte")
        case .activeEnergy: String(localized: "Aktive Kalorien")
        case .heartRate: String(localized: "Puls heute")
        case .heartRateWeek: String(localized: "Puls (letzte 7 Tage)")
        case .sleep: String(localized: "Schlaf (letzte Nacht)")
        }
    }

    private func value(_ item: SourceDiagnostic) -> String {
        switch item.kind {
        case .steps: Fmt.number(item.value)
        case .activeEnergy: Fmt.kcal(item.value)
        case .heartRate, .heartRateWeek: "Ø \(Fmt.number(item.value)) bpm"
        case .sleep: "\(Fmt.number(item.value, decimals: 1)) h"
        }
    }

    private func detail(_ item: SourceDiagnostic) -> String {
        let latest = item.latest.map { $0.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Fmt.locale)) } ?? "–"
        return String(localized: "\(String(item.count)) Einträge · zuletzt \(latest)")
    }
}
