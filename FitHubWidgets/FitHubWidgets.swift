import WidgetKit
import SwiftUI

// MARK: - Timeline

struct FitEntry: TimelineEntry {
    let date: Date
    let snap: FitSnapshot
    /// Si no es nil, el widget no está recibiendo datos de la app.
    var problem: String? = nil
}

private extension View {
    func warning(_ text: String?) -> some View {
        overlay(alignment: .bottom) {
            if let text {
                Text(text)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Theme.orange, in: Capsule())
            }
        }
    }
}

struct FitProvider: TimelineProvider {
    func placeholder(in context: Context) -> FitEntry {
        FitEntry(date: .now, snap: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (FitEntry) -> Void) {
        completion(FitEntry(date: .now, snap: context.isPreview ? .preview : .load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FitEntry>) -> Void) {
        let entry = FitEntry(date: .now, snap: .load(), problem: SharedStore.problem)
        // A medianoche se reinicia el día.
        let midnight = Calendar.current.startOfDay(for: Date().addingTimeInterval(86400))
        let next = min(Date().addingTimeInterval(30 * 60), midnight.addingTimeInterval(5))
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

private let sub = Color.white.opacity(0.6)

// MARK: - Widget 1: anillo de calorías

struct CalorieWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: FitEntry
    private var s: FitSnapshot { entry.snap }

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
            VStack(alignment: .leading, spacing: 3) {
                Text("Calorías de hoy").font(.headline)
                Gauge(value: min(s.progress, 1)) { EmptyView() }
                    .gaugeStyle(.accessoryLinearCapacity)
                Text(verbatim: "\(Int(s.caloriesIn)) / \(Int(s.calorieGoal)) kcal").font(.caption)
            }

        case .accessoryInline:
            Text(verbatim: "\(Int(s.caloriesIn)) de \(Int(s.calorieGoal)) kcal")

        case .systemMedium:
            HStack(spacing: 16) {
                ring(size: 120, numberSize: 22, label: "kcal")
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Ic("flame", 14).foregroundStyle(Theme.green)
                        Text("Quedan").foregroundStyle(sub)
                        Spacer()
                        Text(verbatim: "\(max(Int(s.remaining), 0)) kcal").bold()
                    }
                    .font(.system(size: 12))
                    macro("Proteína", s.protein, s.proteinGoal, Theme.pink)
                    macro("Carbos", s.carbs, s.carbsGoal, Theme.orange)
                    macro("Grasas", s.fat, s.fatGoal, Theme.blue)
                }
            }

        default:
            ring(size: 130, numberSize: 24, label: "de \(Int(s.calorieGoal))")
        }
    }

    private func ring(size: CGFloat, numberSize: CGFloat, label: String) -> some View {
        ZStack {
            DayRings(kcal: s.progress, protein: s.proteinProgress, carbs: s.carbsProgress, fat: s.fatProgress,
                     full: true, animated: false)
            VStack(spacing: 0) {
                Text(verbatim: "\(Int(s.caloriesIn))")
                    .font(.system(size: numberSize, weight: .heavy))
                    .minimumScaleFactor(0.6)
                Text(label).font(.system(size: 10)).foregroundStyle(sub)
            }
        }
        .frame(maxWidth: size, maxHeight: size)
    }

    private func macro(_ name: String, _ v: Double, _ goal: Double, _ c: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(name).foregroundStyle(sub)
                Spacer()
                Text(verbatim: "\(Int(v))/\(Int(goal)) g").fontWeight(.semibold)
            }
            .font(.system(size: 11))
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(c.opacity(0.2))
                    Capsule().fill(c).frame(width: max(g.size.width * min(goal > 0 ? v / goal : 0, 1), 5))
                }
            }
            .frame(height: 5)
        }
    }
}

struct CalorieWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CalorieWidget", provider: FitProvider()) { entry in
            CalorieWidgetView(entry: entry)
                .warning(entry.problem)
                .foregroundStyle(.white)
                .containerBackground(for: .widget) { WidgetBackdrop() }
                .widgetURL(URL(string: "fithub://today"))
        }
        .configurationDisplayName("Calorías del día")
        .description("Tu anillo de calorías y macros.")
        .supportedFamilies([.systemSmall, .systemMedium,
                            .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Widget 2: agregar foto de comida

struct PhotoWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: FitEntry

    var body: some View {
        if family == .accessoryCircular {
            ZStack {
                AccessoryWidgetBackground()
                Ic("camera", 24)
            }
        } else {
            VStack(alignment: .leading) {
                Ic("camera", 24)
                    .foregroundStyle(Theme.green)
                    .frame(width: 46, height: 46)
                    .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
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
}

struct PhotoWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PhotoWidget", provider: FitProvider()) { entry in
            PhotoWidgetView(entry: entry)
                .foregroundStyle(.white)
                .containerBackground(for: .widget) {
                    ZStack {
                        WidgetBackdrop()
                        LinearGradient(colors: [Theme.green.opacity(0.22), Theme.blue.opacity(0.12)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                }
                .widgetURL(URL(string: "fithub://add"))
        }
        .configurationDisplayName("Agregar foto")
        .description("Abrí la cámara para cargar tu comida con IA.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

// MARK: - Widget 3: actividad y agua

struct ActivityWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: FitEntry
    private var s: FitSnapshot { entry.snap }

    var body: some View {
        if family == .systemMedium {
            HStack(spacing: 10) {
                tile("steps", Theme.blue, "\(s.steps)", "pasos")
                tile("route", Theme.green, String(format: "%.1f", s.distanceKm), "km hoy")
                tile("drop", Theme.sky, "\(s.waterMl)", "ml de agua")
                tile("dumbbell", Theme.purple, "\(s.gymMinutesWeek)", "min gym")
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                small("steps", Theme.blue, "\(s.steps) pasos")
                small("flame", Theme.orange, "\(Int(s.caloriesOut)) kcal")
                small("drop", Theme.sky, "\(s.waterMl) ml")
                small("dumbbell", Theme.purple, "\(s.gymMinutesWeek) min gym")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func tile(_ icon: String, _ color: Color, _ value: String, _ label: String) -> some View {
        VStack(spacing: 4) {
            Ic(icon, 20).foregroundStyle(color)
            Text(value).font(.system(size: 18, weight: .heavy)).minimumScaleFactor(0.5).lineLimit(1)
            Text(label).font(.system(size: 10)).foregroundStyle(sub)
        }
        .frame(maxWidth: .infinity)
    }

    private func small(_ icon: String, _ color: Color, _ text: String) -> some View {
        HStack(spacing: 8) {
            Ic(icon, 18).foregroundStyle(color).frame(width: 20)
            Text(text).font(.system(size: 14, weight: .bold))
        }
    }
}

struct ActivityWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ActivityWidget", provider: FitProvider()) { entry in
            ActivityWidgetView(entry: entry)
                .warning(entry.problem)
                .foregroundStyle(.white)
                .containerBackground(for: .widget) { WidgetBackdrop(tint: Theme.blue) }
                .widgetURL(URL(string: "fithub://today"))
        }
        .configurationDisplayName("Actividad")
        .description("Pasos, distancia, agua y gimnasio.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Bundle

@main
struct FitHubWidgetBundle: WidgetBundle {
    var body: some Widget {
        CalorieWidget()
        PhotoWidget()
        ActivityWidget()
    }
}
