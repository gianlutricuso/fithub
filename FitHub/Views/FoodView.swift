import SwiftUI
import SwiftData

struct FoodView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \FoodEntry.date, order: .reverse) private var foods: [FoodEntry]
    @ObservedObject private var profile = Profile.shared
    @ObservedObject private var router = Router.shared

    private var plan: Plan { profile.plan }
    private var today: [FoodEntry] {
        foods.filter { Calendar.current.isDateInToday($0.date) }.sorted { $0.date < $1.date }
    }
    private var total: Double { today.reduce(0.0) { $0 + $1.calories } }

    private var last7: [(day: Date, kcal: Double)] {
        let cal = Calendar.current
        return (0..<7).reversed().map { (off: Int) -> (day: Date, kcal: Double) in
            let day = cal.startOfDay(for: cal.date(byAdding: .day, value: -off, to: .now) ?? .now)
            let sum = foods.filter { cal.isDate($0.date, inSameDayAs: day) }.reduce(0.0) { $0 + $1.calories }
            return (day: day, kcal: sum)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    ScreenHeader(kicker: "\(Int(total)) de \(Int(plan.kcal)) kcal", title: "Comida",
                                 trailing: AnyView(RoundGlassButton(icon: "plus", color: Theme.green, bold: true) {
                                     router.showAddFood = true
                                 }))
                        .rise(0)

                    summaryCard.rise(1)
                    weekCard.rise(2)
                    SectionLabel("Hoy")
                    todayCard.rise(3)
                }
                .page()
            }
            .screen()
        }
    }

    private var summaryCard: some View {
        let left = plan.kcal - total
        return HStack(spacing: 16) {
            ZStack {
                DayRings(kcal: plan.kcal > 0 ? total / plan.kcal : 0, full: false)
                Text(verbatim: "\(plan.kcal > 0 ? Int((total / plan.kcal * 100).rounded()) : 0)%")
                    .font(.system(size: 18, weight: .heavy).monospacedDigit())
            }
            .frame(width: 96, height: 96)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: left >= 0 ? "Quedan \(Int(left)) kcal" : "Excedido \(Int(-left)) kcal")
                    .font(.system(size: 17, weight: .bold))
                Text(verbatim: "Meta: \(profile.goal.title.lowercased())")
                    .font(.system(size: 13)).foregroundStyle(Theme.sub)
                    .padding(.top, 2).padding(.bottom, 10)
                HStack(spacing: 12) {
                    macro("P", today.reduce(0) { $0 + $1.protein }, plan.protein, Theme.pink)
                    macro("C", today.reduce(0) { $0 + $1.carbs }, plan.carbs, Theme.orange)
                    macro("G", today.reduce(0) { $0 + $1.fat }, plan.fat, Theme.blue)
                }
                .lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .glass()
    }

    private func macro(_ letter: String, _ v: Double, _ goal: Double, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Text(letter).fontWeight(.bold).foregroundStyle(color)
            Text(verbatim: "\(Int(v))/\(Int(goal))")
        }
        .font(.system(size: 12))
    }

    private var weekCard: some View {
        let days = last7
        let maxValue = max(plan.kcal * 1.2, days.map(\.kcal).max() ?? 0)
        return VStack(spacing: 12) {
            HStack {
                Text("Últimos 7 días").font(.system(size: 16, weight: .bold))
                Spacer()
                Text(verbatim: "meta \(Int(plan.kcal))").font(.system(size: 13)).foregroundStyle(Theme.sub)
            }
            DayBars(bars: days.map { d in
                DayBar(label: DayBars.label(d.day), value: d.kcal,
                       colors: d.kcal > plan.kcal ? Theme.overColors : Theme.kcalColors)
            }, maxValue: maxValue, height: 82, goal: plan.kcal)
        }
        .glass()
    }

    @ViewBuilder private var todayCard: some View {
        let list = today
        if list.isEmpty {
            VStack(spacing: 10) {
                IconChip(icon: "camera", color: Theme.green, size: 56, iconSize: 28)
                Text("Todavía no cargaste nada hoy").font(.system(size: 16, weight: .semibold))
                Text("Sacale una foto a tu plato y la IA calcula calorías y macros.")
                    .font(.system(size: 13)).foregroundStyle(Theme.sub).multilineTextAlignment(.center)
            }
            .glass(padding: 24)
        } else {
            VStack(spacing: 0) {
                ForEach(list) { e in
                    FoodRow(entry: e)
                        .contentShape(Rectangle())
                        .contextMenu {
                            Button(SavedMeals.shared.contains(e.name) ? "Actualizar la guardada" : "Guardar para repetir") {
                                keep(e)
                            }
                            Button("Eliminar", role: .destructive) { delete(e) }
                        }
                    if e.id != list.last?.id { Hairline() }
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 4)
            .glass(padding: 0)
        }
    }

    @MainActor
    private func keep(_ e: FoodEntry) {
        SavedMeals.shared.keep(name: e.name, calories: e.calories, protein: e.protein, carbs: e.carbs, fat: e.fat)
        Router.shared.show(Toast(icon: "check", text: "Guardada para repetir"))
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

    /// Ilustración estable según la comida.
    private var art: Int {
        switch entry.meal {
        case "Almuerzo", "Cena": return 0
        case "Desayuno": return 2
        default: return 1
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            if let data = entry.imageData, let img = UIImage(data: data) {
                Image(uiImage: img).resizable().scaledToFill()
                    .frame(width: 46, height: 46)
                    .clipShape(Circle())
            } else {
                PlateArt(kind: art)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entry.name).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                    if entry.viaClaude { Ic("sparkle", 14).foregroundStyle(Theme.pink) }
                }
                Text(verbatim: "\(entry.meal) · P \(Int(entry.protein)) · C \(Int(entry.carbs)) · G \(Int(entry.fat))")
                    .font(.system(size: 12)).foregroundStyle(Theme.sub).lineLimit(1)
            }
            Spacer(minLength: 4)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(verbatim: "\(Int(entry.calories))").font(.system(size: 16, weight: .bold).monospacedDigit())
                Text("kcal").font(.system(size: 11)).foregroundStyle(Theme.sub)
            }
            .fixedSize()
        }
        .padding(.vertical, 11)
    }
}
