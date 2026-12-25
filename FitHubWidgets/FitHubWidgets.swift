import AppIntents
import SwiftUI
import WidgetKit

private struct FamilyReader<Content: View>: View {
    @Environment(\.widgetFamily) private var family
    @ViewBuilder let content: (WidgetFamily) -> Content
    var body: some View { content(family) }
}

/// Lo común a todos los widgets con datos: vinculación, avisos y fondo.
private struct Shell<Content: View>: View {
    let entry: FitEntry
    var tint = Color(hex: 0x1fae55)
    let action: String
    @ViewBuilder let content: (FitSnapshot, WidgetFamily) -> Content

    var body: some View {
        FamilyReader { family in
            if let code = entry.pairing { PairingView(code: code) }
            else { content(entry.snap, family).overlay(alignment: .bottom) { warning } }
        }
        .foregroundStyle(.white)
        .containerBackground(for: .widget) { WidgetBackdrop(tint: tint) }
        .widgetURL(URL(string: "fithub://\(action)"))
    }

    @ViewBuilder private var warning: some View {
        if let text = entry.problem {
            Text(text)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.black)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Theme.orange, in: Capsule())
        }
    }
}

struct CalorieWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CalorieWidget", provider: FitProvider()) { entry in
            Shell(entry: entry, action: "today") { CalorieWidgetView(s: $0, family: $1) }
        }
        .configurationDisplayName("Calorías del día")
        .description("Tu anillo de calorías y macros. El grande es un resumen completo.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct PhotoWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PhotoWidget", provider: PlainProvider()) { _ in
            FamilyReader { PhotoWidgetView(family: $0) }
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
        .configurationDisplayName("Accesos rápidos")
        .description("Foto de comida. El mediano suma código de barras, entrenar y Coach.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}

struct ActivityWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ActivityWidget", provider: FitProvider()) { entry in
            Shell(entry: entry, tint: Theme.blue, action: "today") { ActivityWidgetView(s: $0, family: $1) }
        }
        .configurationDisplayName("Actividad")
        .description("Pasos, distancia, calorías activas, gimnasio y agua.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct WaterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WaterWidget", provider: FitProvider()) { entry in
            Shell(entry: entry, tint: Theme.blue, action: "today") { WaterWidgetView(s: $0, family: $1) }
        }
        .configurationDisplayName("Agua")
        .description("Sumá un vaso sin abrir la app.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WeekWidget", provider: FitProvider()) { entry in
            Shell(entry: entry, tint: Theme.purple, action: "today") { WeekWidgetView(s: $0, family: $1) }
        }
        .configurationDisplayName("Tu semana")
        .description("Metas de gimnasio y kilómetros, y tus rachas.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct GymWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "GymWidget", provider: FitProvider()) { entry in
            Shell(entry: entry, tint: Theme.purple, action: "gym") { GymWidgetView(s: $0, family: $1) }
        }
        .configurationDisplayName("Gimnasio")
        .description("Días de la semana, qué rutina te toca y el tiempo mientras entrenás.")
        .supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}

struct WeightWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WeightWidget", provider: FitProvider()) { entry in
            Shell(entry: entry, action: "weight") { s, _ in WeightWidgetView(s: s) }
        }
        .configurationDisplayName("Peso")
        .description("Tu último peso y cómo viene cambiando.")
        .supportedFamilies([.systemSmall])
    }
}

struct CoachWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CoachWidget", provider: FitProvider()) { entry in
            Shell(entry: entry, tint: Theme.magenta, action: "coach") { s, _ in CoachWidgetView(s: s) }
        }
        .configurationDisplayName("Coach IA")
        .description("El consejo más importante para vos hoy.")
        .supportedFamilies([.systemMedium])
    }
}

/// Botón para el Centro de control, la pantalla de bloqueo o el botón de acción (iOS 18 o posterior).
@available(iOS 18.0, *)
struct WaterControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "WaterControl") {
            ControlWidgetButton(action: AddWaterIntent(ml: 250)) {
                Label("Agua 250 ml", systemImage: "drop.fill")
            }
        }
        .displayName("Sumar agua")
        .description("Suma 250 ml en FitHub.")
    }
}

@main
struct FitHubWidgetBundle: WidgetBundle {
    var body: some Widget {
        CalorieWidget()
        PhotoWidget()
        ActivityWidget()
        WaterWidget()
        WeekWidget()
        GymWidget()
        WeightWidget()
        CoachWidget()
        WorkoutLiveActivity()
        if #available(iOS 18.0, *) { WaterControl() }
    }
}
