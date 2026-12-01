import CoreLocation
import Foundation
import HealthKit
import MUKICore

/// Echte HealthKit-Anbindung. Apple Health ist die einzige Quelle für Geräte-Daten
/// (Polar Loop 2 über Polar Flow, Withings-Waage über die Withings-App).
final class HealthKitService: HealthService, @unchecked Sendable {
    // @unchecked: HKHealthStore ist thread-sicher; weitere Zustände gibt es nicht.
    private let store = HKHealthStore()

    private static var readTypes: Set<HKObjectType> {[
        HKQuantityType(.activeEnergyBurned),
        HKQuantityType(.basalEnergyBurned),
        HKQuantityType(.stepCount),
        HKQuantityType(.bodyMass),
        HKQuantityType(.bodyFatPercentage),
        HKQuantityType(.leanBodyMass),
        HKQuantityType(.heartRate),
        HKQuantityType(.restingHeartRate),
        HKQuantityType(.heartRateVariabilitySDNN),
        HKQuantityType(.walkingHeartRateAverage),
        HKQuantityType(.vo2Max),
        HKQuantityType(.heartRateRecoveryOneMinute),
        HKQuantityType(.bloodPressureSystolic),
        HKQuantityType(.bloodPressureDiastolic),
        HKQuantityType(.oxygenSaturation),
        HKQuantityType(.respiratoryRate),
        HKCategoryType(.irregularHeartRhythmEvent),
        HKCategoryType(.sleepAnalysis),
        HKObjectType.workoutType(),
    ]}
    /// Schreiben: Ernährung (pro Eintrag) und optional Krafttraining.
    private static var dietaryTypes: [HKQuantityType] {[
        HKQuantityType(.dietaryEnergyConsumed),
        HKQuantityType(.dietaryProtein),
        HKQuantityType(.dietaryCarbohydrates),
        HKQuantityType(.dietaryFatTotal),
    ]}
    private static var shareTypes: Set<HKSampleType> {
        var types = Set<HKSampleType>()
        for type in dietaryTypes { types.insert(type) }
        types.insert(HKObjectType.workoutType())
        types.insert(HKSeriesType.workoutRoute())
        types.insert(HKQuantityType(.distanceWalkingRunning))
        types.insert(HKQuantityType(.distanceCycling))
        return types
    }
    /// Eigener Metadaten-Schlüssel für die Mahlzeit (Frühstück, Mittag …).
    static let mealTypeMetadataKey = "MUKIMealType"
    static let entryIDMetadataKey = "MUKIEntryID"

    private static var observedTypes: [HKSampleType] {[
        HKQuantityType(.activeEnergyBurned),
        HKQuantityType(.basalEnergyBurned),
        HKQuantityType(.stepCount),
        HKQuantityType(.bodyMass),
        HKQuantityType(.bodyFatPercentage),
        HKQuantityType(.leanBodyMass),
        HKCategoryType(.sleepAnalysis),
        HKObjectType.workoutType(),
    ]}

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAuthorization() async throws {
        guard isAvailable else { throw HealthServiceError.notAvailable }
        try await store.requestAuthorization(toShare: Self.shareTypes, read: Self.readTypes)
        await enableBackgroundDelivery()
    }

    func dailyEnergy(from: DayKey, to: DayKey, calendar: Calendar) async throws -> [DailyEnergy] {
        async let basal = dailySums(.basalEnergyBurned, unit: .kilocalorie(), from: from, to: to, calendar: calendar)
        async let active = dailySums(.activeEnergyBurned, unit: .kilocalorie(), from: from, to: to, calendar: calendar)
        let (basalByDay, activeByDay) = try await (basal, active)

        let days = Set(basalByDay.keys).union(activeByDay.keys).sorted()
        return days.map { day in
            DailyEnergy(day: day, basalKcal: basalByDay[day] ?? 0, activeKcal: activeByDay[day] ?? 0)
        }
    }

    func dailySteps(from: DayKey, to: DayKey, calendar: Calendar) async throws -> [DayKey: Double] {
        try await dailySums(.stepCount, unit: .count(), from: from, to: to, calendar: calendar)
    }

    func bodyMeasurements(_ metric: BodyMetric, from: Date, to: Date) async throws -> [MeasuredValue] {
        let (identifier, unit): (HKQuantityTypeIdentifier, HKUnit) = switch metric {
        case .bodyMass: (.bodyMass, .gramUnit(with: .kilo))
        case .bodyFatFraction: (.bodyFatPercentage, .percent())   // HealthKit liefert 0…1
        case .leanBodyMass: (.leanBodyMass, .gramUnit(with: .kilo))
        }
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(identifier), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        let samples = try await descriptor.result(for: store)
        return samples.map { MeasuredValue(date: $0.startDate, value: $0.quantity.doubleValue(for: unit)) }
    }

    func heartSummary(today: DayKey, days: Int, calendar: Calendar) async throws -> HeartSummary {
        let start = today.adding(days: -days, calendar: calendar).startDate(in: calendar)
        let end = today.endDate(in: calendar)
        async let resting = dailyAverages(.restingHeartRate, unit: Self.beatsPerMinute, from: start, to: end, calendar: calendar)
        async let hrv = dailyAverages(.heartRateVariabilitySDNN, unit: .secondUnit(with: .milli), from: start, to: end, calendar: calendar)
        async let todaySamples = quantitySamples(.heartRate, unit: Self.beatsPerMinute, from: today.startDate(in: calendar), to: end)
        async let recentWorkouts = workouts(from: today.adding(days: -14, calendar: calendar).startDate(in: calendar), to: end)
        async let hourly = hourlyHeartRate(from: today.startDate(in: calendar), to: end)
        // Einzeln abgesichert: Fehlt z. B. HRV, bleiben Puls und Ruhepuls trotzdem da.
        let restingByDay = (try? await resting) ?? [:]
        let hrvByDay = (try? await hrv) ?? [:]
        let pulse = (try? await todaySamples) ?? []
        let todayHourly = (try? await hourly) ?? []
        let lastWorkout = (try? await recentWorkouts)?.last { $0.averageHeartRate != nil }
        return HeartSummary(
            restingByDay: restingByDay,
            hrvByDay: hrvByDay,
            todayMin: pulse.min(),
            todayAverage: pulse.isEmpty ? nil : pulse.reduce(0, +) / Double(pulse.count),
            todayMax: pulse.max(),
            lastWorkoutAverage: lastWorkout?.averageHeartRate,
            todayHourly: todayHourly
        )
    }

    /// Puls je Stunde: Durchschnitt und Spitze.
    private func hourlyHeartRate(from start: Date, to end: Date) async throws -> [HourlyHeartRate] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.heartRate), predicate: predicate),
            options: [.discreteAverage, .discreteMax],
            anchorDate: start,
            intervalComponents: DateComponents(hour: 1)
        )
        let collection = try await descriptor.result(for: store)
        return collection.statistics().compactMap { statistics in
            guard let average = statistics.averageQuantity()?.doubleValue(for: Self.beatsPerMinute),
                  let maximum = statistics.maximumQuantity()?.doubleValue(for: Self.beatsPerMinute) else { return nil }
            return HourlyHeartRate(hour: statistics.startDate, average: average, max: maximum)
        }
    }

    func heartHealth(from: Date, to: Date, calendar: Calendar) async throws -> HeartHealthData {
        let perMinute = HKUnit.count().unitDivided(by: .minute())
        let vo2Unit = HKUnit.literUnit(with: .milli).unitDivided(by: HKUnit.gramUnit(with: .kilo).unitMultiplied(by: .minute()))
        let mmHg = HKUnit.millimeterOfMercury()
        // Jede Abfrage einzeln abgesichert: fehlt ein Typ oder eine Berechtigung, bleiben die anderen nutzbar.
        async let resting = try? dailyAverages(.restingHeartRate, unit: Self.beatsPerMinute, from: from, to: to, calendar: calendar)
        async let hrv = try? dailyAverages(.heartRateVariabilitySDNN, unit: .secondUnit(with: .milli), from: from, to: to, calendar: calendar)
        async let walking = try? dailyAverages(.walkingHeartRateAverage, unit: Self.beatsPerMinute, from: from, to: to, calendar: calendar)
        async let respiratory = try? dailyAverages(.respiratoryRate, unit: perMinute, from: from, to: to, calendar: calendar)
        async let vo2 = try? datedSamples(.vo2Max, unit: vo2Unit, from: from, to: to)
        async let recovery = try? datedSamples(.heartRateRecoveryOneMinute, unit: Self.beatsPerMinute, from: from, to: to)
        async let systolic = try? datedSamples(.bloodPressureSystolic, unit: mmHg, from: from, to: to)
        async let diastolic = try? datedSamples(.bloodPressureDiastolic, unit: mmHg, from: from, to: to)
        async let oxygen = try? datedSamples(.oxygenSaturation, unit: .percent(), from: from, to: to)
        async let irregular = try? irregularRhythmDates(from: from, to: to)

        // Blutdruck: systolisch und diastolisch zur selben Zeit gemessen → eine Messung.
        let diastolicByDate = Dictionary((await diastolic ?? []).map { ($0.date, $0.value) }, uniquingKeysWith: { first, _ in first })
        let pressure = (await systolic ?? []).compactMap { sample in
            diastolicByDate[sample.date].map { BloodPressureReading(date: sample.date, systolic: sample.value, diastolic: $0) }
        }
        return HeartHealthData(
            restingByDay: await resting ?? [:],
            hrvByDay: await hrv ?? [:],
            walkingByDay: await walking ?? [:],
            respiratoryByDay: await respiratory ?? [:],
            vo2max: await vo2 ?? [],
            recovery: await recovery ?? [],
            bloodPressure: pressure,
            oxygen: await oxygen ?? [],
            irregularRhythmEvents: await irregular ?? []
        )
    }

    private func datedSamples(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, from: Date, to: Date) async throws -> [MeasuredValue] {
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(identifier), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        return try await descriptor.result(for: store).map { MeasuredValue(date: $0.startDate, value: $0.quantity.doubleValue(for: unit)) }
    }

    private func irregularRhythmDates(from: Date, to: Date) async throws -> [Date] {
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.irregularHeartRhythmEvent), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        return try await descriptor.result(for: store).map(\.startDate)
    }

    /// Puls als Minuten-Mittel. Viele Tracker (z. B. Polar) speichern Serien: ein Sample über eine längere
    /// Zeit mit vielen Messpunkten. Dessen `quantity` ist nur ein Wert – Spitzen im Training gingen verloren.
    /// Die Statistik-Abfrage zerlegt Serien in ihre Messpunkte, deshalb minutenweise Mittelwerte.
    func heartRateSamples(from: Date, to: Date) async throws -> [MeasuredValue] {
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        // Bis zu gut einem Tag minutengenau, längere Zeiträume in 5-Minuten-Schritten (schneller, für Wochenwerte genau genug).
        let minutes = to.timeIntervalSince(from) > 26 * 3600 ? 5 : 1
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.heartRate), predicate: predicate),
            options: .discreteAverage,
            anchorDate: Calendar.current.startOfDay(for: from),
            intervalComponents: DateComponents(minute: minutes)
        )
        let collection = try await descriptor.result(for: store)
        let values = collection.statistics().compactMap { statistics in
            statistics.averageQuantity().map {
                MeasuredValue(date: statistics.startDate, value: $0.doubleValue(for: Self.beatsPerMinute))
            }
        }
        if !values.isEmpty { return values }
        // Ersatzweg: einzelne Messungen lesen und selbst in Zeitschritte mitteln.
        let raw = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.heartRate), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        let samples = try await raw.result(for: store)
        let step = Double(minutes * 60)
        var buckets: [Date: [Double]] = [:]
        for sample in samples {
            let start = Date(timeIntervalSince1970: (sample.startDate.timeIntervalSince1970 / step).rounded(.down) * step)
            buckets[start, default: []].append(sample.quantity.doubleValue(for: Self.beatsPerMinute))
        }
        return buckets.keys.sorted().map { key in
            let list = buckets[key] ?? []
            return MeasuredValue(date: key, value: list.reduce(0, +) / Double(list.count))
        }
    }

    private func quantitySamples(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, from: Date, to: Date) async throws -> [Double] {
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(identifier), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        return try await descriptor.result(for: store).map { $0.quantity.doubleValue(for: unit) }
    }

    /// Tagesmittel (z. B. Ruhepuls), mehrere Quellen nach HealthKit-Priorität.
    private func dailyAverages(_ identifier: HKQuantityTypeIdentifier, unit: HKUnit, from start: Date, to end: Date, calendar: Calendar) async throws -> [DayKey: Double] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(identifier), predicate: predicate),
            options: .discreteAverage,
            anchorDate: start,
            intervalComponents: DateComponents(day: 1)
        )
        let collection = try await descriptor.result(for: store)
        var result: [DayKey: Double] = [:]
        for statistics in collection.statistics() {
            guard let average = statistics.averageQuantity() else { continue }
            result[DayKey(statistics.startDate, calendar: calendar)] = average.doubleValue(for: unit)
        }
        return result
    }

    func sleepSegments(from: Date, to: Date) async throws -> [SleepSegment] {
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        let samples = try await descriptor.result(for: store)
        return samples.compactMap { sample in
            guard let value = HKCategoryValueSleepAnalysis(rawValue: sample.value) else { return nil }
            let stage: SleepSegment.Stage = switch value {
            case .inBed: .inBed
            case .awake: .awake
            case .asleepCore: .core
            case .asleepDeep: .deep
            case .asleepREM: .rem
            case .asleepUnspecified: .asleep
            @unknown default: .asleep
            }
            return SleepSegment(start: sample.startDate, end: sample.endDate, stage: stage)
        }
    }

    func workouts(from: Date, to: Date) async throws -> [ExternalWorkout] {
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        let workouts = try await descriptor.result(for: store)
        let ownBundle = Bundle.main.bundleIdentifier
        var result: [ExternalWorkout] = []
        for workout in workouts {
            let kcal = workout.statistics(for: HKQuantityType(.activeEnergyBurned))?
                .sumQuantity()?.doubleValue(for: .kilocalorie())
            var heartRate = workout.statistics(for: HKQuantityType(.heartRate))?
                .averageQuantity()?.doubleValue(for: Self.beatsPerMinute)
            if heartRate == nil {
                heartRate = try? await averageHeartRate(from: workout.startDate, to: workout.endDate)
            }
            let source = workout.sourceRevision.source
            result.append(ExternalWorkout(
                id: workout.uuid,
                start: workout.startDate,
                end: workout.endDate,
                activeKcal: kcal,
                averageHeartRate: heartRate,
                sourceName: source.name,
                isFromThisApp: source.bundleIdentifier == ownBundle
            ))
        }
        return result
    }

    func saveFood(_ sample: FoodHealthSample) async throws -> [UUID] {
        guard isAvailable else { throw HealthServiceError.notAvailable }
        let metadata: [String: Any] = [
            HKMetadataKeyFoodType: sample.name,
            Self.mealTypeMetadataKey: sample.meal.rawValue,
            Self.entryIDMetadataKey: sample.entryID.uuidString,
        ]
        let values: [(HKQuantityTypeIdentifier, HKUnit, Double)] = [
            (.dietaryEnergyConsumed, .kilocalorie(), sample.nutrients.kcal),
            (.dietaryProtein, .gram(), sample.nutrients.proteinGrams),
            (.dietaryCarbohydrates, .gram(), sample.nutrients.carbsGrams),
            (.dietaryFatTotal, .gram(), sample.nutrients.fatGrams),
        ]
        let samples = values
            .filter { $0.2 > 0 || $0.0 == .dietaryEnergyConsumed }
            .map { identifier, unit, value in
                HKQuantitySample(
                    type: HKQuantityType(identifier),
                    quantity: HKQuantity(unit: unit, doubleValue: max(0, value)),
                    start: sample.date,
                    end: sample.date,
                    metadata: metadata
                )
            }
        try await store.save(samples)
        return samples.map(\.uuid)
    }

    func deleteFoodSamples(_ uuids: [UUID]) async throws {
        guard !uuids.isEmpty, isAvailable else { return }
        let predicate = HKQuery.predicateForObjects(with: Set(uuids))
        for type in Self.dietaryTypes {
            _ = try await store.deleteObjects(of: type, predicate: predicate)
        }
    }

    func saveStrengthWorkout(start: Date, end: Date, sessionID: UUID) async throws -> UUID {
        guard isAvailable else { throw HealthServiceError.notAvailable }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        try await builder.beginCollection(at: start)
        try await builder.addMetadata([
            HKMetadataKeySyncIdentifier: sessionID.uuidString,
            HKMetadataKeySyncVersion: 1,
        ])
        try await builder.endCollection(at: end)
        guard let workout = try await builder.finishWorkout() else { throw HealthServiceError.workoutNotSaved }
        return workout.uuid
    }

    func sourceDiagnostics(from: Date, to: Date) async -> [SourceDiagnostic] {
        let predicate = HKQuery.predicateForSamples(withStart: from, end: to)
        var result: [SourceDiagnostic] = []
        let quantities: [(SourceDiagnostic.Kind, HKQuantityTypeIdentifier, HKUnit, Bool)] = [
            (.steps, .stepCount, .count(), true),
            (.activeEnergy, .activeEnergyBurned, .kilocalorie(), true),
            (.heartRate, .heartRate, Self.beatsPerMinute, false),
        ]
        for (kind, identifier, unit, isSum) in quantities {
            let descriptor = HKSampleQueryDescriptor(
                predicates: [.quantitySample(type: HKQuantityType(identifier), predicate: predicate)],
                sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
            )
            let samples = (try? await descriptor.result(for: store)) ?? []
            let grouped = Dictionary(grouping: samples) { $0.sourceRevision.source.name }
            for (source, items) in grouped {
                let values = items.map { $0.quantity.doubleValue(for: unit) }
                let total = values.reduce(0, +)
                result.append(SourceDiagnostic(
                    kind: kind, source: source, count: items.count,
                    value: isSum ? total : total / Double(max(values.count, 1)),
                    latest: items.map(\.endDate).max()
                ))
            }
        }
        // Puls der letzten 7 Tage: zeigt, ob der Tracker überhaupt Puls schreibt (oder nur im Training).
        let weekPredicate = HKQuery.predicateForSamples(withStart: from.addingTimeInterval(-6 * 86_400), end: to)
        let weekDescriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.heartRate), predicate: weekPredicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        let weekSamples = (try? await weekDescriptor.result(for: store)) ?? []
        for (source, items) in Dictionary(grouping: weekSamples, by: { $0.sourceRevision.source.name }) {
            let values = items.map { $0.quantity.doubleValue(for: Self.beatsPerMinute) }
            result.append(SourceDiagnostic(
                kind: .heartRateWeek, source: source, count: items.count,
                value: values.reduce(0, +) / Double(max(values.count, 1)), latest: items.map(\.endDate).max()
            ))
        }
        let sleepDescriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: HKQuery.predicateForSamples(withStart: from.addingTimeInterval(-12 * 3600), end: to))],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        let sleep = (try? await sleepDescriptor.result(for: store)) ?? []
        for (source, items) in Dictionary(grouping: sleep, by: { $0.sourceRevision.source.name }) {
            let hours = items.reduce(0) { $0 + $1.endDate.timeIntervalSince($1.startDate) } / 3600
            result.append(SourceDiagnostic(kind: .sleep, source: source, count: items.count, value: hours, latest: items.map(\.endDate).max()))
        }
        return result
    }

    func saveCardioWorkout(_ workout: CardioWorkoutSample) async throws -> UUID {
        guard isAvailable else { throw HealthServiceError.notAvailable }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = workout.activity.healthKitType
        configuration.locationType = workout.activity.supportsRoute && !workout.route.isEmpty ? .outdoor : .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        try await builder.beginCollection(at: workout.start)
        try await builder.addMetadata([
            HKMetadataKeySyncIdentifier: workout.sessionID.uuidString,
            HKMetadataKeySyncVersion: 1,
        ])
        if workout.distanceMeters > 0, let distanceType = workout.activity.distanceType {
            let sample = HKQuantitySample(
                type: HKQuantityType(distanceType),
                quantity: HKQuantity(unit: .meter(), doubleValue: workout.distanceMeters),
                start: workout.start, end: workout.end
            )
            try await builder.addSamples([sample])
        }
        try await builder.endCollection(at: workout.end)
        guard let saved = try await builder.finishWorkout() else { throw HealthServiceError.workoutNotSaved }
        let locations = workout.route.flatMap { $0 }.map { point in
            CLLocation(
                coordinate: CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude),
                altitude: point.altitude ?? 0, horizontalAccuracy: point.horizontalAccuracy,
                verticalAccuracy: point.altitude == nil ? -1 : 10, timestamp: point.time
            )
        }
        if !locations.isEmpty {
            let routeBuilder = HKWorkoutRouteBuilder(healthStore: store, device: .local())
            try await routeBuilder.insertRouteData(locations)
            _ = try await routeBuilder.finishRoute(with: saved, metadata: nil)
        }
        return saved.uuid
    }

    func changes() -> AsyncStream<Void> {
        // Nur den neuesten Hinweis puffern: viele Änderungen hintereinander = ein Neuladen.
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            // Puls nur im Vordergrund beobachten (keine Hintergrund-Zustellung, spart Akku).
            let queries = (Self.observedTypes + [HKQuantityType(.heartRate)]).map { type in
                HKObserverQuery(sampleType: type, predicate: nil) { _, completionHandler, _ in
                    continuation.yield(())
                    completionHandler()
                }
            }
            let box = QueryBox(store: store, queries: queries)
            for query in queries {
                store.execute(query)
            }
            continuation.onTermination = { _ in box.stopAll() }
        }
    }

    /// Observer für Schlafdaten, der auch im Hintergrund läuft (Background Delivery weckt die App).
    /// Muss bei jedem App-Start registriert werden, damit iOS die Zustellung zuordnen kann.
    func startSleepObserver(_ handler: @escaping @Sendable () async -> Void) {
        guard isAvailable else { return }
        let query = HKObserverQuery(sampleType: HKCategoryType(.sleepAnalysis), predicate: nil) { _, completionHandler, error in
            guard error == nil else {
                completionHandler()
                return
            }
            // iOS verlangt den Aufruf, sobald die Arbeit erledigt ist.
            nonisolated(unsafe) let finish = completionHandler
            Task {
                await handler()
                finish()
            }
        }
        store.execute(query)
    }

    // MARK: - Private

    /// Tagessummen; HealthKit entfernt dabei Duplikate mehrerer Quellen nach Quellen-Priorität.
    private func dailySums(
        _ identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        from: DayKey,
        to: DayKey,
        calendar: Calendar
    ) async throws -> [DayKey: Double] {
        let start = from.startDate(in: calendar)
        let end = to.endDate(in: calendar)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(identifier), predicate: predicate),
            options: .cumulativeSum,
            anchorDate: start,
            intervalComponents: DateComponents(day: 1)
        )
        let collection = try await descriptor.result(for: store)
        var result: [DayKey: Double] = [:]
        for statistics in collection.statistics() {
            guard let sum = statistics.sumQuantity() else { continue }
            result[DayKey(statistics.startDate, calendar: calendar)] = sum.doubleValue(for: unit)
        }
        return result
    }

    private static let beatsPerMinute = HKUnit.count().unitDivided(by: .minute())

    private func averageHeartRate(from start: Date, to end: Date) async throws -> Double? {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        let descriptor = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.heartRate), predicate: predicate),
            options: .discreteAverage
        )
        return try await descriptor.result(for: store)?.averageQuantity()?.doubleValue(for: Self.beatsPerMinute)
    }

    private func enableBackgroundDelivery() async {
        for type in Self.observedTypes {
            // Fehler sind hier nicht kritisch: ohne Hintergrund-Zustellung wird beim Öffnen neu geladen.
            try? await store.enableBackgroundDelivery(for: type, frequency: .immediate)
        }
    }
}

/// Hält laufende Observer-Queries, damit sie beim Beenden des Streams gestoppt werden.
private final class QueryBox: @unchecked Sendable {
    private let store: HKHealthStore
    private let queries: [HKObserverQuery]

    init(store: HKHealthStore, queries: [HKObserverQuery]) {
        self.store = store
        self.queries = queries
    }

    func stopAll() {
        for query in queries {
            store.stop(query)
        }
    }
}

extension CardioActivity {
    var healthKitType: HKWorkoutActivityType {
        switch self {
        case .running, .treadmill: .running
        case .walking: .walking
        case .cycling, .indoorCycling: .cycling
        case .hiking: .hiking
        case .crossTrainer: .elliptical
        case .rowing: .rowing
        case .swimming: .swimming
        case .other: .other
        }
    }

    /// Nur Strecken, die das iPhone per GPS misst, werden als Distanz-Sample geschrieben.
    var distanceType: HKQuantityTypeIdentifier? {
        switch self {
        case .running, .walking, .hiking: .distanceWalkingRunning
        case .cycling: .distanceCycling
        default: nil
        }
    }
}
