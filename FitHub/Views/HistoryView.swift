import SwiftUI
import SwiftData
import Charts

struct HistoryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Workout.startDate, order: .reverse) private var workouts: [Workout]
    @State private var filter: ActivityKind?

    private var filtered: [Workout] {
        guard let filter else { return workouts }
        return workouts.filter { $0.kind == filter }
    }

    private var daily: [(day: Date, km: Double)] {
        let cal = Calendar.current
        return (0..<7).reversed().map { off -> (day: Date, km: Double) in
            let day = cal.startOfDay(for: cal.date(byAdding: .day, value: -off, to: .now) ?? .now)
            let meters = filtered.filter { cal.isDate($0.startDate, inSameDayAs: day) }
                .reduce(0.0) { $0 + $1.distanceMeters }
            return (day: day, km: meters / 1000)
        }
    }

    private var weekKm: Double { daily.reduce(0.0) { $0 + $1.km } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Filtro", selection: $filter) {
                        Text("Todo").tag(ActivityKind?.none)
                        ForEach(ActivityKind.allCases) { Text($0.title).tag(ActivityKind?.some($0)) }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Últimos 7 días · \(String(format: "%.1f", weekKm)) km") {
                    Chart(daily, id: \.day) { d in
                        BarMark(x: .value("Día", d.day, unit: .day), y: .value("km", d.km))
                            .foregroundStyle(Color.green.gradient)
                            .cornerRadius(4)
                    }
                    .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow)) } }
                    .frame(height: 140)
                }

                Section("Entrenamientos") {
                    if filtered.isEmpty {
                        Text("Sin entrenamientos todavía.").foregroundStyle(.secondary)
                    }
                    ForEach(filtered) { w in
                        NavigationLink { WorkoutDetailView(workout: w) } label: { WorkoutRow(workout: w) }
                    }
                    .onDelete { offsets in
                        for i in offsets { context.delete(filtered[i]) }
                        try? context.save()
                        WidgetBridge.refresh(context: context)
                    }
                }
            }
            .navigationTitle("Historial")
        }
    }
}
