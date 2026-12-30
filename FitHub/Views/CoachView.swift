import SwiftUI
import SwiftData

/// Análisis de la semana con tips de comida, entrenamiento y descanso.
struct CoachView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var foods: [FoodEntry]
    @Query private var workouts: [Workout]
    @Query private var visits: [GymVisit]
    @ObservedObject private var p = Profile.shared

    @State private var aiReport: CoachReport? = Coach.cached()
    @State private var loading = false
    @State private var errorText: String?
    @State private var showChat = false

    private var week: WeekStats {
        WeekStats.compute(foods: foods, workouts: workouts, visits: visits, plan: p.plan,
                          steps: HealthService.shared.steps)
    }
    private var modelName: String { p.model == ClaudeService.sonnetModel ? "Sonnet 5.5" : "Haiku 5.5" }

    var body: some View {
        let w = week
        let report = aiReport ?? Coach.local(w, goal: p.goal)
        VStack(spacing: 0) {
            SheetHeader(title: "Tu semana") {
                Button("Cerrar") { dismiss() }.scaled(16).foregroundStyle(Theme.sub)
            } trailing: {
                Button { askAI() } label: { Ic("refresh", 20, bold: true).foregroundStyle(Theme.pink).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .accessibilityLabel("Actualizar análisis")
                    .disabled(loading || !ClaudeService.hasKey)
                    .opacity(ClaudeService.hasKey ? 1 : 0.35)
            }
            ScrollView {
                if loading { skeleton } else { content(w, report) }
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(Theme.text)
        .sheetStyle()
        .sheet(isPresented: $showChat) { ChatView() }
        .onAppear { if Demo.open == "chat" { showChat = true } }
    }

    private var skeleton: some View {
        VStack(spacing: 12) {
            IconText(icon: "sparkle", text: "Analizando tu semana…", size: 18)
                .scaled(16, .semibold)
                .padding(.horizontal, 20).padding(.vertical, 12)
                .background(Theme.ai, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.vertical, 28)
            ForEach(0..<2, id: \.self) { _ in
                VStack(spacing: 10) {
                    Shimmer(width: 0.55)
                    Shimmer()
                    Shimmer(width: 0.75)
                }
                .glass()
            }
        }
        .padding(.horizontal, 16)
    }

    private func content(_ w: WeekStats, _ r: CoachReport) -> some View {
        VStack(spacing: 12) {
            VStack(spacing: 0) {
                ZStack {
                    RingArc(progress: Double(w.score) / 100, lineWidth: 12,
                            colors: [Theme.orange, Theme.magenta, Theme.purple])
                    VStack(spacing: 0) {
                        AnimatedNumber(value: Double(w.score)).scaled(44, .heavy)
                        Text("de 100").scaled(12).foregroundStyle(Theme.sub)
                    }
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    .accessibilityElement(children: .combine)
                }
                .frame(width: 140, height: 140)
                Text(r.summary)
                    .scaled(16, .semibold)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8).padding(.top, 14).padding(.bottom, 4)
                Text(verbatim: "Objetivo: \(p.goal.title.lowercased())").scaled(12).foregroundStyle(Theme.sub)
            }
            .padding(.top, 8).padding(.bottom, 4)
            .rise(0)

            TileGrid {
                stat("flame", "Promedio diario", "\(Int(w.avgKcal))", "kcal", "meta \(Int(w.plan.kcal))", Theme.orange)
                stat("food", "Proteína", "\(Int(w.avgProtein))", "g/día", "meta \(Int(w.plan.protein)) g", Theme.pink)
                stat("dumbbell", "Gimnasio", "\(w.gymVisits)", "visitas", Fmt.minutes(w.gymMinutes), Theme.purple)
                stat("steps", "Pasos", CountingText.format(Double(w.stepsToday), decimals: 0, grouped: true), "hoy", "meta 8.000", Theme.blue)
            }
            .rise(1)

            dayStrip(w).rise(2)

            if !r.wins.isEmpty {
                SectionLabel("Lo que va bien")
                VStack(spacing: 0) {
                    ForEach(Array(r.wins.enumerated()), id: \.offset) { i, win in
                        HStack(alignment: .top, spacing: 12) {
                            Ic("check", 18, bold: true).foregroundStyle(Theme.green).padding(.top, 1)
                            Text(win).scaled(14).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 11)
                        if i < r.wins.count - 1 { Hairline() }
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 6)
                .glass(padding: 0)
                .rise(3)
            }

            SectionLabel("Para mejorar")
            ForEach(Array(r.tips.enumerated()), id: \.element.id) { i, tip in
                tipCard(tip).rise(4 + i)
            }

            HStack(spacing: 8) {
                Ic("sparkle", 14).foregroundStyle(Theme.pink)
                Text(verbatim: r.byAI ? "Generado por Claude \(modelName) con tus datos de la semana"
                            : "Calculado con tus números de la semana")
            }
            .scaled(12).foregroundStyle(Theme.sub)
            .padding(.top, 4)

            if ClaudeService.hasKey {
                Button { askAI() } label: {
                    IconText(icon: "sparkle", text: aiReport == nil ? "Analizar con Claude" : "Actualizar análisis")
                }
                .buttonStyle(AIButtonStyle())
                Button { showChat = true } label: { Text("Preguntale al Coach") }
                    .buttonStyle(TintButtonStyle(color: Theme.pink))
            } else {
                Text("Cargá tu API key en Cuenta para que Claude analice tu semana en detalle.")
                    .scaled(12).foregroundStyle(Theme.sub).multilineTextAlignment(.center)
            }
            if let errorText {
                Text(errorText).scaled(13).foregroundStyle(Theme.pink)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 30)
    }

    private func stat(_ icon: String, _ title: String, _ value: String, _ unit: String, _ note: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Ic(icon, 16)
                Text(title).scaled(13, .semibold).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(color)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).scaled(24, .bold, digits: true)
                Text(unit).scaled(14, .medium).foregroundStyle(Theme.sub)
            }
            Text(note).scaled(11).foregroundStyle(Theme.sub).padding(.top, -6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(padding: 14)
    }

    private func dayStrip(_ w: WeekStats) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Calorías por día").scaled(14, .bold)
                Spacer()
                Text(verbatim: "\(w.inRange)/7 en tu meta").scaled(12).foregroundStyle(Theme.sub)
            }
            HStack(spacing: 8) {
                ForEach(w.days) { d in
                    let diff = w.plan.kcal > 0 ? (d.kcal - w.plan.kcal) / w.plan.kcal : 0
                    let ok = d.logged && abs(diff) <= 0.1
                    let col: Color = !d.logged ? Theme.sub : ok ? Theme.green : diff > 0 ? Theme.orange : Theme.blue
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(col.opacity(0.13))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(col.opacity(0.33)))
                            .overlay {
                                if d.logged {
                                    Ic(ok ? "check" : diff > 0 ? "plus" : "trend", 14, bold: true).foregroundStyle(col)
                                } else {
                                    Text("–").foregroundStyle(col)
                                }
                            }
                            .frame(height: 34)
                        Text(DayBars.label(d.date)).scaled(11).foregroundStyle(Theme.sub)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: dayText(d.date, kcal: d.logged ? d.kcal : nil, ok: ok, above: diff > 0)))
                }
            }
            HStack(spacing: 12) {
                Text("● en meta").foregroundStyle(Theme.green)
                Text("● arriba").foregroundStyle(Theme.orange)
                Text("● abajo").foregroundStyle(Theme.blue)
            }
            .scaled(11)
            .frame(maxWidth: .infinity)
        }
        .glass()
    }

    /// Lo que dice VoiceOver de cada día.
    private func dayText(_ date: Date, kcal: Double?, ok: Bool, above: Bool) -> String {
        guard let kcal else { return "\(Fmt.day(date)): sin comidas cargadas" }
        let state = ok ? "en tu meta" : above ? "arriba de tu meta" : "abajo de tu meta"
        return "\(Fmt.day(date)): \(Int(kcal)) kcal, \(state)"
    }

    private func tipCard(_ tip: CoachTip) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                IconChip(icon: tip.icon, color: tip.color, size: 34, iconSize: 18)
                Text(tip.category.uppercased()).scaled(11, .bold).tracking(0.5).foregroundStyle(tip.color)
            }
            .padding(.bottom, 8)
            Text(tip.title).scaled(16, .bold)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 4)
            Text(tip.body).scaled(14).foregroundStyle(Theme.sub).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass()
    }

    @MainActor
    private func askAI() {
        loading = true
        errorText = nil
        let w = week
        Task {
            do {
                let r = try await Coach.ai(w, profile: p)
                Coach.store(r)
                withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { aiReport = r }
                WidgetBridge.refresh(context: context)
            } catch {
                errorText = error.localizedDescription
            }
            loading = false
        }
    }
}
