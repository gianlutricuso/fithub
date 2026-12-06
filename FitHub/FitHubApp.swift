import SwiftUI
import SwiftData

@main
struct FitHubApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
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
                .preferredColorScheme(.dark)
                .tint(Theme.green)
        }
        .modelContainer(container)
    }
}
