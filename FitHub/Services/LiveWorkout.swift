import ActivityKit
import Foundation

/// Muestra el entrenamiento en la pantalla de bloqueo mientras grabás.
enum LiveWorkout {
    typealias State = WorkoutActivityAttributes.ContentState
    private static var current: Activity<WorkoutActivityAttributes>?
    private static var last: State?
    private static var lastSent = Date.distantPast

    static func start(title: String, icon: String) {
        endAll()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = State(clockStart: .now, elapsed: 0, paused: false, meters: 0, kcal: 0)
        current = try? Activity.request(attributes: WorkoutActivityAttributes(title: title, icon: icon),
                                        content: ActivityContent(state: state, staleDate: nil))
        last = state
        lastSent = .now
    }

    /// Como mucho cada 10 segundos, salvo que pauses o sigas.
    static func update(elapsed: TimeInterval, paused: Bool, meters: Double, kcal: Double) {
        guard let current, let last else { return }
        let changed = paused != last.paused
        guard changed || (!paused && Date().timeIntervalSince(lastSent) >= 10) else { return }
        let state = State(clockStart: Date().addingTimeInterval(-elapsed), elapsed: elapsed, paused: paused, meters: meters, kcal: kcal)
        self.last = state
        lastSent = .now
        Task { await current.update(ActivityContent(state: state, staleDate: nil)) }
    }

    /// También limpia las que hayan quedado si la app se cerró a mitad de una grabación.
    static func endAll() {
        current = nil
        last = nil
        let old = Activity<WorkoutActivityAttributes>.activities
        guard !old.isEmpty else { return }
        Task { for a in old { await a.end(nil, dismissalPolicy: .immediate) } }
    }
}
