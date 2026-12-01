import ActivityKit
import AVFoundation
import CoreLocation
import MapKit
import MUKICore
import SwiftData
import SwiftUI

// MARK: - Anzeige

extension CardioActivity {
    var title: String {
        switch self {
        case .running: String(localized: "Laufen")
        case .walking: String(localized: "Gehen")
        case .cycling: String(localized: "Radfahren")
        case .hiking: String(localized: "Wandern")
        case .crossTrainer: String(localized: "Crosstrainer")
        case .treadmill: String(localized: "Laufband")
        case .rowing: String(localized: "Rudern")
        case .indoorCycling: String(localized: "Ergometer")
        case .swimming: String(localized: "Schwimmen")
        case .other: String(localized: "Sonstiges")
        }
    }

    var systemImage: String {
        switch self {
        case .running: "figure.run"
        case .walking: "figure.walk"
        case .cycling: "figure.outdoor.cycle"
        case .hiking: "figure.hiking"
        case .crossTrainer: "figure.elliptical"
        case .treadmill: "figure.run.treadmill"
        case .rowing: "figure.rower"
        case .indoorCycling: "figure.indoor.cycle"
        case .swimming: "figure.pool.swim"
        case .other: "figure.mixed.cardio"
        }
    }

    /// Bei Radfahren ist km/h üblicher als min/km.
    var showsSpeed: Bool { self == .cycling }
}

extension CardioIntensity {
    var title: String {
        switch self {
        case .light: String(localized: "Locker")
        case .moderate: String(localized: "Mittel")
        case .vigorous: String(localized: "Intensiv")
        }
    }
}

enum CardioFormat {
    static func time(_ seconds: TimeInterval) -> String {
        Duration.seconds(Int(seconds)).formatted(.time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond))
    }

    static func distance(_ meters: Double) -> String {
        "\(Fmt.number(meters / 1000, decimals: 2)) km"
    }

    static func pace(_ secondsPerKm: TimeInterval?) -> String {
        guard let secondsPerKm, secondsPerKm.isFinite, secondsPerKm < 3600 else { return "–" }
        return "\(Duration.seconds(Int(secondsPerKm)).formatted(.time(pattern: .minuteSecond))) /km"
    }

    static func speed(_ kmh: Double?) -> String {
        guard let kmh else { return "–" }
        return "\(Fmt.number(kmh, decimals: 1)) km/h"
    }
}

// MARK: - Aufzeichnung

/// Zeichnet eine Einheit auf – Zeit mit Pausen und auf Wunsch die GPS-Strecke (auch bei gesperrtem iPhone).
@MainActor
@Observable
final class CardioRecorder {
    static let shared = CardioRecorder()

    enum GPSStatus { case off, searching, good, denied }

    private(set) var session: CardioSession?
    private(set) var clock: ActivityClock?
    private(set) var segments: [[RoutePoint]] = []
    private(set) var distance: Double = 0
    private(set) var gpsStatus: GPSStatus = .off
    private(set) var lastCoordinate: CLLocationCoordinate2D?

    private var updatesTask: Task<Void, Never>?
    private var serviceSession: CLServiceSession?
    private var backgroundSession: CLBackgroundActivitySession?
    private var hasLiveActivity = false
    private var lastActivityUpdate: Date = .distantPast
    private let announcer = DistanceAnnouncer()
    private var announces = false

    static let announceKey = "cardio.announce"

    var isRecording: Bool { session != nil }
    /// Von Siri gestartet: Live-Ansicht beim Öffnen zeigen.
    var requestsLiveView = false
    var isPaused: Bool { clock?.isPaused ?? false }

    func movingTime(at date: Date) -> TimeInterval { clock?.movingTime(at: date) ?? 0 }

    func start(activity: CardioActivity, intensity: CardioIntensity, route: Bool, context: ModelContext) {
        guard session == nil else { return }
        let new = CardioSession(activity: activity, intensity: intensity, usesRoute: route && activity.supportsRoute)
        context.insert(new)
        try? context.save()
        session = new
        clock = ActivityClock(startedAt: new.startedAt)
        segments = [[]]
        distance = 0
        announces = new.usesRoute && UserDefaults.standard.bool(forKey: Self.announceKey)
        if new.usesRoute { startLocation(activity) }
        startLiveActivity(new)
    }

    /// Nach einem Neustart der App: laufende Einheit wieder aufnehmen (Pausen davor gehen verloren).
    func resume(_ running: CardioSession) {
        guard session == nil else { return }
        session = running
        clock = ActivityClock(startedAt: running.startedAt)
        segments = running.route.isEmpty ? [[]] : running.route + [[]]
        distance = RouteMath.totalDistance(segments)
        announces = running.usesRoute && UserDefaults.standard.bool(forKey: Self.announceKey)
        if running.usesRoute { startLocation(running.activity) }
        startLiveActivity(running)
    }

    func pause() {
        clock?.pause(at: .now)
        updateLiveActivity(force: true)
    }

    func resume() {
        clock?.resume(at: .now)
        // Neuer Abschnitt: Die Strecke während der Pause wird nicht mitgezählt.
        segments.append([])
        updateLiveActivity(force: true)
    }

    /// Beendet und speichert. kcal: MET-Schätzung (der Tracker-Wert kommt später über die Verknüpfung).
    func finish(weightKg: Double?, context: ModelContext) -> CardioSession? {
        guard let session, let clock else { return nil }
        let end = Date.now
        let moving = clock.movingTime(at: end)
        let cleaned = segments.filter { !$0.isEmpty }
        session.endedAt = end
        session.movingSeconds = moving
        session.distanceMeters = distance
        session.elevationGainMeters = RouteMath.elevationGain(cleaned)
        session.route = cleaned
        let speed = session.usesRoute ? RouteMath.speedKmh(distanceMeters: distance, movingTime: moving) : nil
        let met = CardioEnergy.met(activity: session.activity, speedKmh: speed, intensity: session.intensity)
        session.estimatedKcal = CardioEnergy.kcal(met: met, weightKg: weightKg ?? 75, duration: moving)
        try? context.save()
        stopLocation()
        endLiveActivity()
        reset()
        return session
    }

    func discard(context: ModelContext) {
        if let session { context.delete(session) }
        try? context.save()
        stopLocation()
        endLiveActivity()
        reset()
    }

    private func reset() {
        session = nil
        clock = nil
        segments = []
        distance = 0
        lastCoordinate = nil
    }

    private func startLocation(_ activity: CardioActivity) {
        gpsStatus = .searching
        serviceSession = CLServiceSession(authorization: .whenInUse)
        backgroundSession = CLBackgroundActivitySession()
        updatesTask = Task { [weak self] in
            do {
                for try await update in CLLocationUpdate.liveUpdates(.fitness) {
                    guard let self else { return }
                    self.handle(update, activity: activity)
                }
            } catch {}
        }
    }

    private func handle(_ update: CLLocationUpdate, activity: CardioActivity) {
        if update.authorizationDenied || update.authorizationDeniedGlobally || update.authorizationRestricted {
            gpsStatus = .denied
            return
        }
        guard let location = update.location else { return }
        lastCoordinate = location.coordinate
        let point = RoutePoint(
            latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
            altitude: location.verticalAccuracy >= 0 ? location.altitude : nil,
            time: location.timestamp, horizontalAccuracy: location.horizontalAccuracy
        )
        gpsStatus = location.horizontalAccuracy >= 0 && location.horizontalAccuracy <= RouteMath.maxAccuracy ? .good : .searching
        guard !isPaused, !segments.isEmpty else { return }
        let previous = segments[segments.count - 1].last
        guard RouteMath.accept(point, after: previous, activity: activity) else { return }
        let before = distance
        if let previous { distance += RouteMath.distance(previous, point) }
        segments[segments.count - 1].append(point)
        if announces, let mark = DistanceAnnouncement.crossedMark(previous: before, current: distance, every: DistanceAnnouncement.interval(for: activity)) {
            announcer.announce(kilometers: mark, movingTime: movingTime(at: .now), distance: distance, activity: activity)
        }
        updateLiveActivity(force: false)
        // Zwischenspeichern, damit bei einem Absturz nichts verloren geht (etwa jede Minute).
        if segments.joined().count % 60 == 0 { session?.route = segments.filter { !$0.isEmpty } }
    }

    // MARK: Live Activity

    private func contentState(at date: Date = .now) -> CardioActivityAttributes.ContentState {
        let moving = movingTime(at: date)
        return CardioActivityAttributes.ContentState(
            timerStart: date.addingTimeInterval(-moving),
            pausedMovingSeconds: isPaused ? moving : nil,
            distanceMeters: distance,
            paceSecondsPerKm: RouteMath.pace(distanceMeters: distance, movingTime: moving),
            speedKmh: RouteMath.speedKmh(distanceMeters: distance, movingTime: moving)
        )
    }

    // Wie beim Pausen-Timer: Activities immer innerhalb des Tasks holen (Activity ist nicht Sendable).
    private func startLiveActivity(_ session: CardioSession) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled, !hasLiveActivity else { return }
        hasLiveActivity = true
        let attributes = CardioActivityAttributes(
            title: session.activity.title, systemImage: session.activity.systemImage,
            usesRoute: session.usesRoute, showsSpeed: session.activity.showsSpeed
        )
        let content = ActivityContent(state: contentState(), staleDate: nil)
        lastActivityUpdate = .now
        Task {
            // Es gibt immer nur eine Ausdauer-Activity.
            for old in Activity<CardioActivityAttributes>.activities {
                await old.end(nil, dismissalPolicy: .immediate)
            }
            _ = try? Activity.request(attributes: attributes, content: content)
        }
    }

    /// Höchstens alle 10 Sekunden (die Uhr läuft im System selbst weiter).
    private func updateLiveActivity(force: Bool) {
        guard hasLiveActivity, force || Date.now.timeIntervalSince(lastActivityUpdate) >= 10 else { return }
        lastActivityUpdate = .now
        let state = contentState()
        Task {
            for activity in Activity<CardioActivityAttributes>.activities {
                await activity.update(ActivityContent(state: state, staleDate: nil))
            }
        }
    }

    private func endLiveActivity() {
        guard hasLiveActivity else { return }
        hasLiveActivity = false
        let state = contentState()
        Task {
            for activity in Activity<CardioActivityAttributes>.activities {
                await activity.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: .after(.now.addingTimeInterval(15 * 60)))
            }
        }
    }

    private func stopLocation() {
        updatesTask?.cancel()
        updatesTask = nil
        backgroundSession?.invalidate()
        backgroundSession = nil
        serviceSession?.invalidate()
        serviceSession = nil
        gpsStatus = .off
    }
}

/// Sprachansage über die laufende Musik (wird kurz leiser).
@MainActor
final class DistanceAnnouncer {
    private let synthesizer = AVSpeechSynthesizer()

    func announce(kilometers: Int, movingTime: TimeInterval, distance: Double, activity: CardioActivity) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        try? session.setActive(true)
        // Als Text eingesetzt, damit der Schlüssel im String-Katalog eindeutig „%@“ ist.
        let km = String(kilometers), minutes = String(Int(movingTime) / 60), seconds = String(Int(movingTime) % 60)
        var text = String(localized: "\(km) Kilometer, \(minutes) Minuten \(seconds).")
        if activity.showsSpeed, let speed = RouteMath.speedKmh(distanceMeters: distance, movingTime: movingTime) {
            text += " " + String(localized: "Schnitt \(Fmt.number(speed, decimals: 1)) Kilometer pro Stunde.")
        } else if let pace = RouteMath.pace(distanceMeters: distance, movingTime: movingTime) {
            let paceMinutes = String(Int(pace) / 60), paceSeconds = String(Int(pace) % 60)
            text += " " + String(localized: "Pace \(paceMinutes) Minuten \(paceSeconds).")
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: Locale.current.identifier.replacingOccurrences(of: "_", with: "-"))
            ?? AVSpeechSynthesisVoice(language: Locale.current.language.languageCode?.identifier)
        synthesizer.speak(utterance)
    }
}

// MARK: - Start

struct CardioStartSheet: View {
    var onStarted: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @AppStorage("cardio.lastActivity") private var lastActivity = CardioActivity.running.rawValue
    @AppStorage("cardio.route") private var withRoute = true
    @AppStorage(CardioRecorder.announceKey) private var announce = false
    @State private var activity: CardioActivity = .running
    @State private var intensity: CardioIntensity = .moderate

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 10)], spacing: 10) {
                        ForEach(CardioActivity.allCases) { option in
                            Button { activity = option } label: {
                                VStack(spacing: 6) {
                                    Image(systemName: option.systemImage).font(.title2)
                                    Text(option.title).font(.caption).lineLimit(1).minimumScaleFactor(0.8)
                                }
                                .frame(maxWidth: .infinity, minHeight: 64)
                                .background(activity == option ? Theme.accent.opacity(0.18) : Color.secondary.opacity(0.08), in: .rect(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(activity == option ? Theme.accent : .clear, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(activity == option ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Was machst du?")
                }
                if activity.supportsRoute {
                    Section {
                        Toggle("Strecke aufzeichnen (GPS)", isOn: $withRoute)
                        if withRoute {
                            Toggle(activity == .cycling ? "Ansage alle 5 km" : "Ansage jeden Kilometer", isOn: $announce)
                        }
                    } footer: {
                        Text("Mit Karte, Strecke und Tempo. Die Strecke bleibt auf deinem iPhone (und in Apple Health, wenn MUKI das Training dort speichert).")
                    }
                }
                if !activity.supportsRoute || !withRoute {
                    Section {
                        Picker("Wie anstrengend?", selection: $intensity) {
                            ForEach(CardioIntensity.allCases, id: \.self) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    } footer: {
                        Text("Nur für die Kalorien-Schätzung, falls dein Tracker das Training nicht aufzeichnet.")
                    }
                }
            }
            .navigationTitle("Aktivität starten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    lastActivity = activity.rawValue
                    CardioRecorder.shared.start(activity: activity, intensity: intensity, route: withRoute, context: context)
                    dismiss()
                    onStarted()
                } label: {
                    Label("Los", systemImage: "play.fill").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding()
                .background(.bar)
            }
            .onAppear { activity = CardioActivity(rawValue: lastActivity) ?? .running }
            .sensoryFeedback(.selection, trigger: activity)
        }
    }
}

// MARK: - Live

struct CardioLiveView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.healthService) private var health
    @State private var recorder = CardioRecorder.shared
    @State private var confirmsEnd = false
    @State private var finished: CardioSession?
    @State private var camera: MapCameraPosition = .userLocation(fallback: .automatic)

    var body: some View {
        NavigationStack {
            Group {
                if let session = recorder.session {
                    live(session)
                } else if let finished {
                    CardioDetailView(session: finished)
                } else {
                    ContentUnavailableView("Keine Aktivität läuft", systemImage: "figure.run")
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly)
                }
            }
        }
    }

    private func live(_ session: CardioSession) -> some View {
        VStack(spacing: 0) {
            if session.usesRoute {
                CardioLiveMap(lines: CardioRouteLines.lines(recorder.segments), camera: $camera)
                .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll))
                .frame(maxHeight: .infinity)
                .overlay(alignment: .topLeading) { gpsBadge.padding(10) }
            } else {
                Image(systemName: session.activity.systemImage)
                    .font(.system(size: 90))
                    .foregroundStyle(Theme.accent.gradient)
                    .symbolEffect(.pulse, isActive: !recorder.isPaused)
                    .frame(maxHeight: .infinity)
            }
            stats(session)
        }
        .navigationTitle(session.activity.title)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Aktivität beenden?", isPresented: $confirmsEnd, titleVisibility: .visible) {
            Button("Speichern") { Task { await finish() } }
            Button("Verwerfen", role: .destructive) {
                recorder.discard(context: context)
                dismiss()
            }
        }
    }

    private func stats(_ session: CardioSession) -> some View {
        VStack(spacing: 16) {
            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                liveNumbers(session, moving: recorder.movingTime(at: timeline.date))
            }
            controls
        }
        .padding()
        .background(.bar)
    }

    private func liveNumbers(_ session: CardioSession, moving: TimeInterval) -> some View {
        let time = CardioFormat.time(moving)
        let distance = CardioFormat.distance(recorder.distance)
        let showsSpeed = session.activity.showsSpeed
        let tempoTitle = showsSpeed ? String(localized: "Ø Tempo") : String(localized: "Ø Pace")
        let tempo = showsSpeed
            ? CardioFormat.speed(RouteMath.speedKmh(distanceMeters: recorder.distance, movingTime: moving))
            : CardioFormat.pace(RouteMath.pace(distanceMeters: recorder.distance, movingTime: moving))
        return VStack(spacing: 16) {
            Text(time)
                .font(.system(size: 56, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .accessibilityLabel(String(localized: "Zeit \(time)"))
            if session.usesRoute {
                HStack {
                    metric(String(localized: "Strecke"), distance)
                    Divider().frame(height: 36)
                    metric(tempoTitle, tempo)
                }
            }
        }
    }

    private var controls: some View {
        let paused = recorder.isPaused
        let pauseTitle = paused ? String(localized: "Weiter") : String(localized: "Pause")
        let pauseIcon = paused ? "play.fill" : "pause.fill"
        return HStack(spacing: 14) {
            Button {
                if recorder.isPaused { recorder.resume() } else { recorder.pause() }
            } label: {
                Label(pauseTitle, systemImage: pauseIcon)
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            .buttonStyle(.bordered)
            Button {
                confirmsEnd = true
            } label: {
                Label(String(localized: "Beenden"), systemImage: "stop.fill")
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.over)
        }
        .controlSize(.large)
        .font(.headline)
        .sensoryFeedback(.impact, trigger: paused)
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title2.weight(.semibold)).monospacedDigit()
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var gpsBadge: some View {
        switch recorder.gpsStatus {
        case .searching:
            Label("GPS sucht …", systemImage: "location.magnifyingglass").badgeStyle()
        case .denied:
            Label("Standort nicht erlaubt – nur Zeit wird gemessen", systemImage: "location.slash").badgeStyle()
        case .good, .off:
            EmptyView()
        }
    }

    private func finish() async {
        let weights = (try? await health.bodyMeasurements(.bodyMass, from: .now.addingTimeInterval(-90 * 86_400), to: .now)) ?? []
        finished = recorder.finish(weightKg: weights.last?.value, context: context)
        if let finished { await CardioHealthSync(context: context, health: health).process(finished) }
    }
}

private extension View {
    func badgeStyle() -> some View {
        font(.caption.weight(.medium))
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(.regularMaterial, in: .capsule)
    }
}

// MARK: - Detail

struct CardioDetailView: View {
    let session: CardioSession
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var confirmsDelete = false
    @State private var explanation: Explanation?

    private var coordinates: [[CLLocationCoordinate2D]] {
        CardioRouteLines.lines(session.route)
    }

    var body: some View {
        List {
            if !coordinates.joined().isEmpty {
                Section {
                    CardioRouteMap(lines: coordinates)
                    .frame(height: 260)
                    .listRowInsets(EdgeInsets())
                }
            }
            Section {
                LabeledContent("Zeit", value: CardioFormat.time(session.movingSeconds))
                if session.distanceMeters > 0 {
                    LabeledContent("Strecke", value: CardioFormat.distance(session.distanceMeters))
                    if session.activity.showsSpeed {
                        LabeledContent("Ø Tempo", value: CardioFormat.speed(RouteMath.speedKmh(distanceMeters: session.distanceMeters, movingTime: session.movingSeconds)))
                    } else {
                        LabeledContent("Ø Pace", value: CardioFormat.pace(RouteMath.pace(distanceMeters: session.distanceMeters, movingTime: session.movingSeconds)))
                    }
                }
                if session.elevationGainMeters >= 5 {
                    LabeledContent("Höhenmeter", value: "\(Fmt.number(session.elevationGainMeters)) m")
                }
                Button { explanation = energyExplanation } label: {
                    LabeledContent("Energie", value: Fmt.kcal(session.kcal))
                }
                .buttonStyle(.plain)
                if let heartRate = session.linkedAverageHeartRate {
                    LabeledContent("Ø Puls", value: "\(Fmt.number(heartRate)) bpm")
                }
            } header: {
                Text(session.startedAt.formatted(.dateTime.weekday(.wide).day().month().hour().minute().locale(Fmt.locale)))
            }
            Section {
                Label(healthStatus, systemImage: session.isHandledInHealth ? "heart.text.square.fill" : "clock")
                    .foregroundStyle(session.isHandledInHealth ? Theme.accent : .secondary)
            } footer: {
                Text("Läuft dein Tracker mit, verknüpft MUKI dessen Training (Kalorien, Puls). Sonst speichert MUKI die Einheit 2 Stunden nach dem Ende in Apple Health – mit Strecke, aber ohne Kalorien, damit nichts doppelt zählt.")
            }
            Section {
                Button("Aktivität löschen", role: .destructive) { confirmsDelete = true }
            }
        }
        .navigationTitle(session.activity.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $explanation) { ExplanationSheet(explanation: $0) }
        .confirmationDialog("Aktivität löschen?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Löschen", role: .destructive) {
                context.delete(session)
                try? context.save()
                dismiss()
            }
        } message: {
            Text("Ein schon in Apple Health gespeichertes Training bleibt dort.")
        }
    }

    private var healthStatus: String {
        if let source = session.linkedSourceName { return String(localized: "Verknüpft mit \(source)") }
        if session.exportedHKWorkoutUUID != nil { return String(localized: "In Apple Health gespeichert") }
        if !AppSettings.writeCardioWorkouts { return String(localized: "Nicht in Apple Health (Einstellung aus)") }
        return String(localized: "Wartet auf Tracker-Daten")
    }

    private var energyExplanation: Explanation {
        if let linked = session.linkedKcal {
            return Explanation(
                title: String(localized: "Energie"),
                summary: String(localized: "Vom Tracker gemessen (\(session.linkedSourceName ?? "")): \(Fmt.kcal(linked)) aktiv.")
            )
        }
        return Explanation(
            title: String(localized: "Energie (Schätzung)"),
            summary: String(localized: "Geschätzt aus Aktivität, Tempo bzw. Intensität, Dauer und deinem Gewicht. Zeichnet dein Tracker die Einheit auf, ersetzt MUKI die Schätzung durch seinen Wert."),
            formula: String(localized: "kcal ≈ MET × Körpergewicht (kg) × Stunden"),
            notes: [String(localized: "Die Tagesbilanz ändert sich dadurch nicht – dein Verbrauch kommt weiter aus Apple Health.")],
            source: "Compendium of Physical Activities (Ainsworth et al. 2011; Herrmann et al. 2024)"
        )
    }
}

/// Zeile im Training-Verlauf.
struct CardioRow: View {
    let session: CardioSession

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: session.activity.systemImage)
                .font(.title3)
                .foregroundStyle(Theme.accent)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.activity.title).font(.headline)
                Text(session.startedAt.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Fmt.locale)))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(session.distanceMeters > 0 ? CardioFormat.distance(session.distanceMeters) : CardioFormat.time(session.movingSeconds))
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                Text(Fmt.kcal(session.kcal)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Apple Health

/// Verknüpft mit dem Tracker-Workout oder speichert nach 2 Stunden selbst (mit Strecke, ohne Kalorien).
/// Läuft auf dem Main Actor, weil `ModelContext` nicht Sendable ist (wie `WorkoutHealthSync`).
@MainActor
struct CardioHealthSync {
    let context: ModelContext
    let health: any HealthService

    func processFinished(now: Date = .now) async {
        // Bewusst ohne #Predicate: alle holen und in Swift filtern (eindeutige Typen, wenige Einträge).
        let all: [CardioSession] = (try? context.fetch(FetchDescriptor<CardioSession>())) ?? []
        let open = all.filter { session in
            session.endedAt != nil && !session.isHandledInHealth
                && now.timeIntervalSince(session.startedAt) < WorkoutHealthSync.lookback
        }
        for session in open { await process(session, now: now) }
    }

    func process(_ session: CardioSession, now: Date = .now) async {
        guard let end = session.endedAt else { return }
        let start = session.startedAt
        let candidates = (try? await health.workouts(
            from: start.addingTimeInterval(-WorkoutHealthSync.searchMargin), to: end.addingTimeInterval(WorkoutHealthSync.searchMargin)
        )) ?? []
        let decision = StrengthWorkoutExport.decide(
            enabled: AppSettings.writeCardioWorkouts, alreadyHandled: session.isHandledInHealth,
            logStart: start, logEnd: end, now: now, candidates: candidates,
            preferredSource: AppSettings.tracker.sourceKeyword
        )
        switch decision {
        case .link(let workout):
            session.linkedHKWorkoutUUID = workout.id
            session.linkedKcal = workout.activeKcal
            session.linkedAverageHeartRate = workout.averageHeartRate
            session.linkedSourceName = workout.sourceName
            try? context.save()
        case .export:
            let sample = CardioWorkoutSample(
                sessionID: session.id, activity: session.activity, start: start, end: end,
                distanceMeters: session.distanceMeters, route: session.route
            )
            if let uuid = try? await health.saveCardioWorkout(sample) {
                session.exportedHKWorkoutUUID = uuid
                try? context.save()
            }
        case .wait, .nothing:
            break
        }
    }
}

// MARK: - Karten (einfach gehalten, damit der Compiler schnell bleibt)

enum CardioRouteLines {
    /// Abschnitte mit mindestens 2 Punkten als Koordinaten.
    static func lines(_ segments: [[RoutePoint]]) -> [[CLLocationCoordinate2D]] {
        segments.filter { $0.count > 1 }.map { segment in
            segment.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
        }
    }
}

private struct CardioLiveMap: View {
    let lines: [[CLLocationCoordinate2D]]
    @Binding var camera: MapCameraPosition

    var body: some View {
        Map(position: $camera) {
            UserAnnotation()
            ForEach(lines.indices, id: \.self) { index in
                MapPolyline(coordinates: lines[index])
                    .stroke(Theme.accent, lineWidth: 5)
            }
        }
    }
}

private struct CardioRouteMap: View {
    let lines: [[CLLocationCoordinate2D]]

    private var start: CLLocationCoordinate2D? { lines.first?.first }
    private var end: CLLocationCoordinate2D? { lines.last?.last }

    var body: some View {
        Map(initialPosition: .automatic, interactionModes: [.zoom, .pan]) {
            ForEach(lines.indices, id: \.self) { index in
                MapPolyline(coordinates: lines[index])
                    .stroke(Theme.accent, lineWidth: 4)
            }
            if let start {
                Annotation("Start", coordinate: start) { RouteDot(color: .green) }
            }
            if let end {
                Annotation("Ziel", coordinate: end) { RouteDot(color: .red) }
            }
        }
    }
}

private struct RouteDot: View {
    let color: Color

    var body: some View {
        Circle().fill(color).frame(width: 12, height: 12)
    }
}
