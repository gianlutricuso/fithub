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
    @State private var open: String?

    private var week: WeekStats {
        WeekStats.compute(foods: foods, workouts: workouts, visits: visits, plan: p.plan,
                          steps: HealthService.shared.steps)
    }

    var body: some View {
        let w = week
        let report = aiReport ?? Coach.local(w, goal: p.goal)
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    scoreCard(w, report).rise(0)
                    dayStrip(w).rise(1)

                    if !report.wins.isEmpty {
                        SectionLabel("Lo que hiciste bien")
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(report.wins, id: \.self) { win in
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green)
                                    Text(win).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                        .glass()
                        .rise(2)
                    }

                    SectionLabel("Qué hacer esta semana")
                    ForEach(Array(report.tips.enumerated()), id: \.element.id) { i, tip in
                        tipCard(tip).rise(3 + i)
                    }

                    Button { askAI() } label: {
                        HStack(spacing: 8) {
                            if loading { ProgressView().tint(.black) } else { Image(systemName: "sparkles") }
                            Text(loading ? "Analizando tu semana…" : (aiReport == nil ? "Analizar con Claude" : "Actualizar análisis"))
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle(colors: [Theme.magenta, Theme.purple]))
                    .disabled(loading || !ClaudeService.hasKey)
                    .opacity(ClaudeService.hasKey ? 1 : 0.45)
                    .padding(.top, 6)

                    if !ClaudeService.hasKey {
                        Text("Estos tips salen de tus números. Cargá tu API key en Cuenta para que Claude analice tu semana en detalle.")
                            .font(.system(size: 12)).foregroundStyle(Theme.sub).multilineTextAlignment(.center)
                    }
                    if let errorText {
                        Text(errorText).font(.system(size: 13)).foregroundStyle(Theme.pink)
                    }
                }
                .padding(16)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .background(AppBackground())
            .navigationTitle("Coach IA")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } } }
        }
        .presentationBackground(.black)
    }

    private func scoreCard(_ w: WeekStats, _ r: CoachReport) -> some View {
        HStack(spacing: 16) {
            ZStack {
                RingArc(progress: Double(w.score) / 100, lineWidth: 9,
                        colors: w.score >= 60 ? Theme.kcalColors : Theme.overColors)
                VStack(spacing: 0) {
                    AnimatedNumber(value: Double(w.score)).font(.system(size: 26, weight: .heavy, design: .rounded))
                    Text("de 100").font(.system(size: 10)).foregroundStyle(Theme.sub)
                }
            }
            .frame(width: 92, height: 92)
            VStack(alignment: .leading, spacing: 6) {
                Text(r.byAI ? "ANÁLISIS DE CLAUDE" : "TU SEMANA")
                    .font(.system(size: 11, weight: .bold)).tracking(0.6).foregroundStyle(Theme.magenta)
                Text(r.summary).font(.system(size: 15, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .glass(border: Theme.magenta.opacity(0.28))
    }

    private func dayStrip(_ w: WeekStats) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Calorías por día").font(.system(size: 14, weight: .bold))
                Spacer()
                Text("Promedio \(Int(w.avgKcal)) kcal").font(.system(size: 12)).foregroundStyle(Theme.sub)
            }
            HStack(spacing: 8) {
                ForEach(w.days) { d in
                    let diff = w.plan.kcal > 0 ? (d.kcal - w.plan.kcal) / w.plan.kcal : 0
                    let ok = d.logged && abs(diff) <= 0.1
                    let col: Color = !d.logged ? Theme.sub : ok ? Theme.green : diff > 0 ? Theme.orange : Theme.blue
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(col.opacity(0.14))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(col.opacity(0.4)))
                            .overlay(
                                Image(systemName: !d.logged ? "minus" : ok ? "checkmark" : diff > 0 ? "arrow.up" : "arrow.down")
                                    .font(.system(size: 12, weight: .heavy)).foregroundStyle(col)
                            )
                            .frame(height: 34)
                        Text(d.date.formatted(.dateTime.weekday(.narrow)).uppercased())
                            .font(.system(size: 11)).foregroundStyle(Theme.sub)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            HStack(spacing: 14) {
                legend(Theme.green, "En meta")
                legend(Theme.orange, "Te pasaste")
                legend(Theme.blue, "Te faltó")
            }
        }
        .glass()
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(c).frame(width: 7, height: 7)
            Text(t).font(.system(size: 11)).foregroundStyle(Theme.sub)
        }
    }

    private func tipCard(_ tip: CoachTip) -> some View {
        let expanded = open == tip.id || open == nil && tip.id == (aiReport ?? Coach.local(week, goal: p.goal)).tips.first?.id
        return Button {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { open = expanded ? "" : tip.id }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    IconChip(icon: tip.icon, color: tip.color, size: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tip.category.uppercased()).font(.system(size: 10, weight: .bold)).tracking(0.6).foregroundStyle(tip.color)
                        Text(tip.title).font(.system(size: 15, weight: .semibold))
                            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.sub)
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                }
                if expanded {
                    Text(tip.body).font(.system(size: 14)).foregroundStyle(.white.opacity(0.85))
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                }
            }
            .foregroundStyle(.white)
            .glass(padding: 14)
        }
        .buttonStyle(PressStyle())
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
                withAnimation(.spring(response: 0.5, dampingFraction: 0.85)) { aiReport = r; open = nil }
                WidgetBridge.refresh(context: context)
            } catch {
                errorText = error.localizedDescription
            }
            loading = false
        }
    }
}
