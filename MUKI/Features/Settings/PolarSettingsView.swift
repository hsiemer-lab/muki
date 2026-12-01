import AuthenticationServices
import MUKICore
import SwiftUI

/// Einstellungen → Polar. Verbunden: Status, Test, Trennen. Nicht verbunden: „Mit Polar anmelden“.
/// Die Anmeldung läuft über den MUKI-Anmeldedienst (Cloudflare Worker), die App kennt kein Secret.
struct PolarSettingsView: View {
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @AppStorage(PolarSettings.connectedKey) private var isConnected = false
    @State private var isWorking = false
    @State private var message: String?
    @State private var testResult: String?
    @State private var confirmDisconnect = false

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
                Section {
                    Button("Polar trennen", role: .destructive) { confirmDisconnect = true }
                } footer: {
                    Text("Trennen widerruft den Zugang bei Polar und löscht den Schlüssel von diesem iPhone.")
                }
            } else {
                Section {
                    Button {
                        Task { await signIn() }
                    } label: {
                        if isWorking { ProgressView() } else { Label("Mit Polar anmelden", systemImage: "person.crop.circle.badge.checkmark") }
                    }
                    .disabled(PolarConfig.serviceURL == nil || isWorking)
                } footer: {
                    if PolarConfig.serviceURL == nil {
                        Text("Der Polar-Anmeldedienst ist in dieser App-Version nicht eingerichtet.")
                    } else {
                        Text("Du meldest dich bei Polar an und bestätigst einmal, dass MUKI deine Daten lesen darf. Dein Passwort sieht MUKI nicht.")
                    }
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
        guard let clientID = PolarConfig.clientID else {
            message = PolarError.missingCredentials.localizedDescription
            return
        }
        isWorking = true
        message = nil
        defer { isWorking = false }
        let state = UUID().uuidString
        do {
            // Ohne redirect_uri: Polar nimmt die hinterlegte Adresse des Anmeldedienstes, der zurück an muki:// leitet.
            let callback = try await webAuthenticationSession.authenticate(
                using: PolarAccessLink.authorizationRequest(clientID: clientID, state: state),
                callbackURLScheme: PolarAccessLink.callbackScheme,
                preferredBrowserSession: .ephemeral
            )
            let code = try PolarAccessLink.code(fromCallback: callback, expectedState: state)
            try await PolarAccessLinkService.shared.connect(code: code)
            await test()
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            // Abgebrochen – nichts zu tun.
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
