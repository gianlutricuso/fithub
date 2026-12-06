import SwiftUI
import SwiftData

struct AccountView: View {
    @Environment(\.modelContext) private var context
    @ObservedObject private var p = Profile.shared
    @ObservedObject private var health = HealthService.shared
    @Query private var foods: [FoodEntry]
    @Query private var workouts: [Workout]
    @Query private var visits: [GymVisit]

    @State private var apiKey = ""
    @State private var keyStatus: String?
    @State private var testing = false

    private let spring = Animation.spring(response: 0.4, dampingFraction: 0.8)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    ScreenHeader(kicker: "Perfil y metas", title: "Cuenta").rise(0)
                    profileCard.rise(1)

                    SectionLabel("Tu objetivo")
                    VStack(spacing: 2) {
                        ForEach(FitGoal.allCases) { g in
                            OptionRow(selected: p.goal == g, icon: g.icon, title: g.title, detail: g.detail) {
                                withAnimation(spring) { p.goal = g }
                                changed()
                            }
                        }
                    }
                    .glass(padding: 6)
                    .rise(2)

                    SectionLabel("Tus datos")
                    dataCard.rise(3)

                    SectionLabel("Nivel de actividad")
                    VStack(spacing: 2) {
                        ForEach(ActivityLevel.allCases) { a in
                            OptionRow(selected: p.activity == a, title: a.title, detail: a.detail) {
                                withAnimation(spring) { p.activity = a }
                                changed()
                            }
                        }
                    }
                    .glass(padding: 6)

                    SectionLabel("Tu plan diario")
                    planCard

                    SectionLabel("Notificaciones")
                    NotificationSettingsCard()

                    SectionLabel("Inteligencia artificial")
                    aiCard

                    SectionLabel("Permisos")
                    VStack(spacing: 10) {
                        Button { Task { await health.requestAuthorization() } } label: {
                            Label("Conectar Apple Salud", systemImage: "heart.fill")
                        }
                        .buttonStyle(TintButtonStyle(color: Theme.pink))
                        Button {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        } label: { Label("Abrir Ajustes de iOS", systemImage: "gearshape.fill") }
                        .buttonStyle(TintButtonStyle())
                    }
                    .glass()

                    HStack(spacing: 8) {
                        AppLogo(size: 22)
                        Text("FitHub").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.sub)
                    }
                    .padding(.top, 8)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 110)
            }
            .scrollDismissesKeyboard(.interactively)
            .screen()
            .onAppear { apiKey = Keychain.get(ClaudeService.keyName) ?? "" }
        }
    }

    @MainActor
    private func changed() { WidgetBridge.refresh(context: context) }

    // MARK: Perfil

    private var profileCard: some View {
        HStack(spacing: 14) {
            Avatar(size: 60)
            VStack(alignment: .leading, spacing: 3) {
                TextField("Tu nombre", text: $p.name)
                    .font(.system(size: 19, weight: .bold))
                Text("\(p.isMale ? "Hombre" : "Mujer") · \(p.age) años · \(p.height) cm · \(Int(p.weight)) kg")
                    .font(.system(size: 13)).foregroundStyle(Theme.sub)
            }
        }
        .glass()
    }

    private var dataCard: some View {
        VStack(spacing: 0) {
            SettingRow(icon: "person.fill", title: "Género") {
                HStack(spacing: 2) {
                    ForEach([true, false], id: \.self) { male in
                        Button {
                            withAnimation(spring) { p.isMale = male }
                            changed()
                        } label: {
                            Text(male ? "Hombre" : "Mujer")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(p.isMale == male ? .black : .white)
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background { if p.isMale == male { Capsule().fill(Theme.green) } }
                        }
                        .buttonStyle(PressStyle())
                    }
                }
                .padding(3)
                .background(.white.opacity(0.07), in: Capsule())
            }
            Divider8()
            SettingRow(icon: "birthday.cake.fill", title: "Edad") {
                ValueStepper(text: "\(p.age) años",
                             minus: { withAnimation { p.age = max(14, p.age - 1) }; changed() },
                             plus: { withAnimation { p.age = min(90, p.age + 1) }; changed() })
            }
            Divider8()
            SettingRow(icon: "ruler.fill", title: "Estatura") {
                ValueStepper(text: "\(p.height) cm",
                             minus: { withAnimation { p.height = max(130, p.height - 1) }; changed() },
                             plus: { withAnimation { p.height = min(220, p.height + 1) }; changed() })
            }
            Divider8()
            SettingRow(icon: "scalemass.fill", title: "Peso") {
                ValueStepper(text: "\(Int(p.weight)) kg",
                             minus: { withAnimation { p.weight = max(35, p.weight - 1) }; changed() },
                             plus: { withAnimation { p.weight = min(200, p.weight + 1) }; changed() })
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 4)
        .glass(padding: 0)
    }

    // MARK: Plan

    private var planCard: some View {
        let plan = p.plan
        let c = p.computed
        return VStack(alignment: .leading, spacing: 12) {
            Text(p.manual ? "PERSONALIZADO" : "CALCULADO PARA VOS")
                .font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.sub)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                AnimatedNumber(value: plan.kcal).font(.system(size: 42, weight: .heavy, design: .rounded))
                Text("kcal/día").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.sub)
            }
            HStack(spacing: 10) {
                planMacro("Proteína", plan.protein, Theme.pink)
                planMacro("Carbos", plan.carbs, Theme.orange)
                planMacro("Grasas", plan.fat, Theme.blue)
            }
            if !p.manual {
                Text("Metabolismo basal \(Int(c.bmr)) kcal · Gasto total \(Int(c.tdee)) kcal · \(p.goal.detail.lowercased()) · proteína \(String(format: "%.1f", p.goal.proteinPerKg)) g por kg")
                    .font(.system(size: 12)).foregroundStyle(Theme.sub).fixedSize(horizontal: false, vertical: true)
            }
            Divider8()
            SettingRow(title: "Editar a mano", detail: "Poné tus propias metas") {
                Toggle("", isOn: Binding(get: { p.manual }, set: { on in
                    withAnimation(spring) { if on { p.startManual() } else { p.manual = false } }
                    changed()
                }))
                .labelsHidden()
                .tint(Theme.green)
            }
            if p.manual {
                VStack(spacing: 0) {
                    SettingRow(title: "Calorías") {
                        ValueStepper(text: "\(Int(p.customKcal)) kcal",
                                     minus: { p.customKcal = max(800, p.customKcal - 50); changed() },
                                     plus: { p.customKcal += 50; changed() })
                    }
                    SettingRow(title: "Proteína") {
                        ValueStepper(text: "\(Int(p.customProtein)) g",
                                     minus: { p.customProtein = max(0, p.customProtein - 5); changed() },
                                     plus: { p.customProtein += 5; changed() })
                    }
                    SettingRow(title: "Carbohidratos") {
                        ValueStepper(text: "\(Int(p.customCarbs)) g",
                                     minus: { p.customCarbs = max(0, p.customCarbs - 5); changed() },
                                     plus: { p.customCarbs += 5; changed() })
                    }
                    SettingRow(title: "Grasas") {
                        ValueStepper(text: "\(Int(p.customFat)) g",
                                     minus: { p.customFat = max(0, p.customFat - 5); changed() },
                                     plus: { p.customFat += 5; changed() })
                    }
                    Button("Volver al cálculo automático (\(Int(c.kcal)) kcal)") {
                        withAnimation(spring) { p.manual = false }
                        changed()
                    }
                    .buttonStyle(TintButtonStyle())
                    .padding(.top, 6)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .glass()
    }

    private func planMacro(_ name: String, _ v: Double, _ color: Color) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 0) {
                AnimatedNumber(value: v)
                Text(" g")
            }
            .font(.system(size: 20, weight: .heavy, design: .rounded))
            .foregroundStyle(color)
            Text(name).font(.system(size: 11)).foregroundStyle(Theme.sub)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: IA

    private var aiCard: some View {
        VStack(spacing: 10) {
            OptionRow(selected: p.model == ClaudeService.defaultModel, icon: "bolt.fill", iconColor: Theme.orange,
                      title: "Claude Haiku 5.5", detail: "Recomendado · rápido y muy económico") {
                withAnimation(spring) { p.model = ClaudeService.defaultModel }
            }
            OptionRow(selected: p.model == ClaudeService.sonnetModel, icon: "cpu.fill", iconColor: Theme.purple,
                      title: "Claude Sonnet 5.5", detail: "Más preciso con platos complicados · ~20× más caro") {
                withAnimation(spring) { p.model = ClaudeService.sonnetModel }
            }
            HStack(spacing: 10) {
                Image(systemName: "key.fill").foregroundStyle(Theme.sub)
                SecureField("API key (sk-ant-…)", text: $apiKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if ClaudeService.hasKey {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green)
                }
            }
            .padding(12)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            HStack(spacing: 10) {
                Button("Guardar") {
                    Keychain.set(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), for: ClaudeService.keyName)
                    keyStatus = apiKey.isEmpty ? "API key borrada." : "Guardada en el llavero del iPhone."
                }
                .buttonStyle(TintButtonStyle(color: Theme.green))
                Button {
                    testing = true; keyStatus = nil
                    let m = p.model
                    Task {
                        do { try await ClaudeService.ping(model: m); keyStatus = "Conexión con Claude OK." }
                        catch { keyStatus = error.localizedDescription }
                        testing = false
                    }
                } label: {
                    HStack(spacing: 6) {
                        if testing { ProgressView() }
                        Text("Probar")
                    }
                }
                .buttonStyle(TintButtonStyle())
                .disabled(testing)
            }
            if let keyStatus {
                Text(keyStatus).font(.system(size: 13)).foregroundStyle(Theme.sub)
            }
            Text("Conseguí tu clave en console.anthropic.com. Se guarda cifrada en el iPhone y solo se envía a Anthropic. Cada análisis usa créditos de tu cuenta.")
                .font(.system(size: 12)).foregroundStyle(Theme.sub)
                .fixedSize(horizontal: false, vertical: true)
        }
        .glass(padding: 10)
    }
}

// MARK: - Notificaciones

struct NotificationSettingsCard: View {
    @Environment(\.modelContext) private var context
    @ObservedObject private var p = Profile.shared
    @Query private var foods: [FoodEntry]
    @Query private var workouts: [Workout]
    @Query private var visits: [GymVisit]

    var body: some View {
        VStack(spacing: 0) {
            row("camera.fill", Theme.green, "Comidas", "Comer y sacarle foto", test: "meal", isOn: $p.remindMeals)
            if p.remindMeals {
                VStack(spacing: 4) {
                    ForEach(Meal.allCases) { m in
                        HStack {
                            Text(m.rawValue).font(.system(size: 15))
                            Spacer()
                            DatePicker("", selection: timeBinding(m), displayedComponents: .hourAndMinute)
                                .labelsHidden()
                        }
                        .padding(.leading, 48)
                    }
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Solo si todavía no la cargaste").font(.system(size: 15))
                            Text("Si ya la subiste, no te aviso").font(.system(size: 11)).foregroundStyle(Theme.sub)
                        }
                        Spacer()
                        Toggle("", isOn: bind($p.onlyIfMissing)).labelsHidden().tint(Theme.green)
                    }
                    .padding(.leading, 48)
                    .padding(.top, 4)
                }
                .padding(.bottom, 10)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            Divider8()
            row("drop.fill", Theme.blue, "Agua", "De 10 a 22 h", test: "water", isOn: $p.remindWater)
            if p.remindWater {
                HStack {
                    Text("Cada").font(.system(size: 15))
                    Spacer()
                    ValueStepper(text: p.waterEvery == 1 ? "1 hora" : "\(p.waterEvery) horas",
                                 minus: { p.waterEvery = max(1, p.waterEvery - 1); update() },
                                 plus: { p.waterEvery = min(4, p.waterEvery + 1); update() })
                }
                .padding(.leading, 48)
                .padding(.bottom, 12)
                .transition(.opacity)
            }
            Divider8()
            row("sparkles", Theme.magenta, "Coach IA", "Tip diario y resumen", test: "coach", isOn: $p.remindCoach)
            Divider8()
            row("dumbbell.fill", Theme.purple, "Gimnasio", "Llegada y salida", test: "gym", isOn: $p.remindGym)
        }
        .padding(.horizontal, 14).padding(.vertical, 4)
        .glass(padding: 0)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: p.remindMeals)
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: p.remindWater)
    }

    private func row(_ icon: String, _ color: Color, _ title: String, _ detail: String,
                     test: String, isOn: Binding<Bool>) -> some View {
        SettingRow(icon: icon, color: color, title: title, detail: detail) {
            HStack(spacing: 8) {
                if isOn.wrappedValue {
                    Button("Probar") { runTest(test) }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.sub)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(.white.opacity(0.08), in: Capsule())
                        .buttonStyle(PressStyle())
                }
                Toggle("", isOn: bind(isOn)).labelsHidden().tint(Theme.green)
            }
        }
    }

    /// Cada cambio pide permiso (si hace falta) y reprograma.
    private func bind(_ b: Binding<Bool>) -> Binding<Bool> {
        Binding(get: { b.wrappedValue }, set: { v in
            b.wrappedValue = v
            update()
        })
    }

    private func timeBinding(_ m: Meal) -> Binding<Date> {
        Binding(get: {
            let mins = p.minutes(for: m)
            return Calendar.current.date(bySettingHour: mins / 60, minute: mins % 60, second: 0, of: .now) ?? .now
        }, set: { d in
            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
            p.setMinutes((c.hour ?? 0) * 60 + (c.minute ?? 0), for: m)
            update()
        })
    }

    private func update() {
        Task {
            _ = await Reminders.requestPermission()
            await MainActor.run { WidgetBridge.refresh(context: context) }
        }
    }

    private func runTest(_ kind: String) {
        let plan = p.plan
        let eaten = foods.filter { Calendar.current.isDateInToday($0.date) }.reduce(0) { $0 + $1.calories }
        let cfg = p.reminderConfig(kcalEaten: eaten)
        let week = WeekStats.compute(foods: foods, workouts: workouts, visits: visits, plan: plan,
                                     steps: HealthService.shared.steps)
        let tip = (Coach.cached() ?? Coach.local(week, goal: p.goal)).tips.first
        Task {
            _ = await Reminders.requestPermission()
            Reminders.test(kind, cfg: cfg, tip: tip)
        }
    }
}
