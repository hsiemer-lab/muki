import Foundation
import Testing
@testable import MUKICore

@Suite("Sportarten-Pläne")
struct SportProgramTests {
    @Test("Jede Sportart hat Plan A und B mit 5–7 Übungen")
    func structure() {
        for sport in Sport.allCases {
            let programs = SportPrograms.programs(for: sport)
            #expect(programs.map(\.variant) == ["A", "B"], "\(sport)")
            for program in programs {
                #expect((5...7).contains(program.exercises.count), "\(program.id)")
                #expect(program.exercises.allSatisfy { $0.sets >= 2 && $0.reps.lower <= $0.reps.upper })
            }
        }
        #expect(Set(SportPrograms.all.map(\.id)).count == SportPrograms.all.count)
    }

    @Test("Alle Übungen gibt es in der App-Übungsbibliothek")
    func keysExistInLibrary() throws {
        let library = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("MUKI/Persistence/ExerciseLibrary.swift")
        let source = try String(contentsOf: library, encoding: .utf8)
        let regex = try NSRegularExpression(pattern: #"Seed\(key: "(\w+)""#)
        let keys = Set(regex.matches(in: source, range: NSRange(source.startIndex..., in: source)).compactMap {
            Range($0.range(at: 1), in: source).map { String(source[$0]) }
        })
        let missing = SportPrograms.requiredExerciseKeys.subtracting(keys)
        #expect(missing.isEmpty, "Fehlen in ExerciseLibrary: \(missing.sorted())")
    }

    @Test("Verletzungsprävention mit starker Evidenz ist in Fußball enthalten")
    func footballPrevention() {
        let keys = Set(SportPrograms.programs(for: .football).flatMap { $0.exercises.map(\.key) })
        #expect(keys.contains("nordic_curl") && keys.contains("copenhagen"))
    }
}
