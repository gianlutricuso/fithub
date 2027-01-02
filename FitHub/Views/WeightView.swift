import SwiftUI
import SwiftData
import Charts

/// Peso corporal: registro, tendencia y gasto real estimado.
struct WeightView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WeightEntry.date, order: .reverse) private var entries: [WeightEntry]
    @Query private var foods: [FoodEntry]
    @ObservedObject private var p = Profile.shared
    @State private var kg = Profile.shared.weight
    @State private var date = Date()
    @FocusState private var typing: Bool

    private var points: [WeightPoint] { entries.map { WeightPoint(date: $0.date, kg: $0.kg) } }
    /// Últimas 4 semanas.
    private var recent: [WeightPoint] { points.filter { $0.date > Date().addingTimeInterval(-28 * 86400) } }

    /// Calorías de los días cargados del mismo período. Menos de 800 kcal es un día a medio cargar.
    private var dailyKcal: [Double] {
        guard let first = recent.map(\.date).min() else { return [] }
        let cal = Calendar.current
        let days = Dictionary(grouping: foods.filter { $0.date >= cal.startOfDay(for: first) && !cal.isDateInToday($0.date) }) {
            cal.startOfDay(for: $0.date)
        }
        return days.values.map { $0.reduce(0) { $0 + $1.calories } }.filter { $0 >= 800 }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    entryCard
                    if entries.count > 1 { chartCard }
                    expenditureCard
                    if !entries.isEmpty { list }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(AppBackground())
            .navigationTitle("Peso")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } } }
        }
        .foregroundStyle(Theme.text)
        .modifier(ToastHost())
        .onAppear {
            if Demo.open == "undo", let e = entries.first {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    Trash.remove([e], copies: [e.copy], text: "Peso eliminado", in: context) { syncProfile() }
                }
            }
        }
    }

    private var entryCard: some View {
        VStack(spacing: 12) {
            HStack(spacing: 18) {
                step("−", -0.1)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    TextField("0", value: $kg, format: .number.precision(.fractionLength(0...1)))
                        .keyboardType(.decimalPad).focused($typing)
                        .multilineTextAlignment(.center).fixedSize()
                        .scaled(44, .heavy, digits: true)
                    Text("kg").scaled(18, .semibold).foregroundStyle(Theme.sub)
                }
                step("+", 0.1)
            }
            DatePicker("Fecha", selection: $date, in: ...Date.now, displayedComponents: .date).scaled(15)
            Button("Guardar peso") { save() }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!(30...300).contains(kg))
        }
        .glass()
    }

    private func step(_ label: String, _ delta: Double) -> some View {
        Button { kg = ((kg + delta) * 10).rounded() / 10 } label: {
            Text(label).scaled(26).frame(width: 46, height: 46).background(GlassSurface(radius: 23))
        }
        .buttonStyle(PressStyle())
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(delta < 0 ? "Bajar 100 gramos" : "Subir 100 gramos")
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Evolución").scaled(16, .bold)
                Spacer()
                if let w = WeightTrend.kgPerWeek(recent) {
                    Text(verbatim: String(format: "%+.1f kg por semana", w))
                        .scaled(13, .semibold).foregroundStyle(Theme.green)
                }
            }
            Chart(entries) { e in
                LineMark(x: .value("Fecha", e.date), y: .value("kg", e.kg)).foregroundStyle(Theme.green)
                PointMark(x: .value("Fecha", e.date), y: .value("kg", e.kg)).foregroundStyle(Theme.green)
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(height: 180)
        }
        .glass()
    }

    @ViewBuilder private var expenditureCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Tu gasto real").scaled(16, .bold)
            if let real = WeightTrend.realExpenditure(points: recent, dailyKcal: dailyKcal) {
                let plan = p.plan(tdee: real)
                Text(verbatim: "Según lo que comiste y cómo cambió tu peso, gastás unas \(Int((real / 10).rounded() * 10)) kcal por día. Para tu objetivo te corresponden \(Int(plan.kcal)) kcal (hoy tenés \(Int(p.plan.kcal))).")
                    .scaled(14).foregroundStyle(Theme.sub)
                Button("Usar \(Int(plan.kcal)) kcal como meta") {
                    p.use(plan)
                    WidgetBridge.refresh(context: context)
                }
                .buttonStyle(TintButtonStyle(color: Theme.green))
                Text("Es una estimación: vale si cargaste casi todo lo que comiste.").scaled(12).foregroundStyle(Theme.sub)
            } else {
                Text("Con dos semanas de peso (4 registros o más) y 10 días de comidas cargadas calculo cuánto gastás de verdad y ajusto tu meta.")
                    .scaled(14).foregroundStyle(Theme.sub)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass()
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(entries.prefix(60)) { e in
                HStack {
                    Text(Fmt.day(e.date)).scaled(15)
                    Spacer()
                    Text(verbatim: "\(e.kg.formatted()) kg").scaled(15, .bold, digits: true)
                    Button {
                        Trash.remove([e], copies: [e.copy], text: "Peso eliminado", in: context) { syncProfile() }
                    } label: {
                        Text("Borrar").scaled(13).foregroundStyle(Theme.pink)
                            .padding(.leading, 18)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: "Borrar el peso de \(Fmt.day(e.date))"))
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
        .glass(padding: 0)
    }

    private func save() {
        typing = false
        let cal = Calendar.current
        // Un registro por día: si ya había uno, lo reemplaza.
        if let same = entries.first(where: { cal.isDate($0.date, inSameDayAs: date) }) {
            same.kg = kg
        } else {
            context.insert(WeightEntry(date: date, kg: kg))
        }
        try? context.save()
        syncProfile()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    /// El perfil usa siempre el último peso registrado.
    private func syncProfile() {
        var newest = FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        newest.fetchLimit = 1
        if let last = try? context.fetch(newest).first { p.weight = last.kg }
        WidgetBridge.refresh(context: context)
    }
}
