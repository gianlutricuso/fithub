import SwiftUI
import SwiftData
import MapKit

struct WorkoutDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let workout: Workout
    var isSummary = false
    @State private var editing = false
    @State private var segments: [RouteSegment] = []
    @State private var selected: Int?

    var body: some View {
        let coords = workout.coordinates
        ScrollView {
            VStack(spacing: 14) {
                if coords.count > 1 {
                    RouteMap(coordinates: coords, segments: segments, selected: $selected)
                        .rise(0)
                    if !segments.isEmpty {
                        SegmentChips(segments: segments, selected: $selected)
                        SpeedCard(segments: segments, selected: selected)
                            .id(selected)
                    }
                } else {
                    VStack(spacing: 8) {
                        Ic("pin", 28).foregroundStyle(Theme.sub)
                        Text("Sin ruta GPS").foregroundStyle(Theme.sub)
                    }
                    .frame(maxWidth: .infinity).frame(height: 140)
                    .glass()
                }

                TileGrid {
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

                if workout.estimatedDistance {
                    Text("La distancia es estimada: el iPhone no la mide en bici sin GPS. Podés corregirla.")
                        .scaled(13).foregroundStyle(Theme.orange).multilineTextAlignment(.center)
                }

                Button("Corregir actividad") { editing = true }
                    .buttonStyle(TintButtonStyle())

                if !isSummary {
                    Button(role: .destructive) {
                        dismiss()
                        // Se borra cuando la pantalla ya se cerró: mientras tanto todavía lee sus datos.
                        let (ctx, old) = (context, workout)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                            Trash.remove([old], copies: [old.copy], text: "Entrenamiento eliminado", in: ctx) {
                                WidgetBridge.refresh(context: ctx)
                            }
                        }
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
        .defaultScrollAnchor(Demo.scrolledDown ? .bottom : nil)
        .onAppear {
            guard segments.isEmpty else { return }
            segments = RouteAnalysis.segments(points: workout.route, kind: workout.kind)
            selected = Demo.selectedSegment
        }
        .background(AppBackground())
        .sheet(isPresented: $editing) { WorkoutEditView(workout: workout) }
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
