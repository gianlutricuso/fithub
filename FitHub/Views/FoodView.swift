import SwiftUI
import SwiftData
import Charts

struct FoodView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \FoodEntry.date, order: .reverse) private var foods: [FoodEntry]
    @AppStorage("calorieGoal") private var goal: Double = 2200
    @State private var showAdd = false

    private var today: [FoodEntry] {
        foods.filter { Calendar.current.isDateInToday($0.date) }
    }
    private var total: Double { today.reduce(0.0) { $0 + $1.calories } }

    private var last7: [(day: Date, kcal: Double)] {
        let cal = Calendar.current
        return (0..<7).reversed().map { off -> (day: Date, kcal: Double) in
            let day = cal.startOfDay(for: cal.date(byAdding: .day, value: -off, to: .now) ?? .now)
            let sum = foods.filter { cal.isDate($0.date, inSameDayAs: day) }.reduce(0.0) { $0 + $1.calories }
            return (day: day, kcal: sum)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 16) {
                        ZStack {
                            CalorieRing(progress: goal > 0 ? total / goal : 0, lineWidth: 9)
                            Text("\(Int(total))").font(.system(.headline, design: .rounded))
                        }
                        .frame(width: 80, height: 80)
                        VStack(alignment: .leading) {
                            Text("\(Int(total)) / \(Int(goal)) kcal").font(.headline)
                            Text(goal - total >= 0 ? "Quedan \(Int(goal - total)) kcal" : "Excedido por \(Int(total - goal)) kcal")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }

                Section("Últimos 7 días") {
                    Chart {
                        ForEach(last7, id: \.day) { d in
                            BarMark(x: .value("Día", d.day, unit: .day), y: .value("kcal", d.kcal))
                                .foregroundStyle(d.kcal > goal ? Color.orange : Color.green)
                                .cornerRadius(4)
                        }
                        RuleMark(y: .value("Meta", goal))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
                            .foregroundStyle(.secondary)
                    }
                    .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow)) } }
                    .frame(height: 140)
                }

                Section("Hoy") {
                    if today.isEmpty {
                        Text("Sacale una foto a tu comida o contale qué comiste.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(today) { entry in
                        FoodRow(entry: entry)
                    }
                    .onDelete { offsets in
                        for i in offsets { context.delete(today[i]) }
                        try? context.save()
                        WidgetBridge.refresh(context: context)
                    }
                }
            }
            .navigationTitle("Comida")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAdd = true } label: { Image(systemName: "plus.circle.fill") }
                }
            }
            .sheet(isPresented: $showAdd) { NavigationStack { AddFoodView() } }
        }
    }
}

struct FoodRow: View {
    let entry: FoodEntry

    var body: some View {
        HStack(spacing: 12) {
            if let data = entry.imageData, let img = UIImage(data: data) {
                Image(uiImage: img).resizable().scaledToFill()
                    .frame(width: 52, height: 52).clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                Image(systemName: "fork.knife")
                    .frame(width: 52, height: 52)
                    .background(Color.green.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(entry.name).font(.headline).lineLimit(1)
                    if entry.viaClaude { Image(systemName: "sparkles").font(.caption).foregroundStyle(.orange) }
                }
                Text("\(entry.meal) · P \(Int(entry.protein)) · C \(Int(entry.carbs)) · G \(Int(entry.fat))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(Int(entry.calories)) kcal").font(.subheadline.bold())
        }
    }
}
