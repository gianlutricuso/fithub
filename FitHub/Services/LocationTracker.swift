import Foundation
import CoreLocation
import CoreMotion

/// Graba caminatas, carreras y recorridos en bici con GPS (también en segundo plano).
final class LocationTracker: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = LocationTracker()

    enum State { case idle, running, paused }
    struct Result {
        let workout: Workout
        let locations: [CLLocation]
    }

    @Published private(set) var state: State = .idle
    @Published var kind: ActivityKind = .walk
    @Published private(set) var locations: [CLLocation] = []
    @Published private(set) var distance: Double = 0
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var elevationGain: Double = 0
    /// El iPhone detectó que vas en auto o colectivo: no se suma nada hasta que bajes.
    @Published private(set) var inVehicle = false
    @Published private(set) var authStatus: CLAuthorizationStatus = .notDetermined

    private let manager = CLLocationManager()
    private var startDate = Date()
    private var accumulated: TimeInterval = 0
    private var segmentStart: Date?
    private var timer: Timer?
    private var lastValid: CLLocation?
    private var lastAltitude: Double?
    private let motion = CMMotionActivityManager()
    private var rejected = 0

    override init() {
        super.init()
        manager.delegate = self
        authStatus = manager.authorizationStatus
    }

    var coordinates: [CLLocationCoordinate2D] { locations.map(\.coordinate) }
    var isDenied: Bool { authStatus == .denied || authStatus == .restricted }

    var currentPace: Double? { distance > 50 ? elapsed / (distance / 1000) : nil }

    var liveCalories: Double {
        Self.estimateCalories(kind: kind, distance: distance, seconds: elapsed, weight: Self.weight)
    }

    private static var weight: Double {
        let w = UserDefaults.standard.double(forKey: "weightKg")
        return w > 0 ? w : 75
    }

    static func estimateCalories(kind: ActivityKind, distance: Double, seconds: Double, weight: Double) -> Double {
        guard seconds > 0 else { return 0 }
        let kmh = distance / seconds * 3.6
        return kind.met(speedKmh: kmh) * weight * seconds / 3600
    }

    // MARK: Control

    /// Para centrar el mapa en tu posición al abrir Entrenar.
    func askPermission() {
        if authStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
    }

    func start(kind: ActivityKind) {
        guard state == .idle else { return }
        self.kind = kind
        locations = []; distance = 0; elapsed = 0; elevationGain = 0
        accumulated = 0; lastValid = nil; lastAltitude = nil
        inVehicle = false; rejected = 0
        startDate = Date(); segmentStart = startDate

        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 5
        manager.activityType = kind.activityType
        manager.allowsBackgroundLocationUpdates = true
        manager.pausesLocationUpdatesAutomatically = false
        manager.showsBackgroundLocationIndicator = true
        if authStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        manager.startUpdatingLocation()

        state = .running
        startTimer()
        watchVehicle()
        LiveWorkout.start(title: kind.title, icon: kind.icon)
    }

    func pause() {
        guard state == .running else { return }
        if let s = segmentStart { accumulated += Date().timeIntervalSince(s) }
        segmentStart = nil
        manager.stopUpdatingLocation()
        state = .paused
        tick()
    }

    func resume() {
        guard state == .paused else { return }
        segmentStart = Date()
        lastValid = nil // evita sumar el salto de distancia durante la pausa
        inVehicle = false
        watchVehicle()
        manager.startUpdatingLocation()
        state = .running
        tick()
    }

    /// Termina la sesión. Devuelve nil si fue demasiado corta para guardarse.
    func finish() -> Result? {
        guard state != .idle else { return nil }
        let moving = currentElapsed()
        let end = Date()
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        manager.showsBackgroundLocationIndicator = false
        timer?.invalidate(); timer = nil
        motion.stopActivityUpdates()
        inVehicle = false
        LiveWorkout.endAll()

        let locs = locations, dist = distance, gain = elevationGain, k = kind, start = startDate
        state = .idle; segmentStart = nil

        guard moving >= 30 || dist >= 50 else { return nil }
        let kcal = Self.estimateCalories(kind: k, distance: dist, seconds: moving, weight: Self.weight)
        let route = locs.map {
            RoutePoint(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude,
                       alt: $0.altitude, t: $0.timestamp.timeIntervalSince1970)
        }
        let w = Workout(kind: k, startDate: start, endDate: end, distanceMeters: dist,
                        movingSeconds: moving, calories: kcal, elevationGain: gain, route: route)
        return Result(workout: w, locations: locs)
    }

    func discard() {
        manager.stopUpdatingLocation()
        manager.allowsBackgroundLocationUpdates = false
        timer?.invalidate(); timer = nil
        motion.stopActivityUpdates()
        inVehicle = false
        LiveWorkout.endAll()
        state = .idle; segmentStart = nil
    }

    // MARK: Vehículo

    private func watchVehicle() {
        guard CMMotionActivityManager.isActivityAvailable() else { return }
        motion.startActivityUpdates(to: .main) { [weak self] activity in
            guard let self, let a = activity, self.state == .running, a.confidence != .low else { return }
            if a.automotive, !self.inVehicle {
                self.inVehicle = true
                if let s = self.segmentStart { self.accumulated += Date().timeIntervalSince(s) }
                self.segmentStart = nil
                self.tick()
            } else if !a.automotive, a.walking || a.running || a.cycling, self.inVehicle {
                self.inVehicle = false
                self.segmentStart = Date()
                self.lastValid = nil
            }
        }
    }

    // MARK: Tiempo

    private func currentElapsed() -> TimeInterval {
        accumulated + (segmentStart.map { Date().timeIntervalSince($0) } ?? 0)
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
    }

    private func tick() {
        elapsed = currentElapsed()
        guard state != .idle else { return }
        LiveWorkout.update(elapsed: elapsed, paused: state == .paused || inVehicle, meters: distance, kcal: liveCalories)
    }

    // MARK: CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authStatus = manager.authorizationStatus
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations new: [CLLocation]) {
        guard state == .running, !inVehicle else { return }
        // Más rápido que esto no es a pie ni en bici.
        let maxSpeed: Double = kind == .bike ? 16 : 7
        for loc in new {
            guard loc.horizontalAccuracy > 0, loc.horizontalAccuracy <= 30,
                  loc.timestamp >= startDate else { continue }

            if let last = lastValid {
                let d = loc.distance(from: last)
                let dt = loc.timestamp.timeIntervalSince(last.timestamp)
                if d < 3 { continue }                        // ruido GPS
                if dt > 0, d / dt > maxSpeed {               // salto del GPS o vehículo
                    rejected += 1
                    if rejected >= 3 { lastValid = loc; rejected = 0 } // sigue desde acá sin sumar
                    continue
                }
                rejected = 0
                distance += d
            }
            lastValid = loc
            locations.append(loc)

            if loc.verticalAccuracy > 0, loc.verticalAccuracy <= 15 {
                if let la = lastAltitude {
                    let delta = loc.altitude - la
                    if delta >= 2 { elevationGain += delta; lastAltitude = loc.altitude }
                    else if delta <= -2 { lastAltitude = loc.altitude }
                } else {
                    lastAltitude = loc.altitude
                }
            }
        }
        tick()
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
