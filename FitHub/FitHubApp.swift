import SwiftUI
import SwiftData

@main
struct FitHubApp: App {
    let container: ModelContainer

    init() {
        do {
            container = try ModelContainer(for: Workout.self, GymVisit.self, FoodEntry.self)
        } catch {
            fatalError("No se pudo crear la base de datos: \(error)")
        }
        // Debe configurarse en el arranque: iOS relanza la app en segundo plano al cruzar el perímetro del gym.
        GymMonitor.shared.configure(container: container)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}
