import MUKICore
import SwiftUI

struct OnboardingView: View {
    @State private var model: OnboardingModel
    let health: any HealthService
    let onFinish: (UserProfile) -> Void
    var onCancel: (() -> Void)?
    @AppStorage(AppSettings.Key.tracker) private var tracker = FitnessTracker.polar.rawValue

    init(existing: UserProfile? = nil, health: any HealthService, onFinish: @escaping (UserProfile) -> Void, onCancel: (() -> Void)? = nil) {
        _model = State(initialValue: OnboardingModel(existing: existing))
        self.health = health
        self.onFinish = onFinish
        self.onCancel = onCancel
    }

    var body: some View {
        NavigationStack {
            Form {
                switch model.step {
                case .welcome: welcome
                case .goals: goals
                case .body: bodyData
                case .target: target
                case .training: training
                case .lifestyle: LifestyleForm()
                case .health: healthAccess
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbar }
            .safeAreaInset(edge: .bottom) { bottomBar }
            .animation(.default, value: model.step)
        }
    }

    private var title: String {
        switch model.step {
        case .welcome: String(localized: "Willkommen")
        case .goals: String(localized: "Dein Ziel")
        case .body: String(localized: "Über dich")
        case .target: String(localized: "Zielwert & Tempo")
        case .training: String(localized: "Training & Eiweiß")
        case .lifestyle: String(localized: "Dein Alltag")
        case .health: String(localized: "Apple Health")
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if let onCancel {
            ToolbarItem(placement: .cancellationAction) { Button("Abbrechen", action: onCancel) }
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            if model.step.rawValue > (model.isEditing ? OnboardingModel.Step.goals.rawValue : 0) {
                Button("Zurück") { model.back() }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            }
            Button(model.isLastStep ? (model.isEditing ? "Speichern" : "Los geht’s") : "Weiter") {
                if model.isLastStep {
                    UserDefaults.standard.set(true, forKey: PersonalSettings.lifestyleAskedKey)
                    if let profile = model.makeProfile() { onFinish(profile) }
                } else {
                    model.next()
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .frame(maxWidth: .infinity)
            .disabled(!model.canContinue)
        }
        .padding()
        .background(.bar)
    }

    // MARK: - Schritte

    private var welcome: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                Text("MUKI")
                    .font(.largeTitle.bold())
                    .foregroundStyle(Theme.accent)
                Text("Deine Energiebilanz aus deinem Fitness-Tracker, der Waage und deinem Essen – genau, nachvollziehbar und an dein Ziel angepasst.")
                Label("Jede Zahl antippen: MUKI zeigt, woher sie kommt.", systemImage: "info.circle")
                Label("Deine Daten bleiben auf deinem iPhone.", systemImage: "lock")
                Label("Keine medizinische Beratung – MUKI ist ein Werkzeug zur Selbstbeobachtung.", systemImage: "stethoscope")
            }
            .padding(.vertical, 8)
        }
    }

    private var goals: some View {
        Group {
            Section {
                ForEach(GoalOption.allCases, id: \.self) { goal in
                    Button { model.toggle(goal) } label: {
                        HStack {
                            Image(systemName: goal.systemImage)
                                .frame(width: 28)
                                .foregroundStyle(Theme.accent)
                            VStack(alignment: .leading) {
                                Text(goal.displayName).foregroundStyle(.primary)
                                Text(goal.detail).font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: model.isSelected(goal) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(model.isSelected(goal) ? Theme.accent : .secondary)
                                .imageScale(.large)
                        }
                    }
                    .accessibilityAddTraits(model.isSelected(goal) ? .isSelected : [])
                }
            } header: {
                Text("Mehrfachauswahl möglich")
            } footer: {
                Text("Abnehmen + Muskelaufbau ergibt eine Rekomposition: moderates Defizit, Eiweiß und Kalorien gleichrangig.")
            }
            Section("Dein Modus") {
                Text(model.mode.displayName).font(.headline)
            }
        }
    }

    private var bodyData: some View {
        Group {
            Section {
                Picker("Geschlecht", selection: $model.sex) {
                    Text("Bitte wählen").tag(Sex?.none)
                    ForEach(Sex.allCases, id: \.self) { Text($0.displayName).tag(Sex?.some($0)) }
                }
            } footer: {
                Text("Wird für die Start-Schätzung des Grundumsatzes benötigt (Mifflin-St-Jeor), bis genug eigene Messdaten vorliegen.")
            }
            Section {
                Picker("Größe", selection: $model.heightCm) {
                    ForEach(120...230, id: \.self) { Text("\($0) cm").tag($0) }
                }
                Picker("Geburtsjahr", selection: $model.birthYear) {
                    ForEach(model.birthYearRange.reversed(), id: \.self) { Text(String($0)).tag($0) }
                }
            } footer: {
                Text("Dein Gewicht kommt automatisch von der Withings-Waage über Apple Health.")
            }
        }
    }

    private var target: some View {
        Group {
            Section {
                Toggle("Zielgewicht", isOn: $model.usesTargetWeight)
                if model.usesTargetWeight {
                    Stepper(value: $model.targetWeightKg, in: 40...200, step: 0.5) {
                        Text(Fmt.kg(model.targetWeightKg)).monospacedDigit()
                    }
                }
                Toggle("Ziel-Körperfett", isOn: $model.usesTargetBodyFat)
                if model.usesTargetBodyFat {
                    Stepper(value: $model.targetBodyFatPercent, in: 5...45, step: 0.5) {
                        Text("\(Fmt.number(model.targetBodyFatPercent, decimals: 1)) %").monospacedDigit()
                    }
                }
            } header: {
                Text("Zielwert (optional)")
            } footer: {
                Text("Wird später für die Prognose genutzt. Bei Rekomposition ist Körperfett meist das aussagekräftigere Ziel als das Gewicht.")
            }
            if model.hasTempo {
                Section {
                    Picker("Tempo", selection: $model.tempo) {
                        ForEach(Tempo.allCases, id: \.self) { tempo in
                            Text("\(tempo.displayName) (\(Fmt.signedKcal(model.adjustment(for: tempo) ?? 0)))").tag(tempo)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("Tempo")
                } footer: {
                    Text(tempoFooter)
                }
            }
        }
    }

    private var tempoFooter: String {
        switch model.mode {
        case .recomposition, .loseWeight:
            "Zum Erhalt der Muskelmasse empfehlen Studien mit Kraftsportlern etwa 0,5–1 % Gewichtsverlust pro Woche; langsamer schützt die Muskeln tendenziell besser. MUKI warnt, wenn du schneller abnimmst."
        case .buildMuscle:
            "Ein kleiner Überschuss reicht für Muskelaufbau; mehr führt vor allem zu mehr Fettzunahme."
        case .maintain, .endurance, .overview:
            ""
        }
    }

    private var training: some View {
        Group {
            Section {
                Stepper(value: $model.trainingDaysPerWeek, in: 0...7) {
                    LabeledContent("Trainingstage pro Woche", value: "\(model.trainingDaysPerWeek)")
                }
            } footer: {
                Text("Bestimmt den Aktivitätsfaktor, solange noch keine Tracker-Daten vorliegen.")
            }
            Section {
                Picker("Bezug", selection: $model.proteinBasis) {
                    ForEach(ProteinSettings.Basis.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                VStack(alignment: .leading) {
                    LabeledContent("Faktor", value: "\(Fmt.number(model.proteinGramsPerKg, decimals: 1)) g/kg")
                        .monospacedDigit()
                    Slider(
                        value: $model.proteinGramsPerKg,
                        in: model.proteinRange,
                        step: 0.1,
                        onEditingChanged: { editing in
                            if editing { model.markProteinEdited() }
                        }
                    )
                    .accessibilityLabel("Eiweißfaktor")
                    .accessibilityValue("\(Fmt.number(model.proteinGramsPerKg, decimals: 1)) Gramm pro Kilogramm")
                }
            } header: {
                Text("Eiweiß")
            } footer: {
                Text(model.proteinBasis == .bodyMass
                     ? "Standard: 2,0 g/kg im Defizit, sonst 1,8 g/kg. Bereich 1,6–2,4 g/kg."
                     : "Bezogen auf die Magermasse (Gewicht × (1 − Körperfett)). Im Defizit ist dieser Bezug am genauesten. Bereich 2,2–3,1 g/kg.")
            }
        }
    }

    private var healthAccess: some View {
        Section {
            Picker("Mein Fitness-Tracker", selection: $tracker) {
                ForEach(FitnessTracker.allCases) { Text($0.displayName).tag($0.rawValue) }
            }
            VStack(alignment: .leading, spacing: 10) {
                Label("Verbrauch, Grundumsatz, Schritte und Trainings (Fitness-Tracker)", systemImage: "bolt.heart")
                Label("Puls, Ruhepuls, HRV und weitere Herzwerte", systemImage: "heart")
                Label("Schlaf", systemImage: "moon.zzz")
                Label("Gewicht, Körperfett, Magermasse (Withings)", systemImage: "scalemass")
            }
            .padding(.vertical, 4)
            Label("Wichtig: Tippe im nächsten Fenster ganz oben auf „Alle aktivieren“ und dann auf „Erlauben“. Sonst fehlen Werte – iOS sagt MUKI nicht, was du ausgeschaltet hast.", systemImage: "hand.tap")
                .font(.footnote)
                .foregroundStyle(Theme.accent)
            if model.healthAuthorizationRequested {
                Label("Anfrage gesendet", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Theme.accent)
            } else {
                Button("Zugriff erlauben") {
                    Task {
                        do {
                            try await health.requestAuthorization()
                            model.healthAuthorizationRequested = true
                        } catch {
                            model.healthError = error.localizedDescription
                        }
                    }
                }
            }
            if let error = model.healthError {
                Text(error).foregroundStyle(Theme.over)
            }
        } header: {
            Text("MUKI liest aus Apple Health")
        } footer: {
            Text("iOS zeigt aus Datenschutzgründen nicht an, ob du Lesezugriff erteilt hast. Fehlen später Werte, prüfe in der Health-App unter Profil → Apps → MUKI.")
        }
    }
}

#Preview("Neu") {
    OnboardingView(health: MockHealthService(), onFinish: { _ in })
}

#Preview("Bearbeiten") {
    OnboardingView(existing: .preview, health: MockHealthService(), onFinish: { _ in }, onCancel: {})
}
