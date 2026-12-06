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
            List {
                statusSection
                if let c = gym.gymCoordinate { configSection(c) }
                weekSection
                historySection
            }
            .navigationTitle("Gimnasio")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showManual = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showManual) { NavigationStack { ManualVisitView() } }
        }
    }

    // MARK: Estado

    private var statusSection: some View {
        Section {
            if let start = gym.openVisitStart {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Entrenando ahora", systemImage: "figure.strengthtraining.traditional")
                        .font(.headline).foregroundStyle(.purple)
                    TimelineView(.periodic(from: .now, by: 30)) { _ in
                        Text("Desde las \(start.formatted(date: .omitted, time: .shortened)) · \(Fmt.minutes(Date().timeIntervalSince(start) / 60))")
                            .font(.subheadline)
                    }
                }
                Button("Terminé de entrenar") { gym.checkOut(automatic: false) }
            } else {
                Text("No estás en el gimnasio").foregroundStyle(.secondary)
                Button("Llegué al gimnasio (manual)") { gym.checkIn(automatic: false) }
            }

            if gym.gymCoordinate == nil {
                Button {
                    gym.setGymHere()
                } label: {
                    Label("Usar mi ubicación actual como gimnasio", systemImage: "mappin.and.ellipse")
                }
                Text("Hacelo estando dentro del gimnasio. Después activá la detección automática.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        } header: { Text("Estado") }
    }

    private func configSection(_ c: CLLocationCoordinate2D) -> some View {
        Section("Detección automática") {
            TextField("Nombre del gimnasio", text: $gym.gymName)
                .onChange(of: gym.gymName) { _, _ in gym.saveName() }

            Map(initialPosition: .region(MKCoordinateRegion(center: c, latitudinalMeters: 700, longitudinalMeters: 700))) {
                MapCircle(center: c, radius: gym.radius)
                    .foregroundStyle(.purple.opacity(0.2))
                    .stroke(.purple, lineWidth: 2)
                Marker(gym.gymName, systemImage: "dumbbell.fill", coordinate: c).tint(.purple)
            }
            .id("\(c.latitude),\(c.longitude)")
            .frame(height: 170)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .allowsHitTesting(false)

            VStack(alignment: .leading) {
                Text("Radio: \(Int(gym.radius)) m").font(.subheadline)
                Slider(value: $gym.radius, in: 100...300, step: 10) { editing in
                    if !editing { gym.saveRadius() }
                }
            }

            HStack {
                Image(systemName: gym.hasAlways ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(gym.hasAlways ? .green : .orange)
                Text(gym.hasAlways ? "Detección activa" : "Falta el permiso de ubicación «Siempre»")
                    .font(.subheadline)
            }
            if !gym.hasAlways {
                Button("Activar detección automática") { gym.enableAutoDetection() }
                Button("Abrir Ajustes de iOS") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            }
            Button("Cambiar ubicación del gimnasio") { gym.setGymHere() }
            Button("Quitar gimnasio", role: .destructive) { gym.clearGym() }
        }
    }

    // MARK: Semana e historial

    private var weekSection: some View {
        Section("Esta semana") {
            HStack {
                statBlock("\(weekVisits.count)", "visitas")
                statBlock(Fmt.minutes(weekMinutes), "tiempo total")
                statBlock(weekVisits.isEmpty ? "–" : Fmt.minutes(weekMinutes / Double(weekVisits.count)), "promedio")
            }
        }
    }

    private func statBlock(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(.headline, design: .rounded)).minimumScaleFactor(0.7).lineLimit(1)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private var historySection: some View {
        Section("Historial") {
            if visits.isEmpty {
                Text("Todavía no hay visitas registradas.").foregroundStyle(.secondary)
            }
            ForEach(visits) { v in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(v.arrival.formatted(date: .complete, time: .omitted)).font(.subheadline.bold())
                        Text("\(v.arrival.formatted(date: .omitted, time: .shortened)) – \(v.departure?.formatted(date: .omitted, time: .shortened) ?? "en curso")")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if v.automatic { Image(systemName: "location.fill").font(.caption).foregroundStyle(.purple) }
                    Text(Fmt.minutes(v.minutes)).font(.subheadline.bold())
                }
            }
            .onDelete { offsets in
                for i in offsets { context.delete(visits[i]) }
                try? context.save()
                gym.refreshOpenVisit()
                WidgetBridge.refresh(context: context)
            }
        }
    }
}

// MARK: - Agregar visita manual

struct ManualVisitView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var start = Calendar.current.date(byAdding: .hour, value: -1, to: .now) ?? .now
    @State private var minutes = 60

    var body: some View {
        Form {
            DatePicker("Hora de llegada", selection: $start, in: ...Date.now)
            Stepper("Duración: \(Fmt.minutes(Double(minutes)))", value: $minutes, in: 10...300, step: 5)
        }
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
}
