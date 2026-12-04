import MUKICore
import SwiftData
import SwiftUI

/// Profil & Ziele, Geräte, Essen, Training, Apple Health.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.healthService) private var health
    @Query(sort: \ProfileRecord.createdAt) private var records: [ProfileRecord]
    @State private var editing = false
    @Environment(\.openURL) private var openURL
    @AppStorage(AppSettings.Key.tracker) private var tracker = FitnessTracker.polar.rawValue
    @AppStorage(AppSettings.Key.writeNutritionToHealth) private var writeNutrition = true
    @AppStorage(AppSettings.Key.writeStrengthWorkouts) private var writeStrength = false
    @AppStorage(AppSettings.Key.writeCardioWorkouts) private var writeCardio = true
    @AppStorage(DeloadSettings.enabledKey) private var deloadSuggestions = true
    @AppStorage(AppSettings.Key.defaultRestSeconds) private var restSeconds = 90
    @AppStorage(AppSettings.Key.showRIR) private var showRIR = false
    @AppStorage(AppSettings.Key.weeklyBudget) private var weeklyBudget = true
    @AppStorage(AppSettings.Key.scaleReminder) private var scaleReminder = false
    @AppStorage(SmokingSettings.enabledKey) private var smokingEnabled = false
    @Environment(\.foodAI) private var ai
    @State private var aiAvailability: FoodAIAvailability?

    private var record: ProfileRecord? { records.first }

    var body: some View {
        NavigationStack {
            List {
                if let profile = record?.profile {
                    Section("Ziel") {
                        LabeledContent("Modus", value: profile.mode.displayName)
                        LabeledContent("Tempo", value: profile.tempo.displayName)
                        if let weight = profile.targetWeightKg {
                            LabeledContent("Zielgewicht", value: Fmt.kg(weight))
                        }
                        if let fat = profile.targetBodyFatFraction {
                            LabeledContent("Ziel-Körperfett", value: Fmt.percent(fraction: fat))
                        }
                    }
                    Section("Profil") {
                        LabeledContent("Geschlecht", value: profile.sex.displayName)
                        LabeledContent("Größe", value: "\(Fmt.number(profile.heightCm)) cm")
                        LabeledContent("Geburtsjahr", value: String(profile.birthYear))
                        LabeledContent("Trainingstage/Woche", value: "\(profile.trainingDaysPerWeek)")
                        LabeledContent(
                            "Eiweiß",
                            value: "\(Fmt.number(profile.protein.gramsPerKg, decimals: 1)) g/kg \(profile.protein.basis.displayName)"
                        )
                    }
                    Section {
                        Button("Profil & Ziele bearbeiten") { editing = true }
                    }
                }
                Section {
                    Picker("Mein Fitness-Tracker", selection: $tracker) {
                        ForEach(FitnessTracker.allCases) { Text($0.displayName).tag($0.rawValue) }
                    }
                } header: {
                    Text("Geräte")
                } footer: {
                    Text("Jeder Tracker funktioniert, der Verbrauch und Trainings nach Apple Health schreibt (z. B. Polar, WHOOP, Apple Watch, Garmin). Die Auswahl ändert nur Texte und welches Gerät bevorzugt wird, wenn zwei dasselbe Training aufzeichnen.")
                }
                TrainingDaySettingsSection()
                ActivityGoalSettingsSection()
                Section {
                    Toggle("Wochenbudget", isOn: $weeklyBudget)
                    NavigationLink("Mahlzeiten-Zeiten") { MealWindowSettings() }
                    Toggle("Essen in Apple Health speichern", isOn: $writeNutrition)
                    NavigationLink("Meine Supplements") { SupplementListView() }
                    NavigationLink("Getränkezähler") { DrinkSettingsView() }
                } header: {
                    Text("Essen")
                } footer: {
                    Text("Wochenbudget: Ein Genuss-Abend verteilt sich sanft auf die restliche Woche (höchstens ± 200 kcal pro Tag), statt ein Tagesziel zu „reißen“. MUKI ordnet neue Einträge nach der Uhrzeit einer Mahlzeit zu.")
                }
                Section {
                    if let aiAvailability {
                        Label(aiAvailability.explanation, systemImage: aiAvailability.isAvailable ? "checkmark.seal" : "info.circle")
                            .font(.callout)
                    } else {
                        ProgressView()
                    }
                } header: {
                    Text("KI auf dem iPhone")
                } footer: {
                    Text("MUKI nutzt Apple Intelligence direkt auf dem Gerät: kein API-Key, keine Kosten, keine Cloud. Fotos werden nicht gespeichert. KI-Werte sind immer Vorschläge, die du bestätigst.")
                }
                Section {
                    Stepper("Pause: \(Fmt.clock(Double(restSeconds)))", value: $restSeconds, in: 15...600, step: 15)
                    Toggle("„Reserve“ pro Satz erfassen", isOn: $showRIR)
                    Toggle("Krafttraining in Apple Health speichern", isOn: $writeStrength)
                    Toggle("Ausdauer (mit Strecke) in Apple Health speichern", isOn: $writeCardio)
                    Toggle("Leichtere Woche vorschlagen (Deload)", isOn: $deloadSuggestions)
                } header: {
                    Text("Training")
                } footer: {
                    Text("Reserve: Wie viele Wiederholungen du noch geschafft hättest (für Fortgeschrittene). Krafttraining speichern: nur wenn dein Tracker das Training nicht aufgezeichnet hat – MUKI wartet dafür 2 Stunden nach dem Training, damit nichts doppelt erscheint.")
                }
                Section {
                    Toggle("Waagen-Erinnerung um 11 Uhr", isOn: $scaleReminder)
                        .onChange(of: scaleReminder) { _, on in
                            guard on else { return }
                            Task {
                                if !(await ScaleReminderNotifier.requestPermission()) { scaleReminder = false }
                            }
                        }
                } header: {
                    Text("Erinnerungen")
                } footer: {
                    Text("Nur an Tagen ohne Messung. Die Hinweis-Karte auf „Heute“ erscheint ab 11 Uhr immer, die Mitteilung nur mit diesem Schalter.")
                }
                Section {
                    NavigationLink("Dein Alltag (Name, Rauchen, Alkohol)") {
                        Form { LifestyleForm() }.navigationTitle("Dein Alltag")
                    }
                } footer: {
                    Text("MUKI zeigt nur, was zu dir passt – z. B. keinen Rauch-Zähler, wenn du nicht rauchst.")
                }
                MorningSettingsSection()
                if smokingEnabled {
                    Section {
                        NavigationLink("Rauch-Zähler: Verlauf") { SmokingDetailView() }
                    } footer: {
                        Text("Zigaretten, Tabak-Sticks und Vapes getrennt zählen – mit Vergleich zu deinem eigenen Schnitt, ohne Bewertung. Ein- und ausschalten unter „Dein Alltag“.")
                    }
                }
                Section {
                    NavigationLink("Studio-Erinnerung") { GymSettingsView() }
                } footer: {
                    Text("Betrittst du dein Studio, fragt MUKI, ob du das nächste Training starten möchtest – höchstens einmal am Tag.")
                }
                Section {
                    NavigationLink { BackupSettingsView() } label: {
                        LabeledContent("Datensicherung", value: BackupService.hasFolder ? String(localized: "an") : String(localized: "aus"))
                    }
                    NavigationLink("Datenexport (CSV / JSON)") { ExportView() }
                } header: {
                    Text("Daten")
                }
                Section("Apple Health") {
                    Button("Zugriff erneut anfragen") {
                        Task { try? await health.requestAuthorization() }
                    }
                    Button("Health-App öffnen") {
                        if let url = URL(string: "x-apple-health://") { openURL(url) }
                    }
                    NavigationLink("Daten heute prüfen") { HealthDiagnosticsView() }
                }
                Section {
                    NavigationLink { PolarSettingsView() } label: {
                        LabeledContent("Polar", value: PolarSettings.isConnected ? String(localized: "Verbunden") : String(localized: "Aus"))
                    }
                } footer: {
                    Text("Tagespuls und Nightly Recharge direkt von Polar (AccessLink).")
                }
                Section {
                    NavigationLink { HelpView() } label: {
                        Label("Hilfe & häufige Fragen", systemImage: "questionmark.circle")
                    }
                }
                Section {
                    Text("MUKI ersetzt keine ärztliche oder ernährungsmedizinische Beratung.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .task { aiAvailability = await ai.availability() }
            .navigationTitle("Einstellungen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Schließen", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly) }
            }
            .fullScreenCover(isPresented: $editing) {
                OnboardingView(
                    existing: record?.profile,
                    health: health,
                    onFinish: { profile in
                        record?.update(from: profile)
                        try? context.save()
                        editing = false
                    },
                    onCancel: { editing = false }
                )
            }
        }
    }
}

#Preview {
    SettingsView()
        .modelContainer(PreviewData.container)
}

/// Zeitfenster für die automatische Zuordnung zu Frühstück/Mittag/Abend.
struct MealWindowSettings: View {
    @State private var windows = AppSettings.mealWindows()

    var body: some View {
        Form {
            window("Frühstück", range: $windows.breakfast)
            window("Mittagessen", range: $windows.lunch)
            window("Abendessen", range: $windows.dinner)
            Section {
                if !windows.isValid {
                    Label("Die Zeiten überschneiden sich. Es gilt weiter die alte Einstellung.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Theme.over)
                }
                Button("Standard wiederherstellen") { windows = .standard }
            } footer: {
                Text("Alles außerhalb dieser Zeiten zählt als Snack.")
            }
        }
        .navigationTitle("Mahlzeiten-Zeiten")
        .onChange(of: windows) { _, newValue in
            if newValue.isValid { AppSettings.setMealWindows(newValue) }
        }
    }

    private func window(_ title: String, range: Binding<Range<Int>>) -> some View {
        Section(title) {
            DatePicker("Von", selection: minuteBinding(range, lower: true), displayedComponents: .hourAndMinute)
            DatePicker("Bis", selection: minuteBinding(range, lower: false), displayedComponents: .hourAndMinute)
        }
    }

    private func minuteBinding(_ range: Binding<Range<Int>>, lower: Bool) -> Binding<Date> {
        let calendar = Calendar.current
        let midnight = calendar.startOfDay(for: .now)
        return Binding(
            get: {
                let minute = lower ? range.wrappedValue.lowerBound : range.wrappedValue.upperBound
                return midnight.addingTimeInterval(TimeInterval(minute * 60))
            },
            set: { date in
                let parts = calendar.dateComponents([.hour, .minute], from: date)
                let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                let current = range.wrappedValue
                if lower {
                    range.wrappedValue = minute < current.upperBound ? minute..<current.upperBound : minute..<minute
                } else {
                    range.wrappedValue = current.lowerBound < minute ? current.lowerBound..<minute : current.lowerBound..<current.lowerBound
                }
            }
        )
    }
}


/// Trainingstag-Logik: feste Trainings-Wochentage wählen.
struct TrainingDaySettingsSection: View {
    @State private var weekdays = AppSettings.trainingWeekdays
    private let symbols = Calendar.current.shortWeekdaySymbols

    var body: some View {
        Section {
            HStack(spacing: 4) {
                ForEach(1...7, id: \.self) { day in
                    let selected = weekdays.contains(day)
                    Button(symbol(day)) {
                        if selected { weekdays.remove(day) } else { weekdays.insert(day) }
                        AppSettings.trainingWeekdays = weekdays
                    }
                    .buttonStyle(.bordered)
                    .tint(selected ? Theme.accent : .secondary)
                    .font(.caption.weight(selected ? .bold : .regular))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            if !weekdays.isEmpty && weekdays.count < 7 {
                let rest = TrainingDayAdjustment.trainingDayExtraKcal * Double(weekdays.count) / Double(7 - weekdays.count)
                Text("Trainingstage +\(Fmt.kcal(TrainingDayAdjustment.trainingDayExtraKcal)), Ruhetage −\(Fmt.kcal(rest))")
                    .font(.footnote).monospacedDigit()
            }
        } header: {
            Text("Trainingstag-Logik")
        } footer: {
            Text("Wähle deine festen Trainingstage. Dann gibt es dort 150 kcal mehr (am besten aus Kohlenhydraten), an Ruhetagen entsprechend weniger – der Wochenschnitt bleibt gleich. Keine Tage gewählt = aus.")
        }
    }

    /// 1 = Montag … 7 = Sonntag; `shortWeekdaySymbols` beginnt mit Sonntag.
    private func symbol(_ day: Int) -> String {
        let index = day % 7
        return symbols.indices.contains(index) ? String(symbols[index].prefix(2)) : "\(day)"
    }
}


/// Aktivitätsziel: automatisch oder fest.
struct ActivityGoalSettingsSection: View {
    @AppStorage(AppSettings.Key.activityGoal) private var goal: Double = 0

    var body: some View {
        Section {
            Toggle("Automatisch", isOn: Binding(get: { goal <= 0 }, set: { goal = $0 ? 0 : 500 }))
            if goal > 0 {
                Stepper("Ziel: \(Fmt.kcal(goal))", value: $goal, in: 100...2000, step: 50)
                    .monospacedDigit()
            }
        } header: {
            Text("Aktivitätsziel")
        } footer: {
            Text("Innerer Ring in der Tagesbilanz: aktive Kalorien heute. Automatisch = dein üblicher Wert der letzten 14 Tage.")
        }
    }
}

/// Guten-Morgen-Gruß, Wetter und Jahreszeiten-Optik.
struct MorningSettingsSection: View {
    @AppStorage(MorningSettings.greetingKey) private var greeting = true
    @AppStorage(MorningSettings.notifyKey) private var notify = false
    @AppStorage(MorningSettings.weatherKey) private var weather = false
    @AppStorage(MorningSettings.seasonalLookKey) private var seasonalLook = true
    @AppStorage(MorningSettings.seasonalIconKey) private var seasonalIcon = true
    @AppStorage(PersonalSettings.recapNotifyKey) private var recapNotify = true

    var body: some View {
        Section {
            Toggle("Guten-Morgen-Gruß", isOn: $greeting)
            Toggle("Auch als Mitteilung", isOn: $notify)
                .disabled(!greeting)
                .onChange(of: notify) { _, on in
                    guard on else { return }
                    Task { if !(await ScaleReminderNotifier.requestPermission()) { notify = false } }
                }
            Toggle("Wochenrückblick sonntags 19 Uhr als Mitteilung", isOn: $recapNotify)
                .onChange(of: recapNotify) { _, on in
                    Task {
                        if on, !(await ScaleReminderNotifier.requestPermission()) { recapNotify = false }
                        await WeeklyRecapNotifier.reschedule(enabled: recapNotify)
                    }
                }
            Toggle("Wetter im Gruß", isOn: $weather)
                .onChange(of: weather) { _, on in
                    if !on { WeatherService.forget() }
                }
        } header: {
            Text("Guten Morgen & Wochenrückblick")
        } footer: {
            Text("Den Wecker kann keine App erkennen. MUKI grüßt dich, sobald dein Tracker das Ende der Nacht an Apple Health meldet, sonst beim ersten Öffnen am Morgen. Fürs Wetter wird dein Ort auf ca. 10 km gerundet und an Open-Meteo geschickt (kostenlos, ohne Konto). Er bleibt sonst auf deinem iPhone.")
        }
        Section {
            Toggle("Jahreszeiten-Deko", isOn: $seasonalLook)
            Toggle("Weihnachtsmütze am App-Symbol", isOn: $seasonalIcon)
                .onChange(of: seasonalIcon) { _, _ in Task { await SeasonalAppIcon.apply() } }
        } header: {
            Text("Optik")
        } footer: {
            Text("Schnee im Winter, Blätter im Herbst, Blüten im Frühling – dezent und ohne Bewegung, wenn „Bewegung reduzieren“ an ist. Die Mütze trägt das Symbol vom ersten Advent bis 26. Dezember; iOS meldet den Wechsel kurz.")
        }
    }
}
