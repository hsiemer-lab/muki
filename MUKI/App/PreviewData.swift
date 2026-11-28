import MUKICore
import SwiftData

extension UserProfile {
    /// Beispielprofil für Previews: Rekomposition.
    static let preview = UserProfile(
        goals: [.loseFat, .buildMuscle],
        sex: .male,
        heightCm: 180,
        birthYear: 1988,
        targetBodyFatFraction: 0.16,
        tempo: .moderate,
        trainingDaysPerWeek: 3,
        protein: ProteinSettings(basis: .bodyMass, gramsPerKg: 2.0)
    )
}

@MainActor
enum PreviewData {
    /// In-Memory-Datenbank mit Beispielprofil.
    static let container: ModelContainer = {
        do {
            let container = try ModelContainer(
                for: ProfileRecord.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true)
            )
            container.mainContext.insert(ProfileRecord(profile: .preview))
            return container
        } catch {
            fatalError("Preview-Datenbank: \(error)")
        }
    }()
}
