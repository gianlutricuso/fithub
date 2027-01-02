import SwiftUI
import SwiftData
import Charts
import UserNotifications

// MARK: - Sección en Gimnasio

struct StrengthSection: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Routine.created) private var routines: [Routine]
    @Query(sort: \GymSession.start, order: .reverse) private var sessions: [GymSession]
    @Query(sort: \GymVisit.arrival, order: .reverse) private var visits: [GymVisit]
    @ObservedObject private var router = Router.shared
    @State private var open: GymSession?
    @State private var editing: Routine?
    @State private var creating = false
    @State private var showProgress = false
    @State private var logging: GymVisit?

    private var active: GymSession? { sessions.first { $0.end == nil } }
    private var finished: [GymSession] { sessions.filter { $0.end != nil } }

    var body: some View {
        VStack(spacing: 12) {
            SectionLabel("Entrenamiento de fuerza")
            if let s = active { activeCard(s) }
            routinesCard
            if !finished.isEmpty { recentCard }
        }
        .fullScreenCover(item: $open) { SessionView(session: $0) }
        .sheet(item: $editing) { RoutineEditView(routine: $0) }
        .sheet(isPresented: $creating) { RoutineEditView(routine: nil) }
        .sheet(isPresented: $showProgress) { StrengthProgressView() }
        .confirmationDialog("¿Qué entrenaste?", isPresented: Binding(get: { logging != nil }, set: { if !$0 { logging = nil } }),
                            titleVisibility: .visible, presenting: logging) { visit in
            ForEach(routines) { r in Button(r.name) { log(r.name, r.exercises, visit) } }
            Button("Otra cosa") { log("Entrenamiento", [], visit) }
            Button("Cancelar", role: .cancel) {}
        }
        .onAppear {
            if Demo.open == "session" || Demo.open == "finish" || Demo.open == "undo-session", active == nil, let r = routines.first { start(r.name, r.exercises) }
            if Demo.open == "progress" { showProgress = true }
            if Demo.open == "routine" { editing = routines.first }
        }
        .onChange(of: router.logVisit, initial: true) { _, id in
            guard let id else { return }
            router.logVisit = nil
            logging = visits.first { $0.id == id }
        }
    }

    private func activeCard(_ s: GymSession) -> some View {
        Button { open = s } label: {
            HStack(spacing: 12) {
                IconChip(icon: "dumbbell", color: Theme.green, iconSize: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Seguir: \(s.name)").scaled(16, .bold)
                    Text(verbatim: "Empezaste a las \(Fmt.clock(s.start))").scaled(13).foregroundStyle(Theme.sub)
                }
                Spacer()
                PulseDot(color: Theme.green)
            }
            .foregroundStyle(Theme.text)
            .glass(border: Theme.green.opacity(0.4))
        }
        .buttonStyle(PressStyle())
    }

    private var routinesCard: some View {
        VStack(spacing: 0) {
            if routines.isEmpty {
                VStack(spacing: 12) {
                    Text("Armá tu rutina y anotá series y kilos. La app recuerda lo que levantaste la última vez.")
                        .scaled(14).foregroundStyle(Theme.sub).multilineTextAlignment(.center)
                    Button("Empezar con Empuje, Tirón y Piernas") { addTemplates() }
                        .buttonStyle(TintButtonStyle(color: Theme.green))
                }
                .padding(.vertical, 12)
            }
            ForEach(routines) { r in
                HStack(spacing: 12) {
                    Button { editing = r } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.name).scaled(16, .semibold)
                            Text(r.exercises.isEmpty ? "Sin ejercicios" : r.exercises.map(\.name).joined(separator: ", "))
                                .scaled(12).foregroundStyle(Theme.sub).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Button { start(r.name, r.exercises) } label: {
                        IconText(icon: "play", text: "Empezar", size: 14)
                            .scaled(13, .semibold)
                            .foregroundStyle(Theme.green)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(Theme.green.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel(Text(verbatim: "Empezar \(r.name)"))
                    .disabled(active != nil)
                    .opacity(active == nil ? 1 : 0.4)
                }
                .padding(.vertical, 11)
                .contextMenu {
                    Button("Editar") { editing = r }
                    Button("Eliminar", role: .destructive) { r.moveToTrash(context) }
                }
                Hairline()
            }
            HStack(spacing: 10) {
                Button("Nueva rutina") { creating = true }.buttonStyle(TintButtonStyle())
                Button("Sin rutina") { start("Entrenamiento libre", []) }
                    .buttonStyle(TintButtonStyle())
                    .disabled(active != nil)
                    .opacity(active == nil ? 1 : 0.4)
            }
            .padding(.vertical, 12)
        }
        .padding(.horizontal, 16)
        .glass(padding: 0)
    }

    private var recentCard: some View {
        let list = Array(finished.prefix(5))
        return VStack(spacing: 0) {
            ForEach(list) { s in
                Button { open = s } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.name).scaled(16, .semibold)
                            Text(verbatim: "\(Fmt.day(s.start)) · \(s.exercises.flatMap(\.doneSets).count) series")
                                .scaled(13).foregroundStyle(Theme.sub)
                        }
                        Spacer()
                        Text(verbatim: "\(CountingText.format(Strength.volume(s.exercises), decimals: 0, grouped: true)) kg")
                            .scaled(15, .bold, digits: true)
                    }
                    .foregroundStyle(Theme.text)
                    .padding(.vertical, 11)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Hairline()
            }
            Button { showProgress = true } label: { IconText(icon: "trophy", text: "Progreso y récords", size: 18, bold: false) }
                .buttonStyle(TintButtonStyle())
                .padding(.vertical, 12)
        }
        .padding(.horizontal, 16)
        .glass(padding: 0)
    }

    private func addTemplates() {
        for (i, t) in GymCatalog.templates.enumerated() {
            context.insert(Routine(name: t.name, exercises: t.exercises, created: Date().addingTimeInterval(Double(i))))
        }
        try? context.save()
    }

    /// Ejercicios con los kilos de la última vez.
    private func prepared(_ plan: [RoutineExercise]) -> [SessionExercise] {
        let past = finished.flatMap(\.exercises)
        return plan.map { p in
            Strength.start(p, last: past.first { Strength.same($0.name, p.name) && !$0.doneSets.isEmpty })
        }
    }

    private func start(_ name: String, _ plan: [RoutineExercise]) {
        let s = GymSession(name: name, exercises: prepared(plan))
        context.insert(s)
        try? context.save()
        open = s
    }

    /// Carga un entrenamiento que ya pasó, con el horario de la visita.
    private func log(_ name: String, _ plan: [RoutineExercise], _ visit: GymVisit) {
        let s = GymSession(name: name, start: visit.arrival, end: visit.departure ?? .now, exercises: prepared(plan))
        context.insert(s)
        try? context.save()
        // Espera a que se cierre el menú antes de abrir otra pantalla.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { open = s }
    }
}

// MARK: - Entrenamiento en curso (o ya hecho)

struct SessionView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \GymSession.start, order: .reverse) private var all: [GymSession]
    let session: GymSession
    @State private var exercises: [SessionExercise]
    @State private var restEnd: Date?
    @State private var adding = false
    @State private var confirmDelete = false
    @State private var askPending = false
    @FocusState private var typing: Bool

    private static let restID = "rest.timer"
    private var live: Bool { session.end == nil }
    private var doneCount: Int { exercises.flatMap(\.doneSets).count }
    /// Series cargadas que no marcaste como hechas.
    private var pending: Int { Strength.pending(exercises) }

    init(session: GymSession) {
        self.session = session
        _exercises = State(initialValue: session.exercises)
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: session.name) {
                Button("Cerrar") { close() }.scaled(16).foregroundStyle(Theme.sub)
            } trailing: {
                Button(live ? "Terminar" : "Guardar") { finish() }
                    .scaled(16, .bold).foregroundStyle(Theme.green)
            }
            ScrollView {
                VStack(spacing: 12) {
                    summary
                    ForEach($exercises) { $e in
                        exerciseCard($e)
                    }
                    Button { adding = true } label: { IconText(icon: "plus", text: "Agregar ejercicio", size: 18) }
                        .buttonStyle(TintButtonStyle(color: Theme.green))
                    if !live && doneCount < exercises.flatMap(\.sets).count {
                        Button("Marcar todas las series como hechas") { exercises = Strength.allDone(exercises) }
                        .buttonStyle(TintButtonStyle())
                    }
                    Button("Eliminar entrenamiento") { confirmDelete = true }
                        .buttonStyle(TintButtonStyle(color: Theme.pink))
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .foregroundStyle(Theme.text)
        .background(AppBackground())
        .overlay(alignment: .bottom) { restBar }
        .onChange(of: exercises) { _, _ in store() }
        .sheet(isPresented: $adding) {
            ExercisePicker { name in
                let last = all.filter { $0.id != session.id }.flatMap(\.exercises)
                    .first { Strength.same($0.name, name) && !$0.doneSets.isEmpty }
                exercises.append(Strength.start(RoutineExercise(name: name), last: last))
            }
        }
        .confirmationDialog("¿Eliminar este entrenamiento?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Eliminar", role: .destructive) { remove() }
            Button("Cancelar", role: .cancel) {}
        }
        .confirmationDialog(pending == 1 ? "Hay 1 serie sin marcar" : "Hay \(pending) series sin marcar",
                            isPresented: $askPending, titleVisibility: .visible) {
            Button("Marcar como hechas y guardar") {
                exercises = Strength.allDone(exercises)
                complete()
            }
            if doneCount > 0 {
                Button("Guardar sin esas series", role: .destructive) { complete() }
            } else {
                Button("Eliminar entrenamiento", role: .destructive) { remove() }
            }
            Button("Volver", role: .cancel) {}
        } message: {
            Text("Solo se guardan las series con el tilde.")
        }
        .onAppear {
            if Demo.open == "undo-session" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { remove() }
            }
            guard Demo.open == "finish" else { return }
            for i in 0..<2 where !exercises.isEmpty { exercises[0].sets[i].done = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { finish() }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Listo") { typing = false }
            }
        }
    }

    private var summary: some View {
        HStack(spacing: 0) {
            VStack(spacing: 3) {
                if let end = session.end {
                    Text(Fmt.short(end.timeIntervalSince(session.start) / 60)).scaled(20, .heavy)
                } else {
                    TimelineView(.periodic(from: .now, by: 1)) { c in
                        Text(Fmt.duration(c.date.timeIntervalSince(session.start)))
                            .scaled(20, .heavy, digits: true)
                    }
                }
                Text("tiempo").scaled(12).foregroundStyle(Theme.sub)
            }
            .frame(maxWidth: .infinity)
            VerticalHairline(height: 34)
            cell("\(doneCount)", "series")
            VerticalHairline(height: 34)
            cell("\(CountingText.format(Strength.volume(exercises), decimals: 0, grouped: true)) kg", "volumen")
        }
        .glass()
    }

    private func cell(_ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Text(value).scaled(20, .heavy, digits: true).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).scaled(12).foregroundStyle(Theme.sub)
        }
        .frame(maxWidth: .infinity)
    }

    private func exerciseCard(_ e: Binding<SessionExercise>) -> some View {
        let item = e.wrappedValue
        return VStack(spacing: 10) {
            HStack {
                Text(item.name).scaled(17, .bold)
                Spacer()
                Menu {
                    Picker("Descanso", selection: e.rest) {
                        ForEach([30, 45, 60, 90, 120, 150, 180, 240], id: \.self) { Text(verbatim: "Descanso \($0) s").tag($0) }
                    }
                    Button("Quitar ejercicio", role: .destructive) { exercises.removeAll { $0.id == item.id } }
                } label: {
                    IconText(icon: "clock", text: "\(item.rest) s", size: 14, bold: false)
                        .scaled(13, .semibold).foregroundStyle(Theme.sub)
                }
                .accessibilityLabel(Text(verbatim: "Descanso de \(item.rest) segundos, opciones"))
            }
            HStack(spacing: 10) {
                Text("Serie").frame(width: 40, alignment: .leading)
                Text("Kilos").frame(maxWidth: .infinity)
                Text("Reps").frame(maxWidth: .infinity)
                Text("Hecha").frame(width: 44)
            }
            .scaled(11, .semibold).foregroundStyle(Theme.sub)
            ForEach(e.sets) { $s in
                let number = (item.sets.firstIndex { $0.id == s.id } ?? 0) + 1
                HStack(spacing: 10) {
                    Text(verbatim: "\(number)").scaled(15, .bold).foregroundStyle(Theme.sub)
                        .frame(width: 40, alignment: .leading)
                    TextField("0", value: $s.kg, format: .number)
                        .keyboardType(.decimalPad).focused($typing).modifier(SetField())
                        .accessibilityLabel(Text(verbatim: "Kilos, serie \(number)"))
                    TextField("0", value: $s.reps, format: .number)
                        .keyboardType(.numberPad).focused($typing).modifier(SetField())
                        .accessibilityLabel(Text(verbatim: "Repeticiones, serie \(number)"))
                    Button {
                        typing = false
                        s.done.toggle()
                        if s.done && live { startRest(item.rest) }
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    } label: {
                        Ic("check", 18, bold: true)
                            .foregroundStyle(s.done ? Color(hex: 0x03170a) : Theme.faint)
                            .frame(width: 44, height: 36)
                            .background(s.done ? Theme.green : .white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel(Text(verbatim: "Serie \(number) \(s.done ? "hecha" : "sin hacer")"))
                }
            }
            HStack(spacing: 10) {
                Button("Quitar serie") { if e.wrappedValue.sets.count > 1 { e.wrappedValue.sets.removeLast() } }
                    .disabled(item.sets.count <= 1)
                Spacer()
                Button("Agregar serie") {
                    let last = item.sets.last
                    e.wrappedValue.sets.append(SetLog(reps: last?.reps ?? 10, kg: last?.kg ?? 0))
                }
                .foregroundStyle(Theme.green)
            }
            .scaled(13, .semibold).foregroundStyle(Theme.sub)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .glass()
    }

    // MARK: Descanso

    @ViewBuilder private var restBar: some View {
        if let end = restEnd {
            TimelineView(.periodic(from: .now, by: 1)) { c in
                let left = end.timeIntervalSince(c.date)
                HStack(spacing: 14) {
                    Ic("clock", 22, bold: true).foregroundStyle(left > 0 ? Theme.blue : Theme.green)
                    Text(left > 0 ? "Descanso \(Fmt.duration(left.rounded(.up)))" : "¡A la próxima serie!")
                        .scaled(18, .bold, digits: true)
                    Spacer()
                    if left > 0 {
                        Button("+30 s") { startRest(Int(left) + 30) }.foregroundStyle(Theme.blue)
                    }
                    Button(left > 0 ? "Saltar" : "Listo") { stopRest() }.foregroundStyle(Theme.sub)
                }
                .scaled(15, .semibold)
                .padding(16)
                .background(GlassSurface(radius: 24))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.horizontal, 14).padding(.bottom, 8)
            }
        }
    }

    private func startRest(_ seconds: Int) {
        restEnd = Date().addingTimeInterval(Double(seconds))
        Reminders.add(id: Self.restID, title: "Terminó el descanso", body: "A la próxima serie.", action: "gym", category: nil,
                      trigger: UNTimeIntervalNotificationTrigger(timeInterval: Double(max(seconds, 1)), repeats: false))
    }

    private func stopRest() {
        restEnd = nil
        Reminders.center.removePendingNotificationRequests(withIdentifiers: [Self.restID])
    }

    // MARK: Guardar

    private func store() {
        guard session.modelContext != nil else { return }
        session.exercises = exercises
        try? context.save()
    }

    private func remove() {
        stopRest()
        dismiss()
        // Se borra cuando la pantalla ya se cerró: mientras tanto todavía lee sus datos.
        let (ctx, old, last) = (context, session, exercises)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            // Vacío no hay nada que recuperar.
            guard !last.isEmpty else {
                ctx.delete(old)
                try? ctx.save()
                return
            }
            let copy = old.copy
            copy.exercises = last
            Trash.remove([old], copies: [copy], text: "Entrenamiento eliminado", in: ctx) { WidgetBridge.refresh(context: ctx) }
        }
    }

    private func close() {
        // Uno ya terminado y sin series hechas no aporta nada, salvo que falte marcarlas.
        if !live && doneCount == 0 {
            if pending > 0 { askPending = true } else { remove() }
            return
        }
        store()
        dismiss()
    }

    private func finish() {
        typing = false
        if pending > 0 { askPending = true } else { complete() }
    }

    private func complete() {
        stopRest()
        // Sin ninguna serie hecha no hay nada para guardar.
        guard doneCount > 0 else { confirmDelete = true; return }
        let wasLive = live
        exercises = exercises.compactMap { e in
            var e = e
            e.sets = e.doneSets
            return e.sets.isEmpty ? nil : e
        }
        if wasLive { session.end = .now }
        store()
        WidgetBridge.refresh(context: context)
        let records = newRecords()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        if let first = records.first {
            Router.shared.show(Toast(icon: "trophy", text: records.count == 1 ? "Récord en \(first)" : "Récord en \(first) y \(records.count - 1) más",
                                     color: Theme.yellow))
        } else if wasLive {
            Router.shared.show(Toast(icon: "check", text: "Entrenamiento guardado"))
        }
        dismiss()
    }

    /// Ejercicios donde superaste tu mejor marca anterior.
    private func newRecords() -> [String] {
        let past = all.filter { $0.id != session.id && $0.start < session.start }.flatMap(\.exercises)
        return exercises.compactMap { e in
            let before = past.filter { Strength.same($0.name, e.name) }.map { Strength.best($0.sets) }.max() ?? 0
            return before > 0 && Strength.best(e.sets) > before + 0.01 ? e.name : nil
        }
    }
}

private struct SetField: ViewModifier {
    func body(content: Content) -> some View {
        content
            .multilineTextAlignment(.center)
            .scaled(17, .bold, digits: true)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Elegir ejercicio

struct ExercisePicker: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var sessions: [GymSession]
    @Query private var routines: [Routine]
    @State private var search = ""
    let pick: (String) -> Void

    private var names: [String] {
        var out = GymCatalog.exercises
        for n in sessions.flatMap(\.exercises).map(\.name) + routines.flatMap(\.exercises).map(\.name)
        where !out.contains(where: { Strength.same($0, n) }) { out.append(n) }
        return out.sorted { $0.localizedCompare($1) == .orderedAscending }
    }
    private var typed: String { search.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        NavigationStack {
            List {
                if !typed.isEmpty && !names.contains(where: { Strength.same($0, typed) }) {
                    Button { choose(typed) } label: { IconText(icon: "plus", text: "Crear «\(typed)»", size: 18) }
                        .foregroundStyle(Theme.green)
                }
                ForEach(names.filter { typed.isEmpty || $0.localizedStandardContains(typed) }, id: \.self) { n in
                    Button(n) { choose(n) }.foregroundStyle(Theme.text)
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Buscar o crear")
            .navigationTitle("Ejercicio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
        }
    }

    private func choose(_ n: String) { pick(n); dismiss() }
}

extension Routine {
    @MainActor
    func moveToTrash(_ context: ModelContext) {
        Trash.remove([self], copies: [copy], text: "Rutina eliminada", in: context) { WidgetBridge.refresh(context: context) }
    }
}

// MARK: - Editar rutina

struct RoutineEditView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let routine: Routine?
    @State private var name: String
    @State private var exercises: [RoutineExercise]
    @State private var adding = false

    init(routine: Routine?) {
        self.routine = routine
        _name = State(initialValue: routine?.name ?? "")
        _exercises = State(initialValue: routine?.exercises ?? [])
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Nombre (ej. Piernas)", text: $name)
                ForEach($exercises) { $e in
                    Section {
                        Text(e.name).scaled(16, .bold)
                        Stepper("Series: \(e.sets)", value: $e.sets, in: 1...12)
                        Stepper("Repeticiones: \(e.reps)", value: $e.reps, in: 1...50)
                        Stepper("Descanso: \(e.rest) s", value: $e.rest, in: 15...300, step: 15)
                        HStack {
                            Button("Subir") { up(e.id) }.disabled(exercises.first?.id == e.id)
                            Spacer()
                            Button("Quitar", role: .destructive) { exercises.removeAll { $0.id == e.id } }
                        }
                        .buttonStyle(.borderless)
                    }
                }
                Button("Agregar ejercicio") { adding = true }
                if let routine {
                    Section {
                        Button("Eliminar rutina", role: .destructive) {
                            dismiss()
                            routine.moveToTrash(context)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle(routine == nil ? "Nueva rutina" : "Editar rutina")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { save() }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .sheet(isPresented: $adding) { ExercisePicker { exercises.append(RoutineExercise(name: $0)) } }
        }
    }

    private func up(_ id: UUID) {
        guard let i = exercises.firstIndex(where: { $0.id == id }), i > 0 else { return }
        withAnimation { exercises.swapAt(i, i - 1) }
    }

    private func save() {
        let clean = name.trimmingCharacters(in: .whitespaces)
        if let routine {
            routine.name = clean
            routine.exercises = exercises
        } else {
            context.insert(Routine(name: clean, exercises: exercises))
        }
        try? context.save()
        dismiss()
    }
}

// MARK: - Progreso

struct StrengthProgressView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \GymSession.start) private var sessions: [GymSession]
    @State private var selected: String?

    private struct Mark: Identifiable {
        let id: UUID
        let date: Date
        let oneRM: Double
        let top: SetLog
    }

    private var names: [String] {
        var out: [String] = []
        for n in sessions.flatMap(\.exercises).filter({ Strength.best($0.sets) > 0 }).map(\.name)
        where !out.contains(where: { Strength.same($0, n) }) { out.append(n) }
        return out.sorted { $0.localizedCompare($1) == .orderedAscending }
    }

    private func marks(_ name: String) -> [Mark] {
        sessions.compactMap { s in
            let sets = s.exercises.filter { Strength.same($0.name, name) }.flatMap(\.doneSets)
            guard Strength.best(sets) > 0, let top = sets.max(by: { ($0.kg, $0.reps) < ($1.kg, $1.reps) }) else { return nil }
            return Mark(id: s.id, date: s.start, oneRM: Strength.best(sets), top: top)
        }
    }

    var body: some View {
        let list = names
        let name = selected ?? list.first
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if let name {
                        Picker("Ejercicio", selection: Binding(get: { name }, set: { selected = $0 })) {
                            ForEach(list, id: \.self) { Text($0).tag($0) }
                        }
                        .tint(Theme.green)
                        content(marks(name))
                    } else {
                        Text("Cuando guardes entrenamientos con kilos vas a ver tu progreso acá.")
                            .scaled(14).foregroundStyle(Theme.sub).multilineTextAlignment(.center)
                            .glass()
                    }
                }
                .padding(16)
            }
            .background(AppBackground())
            .navigationTitle("Progreso")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } } }
        }
        .foregroundStyle(Theme.text)
    }

    @ViewBuilder private func content(_ marks: [Mark]) -> some View {
        let heaviest = marks.map(\.top).max { ($0.kg, $0.reps) < ($1.kg, $1.reps) }
        HStack(spacing: 12) {
            StatTile(icon: "trophy", title: "Más pesado", value: 0, unit: "kg", color: Theme.yellow,
                     text: heaviest.map { $0.kg.formatted() } ?? "–")
            StatTile(icon: "trend", title: "Máximo estimado", value: marks.map(\.oneRM).max() ?? 0, unit: "kg", color: Theme.green)
        }
        VStack(alignment: .leading, spacing: 10) {
            Text("Máximo estimado a una repetición").scaled(14, .bold)
            Chart(marks) { m in
                LineMark(x: .value("Fecha", m.date), y: .value("kg", m.oneRM)).foregroundStyle(Theme.green)
                PointMark(x: .value("Fecha", m.date), y: .value("kg", m.oneRM)).foregroundStyle(Theme.green)
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(height: 180)
        }
        .glass()
        VStack(spacing: 0) {
            ForEach(marks.reversed()) { m in
                HStack {
                    Text(Fmt.day(m.date)).scaled(15)
                    Spacer()
                    Text(verbatim: "\(m.top.kg.formatted()) kg × \(m.top.reps)").scaled(15, .bold, digits: true)
                }
                .padding(.vertical, 10)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
        .glass(padding: 0)
    }
}
