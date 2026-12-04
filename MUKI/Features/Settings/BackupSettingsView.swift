import MUKICore
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Datensicherung: Ordner wählen, jetzt sichern, wiederherstellen.
struct BackupSettingsView: View {
    @Environment(\.modelContext) private var context
    @State private var picksFolder = false
    @State private var picksRestore = false
    @State private var confirmsRestore: URL?
    @State private var message: String?
    @State private var refresh = 0

    var body: some View {
        Form {
            Section {
                if let name = BackupService.folderName {
                    LabeledContent("Ordner", value: name)
                    if let date = BackupService.lastBackupDate {
                        LabeledContent("Letzte Sicherung", value: date.formatted(.dateTime.day().month().hour().minute().locale(Fmt.locale)))
                    }
                    if let error = BackupService.lastError {
                        Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.over)
                    }
                    Button("Jetzt sichern", systemImage: "arrow.up.doc") { backupNow() }
                    Button("Anderen Ordner wählen", systemImage: "folder") { picksFolder = true }
                    Button("Automatische Sicherung aus", systemImage: "xmark.circle", role: .destructive) {
                        BackupService.removeFolder()
                        refresh += 1
                    }
                } else {
                    Button("Ordner wählen und einschalten", systemImage: "folder.badge.plus") { picksFolder = true }
                }
            } header: {
                Text("Automatisch sichern")
            } footer: {
                Text("Einmal am Tag beim Öffnen sichert MUKI deine Datenbank und Einstellungen in diesen Ordner und behält die letzten 14 Tage. Tipp: Wähle in der Dateien-App einen Ordner in iCloud Drive – dann liegt die Sicherung auch außerhalb des iPhones.")
            }
            Section {
                Button("Aus Sicherung wiederherstellen …", systemImage: "arrow.counterclockwise") { picksRestore = true }
                if BackupService.hasPendingRestore {
                    Label("Wiederherstellung vorgemerkt – MUKI einmal ganz schließen und neu öffnen.", systemImage: "clock.arrow.circlepath")
                        .foregroundStyle(Theme.accent)
                }
            } footer: {
                Text("Wähle einen Ordner „MUKI-Backup-…“. Beim nächsten Start setzt MUKI ihn ein; dein bisheriger Stand wird vorher auf dem iPhone aufbewahrt.")
            }
            Section {
                Text("Ist in den iPhone-Einstellungen das iCloud-Backup an, sind MUKIs Daten dort ohnehin enthalten. Echte iCloud-Synchronisierung zwischen Geräten bräuchte ein bezahltes Apple-Entwicklerkonto.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .id(refresh)
        .navigationTitle("Datensicherung")
        .fileImporter(isPresented: $picksFolder, allowedContentTypes: [.folder]) { result in
            guard case .success(let url) = result else { return }
            do {
                try BackupService.setFolder(url)
                backupNow()
            } catch {
                message = error.localizedDescription
            }
        }
        .fileImporter(isPresented: $picksRestore, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { confirmsRestore = url }
        }
        .confirmationDialog(
            "Sicherung wiederherstellen?",
            isPresented: Binding(get: { confirmsRestore != nil }, set: { if !$0 { confirmsRestore = nil } }),
            titleVisibility: .visible
        ) {
            Button("Wiederherstellen", role: .destructive) {
                guard let url = confirmsRestore else { return }
                do {
                    try BackupService.stageRestore(from: url)
                    message = String(localized: "Vorgemerkt. Schließe MUKI jetzt ganz (in der App-Übersicht nach oben wischen) und öffne es neu.")
                } catch {
                    message = error.localizedDescription
                }
                refresh += 1
            }
        } message: {
            Text("Alles seit dieser Sicherung wird durch ihren Stand ersetzt. Der jetzige Stand bleibt auf dem iPhone aufbewahrt.")
        }
        .alert("Datensicherung", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        } message: {
            Text(message ?? "")
        }
    }

    private func backupNow() {
        try? context.save()
        message = BackupService.backup()
            ? String(localized: "Gesichert.")
            : (BackupService.lastError ?? String(localized: "Sicherung nicht möglich."))
        refresh += 1
    }
}
