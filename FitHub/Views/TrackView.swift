import SwiftUI
import SwiftData
import MapKit

struct TrackView: View {
    @Environment(\.modelContext) private var context
    @ObservedObject private var t = LocationTracker.shared
    @Query(sort: \Workout.startDate, order: .reverse) private var workouts: [Workout]
    @State private var kind: ActivityKind = .run
    @State private var savedWorkout: Workout?
    @State private var confirmStop = false
    @State private var tooShort = false

    static let mapStyle = MapStyle.standard(elevation: .flat, emphasis: .muted,
                                            pointsOfInterest: .excludingAll, showsTraffic: false)

    var body: some View {
        NavigationStack {
            Group {
                if t.state == .idle { idleView } else { activeView }
            }
            .screen()
            .sheet(item: $savedWorkout) { w in
                NavigationStack { WorkoutDetailView(workout: w, isSummary: true) }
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
        ScrollView {
            VStack(spacing: 14) {
                ScreenHeader(kicker: "Elegí tu actividad", title: "Entrenar").rise(0)

                HStack(spacing: 4) {
                    ForEach(ActivityKind.allCases) { k in
                        Button {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { kind = k }
                        } label: {
                            Label(k.title, systemImage: k.icon)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(kind == k ? .black : .white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background {
                                    if kind == k { Capsule().fill(Theme.green) }
                                }
                        }
                        .buttonStyle(PressStyle())
                    }
                }
                .padding(4)
                .glass(radius: 30, padding: 0)
                .rise(1)

                Map { UserAnnotation() }
                    .mapStyle(Self.mapStyle)
                    .mapControls { MapUserLocationButton() }
                    .frame(height: 280)
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.1)))
                    .rise(2)

                if t.isDenied {
                    VStack(spacing: 8) {
                        Text("Necesito permiso de ubicación para grabar tus recorridos.")
                            .font(.system(size: 14)).multilineTextAlignment(.center)
                        Button("Abrir Ajustes de iOS") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                        .buttonStyle(TintButtonStyle(color: Theme.orange))
                    }
                    .glass()
                }

                StartButton(kind: kind) { t.start(kind: kind) }
                    .disabled(t.isDenied)
                    .padding(.vertical, 8)
                    .rise(3)

                if !workouts.isEmpty {
                    HStack {
                        SectionLabel("Últimos entrenamientos")
                        NavigationLink { HistoryView() } label: {
                            Text("Ver todo").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.green)
                        }
                        .padding(.top, 10)
                    }
                    VStack(spacing: 0) {
                        ForEach(Array(workouts.prefix(3))) { w in
                            NavigationLink { WorkoutDetailView(workout: w) } label: { WorkoutRow(workout: w) }
                                .buttonStyle(.plain)
                            if w.id != workouts.prefix(3).last?.id { Divider8() }
                        }
                    }
                    .glass(padding: 12)
                    .rise(4)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 110)
        }
    }

    // MARK: En curso

    private var activeView: some View {
        ScrollView {
            VStack(spacing: 14) {
                ScreenHeader(kicker: t.state == .running ? "Grabando" : "En pausa",
                             title: t.kind.title,
                             kickerColor: t.state == .running ? Theme.green : Theme.orange,
                             live: t.state == .running)

                Map {
                    UserAnnotation()
                    if t.coordinates.count > 1 {
                        MapPolyline(coordinates: t.coordinates)
                            .stroke(LinearGradient(colors: [Theme.green, Theme.cyan], startPoint: .leading, endPoint: .trailing),
                                    style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                    }
                }
                .mapStyle(Self.mapStyle)
                .mapControls { MapUserLocationButton(); MapCompass() }
                .frame(height: 260)
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.1)))

                VStack(spacing: 16) {
                    Text(Fmt.duration(t.elapsed))
                        .font(.system(size: 60, weight: .heavy, design: .rounded).monospacedDigit())
                        .contentTransition(.numericText())
                        .animation(.default, value: Int(t.elapsed))
                    HStack {
                        metric(Fmt.km(t.distance), "km")
                        metric(Fmt.pace(t.currentPace), "min/km")
                        metric(Fmt.kcal(t.liveCalories), "kcal")
                        metric("\(Int(t.elevationGain))", "m subida")
                    }
                    HStack(spacing: 12) {
                        Button {
                            withAnimation { t.state == .running ? t.pause() : t.resume() }
                        } label: {
                            Label(t.state == .running ? "Pausar" : "Seguir",
                                  systemImage: t.state == .running ? "pause.fill" : "play.fill")
                        }
                        .buttonStyle(TintButtonStyle(color: Theme.orange))

                        Button { confirmStop = true } label: {
                            Label("Terminar", systemImage: "stop.fill")
                        }
                        .buttonStyle(TintButtonStyle(color: Theme.pink))
                    }
                }
                .glass(padding: 18)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 110)
        }
        .confirmationDialog("¿Terminar el entrenamiento?", isPresented: $confirmStop, titleVisibility: .visible) {
            Button("Terminar y guardar") { finish() }
            Button("Descartar", role: .destructive) { t.discard() }
            Button("Seguir", role: .cancel) {}
        }
    }

    private func metric(_ value: String, _ unit: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit()).minimumScaleFactor(0.6)
            Text(unit).font(.system(size: 11)).foregroundStyle(Theme.sub)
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

/// Botón grande y redondo para empezar, con un halo que respira.
struct StartButton: View {
    let kind: ActivityKind
    let action: () -> Void
    @State private var breathe = false

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .stroke(Theme.green.opacity(0.35), lineWidth: 2)
                    .scaleEffect(breathe ? 1.18 : 1)
                    .opacity(breathe ? 0 : 1)
                Circle()
                    .fill(LinearGradient(colors: [Theme.lime, Theme.green], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: Theme.green.opacity(0.45), radius: 20, y: 8)
                VStack(spacing: 4) {
                    Image(systemName: kind.icon).font(.system(size: 34, weight: .semibold))
                    Text("EMPEZAR").font(.system(size: 15, weight: .heavy)).tracking(0.8)
                }
                .foregroundStyle(.black)
            }
            .frame(width: 150, height: 150)
        }
        .buttonStyle(PressStyle())
        .onAppear {
            withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) { breathe = true }
        }
    }
}
