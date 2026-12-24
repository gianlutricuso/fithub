import ActivityKit
import Foundation

/// Datos del entrenamiento en vivo (pantalla de bloqueo e isla dinámica).
struct WorkoutActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Inicio "virtual": ahora menos el tiempo en movimiento, para que el reloj corra solo.
        var clockStart: Date
        var elapsed: TimeInterval
        var paused: Bool
        var meters: Double
        var kcal: Double

        var km: String { String(format: "%.2f", meters / 1000) }
        var pace: String {
            guard meters > 50 else { return "--:--" }
            let p = Int(elapsed / (meters / 1000))
            return p < 3600 ? String(format: "%d:%02d", p / 60, p % 60) : "--:--"
        }
        var time: String {
            let t = Int(elapsed)
            return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t % 3600 / 60, t % 60) : String(format: "%02d:%02d", t / 60, t % 60)
        }
    }

    var title: String
    var icon: String
}
