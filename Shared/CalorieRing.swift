import SwiftUI

/// Barra circular de progreso. Pasa a naranja/rojo cuando superás la meta.
struct CalorieRing: View {
    var progress: Double
    var lineWidth: CGFloat = 14

    private var over: Bool { progress > 1 }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.12), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0.001), 1))
                .stroke(
                    AngularGradient(
                        colors: over ? [.orange, .red] : [.mint, .green],
                        center: .center,
                        startAngle: .degrees(0),
                        endAngle: .degrees(360)
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
            if over {
                Circle()
                    .trim(from: 0, to: min(progress - 1, 1))
                    .stroke(Color.red.opacity(0.9),
                            style: StrokeStyle(lineWidth: lineWidth * 0.45, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .padding(lineWidth / 2)
    }
}
