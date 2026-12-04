import SwiftUI
import WatchKit

@main
struct MUKIWatchApp: App {
    init() {
        WatchModel.shared.activate()
    }

    var body: some Scene {
        WindowGroup {
            WatchRootView()
        }
    }
}

/// Akzentfarbe wie in der App.
enum WatchTheme {
    static let accent = Color(red: 0x3D / 255, green: 0xD6 / 255, blue: 0x8C / 255)
    static let over = Color.orange
}

struct WatchRootView: View {
    @State private var model = WatchModel.shared

    var body: some View {
        if let payload = model.payload, payload.isToday {
            TabView {
                if let workout = payload.workout {
                    WorkoutPage(workout: workout, model: model)
                }
                BudgetPage(payload: payload)
                DrinksPage(payload: payload, model: model)
            }
            .tabViewStyle(.verticalPage)
        } else {
            VStack(spacing: 8) {
                Image(systemName: "iphone").font(.title2).foregroundStyle(WatchTheme.accent)
                Text("Öffne MUKI auf dem iPhone, dann erscheinen hier deine Werte.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
            }
            .padding()
        }
    }
}

// MARK: - Restbudget

struct BudgetPage: View {
    let payload: WatchPayload

    private var progress: Double {
        guard let target = payload.targetKcal, target > 0 else { return 0 }
        return min(payload.eatenKcal / target, 1)
    }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().stroke(WatchTheme.accent.opacity(0.2), lineWidth: 10)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke((payload.remainingKcal ?? 0) >= 0 ? WatchTheme.accent : WatchTheme.over, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text(payload.remainingKcal.map { "\(Int(abs($0).rounded()))" } ?? "–")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .monospacedDigit()
                    Text((payload.remainingKcal ?? 0) >= 0 ? "noch kcal" : "kcal gegönnt")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            .frame(width: 110, height: 110)
            if let target = payload.proteinTargetGrams {
                VStack(spacing: 2) {
                    Text("Eiweiß \(Int(payload.proteinGrams)) / \(Int(target)) g").font(.caption).monospacedDigit()
                    ProgressView(value: min(payload.proteinGrams / max(target, 1), 1)).tint(WatchTheme.accent)
                }
            }
        }
        .padding(.horizontal)
        .navigationTitle("Heute")
    }
}

// MARK: - Getränke

struct DrinksPage: View {
    let payload: WatchPayload
    let model: WatchModel

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                Text("\(payload.fluidLiters, format: .number.precision(.fractionLength(1))) l getrunken")
                    .font(.caption).foregroundStyle(.secondary)
                ForEach(payload.drinks) { drink in
                    Button { model.addDrink(drink) } label: {
                        HStack {
                            Image(systemName: drink.symbol).foregroundStyle(.blue)
                            Text(drink.name).lineLimit(1)
                            Spacer()
                            Text("\(drink.count)").monospacedDigit().fontWeight(.semibold)
                            Image(systemName: "plus.circle.fill").foregroundStyle(.blue)
                        }
                    }
                    .accessibilityLabel("\(drink.name): \(drink.count) heute, eins hinzufügen")
                }
            }
        }
        .navigationTitle("Getränke")
    }
}

// MARK: - Training

struct WorkoutPage: View {
    let workout: WatchPayload.Workout
    let model: WatchModel

    private var restEnd: Date? {
        workout.restEndsAt.map { Date(timeIntervalSince1970: $0) }.flatMap { $0 > .now ? $0 : nil }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text(workout.exercise).font(.headline).multilineTextAlignment(.center).lineLimit(2)
                Text("Satz \(workout.setNumber) von \(workout.setCount)").font(.caption).foregroundStyle(.secondary)
                Text(weightText)
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .monospacedDigit()
                if let restEnd {
                    HStack {
                        Image(systemName: "timer")
                        Text(timerInterval: Date.now...restEnd, countsDown: true).monospacedDigit()
                    }
                    .font(.title3)
                    .foregroundStyle(WatchTheme.accent)
                    .onAppear { scheduleHaptic(at: restEnd) }
                }
                Button {
                    model.completeSet()
                } label: {
                    Label("Satz erledigt", systemImage: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .tint(WatchTheme.accent)
                Text("\(workout.doneSets) von \(workout.totalSets) Sätzen")
                    .font(.caption2).foregroundStyle(.secondary)
            }
        }
        .navigationTitle(workout.name)
    }

    private var weightText: String {
        let weight = workout.weightKg.formatted(.number.precision(.fractionLength(0...1)))
        return workout.weightKg > 0 ? "\(weight) kg × \(workout.reps)" : "\(workout.reps) Wdh."
    }

    /// Kurzes Antippen am Handgelenk, wenn die Pause vorbei ist (solange die App sichtbar ist).
    private func scheduleHaptic(at date: Date) {
        let delay = date.timeIntervalSinceNow
        guard delay > 0 else { return }
        Task {
            try? await Task.sleep(for: .seconds(delay))
            WKInterfaceDevice.current().play(.notification)
        }
    }
}
