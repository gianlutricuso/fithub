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
    /// Una visita abierta más de esto casi seguro perdió la salida: se cierra sola y queda marcada para revisar.
    private let maxVisitHours = 5.0
    /// Última vez que se confirmó que estabas dentro del radio; sirve para estimar la salida si iOS no avisó.
    private let lastInsideKey = "gym.lastInside"
    private var lastInside: Date? {
        get { UserDefaults.standard.object(forKey: lastInsideKey) as? Date }
        set { UserDefaults.standard.set(newValue, forKey: lastInsideKey) }
    }
    var modelContainer: ModelContainer? { container }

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
        Task { @MainActor in self.reconcile() }
    }

    /// Se llama al abrir la app y al volver a primer plano: reafirma el monitoreo (iOS lo pierde tras
    /// reinicios, cortes de permiso o cambios de ajustes) y corrige visitas que quedaron abiertas.
    @MainActor
    func reconcile() {
        authStatus = manager.authorizationStatus
        if gymCoordinate != nil, hasAlways { startMonitoring() }
        refreshOpenVisit()
        closeStaleVisit()
        if openVisitStart != nil, gymCoordinate != nil,
           authStatus == .authorizedAlways || authStatus == .authorizedWhenInUse {
            manager.requestLocation()   // confirma si seguís adentro o ya te fuiste
        }
    }

    /// Visita abierta demasiado tiempo: se cierra con una hora estimada y se marca para revisar.
    @MainActor
    private func closeStaleVisit() {
        guard let start = openVisitStart,
              Date().timeIntervalSince(start) > maxVisitHours * 3600 else { return }
        checkOut(automatic: true, stale: true)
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
        // Red de seguridad: si el geofence falla, los cambios significativos de ubicación igual despiertan la app.
        if hasAlways { manager.startMonitoringSignificantLocationChanges() }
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
        lastInside = .now
        openVisitStart = .now
        if automatic { notify(title: "Llegaste al gimnasio", body: "Empecé a contar tu tiempo. Buen entreno.") }
        WidgetBridge.refresh(context: ctx)
    }

    @MainActor
    func checkOut(automatic: Bool, stale: Bool = false) {
        guard let ctx = container?.mainContext else { return }
        let all = (try? ctx.fetch(FetchDescriptor<GymVisit>())) ?? []
        guard let visit = all.first(where: { $0.departure == nil }) else { return }
        let now = Date()
        var end = now
        var review = false
        // Si la salida se detecta tarde (iOS no avisó a tiempo), no cuentes las horas que pasaron afuera.
        if automatic {
            let seen = max(lastInside ?? visit.arrival, visit.arrival)
            if stale || now.timeIntervalSince(seen) > 20 * 60 {
                review = true
                end = seen.timeIntervalSince(visit.arrival) >= 30 * 60
                    ? seen : min(now, visit.arrival.addingTimeInterval(90 * 60))
            }
        }
        visit.departure = end
        visit.needsReview = review
        let mins = visit.minutes
        if automatic && !review && mins < minVisitMinutes {
            ctx.delete(visit)   // falso positivo (pasaste cerca)
        } else if review {
            notify(title: "Revisá tu visita al gimnasio",
                   body: "No detecté tu salida; la cerré en \(Fmt.clock(end)). Tocala para corregir la hora.")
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
        guard let loc = locations.last else { return }
        if wantsOneShot {
            wantsOneShot = false
            store(loc.coordinate)
            return
        }
        // Lectura de respaldo (cambio significativo o chequeo al abrir): confirma si seguís dentro.
        guard let c = gymCoordinate else { return }
        let r = min(max(radius, 100), manager.maximumRegionMonitoringDistance)
        let dist = loc.distance(from: CLLocation(latitude: c.latitude, longitude: c.longitude))
        let margin = max(loc.horizontalAccuracy, 30)
        Task { @MainActor in
            if dist <= r { self.lastInside = loc.timestamp }
            else if dist > r + margin, self.openVisitStart != nil { self.checkOut(automatic: true) }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        wantsOneShot = false
    }

    func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        guard region.identifier == regionID else { return }
        Task { @MainActor in self.checkIn(automatic: true); self.lastInside = .now }
    }

    func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        guard region.identifier == regionID else { return }
        Task { @MainActor in
            self.lastInside = .now   // iOS avisa la salida al momento: hasta ahora estabas adentro
            self.checkOut(automatic: true)
        }
    }

    func locationManager(_ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?, withError error: Error) {
        // Reintenta más tarde en vez de quedarte sin detección.
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            if self?.gymCoordinate != nil { self?.startMonitoring() }
        }
    }

    func locationManager(_ manager: CLLocationManager, didDetermineState state: CLRegionState, for region: CLRegion) {
        guard region.identifier == regionID else { return }
        Task { @MainActor in
            if state == .inside { self.checkIn(automatic: true); self.lastInside = .now }
            else if state == .outside, self.openVisitStart != nil { self.checkOut(automatic: true) }
        }
    }
}
