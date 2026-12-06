import SwiftUI
import SwiftData
import Charts

struct FoodView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \FoodEntry.date, order: .reverse) private var foods: [FoodEntry]
    @ObservedObject private var profile = Profile.shared
    @ObservedObject private var router = Router.shared

    private var plan: Plan { profile.plan }
    private var today: [FoodEntry] { foods.filter { Calendar.current.isDateInToday($0.date) } }
    private var total: Double { today.reduce(0.0) { $0 + $1.calories } }

    private var last7: [(day: Date, kcal: Double)] {
        let cal = Calendar.current
        return (0..<7).reversed().map { (off: Int) -> (day: Date, kcal: Double) in
            let day = cal.startOfDay(for: cal.date(byAdding: .day, value: -off, to: .now) ?? .now)
            let sum = foods.filter { cal.isDate($0.date, inSameDayAs: day) }.reduce(0.0) { $0 + $1.calories }
            return (day: day, kcal: sum)
        }
    }

    private var groups: [(meal: String, items: [FoodEntry])] {
        let order = Meal.allCases.map(\.rawValue) + ["Snack"]
        return order.compactMap { (m: String) -> (meal: String, items: [FoodEntry])? in
            let items = today.filter { $0.meal == m }.sorted { $0.date < $1.date }
            return items.isEmpty ? nil : (meal: m, items: items)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    ScreenHeader(kicker: "Hoy · \(Int(total)) de \(Int(plan.kcal)) kcal", title: "Comida").rise(0)

                    summaryCard.rise(1)

                    Button { router.showAddFood = true } label: {
                        Label("Sacar foto o describir comida", systemImage: "camera.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .rise(2)

                    if groups.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "fork.knife.circle").font(.system(size: 40, weight: .light)).foregroundStyle(Theme.green)
                            Text("Todavía no cargaste nada hoy").font(.system(size: 16, weight: .semibold))
                            Text("Sacale una foto a tu plato y la IA calcula calorías y macros.")
                                .font(.system(size: 13)).foregroundStyle(Theme.sub).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .glass(padding: 24)
                        .rise(3)
                    }

                    ForEach(Array(groups.enumerated()), id: \.element.meal) { idx, g in
                        VStack(spacing: 0) {
                            HStack {
                                Text(g.meal).font(.system(size: 15, weight: .bold))
                                Spacer()
                                Text("\(Int(g.items.reduce(0) { $0 + $1.calories })) kcal")
                                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.sub)
                            }
                            .padding(.bottom, 6)
                            ForEach(g.items) { e in
                                FoodRow(entry: e)
                                    .contextMenu {
                                        Button(role: .destructive) { delete(e) } label: { Label("Eliminar", systemImage: "trash") }
                                    }
                                if e.id != g.items.last?.id { Divider8() }
                            }
                        }
                        .glass(padding: 14)
                        .rise(3 + idx)
                    }

                    SectionLabel("Últimos 7 días")
                    weekChart.rise(6)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 110)
            }
            .screen()
        }
    }

    private var summaryCard: some View {
        HStack(spacing: 16) {
            ZStack {
                DayRings(kcal: plan.kcal > 0 ? total / plan.kcal : 0, full: false)
                AnimatedNumber(value: total.rounded()).font(.system(size: 17, weight: .heavy, design: .rounded))
            }
            .frame(width: 92, height: 92)
            VStack(alignment: .leading, spacing: 8) {
                let left = plan.kcal - total
                Text(left >= 0 ? "Quedan \(Int(left)) kcal" : "Te pasaste \(Int(-left)) kcal")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(left >= 0 ? Theme.green : Theme.orange)
                macroLine("Proteína", today.reduce(0) { $0 + $1.protein }, plan.protein, Theme.pink)
                macroLine("Carbos", today.reduce(0) { $0 + $1.carbs }, plan.carbs, Theme.orange)
                macroLine("Grasas", today.reduce(0) { $0 + $1.fat }, plan.fat, Theme.blue)
            }
        }
        .glass()
    }

    private func macroLine(_ name: String, _ v: Double, _ goal: Double, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(name).font(.system(size: 12)).foregroundStyle(Theme.sub)
                Spacer()
                Text("\(Int(v))/\(Int(goal)) g").font(.system(size: 12, weight: .semibold).monospacedDigit())
            }
            ProgressBar(value: goal > 0 ? v / goal : 0, color: c, height: 5)
        }
    }

    private var weekChart: some View {
        Chart {
            ForEach(last7, id: \.day) { d in
                BarMark(x: .value("Día", d.day, unit: .day), y: .value("kcal", d.kcal))
                    .foregroundStyle(d.kcal > plan.kcal * 1.1
                                     ? LinearGradient(colors: [Theme.amber, Theme.orange], startPoint: .top, endPoint: .bottom)
                                     : LinearGradient(colors: [Theme.lime, Theme.green], startPoint: .top, endPoint: .bottom))
                    .cornerRadius(5)
            }
            RuleMark(y: .value("Meta", plan.kcal))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
                .foregroundStyle(.white.opacity(0.4))
        }
        .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow)) } }
        .frame(height: 150)
        .glass()
    }

    @MainActor
    private func delete(_ e: FoodEntry) {
        withAnimation {
            context.delete(e)
            try? context.save()
        }
        WidgetBridge.refresh(context: context)
    }
}

struct FoodRow: View {
    let entry: FoodEntry

    var body: some View {
        HStack(spacing: 12) {
            if let data = entry.imageData, let img = UIImage(data: data) {
                Image(uiImage: img).resizable().scaledToFill()
                    .frame(width: 50, height: 50)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
                IconChip(icon: (Meal(rawValue: entry.meal) ?? .snack).icon, color: Theme.green, size: 50)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(entry.name).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                    if entry.viaClaude {
                        Image(systemName: "sparkles").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.magenta)
                    }
                }
                HStack(spacing: 8) {
                    macro("P", entry.protein, Theme.pink)
                    macro("C", entry.carbs, Theme.orange)
                    macro("G", entry.fat, Theme.blue)
                }
            }
            Spacer()
            Text("\(Int(entry.calories))").font(.system(size: 16, weight: .bold, design: .rounded))
            + Text(" kcal").font(.system(size: 12)).foregroundColor(Theme.sub)
        }
        .padding(.vertical, 8)
    }

    private func macro(_ l: String, _ v: Double, _ c: Color) -> some View {
        HStack(spacing: 3) {
            Circle().fill(c).frame(width: 6, height: 6)
            Text("\(l) \(Int(v))").font(.system(size: 12)).foregroundStyle(Theme.sub)
        }
    }
}
