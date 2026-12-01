import MUKICore
import SwiftUI

/// Einstellungen → Polar: nur Status und Test. Verbunden wird einmalig am Mac mit
/// `scripts/polar_connect.py` – in der App gibt es keine Anmeldung und keine Zugangsdaten.
struct PolarSettingsView: View {
    @AppStorage(PolarSettings.connectedKey) private var isConnected = false
    @State private var isWorking = false
    @State private var message: String?
    @State private var testResult: String?

    var body: some View {
        Form {
            Section {
                Label(isConnected ? String(localized: "Verbunden") : String(localized: "Nicht verbunden"),
                      systemImage: isConnected ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(isConnected ? Theme.accent : .secondary)
            } footer: {
                Text("Polar Flow gibt an Apple Health nur den Trainingspuls weiter. Über Polar AccessLink holt MUKI zusätzlich deinen Tagespuls (alle 5 Minuten) und Nightly Recharge (HRV, Ø Puls und Atmung der Nacht). Die Daten gehen nur von Polar auf dein iPhone.")
            }

            if isConnected {
                Section {
                    Button {
                        Task { await test() }
                    } label: {
                        if isWorking { ProgressView() } else { Text("Daten jetzt abrufen") }
                    }
                    .disabled(isWorking)
                    if let testResult {
                        Text(testResult).font(.callout).foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("MUKI fragt Polar im Hintergrund ab, sobald „Heute“ lädt. Neue Werte gibt es, sobald deine Polar-Flow-App synchronisiert hat.")
                }
            } else {
                Section {
                    Text("Polar wird einmalig am Mac eingerichtet: im Projektordner „python3 scripts/polar_connect.py“ ausführen, danach die App neu bauen.")
                        .font(.callout)
                }
            }

            if let message {
                Section {
                    Text(message).foregroundStyle(Theme.over)
                }
            }

            Section {
                Text("Daten: Polar Flow über Polar AccessLink.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Polar")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func test() async {
        isWorking = true
        defer { isWorking = false }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: .now)
        let today = await PolarAccessLinkService.shared.heartRate(from: start, to: .now, calendar: calendar)
        let week = await PolarAccessLinkService.shared.heartRate(from: start.addingTimeInterval(-6 * 86_400), to: .now, calendar: calendar)
        let nights = await PolarAccessLinkService.shared.nightlyRecharge()
        message = await PolarAccessLinkService.shared.lastError
        testResult = String(localized: "Puls heute: \(String(today.count)) Werte · letzte 7 Tage: \(String(week.count)) Werte · Nightly Recharge: \(String(nights.count)) Nächte")
    }
}

#Preview {
    NavigationStack { PolarSettingsView() }
}
