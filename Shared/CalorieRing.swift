import SwiftUI

// MARK: - Paleta (modo oscuro)

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xff) / 255,
                  green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255,
                  opacity: alpha)
    }
}

enum Theme {
    static let green = Color(hex: 0x3ef07a)
    static let lime = Color(hex: 0xb6f23e)
    static let orange = Color(hex: 0xff9f2e)
    static let amber = Color(hex: 0xffb02e)
    static let yellow = Color(hex: 0xffd27a)
    static let pink = Color(hex: 0xff4d6d)
    static let rose = Color(hex: 0xff7aa8)
    static let blue = Color(hex: 0x3d9bff)
    static let sky = Color(hex: 0x7af0ff)
    static let purple = Color(hex: 0xb26cff)
    static let cyan = Color(hex: 0x3ee6f0)
    static let magenta = Color(hex: 0xff5fa8)
    static let text = Color(hex: 0xf5f5f7)
    static let sub = Color(hex: 0xebebf5, alpha: 0.55)
    static let faint = Color(hex: 0xebebf5, alpha: 0.28)
    /// Pestañas sin elegir: se lee sobre el vidrio de la barra.
    static let tab = Color(hex: 0xebebf5, alpha: 0.78)
    static let line = Color.white.opacity(0.09)
    static let ai = LinearGradient(stops: [.init(color: orange, location: 0), .init(color: magenta, location: 0.55),
                                           .init(color: purple, location: 1)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)

    static let kcalColors = [lime, green]
    static let overColors = [amber, pink]
    static let proteinColors = [rose, pink]
    static let carbsColors = [yellow, orange]
    static let fatColors = [sky, blue]
}

// MARK: - Anillo con brillo (sin cortes: la sombra no se recorta en un rectángulo)

struct RingArc: View {
    var progress: Double
    var lineWidth: CGFloat
    var colors: [Color]
    var animated = true
    var glow = true

    @State private var shown: Double = 0

    private var value: Double { min(max(animated ? shown : progress, 0.002), 1) }
    private var base: Color { colors.last ?? Theme.green }

    var body: some View {
        ZStack {
            Circle().stroke(base.opacity(0.16), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: value)
                .stroke(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: glow ? base.opacity(0.55) : .clear, radius: lineWidth * 0.35)
        }
        .padding(lineWidth / 2)
        .onAppear {
            guard animated else { return }
            withAnimation(.spring(response: 1.2, dampingFraction: 0.9).delay(0.12)) { shown = progress }
        }
        .onChange(of: progress) { _, v in
            guard animated else { return }
            withAnimation(.spring(response: 0.8, dampingFraction: 0.85)) { shown = v }
        }
    }
}

/// Anillo de calorías con los tres anillos de macros por dentro.
struct DayRings: View {
    var kcal: Double
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var full = true
    var animated = true

    var body: some View {
        GeometryReader { g in
            let s = min(g.size.width, g.size.height)
            let lw = s * (full ? 0.072 : 0.085)
            let lw2 = s * 0.03
            let gap = s * 0.014
            ZStack {
                RingArc(progress: kcal, lineWidth: lw,
                        colors: kcal > 1 ? Theme.overColors : Theme.kcalColors, animated: animated)
                if full {
                    RingArc(progress: protein, lineWidth: lw2, colors: Theme.proteinColors, animated: animated)
                        .padding(lw + gap)
                    RingArc(progress: carbs, lineWidth: lw2, colors: Theme.carbsColors, animated: animated)
                        .padding(lw + gap * 2 + lw2)
                    RingArc(progress: fat, lineWidth: lw2, colors: Theme.fatColors, animated: animated)
                        .padding(lw + gap * 3 + lw2 * 2)
                }
            }
            .frame(width: s, height: s)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// Fondo de la app: negro con luces de color hechas solo con degradados.
struct AppBackground: View {
    var body: some View {
        ZStack {
            Color.black
            light(0x1fae55, 0.42, 0.16, mid: 0.53, at: UnitPoint(x: -0.08, y: -0.06), radius: 320)
            light(0x5b2bd6, 0.26, 0.09, mid: 0.56, at: UnitPoint(x: 1.12, y: 0.46), radius: 302)
            light(0x0d5fbf, 0.24, 0.08, mid: 0.56, at: UnitPoint(x: -0.1, y: 1.04), radius: 280)
        }
        .ignoresSafeArea()
    }

    private func light(_ hex: UInt32, _ a: Double, _ b: Double, mid: Double, at: UnitPoint, radius: CGFloat) -> some View {
        RadialGradient(stops: [.init(color: Color(hex: hex, alpha: a), location: 0),
                               .init(color: Color(hex: hex, alpha: b), location: mid),
                               .init(color: Color(hex: hex, alpha: 0), location: 1)],
                       center: at, startRadius: 0, endRadius: radius)
    }
}

/// Fondo de los widgets.
struct WidgetBackdrop: View {
    var tint: Color = Color(hex: 0x1fae55)
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x141a16), Color(hex: 0x07090a)], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [tint.opacity(0.28), .clear],
                           center: UnitPoint(x: 0, y: 0), startRadius: 0, endRadius: 180)
        }
    }
}
