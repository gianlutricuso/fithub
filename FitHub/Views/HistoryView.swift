import SwiftUI
import SwiftData
import Charts

struct HistoryView: View {
    private enum Metric: String, CaseIterable, Identifiable {
        case km = "Recorridos", gym = "Gimnasio"
        var id: String { rawValue }
    }

    @Environment(\.modelContext) private var context
    @Query(sort: \Workout.startDate, order: .reverse) private var workouts: [Workout]
    @Query private var visits: [GymVisit]
    @State private var filter: ActivityKind?
    @State private var period = HistoryPeriod.week
    @State private var metric = Metric.km

    private var filtered: [Workout] {
        guard let filter else { return workouts }
        return workouts.filter { $0.kind == filter }
    }

    private var items: [(date: Date, value: Double)] {
        metric == .km ? filtered.map { (date: $0.startDate, value: $0.distanceMeters / 1000) }
                      : visits.map { (date: $0.arrival, value: $0.minutes / 60) }
    }
    private var unit: String { metric == .km ? "km" : "h" }

    var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    Picker("Qué ver", selection: $metric) { ForEach(Metric.allCases) { Text($0.rawValue).tag($0) } }
                    Picker("Período", selection: $period) { ForEach(HistoryPeriod.allCases) { Text($0.rawValue).tag($0) } }
                    if metric == .km {
                        Picker("Filtro", selection: $filter) {
                            Text("Todo").tag(ActivityKind?.none)
                            ForEach(ActivityKind.allCases) { Text($0.title).tag(ActivityKind?.some($0)) }
                        }
                    }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }

            chartSection
            recordsSection

            if metric == .km {
                Section("Entrenamientos") {
                    if filtered.isEmpty {
                        Text("Sin entrenamientos todavía.").foregroundStyle(Theme.sub)
                    }
                    ForEach(filtered) { w in
                        NavigationLink { WorkoutDetailView(workout: w) } label: { WorkoutRow(workout: w) }
                    }
                    .onDelete { offsets in
                        let list = filtered
                        for i in offsets { context.delete(list[i]) }
                        try? context.save()
                        WidgetBridge.refresh(context: context)
                    }
                }
                .listRowBackground(Color.white.opacity(0.06))
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle("Historial")
        .navigationBarTitleDisplayMode(.large)
        .toolbar(.visible, for: .navigationBar)
        .padding(.bottom, 70)
    }

    private var chartSection: some View {
        let cal = Calendar.current
        let data = items
        let bars = HistoryLogic.buckets(data, edges: HistoryLogic.edges(period, back: 0, now: .now, calendar: cal))
        let total = bars.reduce(0) { $0 + $1.value }
        let before = HistoryLogic.previousTotal(data, period, now: .now, calendar: cal)
        let colors = metric == .km ? [Theme.lime, Theme.green] : [Theme.magenta, Theme.purple]
        return Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(CountingText.format(total, decimals: 1, grouped: true)).font(.system(size: 30, weight: .heavy))
                    Text(unit).foregroundStyle(Theme.sub)
                    Spacer()
                    if before > 0 {
                        let change = Int(((total / before - 1) * 100).rounded())
                        Text(verbatim: "\(change > 0 ? "+" : "")\(change)% vs. período anterior")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(change >= 0 ? Theme.green : Theme.orange)
                    }
                }
                Chart(bars) { b in
                    BarMark(x: .value("Fecha", b.start, unit: period == .year ? .month : .day), y: .value(unit, b.value))
                        .foregroundStyle(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
                        .cornerRadius(4)
                }
                .chartXAxis {
                    switch period {
                    case .week:
                        AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow).locale(Fmt.locale)) }
                    case .month:
                        AxisMarks(values: .stride(by: .day, count: 7)) { _ in AxisValueLabel(format: .dateTime.day().month(.defaultDigits).locale(Fmt.locale)) }
                    case .year:
                        AxisMarks(values: .stride(by: .month)) { _ in AxisValueLabel(format: .dateTime.month(.narrow).locale(Fmt.locale)) }
                    }
                }
                .frame(height: 160)
            }
            .padding(.vertical, 6)
        } header: {
            Text(period == .week ? "Últimos 7 días" : period == .month ? "Últimos 30 días" : "Últimos 12 meses")
        }
        .listRowBackground(Color.white.opacity(0.06))
    }

    @ViewBuilder private var recordsSection: some View {
        let list = records
        if !list.isEmpty {
            Section("Tus récords") {
                ForEach(list, id: \.title) { r in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.title).font(.system(size: 15, weight: .semibold))
                            Text(Fmt.day(r.date)).font(.system(size: 12)).foregroundStyle(Theme.sub)
                        }
                        Spacer()
                        Text(r.value).font(.system(size: 16, weight: .bold).monospacedDigit())
                    }
                }
            }
            .listRowBackground(Color.white.opacity(0.06))
        }
    }

    /// Las distancias estimadas en bici no cuentan como récord.
    private var records: [(title: String, value: String, date: Date)] {
        var out: [(title: String, value: String, date: Date)] = []
        if metric == .gym {
            if let v = visits.filter({ $0.departure != nil && !$0.needsReview }).max(by: { $0.minutes < $1.minutes }) {
                out.append((title: "Visita más larga", value: Fmt.minutes(v.minutes), date: v.arrival))
            }
            return out
        }
        let valid = filtered.filter { !$0.estimatedDistance }
        for kind in ActivityKind.allCases {
            if let w = valid.filter({ $0.kind == kind && $0.distanceMeters > 0 }).max(by: { $0.distanceMeters < $1.distanceMeters }) {
                out.append((title: "\(kind.title) más larga", value: "\(Fmt.km(w.distanceMeters)) km", date: w.startDate))
            }
        }
        if let w = valid.filter({ $0.kind == .run && $0.distanceMeters >= 1000 })
            .min(by: { ($0.paceSecPerKm ?? .infinity) < ($1.paceSecPerKm ?? .infinity) }) {
            out.append((title: "Carrera más rápida", value: "\(Fmt.pace(w.paceSecPerKm)) min/km", date: w.startDate))
        }
        return out
    }
}
