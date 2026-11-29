import CoreLocation
import MapKit
import MUKICore
import SwiftUI

/// Studio-Standort festlegen und Erinnerung ein-/ausschalten.
struct GymSettingsView: View {
    @State private var enabled = GymGeofence.shared.isEnabled
    @State private var location = GymGeofence.shared.gymLocation
    @State private var locating = false
    @State private var message: String?

    var body: some View {
        Form {
            Section {
                if let location {
                    Map(initialPosition: .region(MKCoordinateRegion(center: location, latitudinalMeters: 600, longitudinalMeters: 600))) {
                        MapCircle(center: location, radius: GymCheckIn.defaultRadiusMeters)
                            .foregroundStyle(Theme.accent.opacity(0.25))
                            .stroke(Theme.accent, lineWidth: 2)
                        Marker("Studio", systemImage: "dumbbell", coordinate: location)
                    }
                    .frame(height: 200)
                    .id("\(location.latitude),\(location.longitude)")
                    .clipShape(.rect(cornerRadius: 12))
                    .listRowInsets(EdgeInsets())
                } else {
                    Text("Noch kein Studio festgelegt.").foregroundStyle(.secondary)
                }
                Button(action: setCurrentLocation) {
                    HStack {
                        Label(location == nil ? "Ich bin gerade im Studio" : "Neu festlegen (aktueller Ort)", systemImage: "location")
                        if locating { Spacer(); ProgressView() }
                    }
                }
                .disabled(locating)
                if let message {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
            } header: {
                Text("Studio")
            } footer: {
                Text("Am besten im Studio auf den Button tippen. Der Ort bleibt nur auf deinem iPhone.")
            }
            Section {
                Toggle("Erinnerung im Studio", isOn: $enabled)
                    .disabled(location == nil)
                    .onChange(of: enabled) { _, on in
                        Task { await GymGeofence.shared.setEnabled(on) }
                    }
            } footer: {
                Text("Für die Erinnerung im Hintergrund fragt iOS nach Standortzugriff „Immer“. MUKI prüft dabei nur, ob du den Bereich (\(Int(GymCheckIn.defaultRadiusMeters)) m) betrittst – keine Wege, kein Verlauf.")
            }
        }
        .navigationTitle("Studio-Erinnerung")
    }

    private func setCurrentLocation() {
        locating = true
        message = nil
        Task {
            defer { locating = false }
            do {
                location = try await GymGeofence.shared.useCurrentLocationAsGym()
                message = String(localized: "Gespeichert.")
                if enabled { await GymGeofence.shared.setEnabled(true) }
            } catch {
                message = String(localized: "Standort nicht gefunden. Prüfe, ob MUKI auf den Standort zugreifen darf (Einstellungen → Datenschutz → Ortungsdienste).")
            }
        }
    }
}
