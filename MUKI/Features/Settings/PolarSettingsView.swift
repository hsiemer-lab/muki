import AuthenticationServices
import MUKICore
import SwiftUI

/// Einstellungen → Polar verbinden: nur Anmelden, Test und Trennen.
/// Client-ID und Secret kommen aus der lokalen `PolarSecrets.plist` (beim Start in den Keychain übernommen).
struct PolarSettingsView: View {
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @AppStorage(PolarSettings.connectedKey) private var isConnected = false
    @State private var isWorking = false
    @State private var message: String?
    @State private var testResult: String?
    @State private var confirmDisconnect = false

    private var hasCredentials: Bool {
        Keychain.string(PolarSettings.KeychainAccount.clientID) != nil
            && Keychain.string(PolarSettings.KeychainAccount.clientSecret) != nil
    }

    var body: some View {
        Form {
            Section {
                Label(isConnected ? String(localized: "Verbunden") : String(localized: "Nicht verbunden"),
                      systemImage: isConnected ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(isConnected ? Theme.accent : .secondary)
            } footer: {
                Text("Polar Flow gibt an Apple Health nur den Trainingspuls weiter. Über Polar AccessLink holt MUKI zusätzlich deinen Tagespuls (alle 5 Minuten) und Nightly Recharge (HRV, Ø Puls und Atmung der Nacht). Die Daten gehen nur von Polar auf dein iPhone.")
            }

            if !isConnected {
                Section {
                    Button {
                        Task { await signIn() }
                    } label: {
                        if isWorking { ProgressView() } else { Text("Mit Polar anmelden") }
                    }
                    .disabled(!hasCredentials || isWorking)
                } footer: {
                    if hasCredentials {
                        Text("Polar fragt einmal, ob MUKI deine Daten lesen darf. Danach bleibt die Verbindung bestehen.")
                    } else {
                        Text("Die Polar-Zugangsdaten fehlen in dieser App-Version (Datei PolarSecrets.plist im Ordner MUKI). Datei anlegen und die App neu bauen.")
                    }
                }
            } else {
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
                    Text("MUKI fragt Polar beim Öffnen von „Heute“ ab. Polar hat neue Werte, sobald deine Polar-Flow-App synchronisiert hat.")
                }
                Section {
                    Button("Polar trennen", role: .destructive) { confirmDisconnect = true }
                } footer: {
                    Text("Trennen widerruft den Zugang bei Polar und löscht den Schlüssel von diesem iPhone.")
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
        .navigationTitle("Polar verbinden")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Polar trennen?", isPresented: $confirmDisconnect, titleVisibility: .visible) {
            Button("Trennen", role: .destructive) {
                Task {
                    await PolarAccessLinkService.shared.disconnect()
                    testResult = nil
                }
            }
        }
    }

    private func signIn() async {
        guard let clientID = Keychain.string(PolarSettings.KeychainAccount.clientID) else { return }
        isWorking = true
        message = nil
        defer { isWorking = false }
        let state = UUID().uuidString
        do {
            let callback = try await webAuthenticationSession.authenticate(
                using: PolarAccessLink.authorizationRequest(clientID: clientID, state: state),
                callbackURLScheme: PolarAccessLink.callbackScheme,
                preferredBrowserSession: .ephemeral
            )
            let code = try PolarAccessLink.code(fromCallback: callback, expectedState: state)
            try await PolarAccessLinkService.shared.connect(code: code)
            await test()
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            message = String(localized: "Anmeldung abgebrochen. Zeigt Polar „Hoppla, es ist ein Fehler aufgetreten“, prüfe unter admin.polaraccesslink.com, dass als Redirect-URL genau muki://polar-callback eingetragen ist.")
        } catch PolarAccessLink.CallbackError.denied {
            message = String(localized: "Polar hat die Anmeldung abgelehnt oder du hast sie abgebrochen.")
        } catch {
            message = error.localizedDescription
        }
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
