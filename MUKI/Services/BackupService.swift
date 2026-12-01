import Foundation
import MUKICore
import SwiftData

/// Datensicherung in einen selbst gewählten Ordner (z. B. iCloud Drive in der Dateien-App).
///
/// Gesichert werden die Datenbank-Dateien (SwiftData/SQLite inkl. WAL) und die Einstellungen.
/// Automatisch einmal am Tag beim Start – bevor die Datenbank geöffnet wird, damit die Kopie stimmig ist.
/// Wiederherstellen: Die Sicherung wird vorgemerkt und beim nächsten Start eingesetzt
/// (der bisherige Stand wird vorher daneben aufbewahrt).
enum BackupService {
    static let folderBookmarkKey = "backup.folderBookmark"
    static let lastBackupKey = "backup.lastDay"
    static let lastBackupDateKey = "backup.lastDate"
    static let lastErrorKey = "backup.lastError"

    private static let storeName = "default.store"
    private static let settingsName = "settings.plist"
    private static let restoreFolderName = "MUKI-Restore"

    private static var fileManager: FileManager { .default }
    private static var supportDirectory: URL { URL.applicationSupportDirectory }

    /// Datenbank-Datei plus SQLite-Begleiter.
    private static var storeFiles: [String] { [storeName, storeName + "-wal", storeName + "-shm"] }

    // MARK: Ordner

    static var hasFolder: Bool { UserDefaults.standard.data(forKey: folderBookmarkKey) != nil }

    static var folderName: String? { resolveFolder()?.lastPathComponent }

    static var lastBackupDate: Date? { UserDefaults.standard.object(forKey: lastBackupDateKey) as? Date }

    static var lastError: String? { UserDefaults.standard.string(forKey: lastErrorKey) }

    /// Merkt sich den gewählten Ordner dauerhaft (Security-Scoped Bookmark).
    static func setFolder(_ url: URL) throws {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        let bookmark = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        UserDefaults.standard.set(bookmark, forKey: folderBookmarkKey)
    }

    static func removeFolder() {
        UserDefaults.standard.removeObject(forKey: folderBookmarkKey)
    }

    private static func resolveFolder() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: folderBookmarkKey) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
        if stale, let fresh = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
            UserDefaults.standard.set(fresh, forKey: folderBookmarkKey)
        }
        return url
    }

    // MARK: Beim Start (vor dem Öffnen der Datenbank)

    static func runAtLaunch(now: Date = .now) {
        applyPendingRestore()
        let today = DayKey(now, calendar: .current)
        let last = UserDefaults.standard.string(forKey: lastBackupKey).flatMap(DayKey.init(string:))
        guard hasFolder, BackupPolicy.isDue(lastBackup: last, today: today) else { return }
        backup(now: now)
    }

    /// Sichert jetzt. Läuft die Datenbank schon, vorher speichern (`context.save()`), dann sind alle Dateien stimmig.
    @discardableResult
    static func backup(now: Date = .now) -> Bool {
        guard let folder = resolveFolder() else { return false }
        let accessing = folder.startAccessingSecurityScopedResource()
        defer { if accessing { folder.stopAccessingSecurityScopedResource() } }
        let day = DayKey(now, calendar: .current)
        let target = folder.appending(path: BackupPolicy.folderName(for: day), directoryHint: .isDirectory)
        do {
            if fileManager.fileExists(atPath: target.path) { try fileManager.removeItem(at: target) }
            try fileManager.createDirectory(at: target, withIntermediateDirectories: true)
            var copied = 0
            for name in storeFiles {
                let source = supportDirectory.appending(path: name)
                guard fileManager.fileExists(atPath: source.path) else { continue }
                try fileManager.copyItem(at: source, to: target.appending(path: name))
                copied += 1
            }
            guard copied > 0 else { throw BackupError.noDatabase }
            try settingsData().write(to: target.appending(path: settingsName))
            // Alte Sicherungen aufräumen (nur eigene Ordner).
            let names = (try? fileManager.contentsOfDirectory(atPath: folder.path)) ?? []
            for name in BackupPolicy.foldersToDelete(names) {
                try? fileManager.removeItem(at: folder.appending(path: name))
            }
            UserDefaults.standard.set(day.description, forKey: lastBackupKey)
            UserDefaults.standard.set(now, forKey: lastBackupDateKey)
            UserDefaults.standard.removeObject(forKey: lastErrorKey)
            return true
        } catch {
            UserDefaults.standard.set(error.localizedDescription, forKey: lastErrorKey)
            return false
        }
    }

    // MARK: Wiederherstellen

    enum BackupError: LocalizedError {
        case noDatabase
        var errorDescription: String? { String(localized: "In diesem Ordner liegt keine MUKI-Sicherung.") }
    }

    /// Merkt eine Sicherung vor; sie wird beim nächsten Start eingesetzt.
    static func stageRestore(from backupFolder: URL) throws {
        let accessing = backupFolder.startAccessingSecurityScopedResource()
        defer { if accessing { backupFolder.stopAccessingSecurityScopedResource() } }
        guard fileManager.fileExists(atPath: backupFolder.appending(path: storeName).path) else { throw BackupError.noDatabase }
        let staging = supportDirectory.appending(path: restoreFolderName, directoryHint: .isDirectory)
        if fileManager.fileExists(atPath: staging.path) { try fileManager.removeItem(at: staging) }
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        for name in storeFiles + [settingsName] {
            let source = backupFolder.appending(path: name)
            guard fileManager.fileExists(atPath: source.path) else { continue }
            try fileManager.copyItem(at: source, to: staging.appending(path: name))
        }
    }

    static var hasPendingRestore: Bool {
        fileManager.fileExists(atPath: supportDirectory.appending(path: restoreFolderName).appending(path: storeName).path)
    }

    private static func applyPendingRestore() {
        let staging = supportDirectory.appending(path: restoreFolderName, directoryHint: .isDirectory)
        guard fileManager.fileExists(atPath: staging.appending(path: storeName).path) else { return }
        // Bisherigen Stand aufheben (nichts geht verloren).
        let keep = supportDirectory.appending(path: "MUKI-vor-Wiederherstellung-\(Int(Date.now.timeIntervalSince1970))", directoryHint: .isDirectory)
        try? fileManager.createDirectory(at: keep, withIntermediateDirectories: true)
        for name in storeFiles {
            let current = supportDirectory.appending(path: name)
            if fileManager.fileExists(atPath: current.path) { try? fileManager.moveItem(at: current, to: keep.appending(path: name)) }
        }
        for name in storeFiles {
            let source = staging.appending(path: name)
            if fileManager.fileExists(atPath: source.path) { try? fileManager.copyItem(at: source, to: supportDirectory.appending(path: name)) }
        }
        if let data = try? Data(contentsOf: staging.appending(path: settingsName)) { restoreSettings(data) }
        try? fileManager.removeItem(at: staging)
    }

    // MARK: Einstellungen

    /// Alle App-Einstellungen außer den Sicherungs-Angaben selbst.
    private static func settingsData() throws -> Data {
        var domain = Bundle.main.bundleIdentifier.flatMap { UserDefaults.standard.persistentDomain(forName: $0) } ?? [:]
        domain = domain.filter { !$0.key.hasPrefix("backup.") }
        return try PropertyListSerialization.data(fromPropertyList: domain, format: .binary, options: 0)
    }

    private static func restoreSettings(_ data: Data) {
        guard let identifier = Bundle.main.bundleIdentifier,
              let values = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return }
        var domain = UserDefaults.standard.persistentDomain(forName: identifier) ?? [:]
        let backupKeys = domain.filter { $0.key.hasPrefix("backup.") }
        domain = values.filter { !$0.key.hasPrefix("backup.") }.merging(backupKeys) { $1 }
        UserDefaults.standard.setPersistentDomain(domain, forName: identifier)
    }
}
