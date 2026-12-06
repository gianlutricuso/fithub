import SwiftUI
import SwiftData
import MapKit

struct TrackView: View {
    @Environment(\.modelContext) private var context
    @ObservedObject private var t = LocationTracker.shared
    @State private var kind: ActivityKind = .walk
    @State private var savedWorkout: Workout?
    @State private var confirmStop = false
    @State private var tooShort = false

    var body: some View {
        NavigationStack {
            Group {
                if t.state == .idle { idleView } else { activeView }
            }
            .navigationTitle("Entrenar")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $savedWorkout) { w in
                NavigationStack {
                    WorkoutDetailView(workout: w, isSummary: true)
                }
            }
            .alert("Entrenamiento muy corto", isPresented: $tooShort) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Se descartó porque duró menos de 30 segundos y casi no te moviste.")
            }
        }
    }

    // MARK: Inicio

    private var idleView: some View {
        VStack(spacing: 20) {
            Picker("Actividad", selection: $kind) {
                ForEach(ActivityKind.allCases) { Label($0.title, systemImage: $0.icon).tag($0) }
            }
            .pickerStyle(.segmented)

            Map { UserAnnotation() }
                .mapControls { MapUserLocationButton() }
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .frame(maxHeight: 320)

            if t.isDenied {
                VStack(spacing: 8) {
                    Text("Necesito permiso de ubicación para grabar tus recorridos.")
                        .font(.footnote).multilineTextAlignment(.center)
                    Button("Abrir Ajustes de iOS") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            }

            Spacer(minLength: 0)

            Button {
                t.start(kind: kind)
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: kind.icon).font(.system(size: 34))
                    Text("EMPEZAR").font(.headline)
                }
                .foregroundStyle(.white)
                .frame(width: 140, height: 140)
                .background(Color.green.gradient, in: Circle())
                .shadow(color: .green.opacity(0.4), radius: 12, y: 6)
            }
            .disabled(t.isDenied)
        }
        .padding()
    }

    // MARK: En curso

    private var activeView: some View {
        VStack(spacing: 0) {
            Map {
                UserAnnotation()
                if t.coordinates.count > 1 {
                    MapPolyline(coordinates: t.coordinates).stroke(.blue, lineWidth: 5)
                }
            }
            .mapControls { MapUserLocationButton(); MapCompass() }

            VStack(spacing: 14) {
                Text(Fmt.duration(t.elapsed))
                    .font(.system(size: 54, weight: .bold, design: .rounded).monospacedDigit())
                HStack {
                    metric(Fmt.km(t.distance), "km")
                    metric(Fmt.pace(t.currentPace), "min/km")
                    metric(Fmt.kcal(t.liveCalories), "kcal")
                    metric("\(Int(t.elevationGain))", "m ↑")
                }
                HStack(spacing: 16) {
                    Button {
                        t.state == .running ? t.pause() : t.resume()
                    } label: {
                        Label(t.state == .running ? "Pausar" : "Seguir",
                              systemImage: t.state == .running ? "pause.fill" : "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered).tint(.orange).controlSize(.large)

                    Button(role: .destructive) { confirmStop = true } label: {
                        Label("Terminar", systemImage: "stop.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).tint(.red).controlSize(.large)
                }
            }
            .padding()
            .background(.bar)
        }
        .confirmationDialog("¿Terminar el entrenamiento?", isPresented: $confirmStop, titleVisibility: .visible) {
            Button("Terminar y guardar") { finish() }
            Button("Descartar", role: .destructive) { t.discard() }
            Button("Seguir", role: .cancel) {}
        }
    }

    private func metric(_ value: String, _ unit: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(.title2, design: .rounded).weight(.semibold)).minimumScaleFactor(0.6)
            Text(unit).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    @MainActor
    private func finish() {
        guard let result = t.finish() else { tooShort = true; return }
        context.insert(result.workout)
        try? context.save()
        savedWorkout = result.workout
        Task {
            await HealthService.shared.save(workout: result.workout, locations: result.locations)
            await HealthService.shared.refreshToday()
            WidgetBridge.refresh(context: context)
        }
    }
}
