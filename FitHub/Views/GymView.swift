import SwiftUI
import SwiftData
import MapKit

struct GymView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \GymVisit.arrival, order: .reverse) private var visits: [GymVisit]
    @ObservedObject private var gym = GymMonitor.shared
    @State private var showManual = false

    private var weekStart: Date {
        Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
    }
    private var weekVisits: [GymVisit] { visits.filter { $0.arrival >= weekStart } }
    private var weekMinutes: Double { weekVisits.reduce(0.0) { $0 + $1.minutes } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    ScreenHeader(kicker: gym.isMonitoring ? "Detección automática activa" : "Configurá tu gimnasio",
                                 title: "Gimnasio",
                                 kickerColor: gym.isMonitoring ? Theme.purple : Theme.sub,
                                 trailing: AnyView(
                                    Button { showManual = true } label: {
                                        Image(systemName: "plus").font(.system(size: 17, weight: .bold))
                                            .frame(width: 42, height: 42).glass(radius: 21, padding: 0)
                                    }.buttonStyle(PressStyle())
                                 ))
                        .rise(0)

                    statusCard.rise(1)
                    if let c = gym.gymCoordinate { configCard(c).rise(2) } else { setupCard.rise(2) }

                    SectionLabel("Esta semana")
                    HStack(spacing: 10) {
                        weekCell("\(weekVisits.count)", "visitas")
                        weekCell(Fmt.minutes(weekMinutes), "total")
                        weekCell(weekVisits.isEmpty ? "–" : Fmt.minutes(weekMinutes / Double(weekVisits.count)), "promedio")
                    }
                    .rise(3)

                    SectionLabel("Historial")
                    historyCard.rise(4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 110)
            }
            .screen()
            .sheet(isPresented: $showManual) { ManualVisitView() }
        }
    }

    // MARK: Estado

    private var statusCard: some View {
        VStack(spacing: 14) {
            if let start = gym.openVisitStart {
                HStack(spacing: 12) {
                    IconChip(icon: "dumbbell.fill", color: Theme.purple, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Entrenando ahora").font(.system(size: 17, weight: .bold))
                        TimelineView(.periodic(from: .now, by: 30)) { _ in
                            Text("Desde las \(start.formatted(date: .omitted, time: .shortened)) · \(Fmt.minutes(Date().timeIntervalSince(start) / 60))")
                                .font(.system(size: 13)).foregroundStyle(Theme.sub)
                        }
                    }
                    Spacer()
                    PulseDot(color: Theme.purple)
                }
                Button("Terminé de entrenar") { withAnimation { gym.checkOut(automatic: false) } }
                    .buttonStyle(TintButtonStyle(color: Theme.purple))
            } else {
                HStack(spacing: 12) {
                    IconChip(icon: "dumbbell", color: Theme.sub, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("No estás en el gimnasio").font(.system(size: 17, weight: .bold))
                        Text(gym.isMonitoring ? "Te aviso cuando llegues" : "Podés marcar la llegada a mano")
                            .font(.system(size: 13)).foregroundStyle(Theme.sub)
                    }
                    Spacer()
                }
                Button { withAnimation { gym.checkIn(automatic: false) } } label: {
                    Label("Llegué al gimnasio", systemImage: "mappin.and.ellipse")
                }
                .buttonStyle(TintButtonStyle(color: Theme.purple))
            }
        }
        .glass(border: gym.openVisitStart != nil ? Theme.purple.opacity(0.4) : nil)
    }

    private var setupCard: some View {
        VStack(spacing: 14) {
            GymIllustration().frame(height: 130)
            Text("Estando dentro del gimnasio, guardá su ubicación. Después la app detecta sola cuándo llegás y cuándo te vas.")
                .font(.system(size: 13)).foregroundStyle(Theme.sub).multilineTextAlignment(.center)
            Button { gym.setGymHere() } label: {
                Label("Usar mi ubicación actual", systemImage: "location.fill")
            }
            .buttonStyle(PrimaryButtonStyle(colors: [Color(hex: 0xd9b8ff), Theme.purple]))
        }
        .glass()
    }

    private func configCard(_ c: CLLocationCoordinate2D) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Map(initialPosition: .region(MKCoordinateRegion(center: c, latitudinalMeters: 700, longitudinalMeters: 700))) {
                MapCircle(center: c, radius: gym.radius)
                    .foregroundStyle(Theme.purple.opacity(0.22))
                    .stroke(Theme.purple, lineWidth: 2)
                Marker(gym.gymName, systemImage: "dumbbell.fill", coordinate: c).tint(Theme.purple)
            }
            .mapStyle(TrackView.mapStyle)
            .id("\(c.latitude),\(c.longitude)")
            .frame(height: 160)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .allowsHitTesting(false)

            TextField("Nombre del gimnasio", text: $gym.gymName)
                .font(.system(size: 17, weight: .semibold))
                .onChange(of: gym.gymName) { _, _ in gym.saveName() }

            VStack(alignment: .leading, spacing: 4) {
                Text("Radio de detección · \(Int(gym.radius)) m").font(.system(size: 13)).foregroundStyle(Theme.sub)
                Slider(value: $gym.radius, in: 100...300, step: 10) { editing in
                    if !editing { gym.saveRadius() }
                }
                .tint(Theme.purple)
            }

            HStack(spacing: 8) {
                Image(systemName: gym.hasAlways ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(gym.hasAlways ? Theme.green : Theme.orange)
                Text(gym.hasAlways ? "Detección activa" : "Falta el permiso de ubicación «Siempre»")
                    .font(.system(size: 14, weight: .semibold))
            }
            if !gym.hasAlways {
                Button("Activar detección automática") { gym.enableAutoDetection() }
                    .buttonStyle(TintButtonStyle(color: Theme.green))
                Button("Abrir Ajustes de iOS") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                .buttonStyle(TintButtonStyle())
            }
            HStack(spacing: 10) {
                Button("Mover aquí") { gym.setGymHere() }.buttonStyle(TintButtonStyle())
                Button("Quitar") { gym.clearGym() }.buttonStyle(TintButtonStyle(color: Theme.pink))
            }
        }
        .glass(padding: 14)
    }

    private func weekCell(_ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Text(value).font(.system(size: 20, weight: .heavy, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.system(size: 12)).foregroundStyle(Theme.sub)
        }
        .frame(maxWidth: .infinity)
        .glass(radius: 20, padding: 14)
    }

    private var historyCard: some View {
        VStack(spacing: 0) {
            if visits.isEmpty {
                Text("Todavía no hay visitas registradas.").font(.system(size: 14)).foregroundStyle(Theme.sub)
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
            }
            ForEach(visits.prefix(20)) { v in
                HStack(spacing: 12) {
                    IconChip(icon: v.automatic ? "location.fill" : "hand.tap.fill", color: Theme.purple, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(v.arrival.formatted(.dateTime.weekday(.wide).day().month())).font(.system(size: 15, weight: .semibold))
                        Text("\(v.arrival.formatted(date: .omitted, time: .shortened)) – \(v.departure?.formatted(date: .omitted, time: .shortened) ?? "en curso")")
                            .font(.system(size: 12)).foregroundStyle(Theme.sub)
                    }
                    Spacer()
                    Text(Fmt.minutes(v.minutes)).font(.system(size: 15, weight: .bold, design: .rounded))
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
                .contextMenu {
                    Button(role: .destructive) {
                        context.delete(v)
                        try? context.save()
                        gym.refreshOpenVisit()
                        WidgetBridge.refresh(context: context)
                    } label: { Label("Eliminar", systemImage: "trash") }
                }
            }
        }
        .glass(padding: 12)
    }
}

/// Ilustración: mancuerna dentro del radio de detección.
struct GymIllustration: View {
    @State private var pulse = false
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [Theme.purple.opacity(0.4), .clear], center: .center, startRadius: 0, endRadius: 70))
                .frame(width: 140, height: 140)
                .scaleEffect(pulse ? 1.08 : 0.94)
            Circle().strokeBorder(Theme.purple, style: StrokeStyle(lineWidth: 1.5, dash: [4, 5]))
                .frame(width: 110, height: 110)
                .rotationEffect(.degrees(pulse ? 30 : 0))
            Image(systemName: "dumbbell.fill")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(LinearGradient(colors: [Color(hex: 0xd9b8ff), Color(hex: 0x7b3fe0)], startPoint: .top, endPoint: .bottom))
                .shadow(color: Theme.purple.opacity(0.6), radius: 10)
        }
        .onAppear { withAnimation(.easeInOut(duration: 2.4).repeatForever()) { pulse = true } }
    }
}

// MARK: - Agregar visita manual

struct ManualVisitView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var start = Calendar.current.date(byAdding: .hour, value: -1, to: .now) ?? .now
    @State private var minutes = 60

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Hora de llegada", selection: $start, in: ...Date.now)
                Stepper("Duración: \(Fmt.minutes(Double(minutes)))", value: $minutes, in: 10...300, step: 5)
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("Agregar visita")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        context.insert(GymVisit(arrival: start,
                                                departure: start.addingTimeInterval(Double(minutes) * 60),
                                                automatic: false))
                        try? context.save()
                        WidgetBridge.refresh(context: context)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
