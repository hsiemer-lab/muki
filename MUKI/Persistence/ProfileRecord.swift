import Foundation
import MUKICore
import SwiftData

/// Gespeichertes Nutzerprofil (SwiftData). Einfache Felder statt eines Blobs,
/// damit spätere Schema-Migrationen leicht bleiben.
@Model
final class ProfileRecord {
    var goalsRaw: [String]
    var sexRaw: String
    var heightCm: Double
    var birthYear: Int
    var targetWeightKg: Double?
    var targetBodyFatFraction: Double?
    var tempoRaw: String
    var trainingDaysPerWeek: Int
    var proteinBasisRaw: String
    var proteinGramsPerKg: Double
    var createdAt: Date
    var updatedAt: Date

    init(profile: UserProfile, now: Date = .now) {
        goalsRaw = profile.goals.map(\.rawValue).sorted()
        sexRaw = profile.sex.rawValue
        heightCm = profile.heightCm
        birthYear = profile.birthYear
        targetWeightKg = profile.targetWeightKg
        targetBodyFatFraction = profile.targetBodyFatFraction
        tempoRaw = profile.tempo.rawValue
        trainingDaysPerWeek = profile.trainingDaysPerWeek
        proteinBasisRaw = profile.protein.basis.rawValue
        proteinGramsPerKg = profile.protein.gramsPerKg
        createdAt = now
        updatedAt = now
    }

    func update(from profile: UserProfile, now: Date = .now) {
        goalsRaw = profile.goals.map(\.rawValue).sorted()
        sexRaw = profile.sex.rawValue
        heightCm = profile.heightCm
        birthYear = profile.birthYear
        targetWeightKg = profile.targetWeightKg
        targetBodyFatFraction = profile.targetBodyFatFraction
        tempoRaw = profile.tempo.rawValue
        trainingDaysPerWeek = profile.trainingDaysPerWeek
        proteinBasisRaw = profile.protein.basis.rawValue
        proteinGramsPerKg = profile.protein.gramsPerKg
        updatedAt = now
    }

    /// Domain-Profil; `nil`, wenn gespeicherte Werte nicht mehr lesbar sind.
    var profile: UserProfile? {
        guard let sex = Sex(rawValue: sexRaw),
              let tempo = Tempo(rawValue: tempoRaw),
              let basis = ProteinSettings.Basis(rawValue: proteinBasisRaw)
        else { return nil }
        return UserProfile(
            goals: Set(goalsRaw.compactMap(GoalOption.init(rawValue:))),
            sex: sex,
            heightCm: heightCm,
            birthYear: birthYear,
            targetWeightKg: targetWeightKg,
            targetBodyFatFraction: targetBodyFatFraction,
            tempo: tempo,
            trainingDaysPerWeek: trainingDaysPerWeek,
            protein: ProteinSettings(basis: basis, gramsPerKg: proteinGramsPerKg)
        )
    }
}
