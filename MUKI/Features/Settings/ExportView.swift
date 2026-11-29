import MUKICore
import SwiftData
import SwiftUI

/// Datenexport als CSV (4 Dateien, für Excel/Numbers) oder JSON (eine Datei, maschinenlesbar).
struct ExportView: View {
    enum Range: Int, CaseIterable, Identifiable {
        case days30 = 30, days90 = 90, year = 365, all = 0
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .days30: String(localized: "30 Tage")
            case .days90: String(localized: "90 Tage")
            case .year: String(localized: "1 Jahr")
            case .all: String(localized: "Alles")
            }
        }
    }

    enum Format: String, CaseIterable, Identifiable {
        case csv, json
        var id: String { rawValue }
        var title: String { self == .csv ? "CSV" : "JSON" }
    }

    @Environment(\.modelContext) private var context
    @Environment(\.healthService) private var health
    @State private var range: Range = .days90
    @State private var format: Format = .csv
    @State private var files: [URL] = []
    @State private var working = false
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                Picker("Zeitraum", selection: $range) {
                    ForEach(Range.allCases) { Text($0.title).tag($0) }
                }
                Picker("Format", selection: $format) {
                    ForEach(Format.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            } footer: {
                Text(format == .csv
                    ? "4 Dateien (Essen, Körper, Training, Supplements) mit Semikolon und Dezimalkomma – öffnen sich direkt in Numbers oder Excel."
                    : "Eine Datei mit allen Daten, z. B. als Sicherung oder für eigene Auswertungen.")
            }
            Section {
                Button(action: build) {
                    HStack {
                        Label("Export erstellen", systemImage: "square.and.arrow.down")
                        if working { Spacer(); ProgressView() }
                    }
                }
                .disabled(working)
                if !files.isEmpty {
                    ShareLink(items: files) {
                        Label("Teilen oder sichern (\(files.count) \(files.count == 1 ? "Datei" : "Dateien"))", systemImage: "square.and.arrow.up")
                    }
                }
                if let errorMessage {
                    Text(errorMessage).font(.footnote).foregroundStyle(.secondary)
                }
            } footer: {
                Text("Die Dateien entstehen nur auf deinem iPhone. Wohin sie gehen, entscheidest du beim Teilen.")
            }
        }
        .navigationTitle("Datenexport")
        .onChange(of: range) { _, _ in files = [] }
        .onChange(of: format) { _, _ in files = [] }
    }

    private func build() {
        working = true
        errorMessage = nil
        files = []
        Task {
            defer { working = false }
            do {
                files = try await ExportBuilder(context: context, health: health).build(days: range.rawValue, format: format)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// Sammelt die Daten und schreibt die Dateien in einen temporären Ordner.
@MainActor
struct ExportBuilder {
    let context: ModelContext
    let health: any HealthService
    var calendar: Calendar = .current

    func build(days: Int, format: ExportView.Format, now: Date = .now) async throws -> [URL] {
        let start: Date = days > 0
            ? DayKey(now, calendar: calendar).adding(days: -days, calendar: calendar).startDate(in: calendar)
            : .distantPast

        let food = foodRows(from: start)
        let sets = setRows(from: start)
        let supplements = supplementRows(from: start)
        let body = try await bodyRows(from: days > 0 ? start : now.addingTimeInterval(-10 * 365 * 86_400), to: now)

        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("MUKI-Export-\(DayKey(now, calendar: calendar).description)", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        switch format {
        case .csv:
            let outputs: [(String, String)] = [
                ("MUKI-Essen.csv", DataExport.foodCSV(food)),
                ("MUKI-Koerper.csv", DataExport.bodyCSV(body)),
                ("MUKI-Training.csv", DataExport.setsCSV(sets)),
                ("MUKI-Supplements.csv", DataExport.supplementsCSV(supplements)),
            ]
            return try outputs.map { name, content in
                let url = folder.appendingPathComponent(name)
                try Data(content.utf8).write(to: url, options: .atomic)
                return url
            }
        case .json:
            let url = folder.appendingPathComponent("MUKI-Export.json")
            let bundle = DataExport.Bundle(exportedAt: now, food: food, body: body, sets: sets, supplements: supplements)
            try DataExport.json(bundle).write(to: url, options: .atomic)
            return [url]
        }
    }

    private func foodRows(from start: Date) -> [DataExport.FoodRow] {
        let descriptor = FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.date >= start }, sortBy: [SortDescriptor(\.date)])
        return ((try? context.fetch(descriptor)) ?? []).map { entry in
            DataExport.FoodRow(
                date: entry.date, meal: entry.meal.displayName, name: entry.name, brand: entry.brand,
                grams: entry.grams, nutrients: entry.nutrients, source: entry.source.rawValue
            )
        }
    }

    private func setRows(from start: Date) -> [DataExport.SetRow] {
        let descriptor = FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.startedAt >= start }, sortBy: [SortDescriptor(\.startedAt)])
        let sessions = (try? context.fetch(descriptor)) ?? []
        return sessions.filter { !$0.isRunning }.flatMap { session in
            session.sortedSets.filter(\.isCompleted).map { set in
                DataExport.SetRow(
                    date: set.completedAt ?? session.startedAt, workout: session.planName, exercise: set.exerciseName,
                    machine: set.machine?.displayName, setNumber: set.setIndex + 1,
                    weightKg: set.weightKg, reps: set.reps, reserve: set.rir
                )
            }
        }
    }

    private func supplementRows(from start: Date) -> [DataExport.SupplementRow] {
        let descriptor = FetchDescriptor<SupplementIntake>(predicate: #Predicate { $0.date >= start }, sortBy: [SortDescriptor(\.date)])
        return ((try? context.fetch(descriptor)) ?? []).map { intake in
            DataExport.SupplementRow(
                date: intake.date, name: intake.supplement?.name ?? String(localized: "Gelöscht"),
                brand: intake.supplement?.brand, servings: intake.servings
            )
        }
    }

    private func bodyRows(from start: Date, to end: Date) async throws -> [DataExport.BodyRow] {
        async let weights = health.bodyMeasurements(.bodyMass, from: start, to: end)
        async let fat = health.bodyMeasurements(.bodyFatFraction, from: start, to: end)
        let (weightSamples, fatSamples) = try await (weights, fat)
        let dailyWeights = TrendCalculator.firstMeasurementPerDay(weightSamples, calendar: calendar)
        let dailyFat = TrendCalculator.firstMeasurementPerDay(fatSamples, calendar: calendar)
        return TrendCalculator.exponentialTrend(daily: dailyWeights, calendar: calendar).map { point in
            DataExport.BodyRow(
                day: point.day, weightKg: point.measured, weightTrendKg: point.trend,
                bodyFatPercent: dailyFat[point.day].map { $0 * 100 }
            )
        }
    }
}

#Preview {
    NavigationStack { ExportView() }
        .modelContainer(PreviewData.container)
}
