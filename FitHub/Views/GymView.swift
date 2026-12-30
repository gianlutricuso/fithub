import SwiftUI
import SwiftData
import MapKit

struct GymView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \GymVisit.arrival, order: .reverse) private var visits: [GymVisit]
    @ObservedObject private var gym = GymMonitor.shared
    @ObservedObject private var router = Router.shared
    @State private var showManual = false
    @State private var showConfig = false
    @State private var editing: GymVisit?

    private var weekStart: Date {
        Calendar.current.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
    }
    private var weekVisits: [GymVisit] { visits.filter { $0.arrival >= weekStart } }
    private var weekMinutes: Double { weekVisits.reduce(0.0) { $0 + $1.minutes } }
    private var active: Bool { gym.isMonitoring || Demo.active }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    ScreenHeader(kicker: active ? "Detección automática activa" : "Configurá tu gimnasio",
                                 title: "Gimnasio",
                                 kickerColor: active ? Theme.purple : Theme.sub,
                                 trailing: AnyView(RoundGlassButton(icon: "plus", label: "Agregar visita", bold: true) { showManual = true }))
                        .rise(0)

                    reviewBanner.rise(1)
                    statusCard.rise(1)
                    gymCard.rise(2)

                    StrengthSection().rise(3)

                    SectionLabel("Esta semana")
                    HStack(spacing: 0) {
                        weekCell("\(weekVisits.count)", "visitas")
                        VerticalHairline(height: 36)
                        weekCell(Fmt.short(weekMinutes), "total")
                        VerticalHairline(height: 36)
                        weekCell(weekVisits.isEmpty ? "–" : "\(Int((weekMinutes / Double(weekVisits.count)).rounded())) min", "promedio")
                    }
                    .glass()
                    .rise(3)

                    historyCard.rise(4)
                }
                .page()
            }
            .screen()
            .sheet(isPresented: $showManual) { ManualVisitView() }
            .sheet(item: $editing) { VisitEditView(visit: $0) }
            .onChange(of: router.editVisit, initial: true) { _, id in
                guard let id else { return }
                router.editVisit = nil
                editing = visits.first { $0.id == id }
            }
        }
    }

    // MARK: Estado

    /// Visitas que la app cerró sola porque no detectó la salida.
    @ViewBuilder private var reviewBanner: some View {
        if let v = visits.first(where: { $0.needsReview }) {
            Button { editing = v } label: {
                HStack(spacing: 10) {
                    Ic("target", 18, bold: true).foregroundStyle(Theme.orange)
                    Text("No detecté tu salida del \(Fmt.day(v.arrival)). Tocá para corregir la hora.")
                        .scaled(14, .semibold).multilineTextAlignment(.leading)
                    Spacer()
                }
                .glass(border: Theme.orange.opacity(0.5))
            }
            .buttonStyle(PressStyle())
        }
    }

    @ViewBuilder private var statusCard: some View {
        if let start = gym.openVisitStart {
            VStack(spacing: 4) {
                Text("ENTRENANDO AHORA").scaled(13, .semibold).foregroundStyle(Theme.purple)
                TimelineView(.periodic(from: .now, by: 30)) { _ in
                    Text(Fmt.minutes(Date().timeIntervalSince(start) / 60))
                        .scaled(52, .heavy, digits: true)
                        .tracking(-0.5)
                }
                Text(verbatim: "Llegaste a las \(Fmt.clock(start))").scaled(13).foregroundStyle(Theme.sub)
                    .padding(.bottom, 10)
                Button { withAnimation { gym.checkOut(automatic: false) } } label: {
                    IconText(icon: "check", text: "Terminé de entrenar")
                }
                .buttonStyle(TintButtonStyle())
                Button("Corregir hora de llegada") {
                    editing = visits.first(where: { $0.departure == nil })
                }
                .scaled(13, .semibold).foregroundStyle(Theme.sub)
                .padding(.top, 4)
            }
            .glass(border: Theme.purple.opacity(0.4))
        } else {
            HStack(spacing: 12) {
                IconChip(icon: "dumbbell", color: Theme.sub, iconSize: 22, fill: .white.opacity(0.07))
                VStack(alignment: .leading, spacing: 2) {
                    Text("No estás en el gimnasio").scaled(16, .semibold)
                    Text(active ? "Te aviso cuando llegues" : "Podés marcar la llegada a mano")
                        .scaled(13).foregroundStyle(Theme.sub)
                }
                Spacer()
            }
            .glass()
            Button { withAnimation { gym.checkIn(automatic: false) } } label: {
                IconText(icon: "pin", text: "Llegué al gimnasio", size: 18, bold: false)
            }
            .buttonStyle(TintButtonStyle())
        }
    }

    // MARK: Tu gimnasio

    private var gymCard: some View {
        let configured = gym.gymCoordinate != nil || Demo.active
        return VStack(spacing: 0) {
            GymArt().frame(height: 150).clipped()
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(configured ? gym.gymName : "Todavía sin ubicación")
                            .scaled(16, .bold)
                        Text(verbatim: "Radio de detección · \(Int(gym.radius)) m")
                            .scaled(13).foregroundStyle(Theme.sub)
                    }
                    Spacer()
                    if configured {
                        Button { withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { showConfig.toggle() } } label: {
                            Ic(active ? "check" : "target", 20, bold: true)
                                .foregroundStyle(active ? Theme.green : Theme.orange)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityLabel(showConfig ? "Cerrar configuración del gimnasio" : "Configurar el gimnasio")
                    }
                }

                if !configured {
                    Text("Estando dentro del gimnasio, guardá su ubicación. Después la app detecta sola cuándo llegás y cuándo te vas.")
                        .scaled(13).foregroundStyle(Theme.sub)
                    Button { gym.setGymHere() } label: { IconText(icon: "pin", text: "Usar mi ubicación actual") }
                        .buttonStyle(PrimaryButtonStyle())
                } else {
                    if !active {
                        Text("Falta el permiso de ubicación «Siempre» para detectarlo solo.")
                            .scaled(13).foregroundStyle(Theme.orange)
                        Button("Activar detección automática") { gym.enableAutoDetection() }
                            .buttonStyle(TintButtonStyle(color: Theme.green))
                        Button("Abrir Ajustes de iOS") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                        .buttonStyle(TintButtonStyle())
                    }
                    if showConfig, let c = gym.gymCoordinate { config(c) }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 14)
        }
        .frame(maxWidth: .infinity)
        .background(GlassSurface())
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func config(_ c: CLLocationCoordinate2D) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Map(initialPosition: .region(MKCoordinateRegion(center: c, latitudinalMeters: 700, longitudinalMeters: 700))) {
                MapCircle(center: c, radius: gym.radius)
                    .foregroundStyle(Theme.purple.opacity(0.22))
                    .stroke(Theme.purple, lineWidth: 2)
                Marker(gym.gymName, coordinate: c).tint(Theme.purple)
            }
            .mapStyle(TrackView.mapStyle)
            .id("\(c.latitude),\(c.longitude)")
            .frame(height: 160)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .allowsHitTesting(false)

            TextField("Nombre del gimnasio", text: $gym.gymName)
                .scaled(16, .semibold)
                .padding(12)
                .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .onChange(of: gym.gymName) { _, _ in gym.saveName() }

            Slider(value: $gym.radius, in: 100...300, step: 10) { editing in
                if !editing { gym.saveRadius() }
            }
            .tint(Theme.purple)

            HStack(spacing: 10) {
                Button("Mover aquí") { gym.setGymHere() }.buttonStyle(TintButtonStyle())
                Button("Quitar") { gym.clearGym(); showConfig = false }.buttonStyle(TintButtonStyle(color: Theme.pink))
            }
        }
        .transition(.opacity)
    }

    private func weekCell(_ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Text(value).scaled(22, .heavy, digits: true).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).scaled(12).foregroundStyle(Theme.sub)
        }
        .frame(maxWidth: .infinity)
    }

    private var historyCard: some View {
        let list = Array(visits.prefix(20))
        return VStack(spacing: 0) {
            if list.isEmpty {
                Text("Todavía no hay visitas registradas.").scaled(14).foregroundStyle(Theme.sub)
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
            }
            ForEach(list) { v in
                Button { editing = v } label: {
                    HStack(spacing: 12) {
                        IconChip(icon: v.automatic ? "pin" : "clock", color: Theme.purple)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Fmt.day(v.arrival)).scaled(16, .semibold)
                            Text(verbatim: "\(Fmt.clock(v.arrival)) – \(v.departure.map { Fmt.clock($0) } ?? "en curso")")
                                .scaled(13).foregroundStyle(Theme.sub)
                        }
                        Spacer()
                        if v.needsReview {
                            Text("Revisar").scaled(11, .bold).foregroundStyle(Theme.orange)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Theme.orange.opacity(0.15), in: Capsule())
                        }
                        Text(verbatim: "\(Int(v.minutes.rounded())) min").scaled(16, .bold, digits: true)
                    }
                    .padding(.vertical, 11)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("Editar horas") { editing = v }
                    Button("Eliminar", role: .destructive) {
                        v.moveToTrash(context)
                    }
                }
                if v.id != list.last?.id { Hairline() }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
        .glass(padding: 0)
    }
}

extension GymVisit {
    @MainActor
    func moveToTrash(_ context: ModelContext) {
        Trash.remove([self], copies: [copy], text: "Visita eliminada", in: context) {
            GymMonitor.shared.visitChanged()
            WidgetBridge.refresh(context: context)
        }
    }
}

// MARK: - Editar visita

struct VisitEditView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let visit: GymVisit
    @State private var arrival: Date
    @State private var departure: Date
    @State private var ongoing: Bool

    init(visit: GymVisit) {
        self.visit = visit
        _arrival = State(initialValue: visit.arrival)
        _departure = State(initialValue: visit.departure ?? .now)
        _ongoing = State(initialValue: visit.departure == nil)
    }

    private var valid: Bool { ongoing || departure > arrival }

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Llegada", selection: $arrival, in: ...Date.now)
                Toggle("Sigo en el gimnasio", isOn: $ongoing)
                if !ongoing {
                    DatePicker("Salida", selection: $departure, in: arrival...Date.now)
                    Text(verbatim: "Duración: \(Fmt.minutes(max(departure.timeIntervalSince(arrival), 0) / 60))")
                        .foregroundStyle(Theme.sub)
                }
                Section {
                    Button("Eliminar visita", role: .destructive) {
                        dismiss()
                        visit.moveToTrash(context)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("Editar visita")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        visit.arrival = arrival
                        visit.departure = ongoing ? nil : departure
                        visit.needsReview = false
                        finish()
                    }
                    .disabled(!valid)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func finish() {
        try? context.save()
        GymMonitor.shared.visitChanged()
        WidgetBridge.refresh(context: context)
        dismiss()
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
