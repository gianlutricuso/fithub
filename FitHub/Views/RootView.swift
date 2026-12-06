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
                .padding(.bottom, 4)
        }
        .overlay(alignment: .top) {
            if let t = router.toast {
                ToastView(toast: t)
                    .padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: router.toast)
        .sheet(isPresented: $router.showAddFood) { AddFoodView() }
        .sheet(isPresented: $router.showCoach) { CoachView() }
        .onOpenURL { url in router.handle(url.host ?? "") }
        .task {
            await health.requestAuthorization()
            if profile.remindMeals || profile.remindWater || profile.remindCoach {
                _ = await Reminders.requestPermission()
            }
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
        .onChange(of: profile.waterMl) { _, _ in WidgetBridge.refresh(context: context) }
    }
}

struct GlassTabBar: View {
    @Binding var tab: Router.Tab
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Router.Tab.allCases, id: \.self) { t in
                Button {
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) { tab = t }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon).font(.system(size: 19, weight: .semibold))
                        Text(t.title).font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(tab == t ? Theme.green : Theme.sub)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background {
                        if tab == t {
                            Capsule()
                                .fill(.white.opacity(0.1))
                                .matchedGeometryEffect(id: "indicator", in: ns)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
            }
        }
        .padding(5)
        .background(Capsule().fill(.ultraThinMaterial))
        .overlay(Capsule().strokeBorder(.white.opacity(0.12), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
        .padding(.horizontal, 14)
    }
}
