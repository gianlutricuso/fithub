import SwiftUI

// Ilustraciones de la maqueta, dibujadas a mano (mismas coordenadas que el SVG).

private func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path {
    Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
}

/// Plato visto de arriba (lista de comidas).
struct PlateArt: View {
    var kind: Int
    var size: CGFloat = 46

    private var colors: [Color] {
        [[Color(hex: 0xffb86b), Color(hex: 0xd96b2b)],
         [Color(hex: 0xff5f8a), Color(hex: 0xb23ad6)],
         [Color(hex: 0xffd27a), Color(hex: 0xe59a3a)]][kind % 3]
    }

    var body: some View {
        Canvas { ctx, s in
            ctx.scaleBy(x: s.width / 48, y: s.height / 48)
            let plate = circle(24, 24, 22)
            ctx.fill(plate, with: .radialGradient(Gradient(colors: [Color(hex: 0x3a3a40), Color(hex: 0x141416)]),
                                                  center: CGPoint(x: 17, y: 14), startRadius: 0, endRadius: 40))
            ctx.stroke(plate, with: .color(.white.opacity(0.12)), lineWidth: 1)
            ctx.stroke(circle(24, 24, 16), with: .color(.white.opacity(0.08)), lineWidth: 1)
            let food = GraphicsContext.Shading.linearGradient(Gradient(colors: colors),
                                                              startPoint: CGPoint(x: 12, y: 14), endPoint: CGPoint(x: 36, y: 34))
            switch kind % 3 {
            case 0:
                var p = Path()
                p.move(to: CGPoint(x: 14, y: 26))
                p.addCurve(to: CGPoint(x: 26, y: 23), control1: CGPoint(x: 17, y: 20), control2: CGPoint(x: 23, y: 18))
                p.addCurve(to: CGPoint(x: 35, y: 31), control1: CGPoint(x: 29, y: 28), control2: CGPoint(x: 35, y: 26))
                p.addCurve(to: CGPoint(x: 24, y: 35), control1: CGPoint(x: 35, y: 36), control2: CGPoint(x: 29, y: 37))
                p.addCurve(to: CGPoint(x: 14, y: 26), control1: CGPoint(x: 19, y: 33), control2: CGPoint(x: 12, y: 32))
                ctx.fill(p, with: food)
                ctx.fill(circle(20, 22, 2.6), with: .color(.white.opacity(0.55)))
                ctx.fill(circle(29, 29, 2), with: .color(.white.opacity(0.4)))
            case 1:
                ctx.fill(Path(ellipseIn: CGRect(x: 13, y: 20.5, width: 22, height: 13)), with: food)
                ctx.fill(circle(19, 21, 4), with: .color(.white.opacity(0.85)))
                ctx.fill(circle(27.5, 20, 3.5), with: .color(colors[0]))
            default:
                for y: CGFloat in [24, 29] {
                    var p = Path()
                    p.move(to: CGPoint(x: 12, y: y))
                    p.addCurve(to: CGPoint(x: 24, y: y - 1), control1: CGPoint(x: 16, y: y - 4), control2: CGPoint(x: 20, y: y + 3))
                    p.addCurve(to: CGPoint(x: 36, y: y - 1), control1: CGPoint(x: 28, y: y - 5), control2: CGPoint(x: 32, y: y + 2))
                    ctx.stroke(p, with: food, style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
                }
                ctx.fill(circle(30, 20, 3.2), with: .color(Theme.pink))
            }
        }
        .frame(width: size, height: size)
    }
}

/// Mancuerna dentro del radio de detección sobre un mapa (pantalla Gimnasio).
struct GymArt: View {
    var body: some View {
        Canvas { ctx, s in
            ctx.fill(Path(CGRect(origin: .zero, size: s)), with: .color(Color(hex: 0x111114)))
            let k = max(s.width / 330, s.height / 150)
            ctx.translateBy(x: (s.width - 330 * k) / 2, y: (s.height - 150 * k) / 2)
            ctx.scaleBy(x: k, y: k)
            var streets = Path()
            for (a, b) in [((0, 40), (330, 25)), ((0, 115), (330, 130)), ((70, 0), (95, 150)), ((250, 0), (235, 150))] {
                streets.move(to: CGPoint(x: a.0, y: a.1))
                streets.addLine(to: CGPoint(x: b.0, y: b.1))
            }
            ctx.stroke(streets, with: .color(Color(hex: 0x1e1f23)), lineWidth: 9)
            ctx.fill(circle(165, 75, 62), with: .radialGradient(Gradient(colors: [Theme.purple.opacity(0.45), Theme.purple.opacity(0)]),
                                                                center: CGPoint(x: 165, y: 75), startRadius: 0, endRadius: 62))
            ctx.stroke(circle(165, 75, 52), with: .color(Theme.purple), style: StrokeStyle(lineWidth: 1.5, dash: [4, 5]))
            let metal = GraphicsContext.Shading.linearGradient(Gradient(colors: [Color(hex: 0xd9b8ff), Color(hex: 0x7b3fe0)]),
                                                               startPoint: CGPoint(x: 165, y: 58), endPoint: CGPoint(x: 165, y: 92))
            let parts: [(CGRect, CGFloat)] = [
                (CGRect(x: 135, y: 71, width: 60, height: 8), 3),
                (CGRect(x: 129, y: 58, width: 10, height: 34), 4),
                (CGRect(x: 191, y: 58, width: 10, height: 34), 4),
                (CGRect(x: 120, y: 64, width: 9, height: 22), 3.5),
                (CGRect(x: 201, y: 64, width: 9, height: 22), 3.5)
            ]
            for (r, c) in parts { ctx.fill(Path(roundedRect: r, cornerRadius: c), with: metal) }
        }
    }
}

struct Avatar: View {
    var size: CGFloat = 64
    var body: some View {
        Canvas { ctx, s in
            ctx.scaleBy(x: s.width / 64, y: s.height / 64)
            let bg = circle(32, 32, 31)
            ctx.fill(bg, with: .linearGradient(Gradient(colors: [Theme.green, Theme.blue]),
                                               startPoint: .zero, endPoint: CGPoint(x: 64, y: 64)))
            ctx.clip(to: bg)
            ctx.fill(circle(32, 25, 10), with: .color(.white.opacity(0.92)))
            var body = Path()
            body.move(to: CGPoint(x: 13, y: 54))
            body.addCurve(to: CGPoint(x: 32, y: 39), control1: CGPoint(x: 16, y: 44), control2: CGPoint(x: 23, y: 39))
            body.addCurve(to: CGPoint(x: 51, y: 54), control1: CGPoint(x: 41, y: 39), control2: CGPoint(x: 48, y: 44))
            body.closeSubpath()
            ctx.fill(body, with: .color(.white.opacity(0.92)))
        }
        .frame(width: size, height: size)
    }
}

/// Ondas que salen del botón EMPEZAR.
struct Ripple: View {
    var delay: Double
    @State private var on = false
    var body: some View {
        Circle()
            .strokeBorder(Theme.green.opacity(0.55), lineWidth: 2)
            .scaleEffect(on ? 1.4 : 0.92)
            .opacity(on ? 0 : 0.9)
            .onAppear {
                withAnimation(.easeOut(duration: 2.6).repeatForever(autoreverses: false).delay(delay)) { on = true }
            }
    }
}

/// Líneas brillantes mientras la IA trabaja.
struct Shimmer: View {
    var width: CGFloat = 1
    @State private var x: CGFloat = -1

    var body: some View {
        GeometryReader { g in
            RoundedRectangle(cornerRadius: 12)
                .fill(.white.opacity(0.05))
                .overlay(
                    LinearGradient(colors: [.clear, .white.opacity(0.12), .clear], startPoint: .leading, endPoint: .trailing)
                        .offset(x: x * g.size.width)
                )
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .frame(width: g.size.width * width)
        }
        .frame(height: 16)
        .onAppear { withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) { x = 1 } }
    }
}
