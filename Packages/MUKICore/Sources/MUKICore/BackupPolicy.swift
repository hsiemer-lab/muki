import Foundation

/// Regeln für die automatische Datensicherung (Ordner je Tag, die letzten N behalten).
public enum BackupPolicy {
    public static let prefix = "MUKI-Backup-"
    public static let keep = 14

    /// Ordnername für einen Tag, z. B. „MUKI-Backup-2026-12-01“ (sortiert sich chronologisch).
    public static func folderName(for day: DayKey) -> String {
        prefix + day.description
    }

    /// Tag aus einem Ordnernamen, `nil` bei fremden Ordnern.
    public static func day(fromFolderName name: String) -> DayKey? {
        guard name.hasPrefix(prefix) else { return nil }
        return DayKey(string: String(name.dropFirst(prefix.count)))
    }

    /// Welche Sicherungs-Ordner gelöscht werden: alle bis auf die neuesten `keep`. Fremde Ordner bleiben unberührt.
    public static func foldersToDelete(_ names: [String], keep: Int = keep) -> [String] {
        let backups = names.compactMap { name in day(fromFolderName: name).map { (name, $0) } }
            .sorted { $0.1 > $1.1 }
        return backups.dropFirst(max(keep, 1)).map(\.0)
    }

    /// Heute schon gesichert?
    public static func isDue(lastBackup: DayKey?, today: DayKey) -> Bool {
        lastBackup.map { $0 < today } ?? true
    }
}
