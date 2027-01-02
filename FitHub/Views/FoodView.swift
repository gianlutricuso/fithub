import SwiftUI
import SwiftData

struct FoodView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \FoodEntry.date, order: .reverse) private var foods: [FoodEntry]
    @ObservedObject private var profile = Profile.shared
    @ObservedObject private var router = Router.shared

    private var plan: Plan { profile.plan }
    /// Días hacia atrás que se están viendo; 0 = hoy.
    @State private var back = Demo.open == "yesterday" ? 1 : 0
    @State private var editing: FoodEntry?

    private var day: Date { Calendar.current.date(byAdding: .day, value: -back, to: .now) ?? .now }
    private var today: [FoodEntry] {
        foods.filter { Calendar.current.isDate($0.date, inSameDayAs: day) }.sorted { $0.date < $1.date }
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
                                 trailing: AnyView(RoundGlassButton(icon: "plus", label: "Agregar comida", color: Theme.green, bold: true) { addFood() }))
                        .rise(0)

                    dayPicker.rise(1)
                    summaryCard.rise(1)
                    todayCard.rise(2)
                    weekCard.rise(3)
                }
                .page()
            }
            .screen()
            .sheet(item: $editing) { FoodEditView(entry: $0) }
            .onAppear { if Demo.open == "edit-food" { editing = today.first } }
        }
    }

    private func addFood() {
        router.foodDay = back == 0 ? nil : day
        router.showAddFood = true
    }

    // MARK: Día

    private var dayPicker: some View {
        HStack(spacing: 0) {
            dayStep(1, "Día anterior")
            Button { withAnimation { back = 0 } } label: {
                VStack(spacing: 1) {
                    Text(Fmt.day(day)).scaled(16, .bold)
                    if back > 0 { Text("Volver a hoy").scaled(12, .semibold).foregroundStyle(Theme.green) }
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .disabled(back == 0)
            dayStep(-1, "Día siguiente").disabled(back == 0).opacity(back == 0 ? 0.3 : 1)
        }
        .foregroundStyle(Theme.text)
        .glass(radius: 22, padding: 2)
    }

    private func dayStep(_ delta: Int, _ label: String) -> some View {
        Button { withAnimation { back = max(back + delta, 0) } } label: {
            Ic("chev", 18, bold: true)
                .rotationEffect(.degrees(delta > 0 ? 180 : 0))
                .frame(width: 52, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }

    private var summaryCard: some View {
        let left = plan.kcal - total
        return HStack(spacing: 16) {
            ZStack {
                DayRings(kcal: plan.kcal > 0 ? total / plan.kcal : 0, full: false)
                Text(verbatim: "\(plan.kcal > 0 ? Int((total / plan.kcal * 100).rounded()) : 0)%")
                    .scaled(18, .heavy, digits: true)
                    .dynamicTypeSize(...DynamicTypeSize.large)
            }
            .frame(width: 96, height: 96)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: left >= 0 ? "\(back == 0 ? "Quedan" : "Te quedaron") \(Int(left)) kcal" : "Excedido \(Int(-left)) kcal")
                    .scaled(17, .bold)
                Text(verbatim: "Meta: \(profile.goal.title.lowercased())")
                    .scaled(13).foregroundStyle(Theme.sub)
                    .padding(.top, 2).padding(.bottom, 10)
                AdaptiveRow(spacing: 12, alignment: .leading) {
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
        .scaled(12)
    }

    private var weekCard: some View {
        let days = last7
        let maxValue = max(plan.kcal * 1.2, days.map(\.kcal).max() ?? 0)
        return VStack(spacing: 12) {
            HStack {
                Text("Últimos 7 días").scaled(16, .bold)
                Spacer()
                Text(verbatim: "meta \(Int(plan.kcal))").scaled(13).foregroundStyle(Theme.sub)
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
                Text(back == 0 ? "Todavía no cargaste nada hoy" : "No cargaste nada este día").scaled(16, .semibold)
                Text("Sacale una foto a tu plato y la IA calcula calorías y macros.")
                    .scaled(13).foregroundStyle(Theme.sub).multilineTextAlignment(.center)
                Button("Agregar comida") { addFood() }.buttonStyle(TintButtonStyle(color: Theme.green))
            }
            .glass(padding: 24)
        } else {
            VStack(spacing: 0) {
                ForEach(list) { e in
                    Button { editing = e } label: { FoodRow(entry: e).contentShape(Rectangle()) }
                        .buttonStyle(.plain)
                        .accessibilityHint("Editar")
                        .contextMenu {
                            Button("Editar") { editing = e }
                            Button(SavedMeals.shared.contains(e.name) ? "Actualizar la guardada" : "Guardar para repetir") {
                                keep(e)
                            }
                            Button("Eliminar", role: .destructive) { e.moveToTrash(context) }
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
                    Text(entry.name).scaled(16, .semibold).lineLimit(2)
                    if entry.viaClaude { Ic("sparkle", 14).foregroundStyle(Theme.pink) }
                }
                Text(verbatim: "\(entry.meal) · P \(Int(entry.protein)) · C \(Int(entry.carbs)) · G \(Int(entry.fat))")
                    .scaled(12).foregroundStyle(Theme.sub).lineLimit(2)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(verbatim: "\(Int(entry.calories))").scaled(16, .bold, digits: true)
                Text("kcal").scaled(11).foregroundStyle(Theme.sub)
            }
            .fixedSize()
            Ic("chev", 14).foregroundStyle(Theme.faint)
        }
        .padding(.vertical, 11)
    }
}
