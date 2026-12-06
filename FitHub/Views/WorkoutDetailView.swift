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
            VStack(spacing: 14) {
                if coords.count > 1 {
                    Map(initialPosition: .rect(mapRect(for: coords))) {
                        MapPolyline(coordinates: coords)
                            .stroke(LinearGradient(colors: [Theme.green, Theme.cyan], startPoint: .leading, endPoint: .trailing),
                                    style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                        if let first = coords.first { Marker("Inicio", coordinate: first).tint(Theme.green) }
                        if let last = coords.last { Marker("Fin", coordinate: last).tint(Theme.pink) }
                    }
                    .mapStyle(TrackView.mapStyle)
                    .frame(height: 300)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.1)))
                    .rise(0)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "location.slash").font(.system(size: 28)).foregroundStyle(Theme.sub)
                        Text("Sin ruta GPS").foregroundStyle(Theme.sub)
                    }
                    .frame(maxWidth: .infinity).frame(height: 140)
                    .glass()
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                    StatTile(icon: "point.topleft.down.to.point.bottomright.curvepath.fill", title: "Distancia",
                             value: workout.distanceMeters / 1000, unit: "km", decimals: 2, color: Theme.green)
                    textTile("timer", "Tiempo", Fmt.duration(workout.movingSeconds), "", Theme.blue)
                    textTile("speedometer", "Ritmo", Fmt.pace(workout.paceSecPerKm), "min/km", Theme.cyan)
                    StatTile(icon: "flame.fill", title: "Calorías", value: workout.calories.rounded(), unit: "kcal", color: Theme.orange)
                    StatTile(icon: "mountain.2.fill", title: "Subida", value: workout.elevationGain.rounded(), unit: "m", color: Theme.yellow)
                    StatTile(icon: "gauge.with.dots.needle.50percent", title: "Vel. media",
                             value: workout.speedKmh, unit: "km/h", decimals: 1, color: Theme.purple)
                }
                .rise(1)

                if !isSummary {
                    Button(role: .destructive) {
                        context.delete(workout)
                        try? context.save()
                        WidgetBridge.refresh(context: context)
                        dismiss()
                    } label: {
                        Label("Eliminar entrenamiento", systemImage: "trash")
                    }
                    .buttonStyle(TintButtonStyle(color: Theme.pink))
                }
            }
            .padding(16)
            .padding(.bottom, 90)
        }
        .scrollIndicators(.hidden)
        .background(AppBackground())
        .navigationTitle("\(workout.kind.title) · \(workout.startDate.formatted(.dateTime.day().month()))")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            if isSummary {
                ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } }
            }
        }
    }

    private func textTile(_ icon: String, _ title: String, _ value: String, _ unit: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(color)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.system(size: 28, weight: .bold, design: .rounded).monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.6)
                if !unit.isEmpty { Text(unit).font(.system(size: 13)).foregroundStyle(Theme.sub) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(radius: 22, padding: 14)
    }
}
