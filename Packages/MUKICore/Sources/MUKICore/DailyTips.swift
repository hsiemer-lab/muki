import Foundation

/// Was du im Alltag nutzt – steuert, welche Zähler und Tipps MUKI zeigt.
public struct Lifestyle: Sendable, Equatable, Codable {
    /// Leer = Nichtraucher:in.
    public var smokingKinds: Set<SmokingKind>
    public var drinksAlcohol: Bool

    public init(smokingKinds: Set<SmokingKind> = [], drinksAlcohol: Bool = true) {
        self.smokingKinds = smokingKinds
        self.drinksAlcohol = drinksAlcohol
    }

    public var smokes: Bool { !smokingKinds.isEmpty }
}

/// Tipp des Tages: feste, geprüfte Liste mit Quellen (keine KI-Texte).
/// Die Formulierungen stehen in der App (lokalisierbar), hier nur Auswahl-Logik und Quellen.
public enum DailyTips {
    public enum Topic: String, Sendable, CaseIterable {
        case nutrition, protein, training, sleep, activity, hydration, season, alcohol, smoking, mindset
    }

    public enum Condition: Sendable, Equatable {
        case always
        case goals(Set<GoalMode>)
        case trainingDay
        case restDay
        case shortSleep
        case shortSleepWithGoals(Set<GoalMode>)
        case lowProteinYesterday
        case lowStepsYesterday
        case seasons(Set<Season>)
        case smoker
        case drinksAlcohol
    }

    public struct Tip: Sendable, Identifiable, Equatable {
        public let id: String
        public let topic: Topic
        public let condition: Condition
        public let source: String

        /// Passt nur in bestimmten Lagen → wird bevorzugt.
        public var isSituational: Bool {
            switch condition {
            case .always, .goals, .seasons, .smoker, .drinksAlcohol: false
            default: true
            }
        }
    }

    public struct Context: Sendable {
        public var mode: GoalMode
        public var isTrainingDay: Bool
        public var lastNightAsleep: TimeInterval?
        /// Eiweiß gestern ÷ Ziel.
        public var proteinYesterdayRatio: Double?
        public var stepsYesterday: Double?
        public var season: Season
        public var lifestyle: Lifestyle

        public init(mode: GoalMode, isTrainingDay: Bool, lastNightAsleep: TimeInterval?, proteinYesterdayRatio: Double?, stepsYesterday: Double?, season: Season, lifestyle: Lifestyle) {
            self.mode = mode
            self.isTrainingDay = isTrainingDay
            self.lastNightAsleep = lastNightAsleep
            self.proteinYesterdayRatio = proteinYesterdayRatio
            self.stepsYesterday = stepsYesterday
            self.season = season
            self.lifestyle = lifestyle
        }
    }

    static let deficit: Set<GoalMode> = [.loseWeight, .recomposition]
    static let muscle: Set<GoalMode> = [.buildMuscle, .recomposition]

    public static let all: [Tip] = [
        // Essen & Eiweiß
        Tip(id: "protein.distribution", topic: .protein, condition: .goals(muscle.union(deficit)),
            source: "Schoenfeld & Aragon 2018, J Int Soc Sports Nutr"),
        Tip(id: "protein.satiety", topic: .protein, condition: .goals(deficit),
            source: "Leidy et al. 2015, Am J Clin Nutr"),
        Tip(id: "protein.evening", topic: .protein, condition: .trainingDay,
            source: "Snijders et al. 2015, J Nutr; Trommelen & van Loon 2016, Nutrients"),
        Tip(id: "protein.lowYesterday", topic: .protein, condition: .lowProteinYesterday,
            source: "Jäger et al. 2017, ISSN Position Stand: Protein and exercise"),
        Tip(id: "nutrition.volume", topic: .nutrition, condition: .always,
            source: "Rolls 2009, Physiol Behav; DGE: 30 g Ballaststoffe pro Tag"),
        Tip(id: "nutrition.slow", topic: .nutrition, condition: .always,
            source: "Andrade et al. 2008, J Am Diet Assoc"),
        Tip(id: "nutrition.trend", topic: .mindset, condition: .always,
            source: "Hall & Kahan 2018, Med Clin North Am"),
        Tip(id: "nutrition.fluctuation", topic: .mindset, condition: .always,
            source: "Turicchi et al. 2020, PLoS One"),
        // Training & Bewegung
        Tip(id: "training.overload", topic: .training, condition: .trainingDay,
            source: "ACSM 2009, Progression Models in Resistance Training"),
        Tip(id: "training.reserve", topic: .training, condition: .trainingDay,
            source: "Refalo et al. 2023, Sports Med"),
        Tip(id: "training.volume", topic: .training, condition: .goals(muscle),
            source: "Schoenfeld, Ogborn & Krieger 2017, J Sports Sci"),
        Tip(id: "training.restDay", topic: .training, condition: .restDay,
            source: "ACSM 2009, Progression Models in Resistance Training"),
        Tip(id: "training.who", topic: .training, condition: .always,
            source: "WHO 2020, Guidelines on physical activity"),
        Tip(id: "training.creatine", topic: .training, condition: .goals(muscle),
            source: "Kreider et al. 2017, ISSN Position Stand: Creatine"),
        Tip(id: "activity.walkAfterMeal", topic: .activity, condition: .always,
            source: "Buffey et al. 2022, Sports Med"),
        Tip(id: "activity.steps", topic: .activity, condition: .lowStepsYesterday,
            source: "Paluch et al. 2022, Lancet Public Health; Ding et al. 2025, Lancet Public Health"),
        // Schlaf
        Tip(id: "sleep.shortAppetite", topic: .sleep, condition: .shortSleep,
            source: "Greer et al. 2013, Nat Commun; Spiegel et al. 2004, Ann Intern Med"),
        Tip(id: "sleep.deficitMuscle", topic: .sleep, condition: .shortSleepWithGoals(deficit),
            source: "Nedeltcheva et al. 2010, Ann Intern Med"),
        Tip(id: "sleep.caffeine", topic: .sleep, condition: .always,
            source: "Gardiner et al. 2023, Sleep Med Rev"),
        Tip(id: "sleep.regular", topic: .sleep, condition: .always,
            source: "Windred et al. 2024, Sleep"),
        Tip(id: "sleep.morningLight", topic: .sleep, condition: .always,
            source: "Blume, Garbazza & Spitschan 2019, Somnologie"),
        // Trinken
        Tip(id: "hydration.mealGlass", topic: .hydration, condition: .always,
            source: "DGE: Orientierungswert rund 1,5 l Getränke pro Tag"),
        Tip(id: "hydration.summer", topic: .hydration, condition: .seasons([.summer]),
            source: "DGE: bei Hitze und Sport mehr trinken"),
        // Jahreszeit
        Tip(id: "season.vitaminD", topic: .season, condition: .seasons([.winter, .autumn]),
            source: "RKI: Antworten auf häufig gestellte Fragen zu Vitamin D"),
        Tip(id: "season.winterWalk", topic: .season, condition: .seasons([.winter]),
            source: "Blume, Garbazza & Spitschan 2019, Somnologie"),
        Tip(id: "season.cookies", topic: .mindset, condition: .seasons([.winter]),
            source: "MUKI-Wochenbudget"),
        // Alkohol & Rauchen (nur wenn zutreffend, höchstens einmal pro Woche)
        Tip(id: "alcohol.sleep", topic: .alcohol, condition: .drinksAlcohol,
            source: "Ebrahim et al. 2013, Alcohol Clin Exp Res"),
        Tip(id: "alcohol.freeDays", topic: .alcohol, condition: .drinksAlcohol,
            source: "DHS – Deutsche Hauptstelle für Suchtfragen"),
        Tip(id: "smoking.twentyMinutes", topic: .smoking, condition: .smoker,
            source: "WHO: Health benefits of smoking cessation"),
        Tip(id: "smoking.help", topic: .smoking, condition: .smoker,
            source: "BIÖG Rauchfrei-Telefon"),
        // Haltung
        Tip(id: "mindset.habits", topic: .mindset, condition: .always,
            source: "Lally et al. 2010, Eur J Soc Psychol"),
    ]

    /// Kürzer als 6,5 h gilt hier als kurze Nacht.
    public static let shortSleepSeconds: TimeInterval = 6.5 * 3600

    public static func matches(_ condition: Condition, _ context: Context) -> Bool {
        switch condition {
        case .always: true
        case .goals(let modes): modes.contains(context.mode)
        case .trainingDay: context.isTrainingDay
        case .restDay: !context.isTrainingDay
        case .shortSleep: (context.lastNightAsleep ?? .infinity) < shortSleepSeconds
        case .shortSleepWithGoals(let modes): (context.lastNightAsleep ?? .infinity) < shortSleepSeconds && modes.contains(context.mode)
        case .lowProteinYesterday: (context.proteinYesterdayRatio ?? 1) < 0.8
        case .lowStepsYesterday: (context.stepsYesterday ?? .infinity) < 6000
        case .seasons(let seasons): seasons.contains(context.season)
        case .smoker: context.lifestyle.smokes
        case .drinksAlcohol: context.lifestyle.drinksAlcohol
        }
    }

    /// Tipp für heute. `history`: Tipp-ID → zuletzt gezeigt.
    /// - Am selben Tag bleibt es beim selben Tipp.
    /// - Ein Tipp kommt frühestens nach 14 Tagen wieder, Alkohol/Rauchen höchstens einmal in 7 Tagen.
    /// - Tipps, die zur Lage passen (kurze Nacht, Trainingstag …), haben Vorrang.
    public static func pick(context: Context, history: [String: DayKey], today: DayKey, calendar: Calendar) -> Tip? {
        if let shownToday = history.first(where: { $0.value == today })?.key,
           let tip = all.first(where: { $0.id == shownToday }) {
            return tip
        }
        let eligible = all.filter { matches($0.condition, context) }
        let weekAgo = today.adding(days: -7, calendar: calendar)
        let sensitiveRecently = Set(all.filter { tip in
            guard let day = history[tip.id] else { return false }
            return day > weekAgo
        }.map(\.topic)).intersection([.alcohol, .smoking])
        let allowed = eligible.filter { !sensitiveRecently.contains($0.topic) }
        let cutoff = today.adding(days: -14, calendar: calendar)
        let fresh = allowed.filter { tip in history[tip.id].map { $0 <= cutoff } ?? true }
        let pool = fresh.isEmpty ? allowed : fresh
        guard !pool.isEmpty else { return nil }
        let situational = pool.filter(\.isSituational)
        let candidates = (situational.isEmpty ? pool : situational).sorted { lhs, rhs in
            // Nie gezeigte zuerst, sonst der am längsten nicht gezeigte.
            switch (history[lhs.id], history[rhs.id]) {
            case (nil, nil): return lhs.id < rhs.id
            case (nil, _): return true
            case (_, nil): return false
            case let (l?, r?): return l == r ? lhs.id < rhs.id : l < r
            }
        }
        // Unter gleich „frischen“ Tipps täglich rotieren, damit nicht immer dieselbe Reihenfolge kommt.
        let neverShown = candidates.filter { history[$0.id] == nil }
        if neverShown.count > 1 {
            return neverShown[MorningGreeting.rotatingIndex(day: today, count: neverShown.count, calendar: calendar)]
        }
        return candidates.first
    }
}
