import SwiftUI
import WidgetKit

/// Todos los widgets con tus datos, para elegir cuál poner.
struct WidgetGallery: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @ObservedObject private var profile = Profile.shared

    var body: some View {
        let s = Demo.active ? .preview : WidgetBridge.last ?? .preview
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 14) {
                        Text("Mantené apretada la pantalla de inicio, tocá Editar → Agregar widget y buscá FitHub. Los de bloqueo se agregan personalizando esa pantalla.")
                            .font(.system(size: 14)).foregroundStyle(Theme.sub)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        SectionLabel("Calorías")
                        pair({ card { CalorieWidgetView(s: s, family: .systemSmall) } }, { card { PhotoWidgetView(family: .systemSmall) } })
                        wide { CalorieWidgetView(s: s, family: .systemMedium) }
                        wide(height: 358) { CalorieWidgetView(s: s, family: .systemLarge) }

                        SectionLabel("Accesos rápidos").id("widgets2")
                        wide { PhotoWidgetView(family: .systemMedium) }
                        SectionLabel("Agua y gimnasio")
                        pair({ card(Theme.blue) { WaterWidgetView(s: s, family: .systemSmall) } }, { card(Theme.purple) { GymWidgetView(s: s, family: .systemSmall) } })
                        SectionLabel("Actividad")
                        wide(Theme.blue) { ActivityWidgetView(s: s, family: .systemMedium) }

                        SectionLabel("Semana y peso").id("widgets3")
                        pair({ card(Theme.purple) { WeekWidgetView(s: s, family: .systemSmall) } }, { card { WeightWidgetView(s: s) } })
                        wide(Theme.purple) { WeekWidgetView(s: s, family: .systemMedium) }
                        SectionLabel("Coach")
                        wide(Theme.magenta) { CoachWidgetView(s: s) }

                        SectionLabel("Pantalla de bloqueo")
                        HStack(spacing: 14) {
                            CalorieWidgetView(s: s, family: .accessoryCircular).frame(width: 60, height: 60)
                            WaterWidgetView(s: s, family: .accessoryCircular).frame(width: 60, height: 60)
                            CalorieWidgetView(s: s, family: .accessoryRectangular).frame(width: 150, height: 64)
                        }
                        .tint(.white)
                        .glass()
                        GymWidgetView(s: s, family: .accessoryRectangular).frame(width: 160, height: 64).tint(.white).glass()
                    }
                    .padding(16)
                }
                .background(AppBackground())
                .onAppear {
                    if let id = Demo.open, id.hasPrefix("widgets"), id != "widgets" { proxy.scrollTo(id, anchor: .top) }
                    else if !Demo.active { WidgetBridge.refresh(context: context) }
                }
            }
            .navigationTitle("Widgets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } } }
        }
        .foregroundStyle(.white)
    }

    private func pair<A: View, B: View>(@ViewBuilder _ a: () -> A, @ViewBuilder _ b: () -> B) -> some View {
        HStack(spacing: 14) { a(); b() }
    }

    private func card<C: View>(_ tint: Color = Color(hex: 0x1fae55), @ViewBuilder _ content: () -> C) -> some View {
        content().padding(16).frame(width: 164, height: 164).modifier(WidgetFrame(tint: tint))
    }

    private func wide<C: View>(_ tint: Color = Color(hex: 0x1fae55), height: CGFloat = 164, @ViewBuilder _ content: () -> C) -> some View {
        content().padding(16).frame(width: 342, height: height).modifier(WidgetFrame(tint: tint))
    }
}

private struct WidgetFrame: ViewModifier {
    let tint: Color
    func body(content: Content) -> some View {
        content
            .background(WidgetBackdrop(tint: tint))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.09)))
    }
}
