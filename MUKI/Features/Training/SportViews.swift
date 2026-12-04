import MUKICore
import SwiftData
import SwiftUI

extension Sport {
    var title: String {
        switch self {
        case .general: String(localized: "Fitness & Muskelaufbau")
        case .basketball: String(localized: "Basketball")
        case .football: String(localized: "Fußball")
        case .golf: String(localized: "Golf")
        case .racket: String(localized: "Tennis & Padel")
        case .running: String(localized: "Laufen")
        case .cycling: String(localized: "Radfahren")
        case .swimming: String(localized: "Schwimmen")
        case .skiing: String(localized: "Ski alpin")
        case .hiking: String(localized: "Wandern & Bergsport")
        }
    }

    var systemImage: String {
        switch self {
        case .general: "dumbbell"
        case .basketball: "basketball"
        case .football: "soccerball"
        case .golf: "figure.golf"
        case .racket: "tennis.racket"
        case .running: "figure.run"
        case .cycling: "bicycle"
        case .swimming: "figure.pool.swim"
        case .skiing: "figure.skiing.downhill"
        case .hiking: "figure.hiking"
        }
    }

    /// Was das Krafttraining für diesen Sport bringt – nach Studienlage.
    var rationale: String {
        switch self {
        case .general:
            String(localized: "Für Muskelaufbau zählen vor allem genug Sätze: etwa 10 oder mehr pro Muskel und Woche, jeder Muskel zweimal pro Woche. Ganzkörper A/B deckt das mit zwei Einheiten ab.")
        case .basketball:
            String(localized: "Sprungtraining (Plyometrie) verbessert Sprunghöhe und Sprint deutlich, schwere Beinkraft legt die Basis. Nordic Hamstring Curls senken Oberschenkelverletzungen um etwa die Hälfte, einbeinige Übungen verbessern die Landung.")
        case .football:
            String(localized: "Zwei Übungen mit sehr guter Evidenz: Nordic Hamstring Curls (rund 50 % weniger Oberschenkelverletzungen) und die Copenhagen-Adduktion (rund 40 % weniger Leistenprobleme). Dazu Schnellkraft für Antritt und Sprung. Ergänzend: Aufwärmprogramm FIFA 11+ vor dem Training.")
        case .golf:
            String(localized: "Kraft- und Schnellkrafttraining erhöht die Schlägerkopf-Geschwindigkeit und damit die Schlagweite. Wichtig sind Beine und Hüfte (Kraftübertragung), Rotationskraft und Rumpfstabilität. Außenrotation schützt die Schulter.")
        case .racket:
            String(localized: "Rotationskraft für Schläge, schnelle Seitwärtsbewegungen und einbeinige Stabilität. Außenrotatoren und Face Pulls halten die Schulter belastbar – Überkopf-Sportarten belasten sie stark.")
        case .running:
            String(localized: "Schweres Krafttraining und Sprünge verbessern die Laufökonomie – du läufst bei gleichem Tempo mit weniger Energie. Kräftige Waden und Hüften machen belastbarer. Wenige Wiederholungen, schwer, lange Pausen.")
        case .cycling:
            String(localized: "Schweres Beintraining (wenige Wiederholungen, hohe Last) verbessert Tritt-Ökonomie und Leistung, ohne nennenswert Gewicht aufzubauen. Rumpf und Rücken halten die Position auf dem Rad.")
        case .swimming:
            String(localized: "Zugkraft (Latzug, Klimmzug) überträgt sich auf den Armzug, Sprünge auf Start und Wende. Außenrotation und Face Pulls beugen der typischen Schwimmer-Schulter vor.")
        case .skiing:
            String(localized: "Skifahren verlangt vor allem exzentrische Beinkraft (Bremsen gegen die Last) und einbeinige Stabilität. Seitsprünge trainieren die Kantenwechsel, Nordic Curls und Copenhagen schützen Oberschenkel und Leiste.")
        case .hiking:
            String(localized: "Step-ups für bergauf, langsames Absenken für bergab (dabei werden die Oberschenkel exzentrisch belastet), kräftige Waden und ein stabiler Rumpf für den Rucksack. Hier gibt es weniger spezifische Studien – die Auswahl folgt allgemeinen trainingswissenschaftlichen Prinzipien.")
        }
    }

    var sources: String {
        switch self {
        case .general: String(localized: "Schoenfeld et al. 2016/2017 (Trainingsvolumen und -frequenz)")
        case .basketball: String(localized: "Ramirez-Campillo et al. 2020 (Plyometrie im Basketball, Meta-Analyse) · van Dyk et al. 2019 (Nordic Hamstring)")
        case .football: String(localized: "van Dyk et al. 2019 · Harøy et al. 2019 (Copenhagen) · Sadigursky et al. 2017 (FIFA 11+)")
        case .golf: String(localized: "Ehlert 2020 (Krafttraining und Golfleistung, systematisches Review)")
        case .racket: String(localized: "Übersichtsarbeiten zur Tennis-Athletik; Evidenz überwiegend aus kleineren Studien")
        case .running: String(localized: "Balsalobre-Fernández et al. 2016 (Krafttraining und Laufökonomie, Meta-Analyse)")
        case .cycling: String(localized: "Rønnestad & Mujika 2014 (Krafttraining im Radsport, Review)")
        case .swimming: String(localized: "Crowley et al. 2017 (Trockentraining im Schwimmen, Review)")
        case .skiing: String(localized: "Hydren et al. 2013 (Athletiktraining im alpinen Skisport, Review)")
        case .hiking: String(localized: "Allgemeine Trainingswissenschaft (Exzentrik, einbeinige Kraft)")
        }
    }

    func programTitle(_ variant: String) -> String {
        switch (self, variant) {
        case (.general, _): String(localized: "Ganzkörper \(variant)")
        case (_, "A"): String(localized: "\(title) A – Kraft & Basis")
        default: String(localized: "\(title) B – Schnellkraft & Stabilität")
        }
    }
}

extension AppSettings {
    static let sportsKey = "training.sports"

    /// Gespeichert als Text („golf,basketball“), damit Ansichten per `@AppStorage` mitbekommen, wenn er sich ändert.
    static var sports: Set<Sport> {
        get { parseSports(UserDefaults.standard.string(forKey: sportsKey) ?? "") }
        set { UserDefaults.standard.set(newValue.map(\.rawValue).sorted().joined(separator: ","), forKey: sportsKey) }
    }

    static func parseSports(_ raw: String) -> Set<Sport> {
        Set(raw.split(separator: ",").compactMap { Sport(rawValue: String($0)) })
    }
}

/// Sportarten wählen und passende Pläne übernehmen.
struct SportProgramsView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<WorkoutPlan> { !$0.isArchived }, sort: \WorkoutPlan.position) private var plans: [WorkoutPlan]
    @Query private var exercises: [Exercise]
    @State private var sports = AppSettings.sports
    @State private var added = 0
    @Environment(\.trainingAI) private var ai
    @State private var otherSport = ""
    @State private var aiPlans: [AISportPlan] = []
    @State private var aiWorking = false
    @State private var aiError: String?

    var body: some View {
        List {
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 8)], spacing: 8) {
                    ForEach(Sport.allCases, id: \.self) { sport in
                        let selected = sports.contains(sport)
                        Button {
                            if selected { sports.remove(sport) } else { sports.insert(sport) }
                            AppSettings.sports = sports
                        } label: {
                            Label(sport.title, systemImage: sport.systemImage)
                                .font(.subheadline.weight(selected ? .semibold : .regular))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .buttonStyle(.bordered)
                        .tint(selected ? Theme.accent : .secondary)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.vertical, 4)
            } header: {
                Text("Was machst du für Sport?")
            } footer: {
                Text("Mehrfachauswahl möglich. MUKI schlägt dir je Sportart zwei Krafteinheiten pro Woche vor, zusätzlich zu deinem Sport.")
            }

            ForEach(Sport.allCases.filter { sports.contains($0) }, id: \.self) { sport in
                Section {
                    Text(sport.rationale).font(.callout).fixedSize(horizontal: false, vertical: true)
                    ForEach(SportPrograms.programs(for: sport)) { program in
                        programRow(program)
                    }
                    Text(sport.sources).font(.caption2).foregroundStyle(.secondary)
                } header: {
                    Label(sport.title, systemImage: sport.systemImage)
                }
            }

            Section {
                TextField("Andere Sportart, z. B. Volleyball, Boxen, Klettern", text: $otherSport)
                    .submitLabel(.go)
                    .onSubmit(suggestWithAI)
                Button(action: suggestWithAI) {
                    HStack {
                        Label("Pläne mit KI vorschlagen", systemImage: "sparkles")
                        if aiWorking { Spacer(); ProgressView() }
                    }
                }
                .disabled(aiWorking || otherSport.trimmingCharacters(in: .whitespaces).count < 3)
                if let aiError {
                    Text(aiError).font(.footnote).foregroundStyle(.secondary)
                }
                ForEach(aiPlans) { plan in aiPlanRow(plan) }
            } header: {
                Text("Andere Sportart")
            } footer: {
                Text("Die KI läuft auf deinem iPhone und kennt keine tagesaktuellen Studien – sie wendet allgemeine trainingswissenschaftliche Prinzipien an. MUKI lässt nur Übungen aus deiner Bibliothek zu und begrenzt Sätze und Wiederholungen. Bitte prüfen, bevor du übernimmst.")
            }

            Section {
                Text("Die Pläne ergänzen dein Sporttraining, sie ersetzen kein Techniktraining. Starte mit Gewichten, bei denen du 2–3 Wiederholungen „in Reserve“ hast, und steigere langsam. Sprünge erst, wenn die Grundübungen sauber sitzen.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Mein Sport")
        .sensoryFeedback(.success, trigger: added)
    }

    private func programRow(_ program: SportProgram) -> some View {
        let title = program.sport.programTitle(program.variant)
        let isAdded = plans.contains { $0.name == title }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                if isAdded {
                    Label("Übernommen", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.accent)
                } else {
                    Button("Übernehmen") { adopt(program, title: title) }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                }
            }
            ForEach(Array(program.exercises.enumerated()), id: \.offset) { _, entry in
                HStack {
                    Text(exerciseName(entry.key)).font(.subheadline)
                    Spacer()
                    Text("\(entry.sets) × \(entry.reps.lower)–\(entry.reps.upper)")
                        .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func aiPlanRow(_ plan: AISportPlan) -> some View {
        let sport = otherSport.trimmingCharacters(in: .whitespaces)
        let title = "\(sport) – \(plan.title)"
        let isAdded = plans.contains { $0.name == title }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(title, systemImage: "sparkles").font(.headline)
                Spacer()
                if isAdded {
                    Label("Übernommen", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.medium)).foregroundStyle(Theme.accent)
                } else {
                    Button("Übernehmen") { adopt(plan.exercises, title: title) }
                        .buttonStyle(.borderedProminent).controlSize(.small)
                }
            }
            Text(plan.rationale).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(Array(plan.exercises.enumerated()), id: \.offset) { _, entry in
                HStack {
                    Text(exerciseName(entry.key)).font(.subheadline)
                    Spacer()
                    Text("\(entry.sets) × \(entry.reps.lower)–\(entry.reps.upper)")
                        .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                }
            }
            Text("KI-Vorschlag – bitte prüfen").font(.caption2).foregroundStyle(.orange)
        }
        .padding(.vertical, 4)
    }

    private func suggestWithAI() {
        let sport = otherSport.trimmingCharacters(in: .whitespaces)
        guard sport.count >= 3, !aiWorking else { return }
        aiWorking = true
        aiError = nil
        aiPlans = []
        ExerciseLibrary.seedIfNeeded(in: context)
        let catalog = ((try? context.fetch(FetchDescriptor<Exercise>())) ?? [])
            .filter { !$0.isArchived }
            .compactMap { exercise in exercise.seedKey.map { (key: $0, name: exercise.name) } }
        Task {
            defer { aiWorking = false }
            do {
                aiPlans = try await ai.suggestPlans(sport: sport, exercises: catalog)
            } catch {
                aiError = error.localizedDescription
            }
        }
    }

    private func exerciseName(_ key: String) -> String {
        exercises.first { $0.seedKey == key }?.name ?? key
    }

    /// Legt den Plan in „Trainingspläne“ an; fehlende Übungen werden vorher aus der Bibliothek ergänzt.
    private func adopt(_ program: SportProgram, title: String) {
        adopt(program.exercises, title: title)
    }

    private func adopt(_ programExercises: [ProgramExercise], title: String) {
        ExerciseLibrary.seedIfNeeded(in: context)
        let all = (try? context.fetch(FetchDescriptor<Exercise>())) ?? []
        let plan = WorkoutPlan(name: title, position: (plans.map(\.position).max() ?? -1) + 1)
        context.insert(plan)
        for (position, entry) in programExercises.enumerated() {
            guard let exercise = all.first(where: { $0.seedKey == entry.key }) else { continue }
            let planned = PlannedExercise(
                exercise: exercise, position: position, targetSets: entry.sets,
                repRange: entry.reps, restSeconds: entry.restSeconds
            )
            planned.plan = plan
            context.insert(planned)
        }
        try? context.save()
        added += 1
    }
}

#Preview {
    NavigationStack { SportProgramsView() }
        .modelContainer(PreviewData.container)
}
