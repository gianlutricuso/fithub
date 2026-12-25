import SwiftUI
import SwiftData

/// Metas de la semana y rachas, en Hoy.
struct GoalsCard: View {
    @Query private var foods: [FoodEntry]
    @Query private var workouts: [Workout]
    @Query private var visits: [GymVisit]
    @ObservedObject private var p = Profile.shared
    @ObservedObject private var router = Router.shared

    var body: some View {
        let cal = Calendar.current
        let arrivals = visits.map(\.arrival)
        let gymDays = Streak.daysInWeek(arrivals, of: .now, calendar: cal)
        let weekStart = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        let km = workouts.filter { $0.startDate >= weekStart }.reduce(0) { $0 + $1.distanceMeters } / 1000
        let weeks = Streak.weeks(arrivals, goal: p.gymGoal, now: .now, calendar: cal)
        let days = Streak.days(foods.map(\.date), now: .now, calendar: cal)

        Button { router.tab = .account } label: {
            VStack(spacing: 14) {
                HStack {
                    Text("Tu semana").font(.system(size: 16, weight: .bold))
                    Spacer()
                    if weeks > 0 { badge("trophy", weeks == 1 ? "1 semana" : "\(weeks) semanas", Theme.purple) }
                    if days > 0 { badge("flame", days == 1 ? "1 día" : "\(days) días", Theme.orange) }
                }
                row("dumbbell", "Gimnasio", "\(gymDays) de \(p.gymGoal) días", Double(gymDays) / Double(max(p.gymGoal, 1)), Theme.purple)
                row("route", "Recorridos", "\(CountingText.format(km, decimals: 1, grouped: false)) de \(p.kmGoal) km",
                    km / Double(max(p.kmGoal, 1)), Theme.green)
                Text("Trofeo: semanas seguidas cumpliendo tu meta de gym. Llama: días seguidos cargando comidas.")
                    .font(.system(size: 11)).foregroundStyle(Theme.sub)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .multilineTextAlignment(.leading)
            }
            .foregroundStyle(Theme.text)
            .glass()
        }
        .buttonStyle(PressStyle())
    }

    private func badge(_ icon: String, _ text: String, _ color: Color) -> some View {
        IconText(icon: icon, text: text, size: 13)
            .font(.system(size: 12, weight: .bold)).foregroundStyle(color)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(color.opacity(0.14), in: Capsule())
    }

    private func row(_ icon: String, _ title: String, _ value: String, _ progress: Double, _ color: Color) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Ic(icon, 16).foregroundStyle(color)
                Text(title).font(.system(size: 14, weight: .semibold))
                Spacer()
                Text(value).font(.system(size: 13).monospacedDigit()).foregroundStyle(progress >= 1 ? color : Theme.sub)
            }
            ProgressBar(value: progress, color: color)
        }
    }
}

struct GoalSettingsCard: View {
    @Environment(\.modelContext) private var context
    @ObservedObject private var p = Profile.shared

    var body: some View {
        VStack(spacing: 0) {
            SettingRow(icon: "dumbbell", title: "Gimnasio") {
                ValueStepper(text: p.gymGoal == 1 ? "1 día" : "\(p.gymGoal) días",
                             minus: { p.gymGoal = max(1, p.gymGoal - 1) }, plus: { p.gymGoal = min(7, p.gymGoal + 1) })
            }
            Hairline()
            SettingRow(icon: "route", title: "Recorridos") {
                ValueStepper(text: "\(p.kmGoal) km",
                             minus: { p.kmGoal = max(5, p.kmGoal - 5) }, plus: { p.kmGoal = min(300, p.kmGoal + 5) })
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 6)
        .glass(padding: 0)
        .onChange(of: [p.gymGoal, p.kmGoal]) { _, _ in WidgetBridge.refresh(context: context) }
    }
}
