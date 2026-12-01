import AuthenticationServices
import MUKICore
import SwiftUI

/// Einstellungen → Polar verbinden: eigener AccessLink-Zugang, Anmeldung, Test und Trennen.
struct PolarSettingsView: View {
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @Environment(\.openURL) private var openURL
    @AppStorage(PolarSettings.connectedKey) private var isConnected = false
    @State private var clientID = Keychain.string(PolarSettings.KeychainAccount.clientID) ?? ""
    @State private var clientSecret = Keychain.string(PolarSettings.KeychainAccount.clientSecret) ?? ""
    @State private var isWorking = false
    @State private var message: String?
    @State private var testResult: String?
    @State private var confirmDisconnect = false

    private var hasCredentials: Bool {
        !clientID.trimmingCharacters(in: .whitespaces).isEmpty && !clientSecret.trimmingCharacters(in: .whitespaces).isEmpty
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
                    step(1, String(localized: "Öffne admin.polaraccesslink.com und melde dich mit deinem Polar-Konto an."))
                    step(2, String(localized: "Lege einen neuen Client an. Name z. B. „MUKI privat“."))
                    step(3, String(localized: "Trage als Redirect-URL genau diese Adresse ein:"))
                    HStack {
                        Text(PolarAccessLink.redirectURI).font(.body.monospaced()).textSelection(.enabled)
                        Spacer()
                        Button {
                            UIPasteboard.general.string = PolarAccessLink.redirectURI
                        } label: {
                            Image(systemName: "doc.on.doc")
                        }
                        .accessibilityLabel("Kopieren")
                    }
                    step(4, String(localized: "Kopiere Client-ID und Client Secret hierher und tippe auf „Mit Polar anmelden“."))
                    Button("admin.polaraccesslink.com öffnen") {
                        if let url = URL(string: "https://admin.polaraccesslink.com") { openURL(url) }
                    }
                } header: {
                    Text("Einmalig: eigenen Zugang anlegen")
                }

                Section {
                    TextField("Client-ID", text: $clientID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                    SecureField("Client Secret", text: $clientSecret)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.body.monospaced())
                    Button {
                        Task { await signIn() }
                    } label: {
                        if isWorking { ProgressView() } else { Text("Mit Polar anmelden") }
                    }
                    .disabled(!hasCredentials || isWorking)
                } header: {
                    Text("Zugangsdaten")
                } footer: {
                    Text("Client-ID und Secret liegen nur im Schlüsselbund dieses iPhones, nicht in Backups oder Exporten. Liegt beim Bauen eine PolarSecrets.plist im Ordner MUKI, sind die Felder schon ausgefüllt.")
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

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(String(number)).font(.headline.monospacedDigit()).foregroundStyle(Theme.accent)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func signIn() async {
        let id = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        let secret = clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        Keychain.set(id, for: PolarSettings.KeychainAccount.clientID)
        Keychain.set(secret, for: PolarSettings.KeychainAccount.clientSecret)
        isWorking = true
        message = nil
        defer { isWorking = false }
        let state = UUID().uuidString
        do {
            let callback = try await webAuthenticationSession.authenticate(
                using: PolarAccessLink.authorizationRequest(clientID: id, state: state),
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
        if let error = await PolarAccessLinkService.shared.lastError {
            message = error
        } else {
            message = nil
        }
        testResult = String(localized: "Puls heute: \(String(today.count)) Werte · letzte 7 Tage: \(String(week.count)) Werte · Nightly Recharge: \(String(nights.count)) Nächte")
    }
}

#Preview {
    NavigationStack { PolarSettingsView() }
}
