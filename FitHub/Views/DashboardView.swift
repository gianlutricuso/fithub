import SwiftUI
import SwiftData

struct DashboardView: View {
    @Environment(\.modelContext) private var context
    @Query private var foods: [FoodEntry]
    @Query private var workouts: [Workout]
    @Query(sort: \GymVisit.arrival, order: .reverse) private var visits: [GymVisit]
    @ObservedObject private var health = HealthService.shared
    @ObservedObject private var gym = GymMonitor.shared
    @AppStorage("calorieGoal") private var goal: Double = 2200
    @AppStorage("weightKg") private var weight: Double = 75

    @State private var showSettings = false
    @State private var showAddFood = false

    private var snap: FitSnapshot {
        Stats.snapshot(foods: foods, workouts: workouts, visits: visits, goal: goal,
                       weight: weight, steps: health.steps, healthActive: health.activeCalories)
    }
    private var todayWorkouts: [Workout] {
        workouts.filter { Calendar.current.isDateInToday($0.startDate) }
            .sorted { $0.startDate > $1.startDate }
    }
    private var refreshKey: String {
        "\(foods.count)-\(workouts.count)-\(visits.count)-\(health.steps)-\(Int(health.activeCalories))-\(Int(goal))"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    ringCard
                    macroCard
                    if let start = gym.openVisitStart { gymBanner(start) }
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        StatCard(icon: "figure.walk", title: "Pasos", value: "\(snap.steps)", tint: .blue)
                        StatCard(icon: "flame.fill", title: "Activas", value: Fmt.kcal(snap.caloriesOut),
                                 unit: "kcal", tint: .orange)
                        StatCard(icon: "map.fill", title: "Recorrido hoy",
                                 value: String(format: "%.1f", snap.distanceKm), unit: "km", tint: .green)
                        StatCard(icon: "dumbbell.fill", title: "Gym semana",
                                 value: "\(snap.gymMinutesWeek)", unit: "min", tint: .purple)
                    }
                    todaySection
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Hoy")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                }
            }
            .sheet(isPresented: $showSettings) { NavigationStack { SettingsView() } }
            .sheet(isPresented: $showAddFood) { NavigationStack { AddFoodView() } }
            .refreshable { await health.refreshToday() }
            .task(id: refreshKey) { WidgetBridge.refresh(context: context) }
        }
    }

    // MARK: Secciones

    private var ringCard: some View {
        VStack(spacing: 14) {
            ZStack {
                CalorieRing(progress: snap.progress, lineWidth: 22)
                VStack(spacing: 2) {
                    Text(Fmt.kcal(snap.caloriesIn))
                        .font(.system(size: 48, weight: .bold, design: .rounded))
                    Text("de \(Int(goal)) kcal").font(.subheadline).foregroundStyle(.secondary)
                    Text(snap.remaining >= 0 ? "Te quedan \(Int(snap.remaining))"
                                              : "Te pasaste \(Int(-snap.remaining))")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(snap.remaining >= 0 ? Color.green : Color.orange)
                }
            }
            .frame(width: 240, height: 240)

            HStack {
                column("Comida", Fmt.kcal(snap.caloriesIn), "fork.knife", .green)
                column("Ejercicio", Fmt.kcal(snap.caloriesOut), "flame.fill", .orange)
                column("Neto", Fmt.kcal(snap.caloriesIn - snap.caloriesOut), "equal.circle", .blue)
            }

            Button { showAddFood = true } label: {
                Label("Agregar comida", systemImage: "camera.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
    }

    private func column(_ title: String, _ value: String, _ icon: String, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Image(systemName: icon).foregroundStyle(color)
            Text(value).font(.system(.headline, design: .rounded))
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var macroCard: some View {
        HStack {
            MacroPill(letter: "P", name: "Proteína", grams: snap.protein, color: .red)
            MacroPill(letter: "C", name: "Carbos", grams: snap.carbs, color: .orange)
            MacroPill(letter: "G", name: "Grasas", grams: snap.fat, color: .purple)
        }
        .padding(.vertical, 14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private func gymBanner(_ start: Date) -> some View {
        HStack {
            Image(systemName: "dumbbell.fill").foregroundStyle(.purple)
            TimelineView(.periodic(from: .now, by: 30)) { _ in
                Text("En el gimnasio · \(Fmt.minutes(Date().timeIntervalSince(start) / 60))")
                    .font(.subheadline.weight(.semibold))
            }
            Spacer()
        }
        .padding(14)
        .background(Color.purple.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
    }

    private var todaySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Entrenamientos de hoy").font(.headline)
            if todayWorkouts.isEmpty {
                Text("Todavía no registraste ninguno. ¡Andá a la pestaña Entrenar!")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(todayWorkouts) { w in
                    NavigationLink { WorkoutDetailView(workout: w) } label: { WorkoutRow(workout: w) }
                        .buttonStyle(.plain)
                    if w.id != todayWorkouts.last?.id { Divider() }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}
