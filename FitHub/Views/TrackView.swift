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
    @State private var showHistory = false
    @State private var camera = MapCameraPosition.userLocation(fallback: .automatic)
    @State private var liveCamera = MapCameraPosition.userLocation(fallback: .automatic)

    static let mapStyle = MapStyle.standard(elevation: .flat, emphasis: .muted,
                                            pointsOfInterest: .excludingAll, showsTraffic: false)

    var body: some View {
        NavigationStack {
            Group {
                if t.state == .idle { idleView } else { activeView }
            }
            .screen()
            .onAppear {
                if !Demo.active { t.askPermission() }
                if Demo.open == "history" { showHistory = true }
                if Demo.showWorkout { savedWorkout = workouts.first { !$0.route.isEmpty } }
            }
            .navigationDestination(isPresented: $showHistory) { HistoryView() }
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
            VStack(spacing: 12) {
                ScreenHeader(kicker: t.isDenied ? "Sin permiso de ubicación" : "GPS listo", title: "Entrenar").rise(0)

                PillSegment(options: ActivityKind.allCases.map { (value: $0, title: $0.title, icon: String?.some($0.icon)) },
                            selection: $kind)
                    .rise(1)

                Map(position: $camera) { UserAnnotation() }
                    .tint(Theme.blue)
                    .mapStyle(Self.mapStyle)
                    .mapControls { MapUserLocationButton() }
                    .frame(height: 220)
                    .mapFrame()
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
                    .padding(.vertical, 14)
                    .rise(3)

                history
            }
            .page()
        }
    }

    private var daily: [(day: Date, km: Double)] {
        let cal = Calendar.current
        return (0..<7).reversed().map { (off: Int) -> (day: Date, km: Double) in
            let day = cal.startOfDay(for: cal.date(byAdding: .day, value: -off, to: .now) ?? .now)
            let meters = workouts.filter { cal.isDate($0.startDate, inSameDayAs: day) }
                .reduce(0.0) { $0 + $1.distanceMeters }
            return (day: day, km: meters / 1000)
        }
    }

    @ViewBuilder private var history: some View {
        let days = daily
        let total = days.reduce(0.0) { $0 + $1.km }

        SectionLabel("Historial")

        VStack(spacing: 10) {
            HStack {
                Text("Últimos 7 días").font(.system(size: 16, weight: .bold))
                Spacer()
                Text(verbatim: "\(CountingText.format(total, decimals: 1, grouped: false)) km")
                    .font(.system(size: 16, weight: .bold).monospacedDigit())
                    .foregroundStyle(Theme.green)
            }
            DayBars(bars: days.map { d in
                DayBar(label: DayBars.label(d.day), value: d.km,
                       colors: d.km > 0 ? [Theme.cyan, Theme.green] : [.white.opacity(0.08), .white.opacity(0.08)],
                       glow: d.km > 0)
            }, maxValue: max(days.map(\.km).max() ?? 0, 9), height: 72)
        }
        .padding(.bottom, -6)
        .glass()
        .rise(4)

        if !workouts.isEmpty {
            VStack(spacing: 0) {
                let list = Array(workouts.prefix(3))
                ForEach(list) { w in
                    NavigationLink { WorkoutDetailView(workout: w) } label: { WorkoutRow(workout: w) }
                        .buttonStyle(.plain)
                    if w.id != list.last?.id { Hairline() }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
            .glass(padding: 0)
            .rise(5)

            NavigationLink { HistoryView() } label: { Text("Ver todo el historial") }
                .buttonStyle(TintButtonStyle())
        }
    }

    // MARK: En curso

    private var liveSegments: [RouteSegment] {
        let points = t.locations.map {
            RoutePoint(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude,
                       alt: $0.altitude, t: $0.timestamp.timeIntervalSince1970)
        }
        return RouteAnalysis.segments(points: points, kind: t.kind)
    }

    private var activeView: some View {
        ScrollView {
            VStack(spacing: 12) {
                ScreenHeader(kicker: t.state == .running ? "Grabando" : "En pausa",
                             title: t.kind.title,
                             kickerColor: t.state == .running ? Theme.green : Theme.orange,
                             live: t.state == .running)

                if t.inVehicle {
                    Text("Vas en vehículo: no estoy sumando. Sigo solo cuando bajes.")
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.orange)
                        .multilineTextAlignment(.center)
                        .glass()
                }

                Map(position: $liveCamera) {
                    UserAnnotation()
                    ForEach(liveSegments) { s in
                        MapPolyline(coordinates: s.coordinates)
                            .stroke(s.mode.color, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                    }
                }
                .mapStyle(Self.mapStyle)
                .mapControls { MapUserLocationButton(); MapCompass() }
                .frame(height: 250)
                .mapFrame()

                VStack(spacing: 18) {
                    VStack(spacing: 0) {
                        Text(Fmt.duration(t.elapsed))
                            .font(.system(size: 64, weight: .heavy).monospacedDigit())
                            .tracking(-0.5)
                            .contentTransition(.numericText())
                            .animation(.default, value: Int(t.elapsed))
                            .lineLimit(1).minimumScaleFactor(0.6)
                        Text("tiempo en movimiento").font(.system(size: 13)).foregroundStyle(Theme.sub)
                    }
                    HStack {
                        metric(Fmt.km(t.distance), "km")
                        metric(Fmt.pace(t.currentPace), "min/km")
                        metric(Fmt.kcal(t.liveCalories), "kcal")
                        metric("\(Int(t.elevationGain))", "m desnivel")
                    }
                    HStack(spacing: 12) {
                        Button {
                            withAnimation { t.state == .running ? t.pause() : t.resume() }
                        } label: {
                            IconText(icon: t.state == .running ? "pause" : "play", text: t.state == .running ? "Pausar" : "Seguir")
                        }
                        .buttonStyle(TintButtonStyle())

                        Button { confirmStop = true } label: { IconText(icon: "stop", text: "Terminar") }
                            .buttonStyle(TintButtonStyle(color: Theme.pink))
                    }
                }
                .glass()
            }
            .page()
        }
        .confirmationDialog("¿Terminar el entrenamiento?", isPresented: $confirmStop, titleVisibility: .visible) {
            Button("Terminar y guardar") { finish() }
            Button("Descartar", role: .destructive) { t.discard() }
            Button("Seguir", role: .cancel) {}
        }
    }

    private func metric(_ value: String, _ unit: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 22, weight: .bold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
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

extension View {
    /// Marco redondeado con borde de vidrio para los mapas.
    func mapFrame() -> some View {
        self
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.09), lineWidth: 1))
    }
}

/// Botón grande y redondo para empezar, con ondas.
struct StartButton: View {
    let kind: ActivityKind
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Ripple(delay: 0)
                Ripple(delay: 1.3)
                Circle()
                    .fill(Theme.green.opacity(0.12))
                    .padding(-8)
                Circle()
                    .fill(RadialGradient(stops: [.init(color: Color(hex: 0x7dffa6), location: 0),
                                                 .init(color: Color(hex: 0x1fc455), location: 0.7)],
                                         center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 132))
                    .shadow(color: Theme.green.opacity(0.45), radius: 25)
                VStack(spacing: 2) {
                    Ic(kind.icon, 38, bold: true)
                    Text("EMPEZAR").font(.system(size: 14, weight: .heavy)).tracking(1)
                }
                .foregroundStyle(Color(hex: 0x03170a))
            }
            .frame(width: 132, height: 132)
        }
        .buttonStyle(PressStyle())
    }
}
