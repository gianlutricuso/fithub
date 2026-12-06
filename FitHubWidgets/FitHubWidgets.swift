import WidgetKit
import SwiftUI

// MARK: - Timeline

struct FitEntry: TimelineEntry {
    let date: Date
    let snap: FitSnapshot
}

struct FitProvider: TimelineProvider {
    func placeholder(in context: Context) -> FitEntry {
        FitEntry(date: .now, snap: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (FitEntry) -> Void) {
        completion(FitEntry(date: .now, snap: context.isPreview ? .preview : .load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FitEntry>) -> Void) {
        let entry = FitEntry(date: .now, snap: .load())
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(30 * 60))))
    }
}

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
                Text("\(Int(s.caloriesIn))")
            }
            .gaugeStyle(.accessoryCircularCapacity)

        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text("Calorías de hoy").font(.headline)
                Gauge(value: min(s.progress, 1)) { EmptyView() }
                    .gaugeStyle(.accessoryLinearCapacity)
                Text("\(Int(s.caloriesIn)) / \(Int(s.calorieGoal)) kcal")
                    .font(.caption)
            }

        case .accessoryInline:
            Text("🔥 \(Int(s.caloriesIn))/\(Int(s.calorieGoal)) kcal")

        case .systemMedium:
            HStack(spacing: 16) {
                ringWithLabel
                VStack(alignment: .leading, spacing: 8) {
                    row("flame.fill", .orange, "Quedan", "\(max(Int(s.remaining), 0)) kcal")
                    row("figure.walk", .blue, "Pasos", "\(s.steps)")
                    row("bolt.fill", .yellow, "Activas", "\(Int(s.caloriesOut)) kcal")
                    HStack(spacing: 10) {
                        macro("P", s.protein, .red)
                        macro("C", s.carbs, .orange)
                        macro("G", s.fat, .purple)
                    }
                }
                Spacer(minLength: 0)
            }

        default: // systemSmall
            ringWithLabel
        }
    }

    private var ringWithLabel: some View {
        ZStack {
            CalorieRing(progress: s.progress, lineWidth: 12)
            VStack(spacing: 0) {
                Text("\(Int(s.caloriesIn))")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.6)
                Text("de \(Int(s.calorieGoal))")
                    .font(.caption2).foregroundStyle(.secondary)
                Text("kcal").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ icon: String, _ color: Color, _ title: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(color).frame(width: 18)
            Text(title).font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 4)
            Text(value).font(.caption.bold())
        }
    }

    private func macro(_ letter: String, _ grams: Double, _ color: Color) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text("\(letter) \(Int(grams))g").font(.caption2)
        }
    }
}

struct CalorieWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CalorieWidget", provider: FitProvider()) { entry in
            CalorieWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(URL(string: "fithub://food"))
        }
        .configurationDisplayName("Calorías del día")
        .description("Tu anillo de calorías consumidas vs. tu meta.")
        .supportedFamilies([.systemSmall, .systemMedium,
                            .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Widget 2: actividad

struct ActivityWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: FitEntry
    private var s: FitSnapshot { entry.snap }

    var body: some View {
        if family == .systemMedium {
            HStack(spacing: 12) {
                tile("figure.walk", .blue, "\(s.steps)", "pasos")
                tile("map.fill", .green, String(format: "%.1f", s.distanceKm), "km hoy")
                tile("dumbbell.fill", .purple, "\(s.gymMinutesWeek)", "min gym/sem")
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                small("figure.walk", .blue, "\(s.steps) pasos")
                small("map.fill", .green, String(format: "%.1f km", s.distanceKm))
                small("dumbbell.fill", .purple, "\(s.gymMinutesWeek) min gym")
                small("flame.fill", .orange, "\(Int(s.caloriesOut)) kcal")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func tile(_ icon: String, _ color: Color, _ value: String, _ label: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.title2).foregroundStyle(color)
            Text(value).font(.system(.title2, design: .rounded).bold()).minimumScaleFactor(0.6)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func small(_ icon: String, _ color: Color, _ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(color).frame(width: 20)
            Text(text).font(.subheadline.bold())
        }
    }
}

struct ActivityWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ActivityWidget", provider: FitProvider()) { entry in
            ActivityWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Actividad")
        .description("Pasos, distancia de hoy y minutos de gimnasio de la semana.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Bundle

@main
struct FitHubWidgetBundle: WidgetBundle {
    var body: some Widget {
        CalorieWidget()
        ActivityWidget()
    }
}
