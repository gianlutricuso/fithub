import Foundation
import HealthKit
import CoreLocation
import CoreMotion

/// Lee pasos y calorías activas de Apple Salud, y guarda tus entrenamientos con su ruta.
final class HealthService: ObservableObject {
    static let shared = HealthService()

    @Published var steps: Int = 0
    @Published var activeCalories: Double = 0
    @Published var authorized = false

    private let store = HKHealthStore()
    var available: Bool { HKHealthStore.isHealthDataAvailable() }

    @MainActor
    func requestAuthorization() async {
        guard available else { return }
        let read: Set<HKObjectType> = [
            HKQuantityType(.stepCount), HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.distanceWalkingRunning), HKObjectType.workoutType()
        ]
        let share: Set<HKSampleType> = [
            HKObjectType.workoutType(), HKSeriesType.workoutRoute(),
            HKQuantityType(.activeEnergyBurned), HKQuantityType(.distanceWalkingRunning),
            HKQuantityType(.distanceCycling)
        ]
        do {
            try await store.requestAuthorization(toShare: share, read: read)
            authorized = true
            await refreshToday()
        } catch {
            authorized = false
        }
    }

    @MainActor
    func refreshToday() async {
        if authorized {
            steps = Int(await sumToday(.stepCount, unit: .count()))
            activeCalories = await sumToday(.activeEnergyBurned, unit: .kilocalorie())
        }
        // Plan B sin HealthKit (por ejemplo, app instalada con firma gratuita): sensor de movimiento.
        if (!authorized || steps == 0), CMPedometer.isStepCountingAvailable() {
            if let s = await pedometerStepsToday() { steps = max(steps, s) }
        }
    }

    private let pedometer = CMPedometer()

    private func pedometerStepsToday() async -> Int? {
        await withCheckedContinuation { cont in
            pedometer.queryPedometerData(from: Calendar.current.startOfDay(for: Date()), to: Date()) { data, _ in
                cont.resume(returning: data?.numberOfSteps.intValue)
            }
        }
    }

    private func sumToday(_ id: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double {
        await withCheckedContinuation { cont in
            let start = Calendar.current.startOfDay(for: Date())
            let pred = HKQuery.predicateForSamples(withStart: start, end: Date())
            let q = HKStatisticsQuery(quantityType: HKQuantityType(id),
                                      quantitySamplePredicate: pred,
                                      options: .cumulativeSum) { _, stats, _ in
                cont.resume(returning: stats?.sumQuantity()?.doubleValue(for: unit) ?? 0)
            }
            store.execute(q)
        }
    }

    /// Guarda el entreno (y su ruta) en Apple Salud para que aparezca en Fitness/Salud.
    func save(workout w: Workout, locations: [CLLocation]) async {
        guard available else { return }
        let kind = w.kind, start = w.startDate, end = w.endDate
        let dist = w.distanceMeters, kcal = w.calories

        let config = HKWorkoutConfiguration()
        config.activityType = kind.hkType
        config.locationType = .outdoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        do {
            try await builder.beginCollection(at: start)
            var samples: [HKSample] = []
            if dist > 0 {
                let type = HKQuantityType(kind == .bike ? .distanceCycling : .distanceWalkingRunning)
                samples.append(HKQuantitySample(type: type,
                                                quantity: HKQuantity(unit: .meter(), doubleValue: dist),
                                                start: start, end: end))
            }
            if kcal > 0 {
                samples.append(HKQuantitySample(type: HKQuantityType(.activeEnergyBurned),
                                                quantity: HKQuantity(unit: .kilocalorie(), doubleValue: kcal),
                                                start: start, end: end))
            }
            if !samples.isEmpty { try await builder.addSamples(samples) }
            try await builder.endCollection(at: end)
            guard let hkWorkout = try await builder.finishWorkout() else { return }
            if !locations.isEmpty {
                let rb = HKWorkoutRouteBuilder(healthStore: store, device: .local())
                try await rb.insertRouteData(locations)
                _ = try await rb.finishRoute(with: hkWorkout, metadata: nil)
            }
        } catch {
            // Si el usuario no dio permiso de escritura, simplemente no se guarda en Salud.
        }
    }
}
