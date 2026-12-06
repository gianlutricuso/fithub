import SwiftUI
import MapKit
import Charts

/// Mapa del recorrido con un color por tramo. Al tocar una línea se elige ese tramo.
struct RouteMap: View {
    let coordinates: [CLLocationCoordinate2D]
    let segments: [RouteSegment]
    @Binding var selected: Int?

    var body: some View {
        MapReader { proxy in
            Map(initialPosition: .rect(mapRect(for: coordinates))) {
                ForEach(segments) { s in
                    MapPolyline(coordinates: s.coordinates)
                        .stroke(s.mode.color.opacity(selected == nil || selected == s.id ? 1 : 0.3),
                                style: StrokeStyle(lineWidth: selected == s.id ? 10 : 6, lineCap: .round, lineJoin: .round))
                }
                if let first = coordinates.first { Marker("Inicio", coordinate: first).tint(Theme.green) }
                if let last = coordinates.last { Marker("Fin", coordinate: last).tint(Theme.pink) }
            }
            .mapStyle(TrackView.mapStyle)
            .onTapGesture { point in
                withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                    selected = segment(at: point, proxy: proxy)
                }
            }
        }
        .frame(height: 300)
        .mapFrame()
    }

    /// El tramo más cercano al dedo (hasta 30 puntos de distancia).
    private func segment(at p: CGPoint, proxy: MapProxy) -> Int? {
        var best: (id: Int, distance: CGFloat)?
        for s in segments {
            let line = s.coordinates.compactMap { proxy.convert($0, to: .local) }
            guard line.count > 1 else { continue }
            for i in 1..<line.count {
                let d = distance(p, line[i - 1], line[i])
                if d < (best?.distance ?? 30) { best = (s.id, d) }
            }
        }
        return best?.id
    }

    private func distance(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let length = dx * dx + dy * dy
        let t = length > 0 ? max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / length)) : 0
        return hypot(p.x - a.x - t * dx, p.y - a.y - t * dy)
    }
}

/// Botones de los tramos (otra forma de elegirlos, además de tocar el mapa).
struct SegmentChips: View {
    let segments: [RouteSegment]
    @Binding var selected: Int?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("Todo", color: Theme.green, on: selected == nil) { selected = nil }
                ForEach(segments) { s in
                    chip("\(s.mode.title) \(Fmt.duration(s.seconds))", color: s.mode.color, on: selected == s.id) {
                        selected = s.id
                    }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func chip(_ title: String, color: Color, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { action() }
        } label: {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(title).font(.system(size: 13, weight: .semibold).monospacedDigit())
            }
            .foregroundStyle(on ? Theme.text : Theme.sub)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(.white.opacity(on ? 0.13 : 0.05), in: Capsule())
            .overlay(Capsule().strokeBorder(on ? color.opacity(0.6) : .white.opacity(0.08), lineWidth: 1))
        }
        .buttonStyle(PressStyle())
    }
}

/// Gráfico de velocidad: de todo el recorrido o del tramo elegido.
struct SpeedCard: View {
    let segments: [RouteSegment]
    let selected: Int?
    @State private var cursor: Double?

    private var current: RouteSegment? { segments.first { $0.id == selected } }
    private var shown: [RouteSegment] { current.map { [$0] } ?? segments }

    /// Valor bajo el dedo al arrastrar sobre el gráfico.
    private var pointed: (sample: SpeedSample, mode: MoveMode)? {
        guard let cursor else { return nil }
        let all = shown.flatMap { s in s.samples.map { (sample: $0, mode: s.mode) } }
        return all.min { abs($0.sample.minute - cursor) < abs($1.sample.minute - cursor) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if let s = current {
                HStack {
                    number(CountingText.format(s.averageKmh, decimals: 1, grouped: false), "km/h media")
                    number(CountingText.format(s.maxKmh, decimals: 1, grouped: false), "km/h máxima")
                    number(Fmt.km(s.meters), "km")
                    number(Fmt.duration(s.seconds), "duración")
                }
            }
            chart
            Text(current == nil ? "Tocá un tramo del recorrido para ver su velocidad."
                                : "Deslizá el dedo por el gráfico para ver cada momento.")
                .font(.system(size: 12)).foregroundStyle(Theme.sub)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass()
    }

    private var header: some View {
        HStack(spacing: 12) {
            if let s = current {
                IconChip(icon: s.mode.icon, color: s.mode.color, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.mode.title).font(.system(size: 16, weight: .bold))
                    Text(verbatim: "Tramo \(s.id + 1) de \(segments.count) · desde el minuto \(Int(s.start / 60))")
                        .font(.system(size: 12)).foregroundStyle(Theme.sub)
                }
            } else {
                Text("Velocidad").font(.system(size: 16, weight: .bold))
            }
            Spacer()
            if let p = pointed {
                Text(verbatim: "\(CountingText.format(p.sample.kmh, decimals: 1, grouped: false)) km/h")
                    .font(.system(size: 15, weight: .bold).monospacedDigit())
                    .foregroundStyle(p.mode.color)
            }
        }
    }

    private var chart: some View {
        Chart {
            ForEach(shown) { s in
                ForEach(s.samples) { p in
                    LineMark(x: .value("Minuto", p.minute), y: .value("km/h", p.kmh),
                             series: .value("Tramo", s.id))
                        .foregroundStyle(s.mode.color)
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.monotone)
                }
            }
            if let p = pointed {
                RuleMark(x: .value("Minuto", p.sample.minute))
                    .foregroundStyle(.white.opacity(0.35))
                PointMark(x: .value("Minuto", p.sample.minute), y: .value("km/h", p.sample.kmh))
                    .foregroundStyle(p.mode.color)
            }
        }
        .chartXScale(domain: domain)
        .chartXSelection(value: $cursor)
        .chartXAxisLabel("minutos")
        .chartYAxisLabel("km/h")
        .frame(height: 170)
    }

    private var domain: ClosedRange<Double> {
        let low = shown.first?.start ?? 0
        let high = shown.last?.samples.last?.time ?? low + 60
        return (low / 60)...(max(high, low + 1) / 60)
    }

    private func number(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 19, weight: .bold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.system(size: 11)).foregroundStyle(Theme.sub)
        }
        .frame(maxWidth: .infinity)
    }
}
