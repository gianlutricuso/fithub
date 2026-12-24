import SwiftUI
import SwiftData

/// Charla con el Coach, que conoce tus datos de hoy y de la semana.
struct ChatView: View {
    struct Message: Identifiable, Equatable {
        let id = UUID()
        let mine: Bool
        let text: String
    }

    @Environment(\.dismiss) private var dismiss
    @Query private var foods: [FoodEntry]
    @Query private var workouts: [Workout]
    @Query private var visits: [GymVisit]
    @Query(sort: \GymSession.start, order: .reverse) private var sessions: [GymSession]
    @ObservedObject private var p = Profile.shared
    @State private var messages: [Message] = []
    @State private var draft = ""
    @State private var loading = false
    @State private var errorText: String?

    private let ideas = ["¿Qué ceno con lo que me queda hoy?", "¿Cómo llego a la proteína?", "¿Qué entreno hoy?"]

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "Coach IA") {
                Button("Cerrar") { dismiss() }.font(.system(size: 16)).foregroundStyle(Theme.sub)
            } trailing: { EmptyView() }

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 10) {
                        if messages.isEmpty {
                            Text("Preguntame lo que quieras. Ya sé tus metas, lo que comiste hoy y cómo venís esta semana.")
                                .font(.system(size: 14)).foregroundStyle(Theme.sub).multilineTextAlignment(.center)
                                .padding(.vertical, 10)
                            ForEach(ideas, id: \.self) { i in Button(i) { send(i) }.buttonStyle(TintButtonStyle()) }
                        }
                        ForEach(messages) { bubble($0).id($0.id) }
                        if loading { Shimmer(width: 0.6).glass() }
                        if let errorText { Text(errorText).font(.system(size: 13)).foregroundStyle(Theme.pink) }
                    }
                    .padding(16)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: messages) { _, m in withAnimation { proxy.scrollTo(m.last?.id, anchor: .bottom) } }
            }

            HStack(spacing: 10) {
                TextField("Escribí tu pregunta", text: $draft, axis: .vertical)
                    .lineLimit(1...4)
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                Button { send(draft) } label: {
                    Text("Enviar").font(.system(size: 15, weight: .bold)).foregroundStyle(canSend ? Theme.pink : Theme.faint)
                }
                .disabled(!canSend)
            }
            .padding(14)
        }
        .foregroundStyle(Theme.text)
        .sheetStyle()
    }

    private var canSend: Bool { !loading && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func bubble(_ m: Message) -> some View {
        Text(m.text)
            .font(.system(size: 15)).lineSpacing(3).textSelection(.enabled)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(m.mine ? Theme.magenta.opacity(0.28) : .white.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .frame(maxWidth: .infinity, alignment: m.mine ? .trailing : .leading)
            .padding(m.mine ? .leading : .trailing, 36)
    }

    @MainActor
    private func send(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !loading else { return }
        messages.append(Message(mine: true, text: text))
        draft = ""
        errorText = nil
        loading = true
        // Solo los últimos mensajes; la charla siempre tiene que empezar con uno tuyo.
        let turns = messages.suffix(12).drop { !$0.mine }.map { (mine: $0.mine, text: $0.text) }
        let system = systemPrompt
        let model = p.model
        Task {
            do {
                let reply = try await ClaudeService.chat(system: system, turns: Array(turns), model: model)
                messages.append(Message(mine: false, text: reply.trimmingCharacters(in: .whitespacesAndNewlines)))
            } catch {
                errorText = error.localizedDescription
                messages.removeLast()
                draft = text   // para reintentar sin volver a escribir
            }
            loading = false
        }
    }

    private var systemPrompt: String {
        let cal = Calendar.current
        let today = foods.filter { cal.isDateInToday($0.date) }
        let plan = p.plan
        let kcal = today.reduce(0) { $0 + $1.calories }, protein = today.reduce(0) { $0 + $1.protein }
        let carbs = today.reduce(0) { $0 + $1.carbs }, fat = today.reduce(0) { $0 + $1.fat }
        let week = WeekStats.compute(foods: foods, workouts: workouts, visits: visits, plan: plan, steps: HealthService.shared.steps)
        let meals = today.map { "\($0.meal): \($0.name) (\(Int($0.calories)) kcal)" }.joined(separator: "; ")
        let training = sessions.prefix(5).map { s in
            let list = s.exercises.compactMap { e -> String? in
                guard let top = e.doneSets.max(by: { $0.kg < $1.kg }) else { return nil }
                return "\(e.name) \(top.kg.formatted()) kg x \(top.reps)"
            }.joined(separator: ", ")
            return "\(s.start.formatted(.dateTime.day().month())) \(s.name): \(list.isEmpty ? "sin series" : list)"
        }.joined(separator: "\n")
        return """
        Sos un coach de nutrición y entrenamiento. Hablás en español rioplatense, directo y amable, sin emojis. \
        Respondé corto (hasta 120 palabras), en texto plano sin markdown, con cantidades concretas y comida común en Argentina. \
        Usá los datos de abajo y no inventes otros. Ante dolor, lesión o un problema de salud, sugerí ver a un profesional.
        Ahora: \(Date.now.formatted(.dateTime.weekday(.wide).hour().minute().locale(Fmt.locale))).
        Perfil: \(p.isMale ? "hombre" : "mujer"), \(p.age) años, \(p.height) cm, \(p.weight.formatted()) kg. Objetivo: \(p.goal.title.lowercased()).
        Metas diarias: \(Int(plan.kcal)) kcal, \(Int(plan.protein)) g proteína, \(Int(plan.carbs)) g carbohidratos, \(Int(plan.fat)) g grasas.
        Hoy lleva: \(Int(kcal)) kcal, \(Int(protein)) g proteína, \(Int(carbs)) g carbohidratos, \(Int(fat)) g grasas.
        Comidas de hoy: \(meals.isEmpty ? "ninguna cargada" : meals).
        Últimos 7 días: promedio \(Int(week.avgKcal)) kcal y \(Int(week.avgProtein)) g de proteína, \(week.gymVisits) visitas al gimnasio, \(String(format: "%.1f", week.km)) km.
        Últimos entrenamientos de fuerza:
        \(training.isEmpty ? "ninguno registrado" : training)
        """
    }
}
