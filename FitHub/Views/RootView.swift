import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    @ObservedObject private var health = HealthService.shared

    var body: some View {
        TabView {
            DashboardView()
                .tabItem { Label("Hoy", systemImage: "circle.hexagongrid.fill") }
            TrackView()
                .tabItem { Label("Entrenar", systemImage: "figure.run") }
            FoodView()
                .tabItem { Label("Comida", systemImage: "fork.knife") }
            GymView()
                .tabItem { Label("Gimnasio", systemImage: "dumbbell.fill") }
            HistoryView()
                .tabItem { Label("Historial", systemImage: "chart.bar.fill") }
        }
        .task {
            await health.requestAuthorization()
            WidgetBridge.refresh(context: context)
        }
        .onChange(of: phase) { _, new in
            switch new {
            case .active:
                GymMonitor.shared.refreshOpenVisit()
                Task {
                    await health.refreshToday()
                    WidgetBridge.refresh(context: context)
                }
            case .background:
                WidgetBridge.refresh(context: context)
            default:
                break
            }
        }
    }
}
