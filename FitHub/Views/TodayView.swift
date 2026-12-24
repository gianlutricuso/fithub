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
        let w = week
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    ScreenHeader(kicker: Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Fmt.locale)),
                                 title: "Hoy",
                                 trailing: AnyView(RoundGlassButton(icon: "user") { router.tab = .account }))
                        .rise(0)

                    ringCard(s).rise(1)
                    CoachCard(report: Coach.cached() ?? Coach.local(w, goal: profile.goal), score: w.score) {
                        router.showCoach = true
                    }
                    .rise(2)
                    totalsRow(s).rise(3)
                    if let start = gym.openVisitStart { gymBanner(start).rise(4) }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                        StatTile(icon: "steps", title: "Pasos", value: Double(s.steps), grouped: true, color: Theme.blue)
                        StatTile(icon: "flame", title: "Activas", value: s.caloriesOut.rounded(), unit: "kcal", color: Theme.orange)
                        StatTile(icon: "route", title: "Recorrido", value: s.distanceKm, unit: "km", decimals: 1, color: Theme.green)
                        StatTile(icon: "dumbbell", title: "Gym semana", value: Double(s.gymMinutesWeek), unit: "min", color: Theme.purple)
                    }
                    .rise(5)
                    GoalsCard().rise(6)
                    WaterCard().rise(7)
                }
                .page()
            }
            .refreshable { await health.refreshToday() }
            .screen()
        }
    }

    // MARK: Anillo

    private func ringCard(_ s: FitSnapshot) -> some View {
        let left = plan.kcal - s.caloriesIn
        return VStack(spacing: 18) {
            ZStack {
                DayRings(kcal: s.progress,
                         protein: plan.protein > 0 ? s.protein / plan.protein : 0,
                         carbs: plan.carbs > 0 ? s.carbs / plan.carbs : 0,
                         fat: plan.fat > 0 ? s.fat / plan.fat : 0)
                VStack(spacing: 1) {
                    Text("CONSUMIDAS").font(.system(size: 10, weight: .bold)).tracking(0.8).foregroundStyle(Theme.sub)
                    AnimatedNumber(value: s.caloriesIn.rounded())
                        .font(.system(size: 40, weight: .heavy))
                        .tracking(-0.5)
                    Text(verbatim: "de \(Int(plan.kcal)) kcal").font(.system(size: 12)).foregroundStyle(Theme.sub)
                    Text(verbatim: left >= 0 ? "Quedan \(Int(left))" : "Te pasaste \(Int(-left))")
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

            Button { router.showAddFood = true } label: { IconText(icon: "camera", text: "Agregar comida") }
                .buttonStyle(PrimaryButtonStyle())
        }
        .padding(.top, 4)
        .glass(padding: 18)
    }

    private func totalsRow(_ s: FitSnapshot) -> some View {
        HStack(spacing: 0) {
            total("food", Theme.green, s.caloriesIn, "Comida")
            VerticalHairline()
            total("flame", Theme.orange, s.caloriesOut, "Ejercicio")
            VerticalHairline()
            total("balance", Theme.blue, s.caloriesIn - s.caloriesOut, "Neto")
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 8)
        .glass(padding: 0)
    }

    private func total(_ icon: String, _ color: Color, _ value: Double, _ label: String) -> some View {
        VStack(spacing: 3) {
            Ic(icon, 18).foregroundStyle(color)
            AnimatedNumber(value: value.rounded()).font(.system(size: 18, weight: .bold))
            Text(label).font(.system(size: 11)).foregroundStyle(Theme.sub)
        }
        .frame(maxWidth: .infinity)
    }

    private func gymBanner(_ start: Date) -> some View {
        Button { router.tab = .gym } label: {
            HStack(spacing: 12) {
                IconChip(icon: "dumbbell", color: Theme.purple, iconSize: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Estás en el gimnasio").font(.system(size: 16, weight: .bold))
                    TimelineView(.periodic(from: .now, by: 30)) { _ in
                        Text(verbatim: "Desde las \(Fmt.clock(start)) · \(Fmt.minutes(Date().timeIntervalSince(start) / 60))")
                            .font(.system(size: 13)).foregroundStyle(Theme.sub)
                    }
                }
                Spacer()
                PulseDot(color: Theme.purple)
            }
            .foregroundStyle(Theme.text)
            .glass(border: Theme.purple.opacity(0.4))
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
                IconChip(icon: "drop", color: Theme.blue)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Agua").font(.system(size: 16, weight: .bold))
                    HStack(spacing: 0) {
                        AnimatedNumber(value: Double(profile.waterToday))
                        Text(verbatim: " de \(goal) ml")
                    }
                    .font(.system(size: 13)).foregroundStyle(Theme.sub)
                }
                Spacer()
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { profile.addWater(250) }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    let reached = profile.waterToday >= goal
                    router.show(Toast(icon: "drop",
                                      text: reached ? "Llegaste a tu meta de agua" : "Sumaste 250 ml de agua",
                                      color: Theme.blue))
                } label: {
                    IconText(icon: "plus", text: "250 ml", size: 16)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.blue)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .background(.white.opacity(0.08), in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.08), lineWidth: 1))
                }
                .buttonStyle(PressStyle())
            }
            HStack(spacing: 4) {
                ForEach(0..<n, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 4)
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
    let score: Int
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Ic("sparkle", 20, bold: true)
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(Theme.ai, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .shadow(color: Theme.magenta.opacity(0.4), radius: 8, y: 4)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Coach IA").font(.system(size: 16, weight: .bold))
                        Text(verbatim: "Tu semana · \(score)/100").font(.system(size: 12)).foregroundStyle(Theme.sub)
                    }
                    Spacer()
                    Ic("chev", 18).foregroundStyle(Theme.faint)
                }
                if let tip = report.tips.first {
                    HStack(alignment: .top, spacing: 10) {
                        RoundedRectangle(cornerRadius: 2).fill(tip.color).frame(width: 3)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tip.category.uppercased()).font(.system(size: 11, weight: .bold)).tracking(0.5).foregroundStyle(tip.color)
                            Text(tip.title).font(.system(size: 16, weight: .semibold))
                                .fixedSize(horizontal: false, vertical: true)
                            Text(tip.body).font(.system(size: 13)).foregroundStyle(Theme.sub)
                                .lineSpacing(2)
                                .lineLimit(2)
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                if report.tips.count > 1 {
                    HStack(spacing: 6) {
                        ForEach(report.tips.dropFirst()) { t in Circle().fill(t.color).frame(width: 7, height: 7) }
                        Text(verbatim: report.tips.count == 2 ? "1 tip más" : "\(report.tips.count - 1) tips más")
                            .font(.system(size: 12)).foregroundStyle(Theme.sub)
                            .padding(.leading, 2)
                    }
                }
            }
            .foregroundStyle(Theme.text)
            .padding(16)
            .frame(maxWidth: .infinity)
            .background {
                ZStack {
                    GlassSurface()
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(LinearGradient(stops: [.init(color: Theme.orange.opacity(0.13), location: 0),
                                                     .init(color: Theme.magenta.opacity(0.07), location: 0.5),
                                                     .init(color: Theme.purple.opacity(0.13), location: 1)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                }
            }
        }
        .buttonStyle(PressStyle())
    }
}
