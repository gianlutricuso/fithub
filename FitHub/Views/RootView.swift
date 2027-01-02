import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    @ObservedObject private var health = HealthService.shared
    @ObservedObject private var router = Router.shared
    @ObservedObject private var profile = Profile.shared

    var body: some View {
        ZStack(alignment: .bottom) {
            AppBackground()

            Group {
                switch router.tab {
                case .today: TodayView()
                case .train: TrackView()
                case .food: FoodView()
                case .gym: GymView()
                case .account: AccountView()
                }
            }
            .id(router.tab)
            .transition(.opacity)

            GlassTabBar(tab: $router.tab)
                .padding(.bottom, 22)
                .ignoresSafeArea(.container, edges: .bottom)
                .ignoresSafeArea(.keyboard)
        }
        .modifier(ToastHost())
        .sheet(isPresented: $router.showAddFood, onDismiss: { router.foodDay = nil }) { AddFoodView(day: router.foodDay) }
        .sheet(isPresented: $router.showCoach) { CoachView() }
        // La letra sigue el tamaño elegido en iOS hasta donde el diseño aguanta sin cortarse.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .onOpenURL { url in router.handle(url.host ?? "") }
        .task {
            if Demo.active { return }
            await health.requestAuthorization()
            await detect()
            if profile.remindMeals || profile.remindWater || profile.remindCoach {
                _ = await Reminders.requestPermission()
            }
            WidgetBridge.refresh(context: context)
        }
        .onChange(of: phase) { _, new in
            if Demo.active { return }
            switch new {
            case .active:
                let pending = WaterQueue.take()
                if pending > 0 { profile.addWater(pending) }
                GymMonitor.shared.reconcile()
                Task {
                    await health.refreshToday()
                    await detect()
                    WidgetBridge.refresh(context: context)
                    Backup.shared.automatic(context: context)
                }
            case .background:
                WidgetBridge.refresh(context: context)
                Backup.shared.automatic(context: context)
            default:
                break
            }
        }
        .onChange(of: profile.waterMl) { _, _ in
            if !Demo.active { WidgetBridge.refresh(context: context) }
        }
    }

    @MainActor
    private func detect() async {
        let added = await ActivityDetector.scan(context: context)
        if added > 0 {
            router.show(Toast(icon: "walk", text: added == 1 ? "Sumé 1 actividad detectada" : "Sumé \(added) actividades detectadas"))
        }
    }
}

struct GlassTabBar: View {
    @Binding var tab: Router.Tab
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Router.Tab.allCases, id: \.self) { t in
                Button {
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.72)) { tab = t }
                } label: {
                    VStack(spacing: 3) {
                        Ic(t.icon, 22)
                            .foregroundStyle(tab == t ? Theme.green : Theme.tab)
                        Text(t.title)
                            .scaled(10, .semibold)
                            .foregroundStyle(tab == t ? Theme.text : Theme.tab)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background {
                        if tab == t {
                            Capsule()
                                .fill(.white.opacity(0.11))
                                .matchedGeometryEffect(id: "indicator", in: ns)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
                .accessibilityAddTraits(tab == t ? .isSelected : [])
                // Manteniendo apretado se ve en grande, como en las barras de iOS.
                .accessibilityShowsLargeContentViewer {
                    Image("ic_\(t.icon)").renderingMode(.template)
                    Text(t.title)
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        .padding(6)
        .frame(height: 68)
        .background(GlassSurface(radius: 34))
        // Oscurece lo que pasa por detrás: los nombres se leen aunque haya un gráfico de color.
        .background(Capsule().fill(.black.opacity(0.5)))
        .background(Capsule().fill(.ultraThinMaterial))
        .shadow(color: .black.opacity(0.45), radius: 16, y: 12)
        .padding(.horizontal, 14)
    }
}
