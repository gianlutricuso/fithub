import SwiftUI
import CoreLocation

/// Cómo ibas en cada parte del recorrido.
enum MoveMode: String {
    case walk, run, bike

    var title: String {
        switch self {
        case .walk: return "Caminando"
        case .run: return "Corriendo"
        case .bike: return "En bici"
        }
    }
    var color: Color {
        switch self {
        case .walk: return Theme.cyan
        case .run: return Theme.orange
        case .bike: return Theme.purple
        }
    }
    var icon: String { rawValue }
}

struct SpeedSample: Identifiable {
    let id: Int
    /// Segundos en movimiento desde el inicio.
    let time: Double
    let kmh: Double
    var minute: Double { time / 60 }
}

struct RouteSegment: Identifiable {
    let id: Int
    let mode: MoveMode
    let coordinates: [CLLocationCoordinate2D]
    let samples: [SpeedSample]
    let meters: Double
    let seconds: Double
    let start: Double

    var averageKmh: Double { seconds > 0 ? meters / seconds * 3.6 : 0 }
    var maxKmh: Double { samples.map(\.kmh).max() ?? 0 }
}

/// Parte el recorrido en tramos según la velocidad.
enum RouteAnalysis {
    /// Por debajo de esto se considera caminar (km/h).
    private static let walkLimit = 7.0
    /// Un cambio más corto que esto se ignora (evita parpadeos por errores del GPS).
    private static let minSeconds = 20.0
    /// Un hueco más largo es una pausa o una parada.
    private static let gapSeconds = 20.0

    private struct Step {
        let from: CLLocationCoordinate2D
        let to: CLLocationCoordinate2D
        let meters: Double
        let seconds: Double
        /// Cambia después de cada pausa.
        let block: Int
        var kmh = 0.0
        var mode = MoveMode.walk
    }

    static func segments(points: [RoutePoint], kind: ActivityKind) -> [RouteSegment] {
        var steps = makeSteps(points)
        guard !steps.isEmpty else { return [] }

        // Velocidad suavizada: promedio de unos segundos antes y después.
        let raw = steps
        for i in raw.indices {
            var meters = raw[i].meters, seconds = raw[i].seconds
            var j = i - 1, back = 0.0
            while j >= 0, raw[j].block == raw[i].block, back < 8 {
                meters += raw[j].meters; seconds += raw[j].seconds; back += raw[j].seconds; j -= 1
            }
            var k = i + 1, ahead = 0.0
            while k < raw.count, raw[k].block == raw[i].block, ahead < 8 {
                meters += raw[k].meters; seconds += raw[k].seconds; ahead += raw[k].seconds; k += 1
            }
            let kmh = seconds > 0 ? meters / seconds * 3.6 : 0
            steps[i].kmh = kmh
            steps[i].mode = kmh < walkLimit ? .walk : (kind == .bike ? .bike : .run)
        }

        absorbShortChanges(&steps)

        var result: [RouteSegment] = []
        var first = 0
        var elapsed = 0.0
        for i in steps.indices {
            let isLast = i == steps.count - 1
            guard isLast || steps[i + 1].mode != steps[i].mode || steps[i + 1].block != steps[i].block else { continue }
            let part = Array(steps[first...i])
            var time = elapsed
            var samples: [SpeedSample] = []
            for (n, s) in part.enumerated() {
                time += s.seconds
                samples.append(SpeedSample(id: first + n, time: time, kmh: s.kmh))
            }
            result.append(RouteSegment(id: result.count,
                                       mode: part[0].mode,
                                       coordinates: [part[0].from] + part.map(\.to),
                                       samples: samples,
                                       meters: part.reduce(0) { $0 + $1.meters },
                                       seconds: time - elapsed,
                                       start: elapsed))
            elapsed = time
            first = i + 1
        }
        return result
    }

    private static func makeSteps(_ points: [RoutePoint]) -> [Step] {
        guard points.count > 1 else { return [] }
        var steps: [Step] = []
        var block = 0
        for i in 1..<points.count {
            let a = points[i - 1], b = points[i]
            let seconds = b.t - a.t
            if seconds > gapSeconds { block += 1; continue }
            guard seconds > 0 else { continue }
            let meters = CLLocation(latitude: a.lat, longitude: a.lon)
                .distance(from: CLLocation(latitude: b.lat, longitude: b.lon))
            steps.append(Step(from: CLLocationCoordinate2D(latitude: a.lat, longitude: a.lon),
                              to: CLLocationCoordinate2D(latitude: b.lat, longitude: b.lon),
                              meters: meters, seconds: seconds, block: block))
        }
        return steps
    }

    private static func absorbShortChanges(_ steps: inout [Step]) {
        var first = 0
        while first < steps.count {
            var last = first
            while last + 1 < steps.count, steps[last + 1].mode == steps[first].mode,
                  steps[last + 1].block == steps[first].block { last += 1 }
            let seconds = steps[first...last].reduce(0) { $0 + $1.seconds }
            if seconds < minSeconds {
                var neighbour: MoveMode?
                if first > 0, steps[first - 1].block == steps[first].block {
                    neighbour = steps[first - 1].mode
                } else if last + 1 < steps.count, steps[last + 1].block == steps[first].block {
                    neighbour = steps[last + 1].mode
                }
                if let neighbour {
                    for i in first...last { steps[i].mode = neighbour }
                }
            }
            first = last + 1
        }
    }
}
