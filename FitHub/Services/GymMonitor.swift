import Foundation
import CoreLocation
import SwiftData
import UserNotifications

/// Detecta automáticamente cuándo llegás y salís del gimnasio usando geofencing (region monitoring).
/// Funciona con la app cerrada: iOS la despierta cuando cruzás el perímetro.
final class GymMonitor: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = GymMonitor()

    @Published private(set) var authStatus: CLAuthorizationStatus = .notDetermined
    @Published var gymName: String
    @Published private(set) var gymCoordinate: CLLocationCoordinate2D?
    @Published var radius: Double
    @Published private(set) var openVisitStart: Date?

    private let manager = CLLocationManager()
    private var container: ModelContainer?
    private let regionID = "fithub.gym"
    private var wantsAlways = false
    private var wantsOneShot = false
    /// Visitas más cortas que esto (ej. pasaste por la puerta en auto) se descartan.
    private let minVisitMinutes = 10.0

    override init() {
        let d = UserDefaults.standard
        gymName = d.string(forKey: "gymName") ?? "Mi gimnasio"
        radius = (d.object(forKey: "gymRadius") as? Double) ?? 120
        if d.object(forKey: "gymLat") != nil {
            gymCoordinate = CLLocationCoordinate2D(latitude: d.double(forKey: "gymLat"),
                                                   longitude: d.double(forKey: "gymLon"))
        }
        super.init()
        manager.delegate = self
        authStatus = manager.authorizationStatus
    }

    var hasAlways: Bool { authStatus == .authorizedAlways }
    var isMonitoring: Bool { gymCoordinate != nil && hasAlways }

    // MARK: Configuración

    func configure(container: ModelContainer) {
        self.container = container
        if gymCoordinate != nil { startMonitoring() }
        Task { @MainActor in self.refreshOpenVisit() }
    }

    /// Pide permiso "Siempre" (primero "Al usar la app", luego iOS permite el upgrade) y notificaciones.
    func enableAutoDetection() {
        wantsAlways = true
        switch authStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse: manager.requestAlwaysAuthorization()
        default: break
        }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// Usa tu ubicación actual como la del gimnasio. Llamalo estando en el gimnasio.
    func setGymHere() {
        wantsOneShot = true
        if authStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else {
            manager.requestLocation()
        }
    }

    func saveRadius() {
        UserDefaults.standard.set(radius, forKey: "gymRadius")
        startMonitoring()
    }

    func saveName() {
        UserDefaults.standard.set(gymName, forKey: "gymName")
    }

    func clearGym() {
        for r in manager.monitoredRegions where r.identifier == regionID { manager.stopMonitoring(for: r) }
        gymCoordinate = nil
        UserDefaults.standard.removeObject(forKey: "gymLat")
        UserDefaults.standard.removeObject(forKey: "gymLon")
    }

    /// Recupera la configuración guardada en la nube.
    func restore(name: String, coordinate: CLLocationCoordinate2D?, radius: Double) {
        gymName = name
        self.radius = radius
        saveName()
        UserDefaults.standard.set(radius, forKey: "gymRadius")
        if let coordinate { store(coordinate) }
    }

    private func store(_ c: CLLocationCoordinate2D) {
        gymCoordinate = c
        UserDefaults.standard.set(c.latitude, forKey: "gymLat")
        UserDefaults.standard.set(c.longitude, forKey: "gymLon")
        startMonitoring()
    }

    private func startMonitoring() {
        guard let c = gymCoordinate,
              CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else { return }
        for r in manager.monitoredRegions where r.identifier == regionID { manager.stopMonitoring(for: r) }
        let region = CLCircularRegion(center: c,
                                      radius: min(max(radius, 100), manager.maximumRegionMonitoringDistance),
                                      identifier: regionID)
        region.notifyOnEntry = true
        region.notifyOnExit = true
        manager.startMonitoring(for: region)
        manager.requestState(for: region)
    }

    // MARK: Visitas

    @MainActor
    func refreshOpenVisit() {
        guard let ctx = container?.mainContext else { return }
        let all = (try? ctx.fetch(FetchDescriptor<GymVisit>())) ?? []
        openVisitStart = all.first(where: { $0.departure == nil })?.arrival
    }

    @MainActor
    func checkIn(automatic: Bool) {
        guard let ctx = container?.mainContext else { return }
        let all = (try? ctx.fetch(FetchDescriptor<GymVisit>())) ?? []
        guard !all.contains(where: { $0.departure == nil }) else { return }
        ctx.insert(GymVisit(arrival: .now, automatic: automatic))
        try? ctx.save()
        openVisitStart = .now
        if automatic { notify(title: "Llegaste al gimnasio", body: "Empecé a contar tu tiempo. Buen entreno.") }
        WidgetBridge.refresh(context: ctx)
    }

    @MainActor
    func checkOut(automatic: Bool) {
        guard let ctx = container?.mainContext else { return }
        let all = (try? ctx.fetch(FetchDescriptor<GymVisit>())) ?? []
        guard let visit = all.first(where: { $0.departure == nil }) else { return }
        visit.departure = .now
        let mins = visit.minutes
        if automatic && mins < minVisitMinutes {
            ctx.delete(visit)   // falso positivo (pasaste cerca)
        } else if automatic {
            notify(title: "Entrenamiento terminado", body: "Estuviste \(Fmt.minutes(mins)) en el gimnasio.")
        }
        try? ctx.save()
        openVisitStart = nil
        WidgetBridge.refresh(context: ctx)
    }

    private func notify(title: String, body: String) {
        guard (UserDefaults.standard.object(forKey: "n.gym") as? Bool) ?? true else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = ["action": "gym"]
        UNUserNotificationCenter.current()
            .add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    // MARK: CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authStatus = manager.authorizationStatus
        if authStatus == .authorizedWhenInUse && wantsAlways {
            manager.requestAlwaysAuthorization()
        }
        if wantsOneShot && (authStatus == .authorizedWhenInUse || authStatus == .authorizedAlways) {
            manager.requestLocation()
        }
        if authStatus == .authorizedAlways && gymCoordinate != nil { startMonitoring() }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard wantsOneShot, let loc = locations.last else { return }
        wantsOneShot = false
        store(loc.coordinate)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        wantsOneShot = false
    }

    func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        guard region.identifier == regionID else { return }
        Task { @MainActor in self.checkIn(automatic: true) }
    }

    func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        guard region.identifier == regionID else { return }
        Task { @MainActor in self.checkOut(automatic: true) }
    }

    func locationManager(_ manager: CLLocationManager, didDetermineState state: CLRegionState, for region: CLRegion) {
        guard region.identifier == regionID else { return }
        Task { @MainActor in
            if state == .inside { self.checkIn(automatic: true) }
            else if state == .outside, self.openVisitStart != nil { self.checkOut(automatic: true) }
        }
    }
}
