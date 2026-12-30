import AppIntents
import SwiftUI
import WidgetKit

// Contenido de los widgets. Está en Shared para que la app también pueda mostrarlos (Cuenta → Ver widgets).
// `accent()` marca lo que iOS colorea cuando la pantalla de inicio está en modo teñido o transparente.

private let sub = Color.white.opacity(0.6)

extension View {
    fileprivate func accent() -> some View { widgetAccentable() }
}

// MARK: - Piezas

private struct Bar: View {
    let value: Double
    let color: Color
    var height: CGFloat = 5

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.2))
                Capsule().fill(color).frame(width: max(g.size.width * min(max(value, 0), 1), height)).accent()
            }
        }
        .frame(height: height)
    }
}

private struct GoalRow: View {
    let icon: String
    let title: String
    let value: String
    let progress: Double
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 5) {
                Ic(icon, 13).foregroundStyle(color).accent()
                Text(title).foregroundStyle(sub)
                Spacer(minLength: 4)
                Text(value).fontWeight(.bold)
            }
            .font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.8)
            Bar(value: progress, color: color)
        }
    }
}

private struct WidgetTitle: View {
    let icon: String
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Ic(icon, 14, bold: true)
            Text(text).font(.system(size: 12, weight: .bold)).lineLimit(1)
        }
        .foregroundStyle(color)
        .accent()
    }
}

private struct WaterButton: View {
    var wide = false

    var body: some View {
        Button(intent: AddWaterIntent(ml: 250)) {
            HStack(spacing: 4) {
                Ic("plus", 13, bold: true)
                Text("250 ml")
            }
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Theme.sky)
            .frame(maxWidth: wide ? .infinity : nil)
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(Theme.blue.opacity(0.28), in: Capsule())
            .accent()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Sumar 250 mililitros de agua")
    }
}

/// Calorías de los últimos 7 días con la línea de tu meta.
private struct WeekBars: View {
    let days: [FitSnapshot.Day]
    let goal: Double

    var body: some View {
        let top = max(days.map(\.kcal).max() ?? 0, goal * 1.15, 1)
        GeometryReader { g in
            let h = g.size.height - 14
            ZStack(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: 7) {
                    ForEach(days, id: \.date) { d in
                        VStack(spacing: 3) {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(color(d.kcal))
                                .frame(height: max(CGFloat(d.kcal / top) * h, 3))
                                .accent()
                            Text(Self.letter(d.date)).font(.system(size: 9, weight: .semibold)).foregroundStyle(sub)
                                .frame(height: 11)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                Rectangle().fill(.white.opacity(0.35)).frame(height: 1)
                    .offset(y: -(CGFloat(goal / top) * h + 14))
            }
        }
    }

    private func color(_ kcal: Double) -> Color {
        kcal == 0 ? .white.opacity(0.12) : kcal > goal * 1.1 ? Theme.orange : kcal < goal * 0.9 ? Theme.blue : Theme.green
    }

    private static func letter(_ d: Date) -> String {
        ["D", "L", "M", "X", "J", "V", "S"][Calendar.current.component(.weekday, from: d) - 1]
    }
}

private struct Sparkline: Shape {
    let values: [Double]

    func path(in r: CGRect) -> Path {
        var p = Path()
        guard values.count > 1, let lo = values.min(), let hi = values.max() else { return p }
        let span = max(hi - lo, 0.5)
        for (i, v) in values.enumerated() {
            let point = CGPoint(x: r.minX + r.width * CGFloat(i) / CGFloat(values.count - 1),
                                y: r.maxY - r.height * CGFloat((v - lo) / span))
            if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        return p
    }
}

private func number(_ v: Double, _ decimals: Int = 0) -> String { String(format: "%.\(decimals)f", v) }

// MARK: - Calorías

struct CalorieWidgetView: View {
    let s: FitSnapshot
    let family: WidgetFamily

    private var over: Bool { s.remaining < 0 }
    private var leftText: String { over ? "Te pasaste \(Int(-s.remaining))" : "Quedan \(Int(s.remaining))" }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: min(s.progress, 1)) {
                Text("kcal")
            } currentValueLabel: {
                Text(verbatim: "\(Int(s.caloriesIn))")
            }
            .gaugeStyle(.accessoryCircularCapacity)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "\(leftText) kcal").font(.headline).accent()
                Gauge(value: min(s.progress, 1)) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity)
                Text(verbatim: "Proteína \(Int(s.protein)) de \(Int(s.proteinGoal)) g").font(.caption)
            }
        case .accessoryInline:
            Text(verbatim: "\(leftText) kcal")
        case .systemMedium:
            HStack(spacing: 16) {
                ring(number: 22, label: "de \(Int(s.calorieGoal))").frame(maxWidth: 122, maxHeight: 122)
                details
            }
        case .systemLarge:
            large
        default:
            ring(number: 24, label: leftText)
        }
    }

    private func ring(number size: CGFloat, label: String) -> some View {
        ZStack {
            DayRings(kcal: s.progress, protein: s.proteinProgress, carbs: s.carbsProgress, fat: s.fatProgress,
                     full: true, animated: false)
                .accent()
            VStack(spacing: 0) {
                Text(verbatim: "\(Int(s.caloriesIn))").font(.system(size: size, weight: .heavy))
                Text(label).font(.system(size: 10, weight: .semibold)).foregroundStyle(over ? Theme.orange : sub)
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            .frame(maxWidth: 74)
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                Ic("flame", 14, bold: true)
                Text(verbatim: "\(leftText) kcal").font(.system(size: 14, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(over ? Theme.orange : Theme.green)
            macro("Proteína", s.protein, s.proteinGoal, Theme.pink)
            macro("Carbos", s.carbs, s.carbsGoal, Theme.orange)
            macro("Grasas", s.fat, s.fatGoal, Theme.blue)
        }
    }

    private func macro(_ name: String, _ v: Double, _ goal: Double, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(name).foregroundStyle(sub)
                Spacer()
                Text(verbatim: "\(Int(v))/\(Int(goal)) g").fontWeight(.semibold)
            }
            .font(.system(size: 11))
            Bar(value: goal > 0 ? v / goal : 0, color: c)
        }
    }

    /// Resumen completo: calorías, semana, metas y agua.
    private var large: some View {
        VStack(spacing: 12) {
            HStack(spacing: 16) {
                ring(number: 22, label: "de \(Int(s.calorieGoal))").frame(width: 118, height: 118)
                details
            }
            WeekBars(days: s.lastWeek(), goal: s.calorieGoal).frame(maxHeight: .infinity)
            HStack(spacing: 14) {
                GoalRow(icon: "dumbbell", title: "Gym", value: "\(s.gymDays)/\(s.gymGoal)", progress: s.gymProgress, color: Theme.purple)
                GoalRow(icon: "route", title: "Km", value: "\(number(s.kmWeek, 1))/\(s.kmGoal)", progress: s.kmProgress, color: Theme.green)
            }
            HStack(spacing: 12) {
                GoalRow(icon: "drop", title: "Agua", value: "\(s.waterMl)/\(s.waterGoal) ml", progress: s.waterProgress, color: Theme.sky)
                WaterButton()
            }
        }
    }
}

// MARK: - Agregar comida

struct PhotoWidgetView: View {
    let family: WidgetFamily

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Ic("camera", 24)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Agregar comida con foto")
        case .systemMedium:
            HStack(spacing: 10) {
                shortcut("camera", "Foto", Theme.green, "add")
                shortcut("target", "Código", Theme.blue, "scan")
                shortcut("run", "Entrenar", Theme.orange, "train")
                shortcut("sparkle", "Coach", Theme.magenta, "coach")
            }
        default:
            VStack(alignment: .leading) {
                Ic("camera", 24)
                    .foregroundStyle(Theme.green)
                    .frame(width: 46, height: 46)
                    .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .accent()
                Spacer()
                Text("Foto de\ncomida").font(.system(size: 16, weight: .bold)).lineSpacing(-2)
                HStack(spacing: 4) {
                    Ic("sparkle", 12).foregroundStyle(Theme.magenta)
                    Text("Analizar con IA").foregroundStyle(sub)
                }
                .font(.system(size: 11, weight: .medium))
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private func shortcut(_ icon: String, _ title: String, _ color: Color, _ action: String) -> some View {
        Link(destination: URL(string: "fithub://\(action)")!) {
            VStack(spacing: 8) {
                Ic(icon, 26)
                    .foregroundStyle(color)
                    .frame(maxWidth: .infinity)
                    .frame(height: 64)
                    .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .accent()
                Text(title).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }
}

// MARK: - Actividad

struct ActivityWidgetView: View {
    let s: FitSnapshot
    let family: WidgetFamily

    var body: some View {
        if family == .systemMedium {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    tile("steps", Theme.blue, "\(s.steps)", "pasos")
                    tile("route", Theme.green, number(s.distanceKm, 1), "km hoy")
                    tile("flame", Theme.orange, "\(Int(s.caloriesOut))", "kcal activas")
                    tile("dumbbell", Theme.purple, "\(s.gymMinutesWeek)", "min gym sem.")
                }
                HStack(spacing: 12) {
                    GoalRow(icon: "drop", title: "Agua", value: "\(s.waterMl)/\(s.waterGoal) ml", progress: s.waterProgress, color: Theme.sky)
                    WaterButton()
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                small("steps", Theme.blue, "\(s.steps) pasos")
                small("route", Theme.green, "\(number(s.distanceKm, 1)) km")
                small("flame", Theme.orange, "\(Int(s.caloriesOut)) kcal")
                small("dumbbell", Theme.purple, "\(s.gymMinutesWeek) min gym")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func tile(_ icon: String, _ color: Color, _ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Ic(icon, 20).foregroundStyle(color).accent()
            Text(value).font(.system(size: 18, weight: .heavy))
            Text(label).font(.system(size: 10)).foregroundStyle(sub)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
    }

    private func small(_ icon: String, _ color: Color, _ text: String) -> some View {
        HStack(spacing: 8) {
            Ic(icon, 18).foregroundStyle(color).frame(width: 20).accent()
            Text(text).font(.system(size: 14, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

// MARK: - Agua

struct WaterWidgetView: View {
    let s: FitSnapshot
    let family: WidgetFamily

    var body: some View {
        if family == .accessoryCircular {
            Gauge(value: min(s.waterProgress, 1)) {
                Ic("drop", 12)
            } currentValueLabel: {
                Text(verbatim: number(Double(s.waterMl) / 1000, 1))
            }
            .gaugeStyle(.accessoryCircularCapacity)
        } else {
            VStack(spacing: 8) {
                ZStack {
                    RingArc(progress: s.waterProgress, lineWidth: 9, colors: Theme.fatColors, animated: false).accent()
                    VStack(spacing: 0) {
                        Text(verbatim: "\(s.waterMl)").font(.system(size: 20, weight: .heavy))
                        Text(verbatim: "de \(s.waterGoal) ml").font(.system(size: 9)).foregroundStyle(sub)
                    }
                    .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 66)
                }
                WaterButton(wide: true)
            }
        }
    }
}

// MARK: - Semana y rachas

struct WeekWidgetView: View {
    let s: FitSnapshot
    let family: WidgetFamily

    var body: some View {
        if family == .systemMedium {
            HStack(spacing: 18) {
                goals
                VStack(alignment: .leading, spacing: 6) {
                    Text("Calorías, 7 días").font(.system(size: 11, weight: .semibold)).foregroundStyle(sub)
                    WeekBars(days: s.lastWeek(), goal: s.calorieGoal)
                }
            }
        } else {
            goals
        }
    }

    private var goals: some View {
        VStack(alignment: .leading, spacing: 10) {
            WidgetTitle(icon: "target", text: "Tu semana", color: Theme.purple)
            GoalRow(icon: "dumbbell", title: "Gym", value: "\(s.gymDays)/\(s.gymGoal)", progress: s.gymProgress, color: Theme.purple)
            GoalRow(icon: "route", title: "Km", value: "\(number(s.kmWeek, 1))/\(s.kmGoal)", progress: s.kmProgress, color: Theme.green)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                streak("trophy", "\(s.gymStreak) sem", Theme.yellow)
                streak("flame", s.foodStreak == 1 ? "1 día" : "\(s.foodStreak) días", Theme.orange)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func streak(_ icon: String, _ text: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Ic(icon, 13, bold: true).foregroundStyle(color).accent()
            Text(text).font(.system(size: 11, weight: .bold))
        }
        .lineLimit(1).minimumScaleFactor(0.7)
    }
}

// MARK: - Gimnasio

struct GymWidgetView: View {
    let s: FitSnapshot
    let family: WidgetFamily

    var body: some View {
        if family == .accessoryRectangular {
            VStack(alignment: .leading, spacing: 2) {
                if let start = s.gymStart {
                    Text("En el gimnasio").font(.headline).accent()
                    Text(start, style: .timer).font(.title3.monospacedDigit().bold())
                } else {
                    Text(verbatim: "Gym \(s.gymDays) de \(s.gymGoal) días").font(.headline).accent()
                    Gauge(value: min(s.gymProgress, 1)) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity)
                    if let next = s.nextRoutine { Text(verbatim: "Toca: \(next)").font(.caption) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                WidgetTitle(icon: "dumbbell", text: s.gymStart == nil ? "Gimnasio" : "Entrenando", color: Theme.purple)
                Spacer(minLength: 0)
                if let start = s.gymStart {
                    Text(start, style: .timer).font(.system(size: 30, weight: .heavy).monospacedDigit())
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text("desde que llegaste").font(.system(size: 11)).foregroundStyle(sub)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(verbatim: "\(s.gymDays)").font(.system(size: 36, weight: .heavy))
                        Text(verbatim: "de \(s.gymGoal) días").font(.system(size: 13, weight: .semibold)).foregroundStyle(sub)
                    }
                    Bar(value: s.gymProgress, color: Theme.purple, height: 6)
                }
                Spacer(minLength: 0)
                if let next = s.nextRoutine {
                    Text(s.gymStart == nil ? "Te toca" : "Hoy toca").font(.system(size: 10)).foregroundStyle(sub)
                    Text(next).font(.system(size: 14, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                } else {
                    Text(verbatim: "\(s.gymMinutesWeek) min esta semana").font(.system(size: 11)).foregroundStyle(sub)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Peso

struct WeightWidgetView: View {
    let s: FitSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            WidgetTitle(icon: "scale", text: "Peso", color: Theme.green)
            if let last = s.weights.last {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(verbatim: last.formatted()).font(.system(size: 30, weight: .heavy))
                    Text("kg").font(.system(size: 13, weight: .semibold)).foregroundStyle(sub)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                if s.weights.count > 1 {
                    Sparkline(values: s.weights)
                        .stroke(Theme.green, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        .padding(.vertical, 5)
                        .accent()
                } else {
                    Spacer(minLength: 0)
                }
                Text(verbatim: s.kgPerWeek.map { String(format: "%+.1f kg por semana", $0) } ?? "Seguí registrando")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(sub).lineLimit(1).minimumScaleFactor(0.8)
            } else {
                Spacer(minLength: 0)
                Text("Registrá tu peso para ver cómo cambia").font(.system(size: 14, weight: .bold))
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Coach

struct CoachWidgetView: View {
    let s: FitSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            WidgetTitle(icon: "sparkle", text: s.tipCategory.isEmpty ? "Coach IA" : "Coach IA · \(s.tipCategory)", color: Theme.rose)
            Text(s.tipTitle.isEmpty ? "Cargá tus comidas y te doy un consejo" : s.tipTitle)
                .font(.system(size: 16, weight: .bold)).lineLimit(2)
            Text(s.tipBody).font(.system(size: 12)).foregroundStyle(sub).lineLimit(4)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}
