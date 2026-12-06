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
                        Ic("pin", 28).foregroundStyle(Theme.sub)
                        Text("Sin ruta GPS").foregroundStyle(Theme.sub)
                    }
                    .frame(maxWidth: .infinity).frame(height: 140)
                    .glass()
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                    StatTile(icon: "route", title: "Distancia",
                             value: workout.distanceMeters / 1000, unit: "km", decimals: 2, color: Theme.green)
                    textTile("clock", "Tiempo", Fmt.duration(workout.movingSeconds), "", Theme.blue)
                    textTile("trend", "Ritmo", Fmt.pace(workout.paceSecPerKm), "min/km", Theme.cyan)
                    StatTile(icon: "flame", title: "Calorías", value: workout.calories.rounded(), unit: "kcal", color: Theme.orange)
                    StatTile(icon: "mountain", title: "Subida", value: workout.elevationGain.rounded(), unit: "m", color: Theme.yellow)
                    StatTile(icon: "bolt", title: "Vel. media",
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
                        Text("Eliminar entrenamiento")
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
        StatTile(icon: icon, title: title, value: 0, unit: unit, color: color, text: value)
    }
}
