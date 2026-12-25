import SwiftUI
import SwiftData

@main
struct FitHubApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    let container: ModelContainer

    init() {
        do {
            let config = ModelConfiguration(isStoredInMemoryOnly: Demo.active)
            container = try ModelContainer(for: Workout.self, GymVisit.self, FoodEntry.self,
                                           Routine.self, GymSession.self, WeightEntry.self, configurations: config)
        } catch {
            fatalError("No se pudo crear la base de datos: \(error)")
        }
        // Debe configurarse en el arranque: iOS relanza la app en segundo plano al cruzar el perímetro del gym.
        GymMonitor.shared.configure(container: container)
        let data = container
        MainActor.assumeIsolated {
            AddWaterIntent.handler = { ml in await WidgetBridge.addWater(ml, context: data.mainContext) }
        }
        #if DEBUG
        if Demo.active {
            let c = container
            MainActor.assumeIsolated { Demo.seed(c) }
        }
        #endif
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
