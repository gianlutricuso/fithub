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
        return (0..<7).reversed().map { (off: Int) -> (day: Date, km: Double) in
            let day = cal.startOfDay(for: cal.date(byAdding: .day, value: -off, to: .now) ?? .now)
            let meters = filtered.filter { cal.isDate($0.startDate, inSameDayAs: day) }
                .reduce(0.0) { $0 + $1.distanceMeters }
            return (day: day, km: meters / 1000)
        }
    }

    private var weekKm: Double { daily.reduce(0.0) { $0 + $1.km } }

    var body: some View {
        List {
            Section {
                Picker("Filtro", selection: $filter) {
                    Text("Todo").tag(ActivityKind?.none)
                    ForEach(ActivityKind.allCases) { Text($0.title).tag(ActivityKind?.some($0)) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }

            Section {
                Chart(daily, id: \.day) { d in
                    BarMark(x: .value("Día", d.day, unit: .day), y: .value("km", d.km))
                        .foregroundStyle(LinearGradient(colors: [Theme.lime, Theme.green], startPoint: .top, endPoint: .bottom))
                        .cornerRadius(5)
                }
                .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow).locale(Fmt.locale)) } }
                .frame(height: 150)
                .padding(.vertical, 6)
            } header: {
                Text(verbatim: "Últimos 7 días · \(String(format: "%.1f", weekKm)) km")
            }
            .listRowBackground(Color.white.opacity(0.06))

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
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle("Historial")
        .navigationBarTitleDisplayMode(.large)
        .toolbar(.visible, for: .navigationBar)
        .padding(.bottom, 70)
    }
}
