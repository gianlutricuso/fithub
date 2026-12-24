import Foundation
import CoreMotion
import CryptoKit
import BackgroundTasks
import SwiftData

/// Arma solo las caminatas, carreras y salidas en bici a partir del historial de movimiento del iPhone.
/// iOS guarda los últimos 7 días, así que no hace falta tener la app abierta.
/// Lo que el iPhone marca como vehículo (auto, colectivo, moto) no se cuenta.
@MainActor
enum ActivityDetector {
    static let enabledKey = "auto.detect"
    private static let scannedKey = "auto.scanned"
    private static let manager = CMMotionActivityManager()
    private static let pedometer = CMPedometer()
    private static var scanning = false

    static var enabled: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

    private enum Move { case walk, run, bike, vehicle, still }

    private struct Span {
        let kind: ActivityKind
        let start: Date
        var end: Date
        var active: TimeInterval
    }

    /// Devuelve cuántas actividades nuevas sumó.
    @discardableResult
    static func scan(context: ModelContext) async -> Int {
        // Mientras grabás a mano no se busca: esa salida todavía no está guardada.
        guard enabled, !scanning, CMMotionActivityManager.isActivityAvailable(),
              LocationTracker.shared.state == .idle else { return 0 }
        scanning = true
        defer { scanning = false }

        let now = Date()
        let oldest = now.addingTimeInterval(-7 * 86400 + 600)
        let last = UserDefaults.standard.object(forKey: scannedKey) as? Date ?? oldest
        let from = max(last, oldest)
        guard let samples = await history(from: from, to: now) else { return 0 }

        let (spans, open) = group(samples, until: now)
        // Lo que sigue en curso se revisa la próxima vez, ya completo.
        var next = now
        if let current = open { next = current.start }

        let existing = (try? context.fetch(FetchDescriptor<Workout>())) ?? []
        var added = 0
        for span in spans {
            let minimum: TimeInterval = span.kind == .run ? 180 : 300
            guard span.active >= minimum,
                  !existing.contains(where: { $0.startDate < span.end && $0.endDate > span.start }) else { continue }

            var distance = 0.0
            var seconds = span.active
            if span.kind != .bike {
                // Sin pasos no hubo caminata: descarta sacudones arriba de un vehículo.
                guard let walked = await steps(from: span.start, to: span.end),
                      Double(walked.steps) >= seconds / 60 * 40, walked.meters >= 200 else { continue }
                distance = walked.meters
                seconds = min(seconds, span.end.timeIntervalSince(span.start))
            }
            // CoreMotion no mide distancia en bici: estimo con ~15 km/h (se puede editar después).
            if span.kind == .bike { distance = seconds * (15.0 / 3.6) }
            let weight = UserDefaults.standard.double(forKey: "weightKg")
            let kcal = LocationTracker.estimateCalories(kind: span.kind, distance: distance, seconds: seconds,
                                                        weight: weight > 0 ? weight : 75)
            let workout = Workout(kind: span.kind, startDate: span.start, endDate: span.end, distanceMeters: distance,
                                  movingSeconds: seconds, calories: kcal, elevationGain: 0, route: [])
            // El mismo tramo tiene siempre el mismo id, así el respaldo no lo duplica.
            workout.id = id(for: span)
            guard !existing.contains(where: { $0.id == workout.id }) else { continue }
            context.insert(workout)
            added += 1
        }
        if added > 0 { try? context.save() }
        UserDefaults.standard.set(next, forKey: scannedKey)
        return added
    }

    // MARK: Segundo plano

    static let taskID = "com.fithub.app.scan"

    /// Despierta la app cada tanto para detectar actividades sin que la abras.
    static func registerBackground() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskID, using: .main) { task in
            scheduleBackground()
            let work = Task { @MainActor in
                if let ctx = GymMonitor.shared.modelContainer?.mainContext {
                    await scan(context: ctx)
                    GymMonitor.shared.reconcile()
                }
                task.setTaskCompleted(success: true)
            }
            task.expirationHandler = { work.cancel() }
        }
    }

    static func scheduleBackground() {
        let request = BGAppRefreshTaskRequest(identifier: taskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 2 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }

    // MARK: Historial

    private static func history(from: Date, to: Date) async -> [CMMotionActivity]? {
        await withCheckedContinuation { cont in
            manager.queryActivityStarting(from: from, to: to, to: .main) { list, error in
                cont.resume(returning: error == nil ? (list ?? []) : nil)
            }
        }
    }

    private static func steps(from: Date, to: Date) async -> (steps: Int, meters: Double)? {
        guard CMPedometer.isStepCountingAvailable() else { return nil }
        return await withCheckedContinuation { cont in
            pedometer.queryPedometerData(from: from, to: to) { data, _ in
                guard let data else { return cont.resume(returning: nil) }
                cont.resume(returning: (data.numberOfSteps.intValue, data.distance?.doubleValue ?? 0))
            }
        }
    }

    private static func move(_ a: CMMotionActivity) -> Move {
        if a.automotive { return .vehicle }
        if a.confidence == .low { return .still }
        if a.running { return .run }
        if a.cycling { return .bike }
        if a.walking { return .walk }
        return .still
    }

    /// Junta lecturas seguidas del mismo tipo. Pausas de hasta 5 minutos (semáforos, esperas) no cortan; un vehículo sí.
    private static func group(_ samples: [CMMotionActivity], until now: Date) -> ([Span], Span?) {
        var spans: [Span] = []
        var current: Span?
        func close() {
            if let c = current { spans.append(c) }
            current = nil
        }
        for (i, sample) in samples.enumerated() {
            let start = sample.startDate
            let end = i + 1 < samples.count ? samples[i + 1].startDate : now
            let kind: ActivityKind
            switch move(sample) {
            case .vehicle: close(); continue
            case .still: continue
            case .walk: kind = .walk
            case .run: kind = .run
            case .bike: kind = .bike
            }
            if var c = current, c.kind == kind, start.timeIntervalSince(c.end) <= 300 {
                c.end = end
                c.active += end.timeIntervalSince(start)
                current = c
            } else {
                close()
                current = Span(kind: kind, start: start, end: end, active: end.timeIntervalSince(start))
            }
        }
        if let c = current, now.timeIntervalSince(c.end) <= 300 { return (spans, c) }
        close()
        return (spans, nil)
    }

    private static func id(for span: Span) -> UUID {
        let seed = "fithub.auto.\(span.kind.rawValue).\(Int(span.start.timeIntervalSince1970))"
        let b = Array(SHA256.hash(data: Data(seed.utf8)).prefix(16))
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
                           b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }
}
