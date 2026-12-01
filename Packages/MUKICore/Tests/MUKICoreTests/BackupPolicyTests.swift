import Foundation
import Testing
@testable import MUKICore

@Suite("Datensicherung")
struct BackupPolicyTests {
    @Test("Ordnername ⇄ Tag, fremde Ordner werden ignoriert")
    func names() {
        let day = DayKey(year: 2026, month: 12, day: 1)
        #expect(BackupPolicy.folderName(for: day) == "MUKI-Backup-2026-12-01")
        #expect(BackupPolicy.day(fromFolderName: "MUKI-Backup-2026-12-01") == day)
        #expect(BackupPolicy.day(fromFolderName: "Fotos") == nil)
    }

    @Test("Nur die neuesten 14 bleiben, fremde Ordner nie löschen")
    func prune() {
        let names = (1...20).map { BackupPolicy.folderName(for: DayKey(year: 2026, month: 11, day: $0)) } + ["Urlaub", "MUKI-Backup-kaputt"]
        let delete = BackupPolicy.foldersToDelete(names.shuffled())
        #expect(delete.count == 6)
        #expect(Set(delete) == Set((1...6).map { BackupPolicy.folderName(for: DayKey(year: 2026, month: 11, day: $0)) }))
        #expect(!delete.contains("Urlaub"))
    }

    @Test("Einmal pro Tag fällig")
    func due() {
        let today = DayKey(year: 2026, month: 12, day: 1)
        #expect(BackupPolicy.isDue(lastBackup: nil, today: today))
        #expect(BackupPolicy.isDue(lastBackup: DayKey(year: 2026, month: 11, day: 30), today: today))
        #expect(!BackupPolicy.isDue(lastBackup: today, today: today))
    }
}
