import SwiftUI
import SwiftData

/// Modo de demostración con los mismos datos que la maqueta.
/// Solo existe en compilaciones de prueba: se usa para sacar capturas en el simulador.
enum Demo {
    #if DEBUG
    private static let args = ProcessInfo.processInfo.arguments
    static let active = args.contains("-demo")
    static let scrolledDown = args.contains("-bottom")
    static let showWorkout = args.contains("-workout")
    static var open: String? { value("-open") }
    static var selectedSegment: Int? { value("-segment").flatMap { Int($0) } }

    /// Recorrido inventado que alterna caminar y correr.
    private static func route(from start: Date) -> [RoutePoint] {
        let parts: [(seconds: Int, kmh: Double, heading: Double)] = [
            (180, 5, 20), (300, 11, 100), (150, 4.5, 190), (240, 10, 280)
        ]
        var lat = -34.5800, lon = -58.4260, t = start.timeIntervalSince1970
        var points = [RoutePoint(lat: lat, lon: lon, alt: 20, t: t)]
        for part in parts {
            for i in 0..<(part.seconds / 3) {
                let meters = (part.kmh + sin(Double(i) / 4) * 0.8) / 3.6 * 3
                let angle = (part.heading + sin(Double(i) / 9) * 25) * .pi / 180
                lat += meters * cos(angle) / 111_000
                lon += meters * sin(angle) / 91_000
                t += 3
                points.append(RoutePoint(lat: lat, lon: lon, alt: 20, t: t))
            }
        }
        return points
    }

    private static func value(_ key: String) -> String? {
        guard let i = args.firstIndex(of: key), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    @MainActor
    static func seed(_ container: ModelContainer) {
        let context = container.mainContext
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)

        func at(_ daysAgo: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            let day = cal.date(byAdding: .day, value: -daysAgo, to: today) ?? today
            return cal.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
        }
        func food(_ date: Date, _ name: String, _ meal: String, _ k: Double, _ p: Double, _ c: Double, _ f: Double, ai: Bool = false) {
            context.insert(FoodEntry(date: date, name: name, meal: meal, calories: k, protein: p, carbs: c, fat: f,
                                     notes: "", viaClaude: ai, imageData: nil))
        }
        func workout(_ kind: ActivityKind, _ start: Date, _ km: Double, _ seconds: Double) {
            context.insert(Workout(kind: kind, startDate: start, endDate: start.addingTimeInterval(seconds),
                                   distanceMeters: km * 1000, movingSeconds: seconds, calories: km * 30,
                                   elevationGain: 14, route: kind == .run && km > 8 ? route(from: start) : []))
        }
        func visit(_ daysAgo: Int, _ hour: Int, _ minute: Int, _ length: Double, auto: Bool) {
            let arrival = at(daysAgo, hour, minute)
            context.insert(GymVisit(arrival: arrival, departure: arrival.addingTimeInterval(length * 60), automatic: auto))
        }

        food(at(0, 8, 30), "Avena con banana y miel", "Desayuno", 380, 12, 66, 8)
        food(at(0, 13), "Pollo grillado con arroz", "Almuerzo", 620, 58, 62, 14, ai: true)
        food(at(0, 17), "Yogur griego con frutos rojos", "Merienda", 340, 26, 14, 19, ai: true)
        let kcal: [Double] = [2350, 2610, 2280, 2190, 2880, 2700, 2420]
        let protein: [Double] = [150, 128, 165, 121, 142, 158, 149]
        for i in 0..<7 { food(at(7 - i, 13), "Comidas del día", "Almuerzo", kcal[i], protein[i], 240, 70) }

        workout(.walk, at(0, 7, 30), 5.4, 3492)
        workout(.run, at(1, 9), 8.4, 2970)
        workout(.bike, at(3, 18), 5.1, 1270)
        workout(.run, at(5, 19), 3.2, 1150)

        visit(0, 8, 10, 62, auto: true)
        visit(2, 19, 0, 75, auto: true)
        visit(4, 18, 30, 48, auto: false)
        for t in GymCatalog.templates { context.insert(Routine(name: t.name, exercises: t.exercises)) }
        for i in 0..<4 {
            let kg = 60 + Double(3 - i) * 2.5
            context.insert(GymSession(name: "Empuje", start: at(i * 3 + 1, 19), end: at(i * 3 + 1, 20), exercises: [
                SessionExercise(name: "Press de banca", sets: (0..<4).map { _ in SetLog(reps: 8, kg: kg, done: true) }),
                SessionExercise(name: "Press militar", sets: (0..<3).map { _ in SetLog(reps: 10, kg: kg / 2, done: true) })
            ]))
        }
        for i in 0..<6 { context.insert(WeightEntry(date: at(i * 4, 8), kg: 78 + Double(i) * 0.3)) }
        try? context.save()

        let p = Profile.shared
        p.name = "Gian"
        p.isMale = true
        p.age = 27
        p.height = 178
        p.weight = 78
        p.activity = .moderate
        p.goal = .recomp
        p.manual = false
        p.addWater(1250 - p.waterToday)

        HealthService.shared.steps = 7845
        HealthService.shared.activeCalories = 520
        GymMonitor.shared.gymName = "SmartFit Palermo"

        let router = Router.shared
        switch value("-tab") {
        case "train": router.tab = .train
        case "food": router.tab = .food
        case "gym": router.tab = .gym
        case "account": router.tab = .account
        default: router.tab = .today
        }
        switch value("-sheet") {
        case "coach": DispatchQueue.main.asyncAfter(deadline: .now() + 1) { router.showCoach = true }
        case "add": DispatchQueue.main.asyncAfter(deadline: .now() + 1) { router.showAddFood = true }
        default: break
        }
    }
    #else
    static let active = false
    static let scrolledDown = false
    static let showWorkout = false
    static let open: String? = nil
    static let selectedSegment: Int? = nil
    #endif
}
