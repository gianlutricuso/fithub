import SwiftUI
import SwiftData
import MapKit

struct WorkoutDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let workout: Workout
    var isSummary = false

    var body: some View {
        let coords = workout.coordinates
        ScrollView {
            VStack(spacing: 16) {
                if coords.count > 1 {
                    Map(initialPosition: .rect(mapRect(for: coords))) {
                        MapPolyline(coordinates: coords).stroke(.blue, lineWidth: 5)
                        if let first = coords.first { Marker("Inicio", coordinate: first).tint(.green) }
                        if let last = coords.last { Marker("Fin", coordinate: last).tint(.red) }
                    }
                    .frame(height: 300)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                } else {
                    ContentUnavailableView("Sin ruta GPS", systemImage: "location.slash")
                        .frame(height: 160)
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    StatCard(icon: "map", title: "Distancia", value: Fmt.km(workout.distanceMeters), unit: "km", tint: .green)
                    StatCard(icon: "timer", title: "Tiempo", value: Fmt.duration(workout.movingSeconds), tint: .blue)
                    StatCard(icon: "speedometer", title: "Ritmo", value: Fmt.pace(workout.paceSecPerKm), unit: "min/km", tint: .teal)
                    StatCard(icon: "flame.fill", title: "Calorías", value: Fmt.kcal(workout.calories), unit: "kcal", tint: .orange)
                    StatCard(icon: "mountain.2.fill", title: "Desnivel +", value: "\(Int(workout.elevationGain))", unit: "m", tint: .brown)
                    StatCard(icon: "gauge.with.dots.needle.50percent", title: "Vel. media",
                             value: String(format: "%.1f", workout.speedKmh), unit: "km/h", tint: .indigo)
                }

                if !isSummary {
                    Button(role: .destructive) {
                        context.delete(workout)
                        try? context.save()
                        WidgetBridge.refresh(context: context)
                        dismiss()
                    } label: {
                        Label("Eliminar entrenamiento", systemImage: "trash").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("\(workout.kind.title) · \(workout.startDate.formatted(date: .abbreviated, time: .omitted))")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isSummary {
                ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } }
            }
        }
    }
}
