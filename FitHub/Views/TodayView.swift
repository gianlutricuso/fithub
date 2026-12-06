import SwiftUI
import SwiftData

struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Query private var foods: [FoodEntry]
    @Query private var workouts: [Workout]
    @Query(sort: \GymVisit.arrival, order: .reverse) private var visits: [GymVisit]
    @ObservedObject private var health = HealthService.shared
    @ObservedObject private var gym = GymMonitor.shared
    @ObservedObject private var profile = Profile.shared
    @ObservedObject private var router = Router.shared

    private var plan: Plan { profile.plan }
    private var snap: FitSnapshot {
        Stats.snapshot(foods: foods, workouts: workouts, visits: visits, goal: plan.kcal,
                       weight: profile.weight, steps: health.steps, healthActive: health.activeCalories)
    }
    private var week: WeekStats {
        WeekStats.compute(foods: foods, workouts: workouts, visits: visits, plan: plan, steps: health.steps)
    }

    var body: some View {
        let s = snap
        let left = plan.kcal - s.caloriesIn
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    ScreenHeader(kicker: Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)),
                                 title: "Hoy",
                                 trailing: AnyView(
                                    Button { router.tab = .account } label: {
                                        Image(systemName: "person.fill")
                                            .font(.system(size: 17, weight: .semibold))
                                            .frame(width: 42, height: 42)
                                            .glass(radius: 21, padding: 0)
                                    }.buttonStyle(PressStyle())
                                 ))
                        .rise(0)

                    ringCard(s, left: left).rise(1)
                    CoachCard(report: Coach.cached() ?? Coach.local(week, goal: profile.goal)) {
                        router.showCoach = true
                    }
                    .rise(2)
                    totalsRow(s).rise(3)
                    if let start = gym.openVisitStart { gymBanner(start).rise(4) }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                        StatTile(icon: "shoeprints.fill", title: "Pasos", value: Double(s.steps), grouped: true, color: Theme.blue)
                        StatTile(icon: "flame.fill", title: "Activas", value: s.caloriesOut.rounded(), unit: "kcal", color: Theme.orange)
                        StatTile(icon: "point.topleft.down.to.point.bottomright.curvepath.fill", title: "Recorrido",
                                 value: s.distanceKm, unit: "km", decimals: 1, color: Theme.green)
                        StatTile(icon: "dumbbell.fill", title: "Gym semana", value: Double(s.gymMinutesWeek), unit: "min", color: Theme.purple)
                    }
                    .rise(5)
                    WaterCard().rise(6)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 110)
            }
            .refreshable { await health.refreshToday() }
            .screen()
        }
    }

    // MARK: Anillo

    private func ringCard(_ s: FitSnapshot, left: Double) -> some View {
        VStack(spacing: 18) {
            ZStack {
                DayRings(kcal: s.progress,
                         protein: plan.protein > 0 ? s.protein / plan.protein : 0,
                         carbs: plan.carbs > 0 ? s.carbs / plan.carbs : 0,
                         fat: plan.fat > 0 ? s.fat / plan.fat : 0)
                VStack(spacing: 1) {
                    Text("CONSUMIDAS").font(.system(size: 10, weight: .bold)).tracking(0.8).foregroundStyle(Theme.sub)
                    AnimatedNumber(value: s.caloriesIn.rounded())
                        .font(.system(size: 40, weight: .heavy, design: .rounded))
                    Text("de \(Int(plan.kcal)) kcal").font(.system(size: 12)).foregroundStyle(Theme.sub)
                    Text(left >= 0 ? "Quedan \(Int(left))" : "Te pasaste \(Int(-left))")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(left >= 0 ? Theme.green : Theme.orange)
                        .padding(.top, 3)
                }
            }
            .frame(width: 250, height: 250)

            HStack(spacing: 16) {
                MacroColumn(name: "Proteína", value: s.protein.rounded(), goal: plan.protein, color: Theme.pink)
                MacroColumn(name: "Carbos", value: s.carbs.rounded(), goal: plan.carbs, color: Theme.orange)
                MacroColumn(name: "Grasas", value: s.fat.rounded(), goal: plan.fat, color: Theme.blue)
            }

            Button { router.showAddFood = true } label: {
                Label("Agregar comida", systemImage: "camera.fill")
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .padding(.top, 6)
        .glass(padding: 18)
    }

    private func totalsRow(_ s: FitSnapshot) -> some View {
        HStack {
            total("fork.knife", Theme.green, s.caloriesIn, "Comida")
            Rectangle().fill(Theme.line).frame(width: 1, height: 40)
            total("flame.fill", Theme.orange, s.caloriesOut, "Ejercicio")
            Rectangle().fill(Theme.line).frame(width: 1, height: 40)
            total("equal.circle.fill", Theme.blue, s.caloriesIn - s.caloriesOut, "Neto")
        }
        .glass(padding: 14)
    }

    private func total(_ icon: String, _ color: Color, _ value: Double, _ label: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(color)
            AnimatedNumber(value: value.rounded()).font(.system(size: 18, weight: .bold, design: .rounded))
            Text(label).font(.system(size: 11)).foregroundStyle(Theme.sub)
        }
        .frame(maxWidth: .infinity)
    }

    private func gymBanner(_ start: Date) -> some View {
        Button { router.tab = .gym } label: {
            HStack(spacing: 12) {
                IconChip(icon: "dumbbell.fill", color: Theme.purple)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Estás en el gimnasio").font(.system(size: 16, weight: .bold))
                    TimelineView(.periodic(from: .now, by: 30)) { _ in
                        Text("Desde las \(start.formatted(date: .omitted, time: .shortened)) · \(Fmt.minutes(Date().timeIntervalSince(start) / 60))")
                            .font(.system(size: 13)).foregroundStyle(Theme.sub)
                    }
                }
                Spacer()
                PulseDot(color: Theme.purple)
            }
            .foregroundStyle(.white)
            .glass(padding: 14, border: Theme.purple.opacity(0.4))
        }
        .buttonStyle(PressStyle())
    }
}

// MARK: - Agua

struct WaterCard: View {
    @ObservedObject private var profile = Profile.shared
    @ObservedObject private var router = Router.shared

    var body: some View {
        let goal = profile.waterGoal
        let n = max(goal / 250, 1)
        let done = min(profile.waterToday / 250, n)
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                IconChip(icon: "drop.fill", color: Theme.blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Agua").font(.system(size: 16, weight: .bold))
                    HStack(spacing: 0) {
                        AnimatedNumber(value: Double(profile.waterToday))
                        Text(" de \(goal) ml")
                    }
                    .font(.system(size: 13)).foregroundStyle(Theme.sub)
                }
                Spacer()
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { profile.addWater(250) }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    let reached = profile.waterToday >= goal
                    router.show(Toast(icon: "drop.fill",
                                      text: reached ? "Llegaste a tu meta de agua" : "Sumaste 250 ml de agua",
                                      color: Theme.blue))
                } label: {
                    Label("250 ml", systemImage: "plus")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.blue)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(Theme.blue.opacity(0.14), in: Capsule())
                }
                .buttonStyle(PressStyle())
            }
            HStack(spacing: 4) {
                ForEach(0..<n, id: \.self) { i in
                    Capsule()
                        .fill(i < done
                              ? AnyShapeStyle(LinearGradient(colors: [Theme.sky, Theme.blue], startPoint: .leading, endPoint: .trailing))
                              : AnyShapeStyle(Theme.blue.opacity(0.14)))
                        .frame(height: 8)
                        .shadow(color: i < done ? Theme.blue.opacity(0.5) : .clear, radius: 4)
                        .animation(.easeOut(duration: 0.4).delay(Double(i) * 0.03), value: done)
                }
            }
        }
        .glass()
    }
}

// MARK: - Tarjeta del Coach

struct CoachCard: View {
    let report: CoachReport
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    IconChip(icon: "sparkles", color: Theme.magenta, size: 36)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Coach IA").font(.system(size: 16, weight: .bold))
                        Text(report.byAI ? "Análisis de tu semana" : "Tu semana en resumen")
                            .font(.system(size: 12)).foregroundStyle(Theme.sub)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.sub)
                }
                Text(report.summary)
                    .font(.system(size: 15))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if let tip = report.tips.first {
                    HStack(alignment: .top, spacing: 10) {
                        IconChip(icon: tip.icon, color: tip.color, size: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tip.category.uppercased()).font(.system(size: 10, weight: .bold)).tracking(0.6).foregroundStyle(tip.color)
                            Text(tip.title).font(.system(size: 14, weight: .semibold))
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                if report.tips.count > 1 {
                    HStack(spacing: 6) {
                        ForEach(report.tips.dropFirst()) { t in Circle().fill(t.color).frame(width: 7, height: 7) }
                        Text("\(report.tips.count - 1) tips más").font(.system(size: 12)).foregroundStyle(Theme.sub)
                    }
                }
            }
            .foregroundStyle(.white)
            .glass(border: Theme.magenta.opacity(0.28))
        }
        .buttonStyle(PressStyle())
    }
}
