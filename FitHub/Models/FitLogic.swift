import Foundation

// Cálculos puros (sin pantallas ni sensores). Se prueban en cada compilación con Tests/main.swift.

// MARK: - Visitas al gimnasio

enum VisitLogic {
    /// Una visita más larga que esto casi seguro perdió la salida.
    static let maxHours = 5.0

    /// Hora de salida cuando la cierra la app. `exitEvent`: iOS avisó que cruzaste el perímetro.
    /// `lastInside`: última vez que se confirmó que estabas adentro.
    static func close(arrival: Date, now: Date, lastInside: Date?, exitEvent: Bool) -> (end: Date, review: Bool) {
        let tooLong = now.timeIntervalSince(arrival) > maxHours * 3600
        let seen = max(lastInside ?? arrival, arrival)
        if !tooLong && (exitEvent || now.timeIntervalSince(seen) <= 20 * 60) { return (now, false) }
        // El aviso llegó tarde: no se cuentan las horas que pasaste afuera.
        let inside = seen.timeIntervalSince(arrival)
        let end = inside >= 30 * 60 && inside <= maxHours * 3600 ? seen : arrival.addingTimeInterval(90 * 60)
        return (min(end, now), true)
    }

    /// Si terminaste a mano estando todavía adentro, no se vuelve a marcar la llegada hasta que salgas.
    /// `entry`: iOS avisó una entrada nueva (y no solo que seguís adentro).
    static func canCheckIn(closedAt: Date?, now: Date, entry: Bool) -> Bool {
        guard let closedAt else { return true }
        return now.timeIntervalSince(closedAt) > (entry ? 2 : 12) * 3600
    }
}

// MARK: - Rutinas

struct RoutineExercise: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var sets = 3
    var reps = 10
    var rest = 90
}

struct SetLog: Codable, Hashable, Identifiable {
    var id = UUID()
    var reps: Int
    var kg: Double
    var done = false
}

struct SessionExercise: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var rest = 90
    var sets: [SetLog]

    var doneSets: [SetLog] { sets.filter { $0.done && $0.reps > 0 } }
}

enum Strength {
    /// Repetición máxima estimada (Epley).
    static func oneRepMax(kg: Double, reps: Int) -> Double {
        guard kg > 0, reps > 0 else { return 0 }
        return reps == 1 ? kg : kg * (1 + Double(reps) / 30)
    }

    static func best(_ sets: [SetLog]) -> Double {
        sets.filter(\.done).map { oneRepMax(kg: $0.kg, reps: $0.reps) }.max() ?? 0
    }

    static func volume(_ exercises: [SessionExercise]) -> Double {
        exercises.flatMap(\.doneSets).reduce(0) { $0 + $1.kg * Double($1.reps) }
    }

    /// Series para arrancar: repite los kilos de la última vez, o deja el plan en cero.
    static func start(_ plan: RoutineExercise, last: SessionExercise?) -> SessionExercise {
        let previous = last?.doneSets ?? []
        let sets = (0..<max(plan.sets, 1)).map { (i: Int) -> SetLog in
            guard let p = i < previous.count ? previous[i] : previous.last else { return SetLog(reps: plan.reps, kg: 0) }
            return SetLog(reps: p.reps, kg: p.kg)
        }
        return SessionExercise(name: plan.name, rest: plan.rest, sets: sets)
    }

    /// Series con repeticiones cargadas y sin el tilde: se perderían al guardar.
    static func pending(_ exercises: [SessionExercise]) -> Int {
        exercises.flatMap(\.sets).filter { !$0.done && $0.reps > 0 }.count
    }

    static func allDone(_ exercises: [SessionExercise]) -> [SessionExercise] {
        exercises.map { e in
            var e = e
            for i in e.sets.indices { e.sets[i].done = true }
            return e
        }
    }

    static func same(_ a: String, _ b: String) -> Bool {
        a.trimmingCharacters(in: .whitespaces).compare(b.trimmingCharacters(in: .whitespaces),
                                                      options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }
}

// MARK: - Rachas

enum Streak {
    /// Días seguidos con registro. Si hoy todavía no hay nada, cuenta hasta ayer.
    static func days(_ dates: [Date], now: Date, calendar cal: Calendar) -> Int {
        let set = Set(dates.map { cal.startOfDay(for: $0) })
        var day = cal.startOfDay(for: now)
        if !set.contains(day) { day = cal.date(byAdding: .day, value: -1, to: day) ?? day }
        var n = 0
        while set.contains(day) {
            n += 1
            guard let previous = cal.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return n
    }

    /// Días distintos en la semana de `date`.
    static func daysInWeek(_ dates: [Date], of date: Date, calendar cal: Calendar) -> Int {
        guard let week = cal.dateInterval(of: .weekOfYear, for: date) else { return 0 }
        return Set(dates.filter { $0 >= week.start && $0 < week.end }.map { cal.startOfDay(for: $0) }).count
    }

    /// Semanas seguidas cumpliendo la meta. La semana en curso suma solo si ya la cumpliste.
    static func weeks(_ dates: [Date], goal: Int, now: Date, calendar cal: Calendar) -> Int {
        guard goal > 0 else { return 0 }
        var n = daysInWeek(dates, of: now, calendar: cal) >= goal ? 1 : 0
        var ref = now
        while let previous = cal.date(byAdding: .weekOfYear, value: -1, to: ref),
              daysInWeek(dates, of: previous, calendar: cal) >= goal {
            n += 1
            ref = previous
        }
        return n
    }
}

// MARK: - Peso

struct WeightPoint: Hashable {
    var date: Date
    var kg: Double
}

enum WeightTrend {
    /// Kilos por semana, con una recta ajustada a todos los registros. Hace falta una semana de datos.
    static func kgPerWeek(_ points: [WeightPoint]) -> Double? {
        let p = points.sorted { $0.date < $1.date }
        guard p.count >= 3, let first = p.first, let last = p.last,
              last.date.timeIntervalSince(first.date) >= 7 * 86400 else { return nil }
        let x = p.map { $0.date.timeIntervalSince(first.date) / 86400 }
        let y = p.map(\.kg)
        let mx = x.reduce(0, +) / Double(x.count), my = y.reduce(0, +) / Double(y.count)
        let sxx = x.reduce(0) { $0 + ($1 - mx) * ($1 - mx) }
        guard sxx > 0 else { return nil }
        let sxy = zip(x, y).reduce(0) { $0 + ($1.0 - mx) * ($1.1 - my) }
        return sxy / sxx * 7
    }

    /// Gasto diario real: lo que comiste menos lo que explica tu cambio de peso (7700 kcal por kilo).
    /// Pide dos semanas de peso y 10 días de comida cargada; si no, no opina.
    static func realExpenditure(points: [WeightPoint], dailyKcal: [Double]) -> Double? {
        let dates = points.map(\.date)
        guard points.count >= 4, dailyKcal.count >= 10, let a = dates.min(), let b = dates.max(),
              b.timeIntervalSince(a) >= 14 * 86400, let slope = kgPerWeek(points) else { return nil }
        let average = dailyKcal.reduce(0, +) / Double(dailyKcal.count)
        let kcal = average - slope / 7 * 7700
        return (1200...6000).contains(kcal) ? kcal : nil
    }
}

// MARK: - Historial

enum HistoryPeriod: String, CaseIterable, Identifiable {
    case week = "Semana", month = "Mes", year = "Año"
    var id: String { rawValue }
}

struct Bucket: Identifiable {
    var start: Date
    var value: Double
    var id: Date { start }
}

enum HistoryLogic {
    /// Límites de cada barra: 7 días, 30 días o 12 meses. `back: 1` es el período anterior.
    static func edges(_ period: HistoryPeriod, back: Int, now: Date, calendar cal: Calendar) -> [Date] {
        let unit: Calendar.Component = period == .year ? .month : .day
        let count = period == .week ? 7 : period == .month ? 30 : 12
        let current = period == .year ? (cal.dateInterval(of: .month, for: now)?.start ?? now) : cal.startOfDay(for: now)
        return (0...count).compactMap { cal.date(byAdding: unit, value: $0 - count + 1 - back * count, to: current) }
    }

    static func buckets(_ items: [(date: Date, value: Double)], edges: [Date]) -> [Bucket] {
        guard edges.count > 1 else { return [] }
        return (0..<(edges.count - 1)).map { i in
            Bucket(start: edges[i], value: items.filter { $0.date >= edges[i] && $0.date < edges[i + 1] }
                .reduce(0) { $0 + $1.value })
        }
    }

    /// Total del período anterior hasta la misma altura, para comparar parejo.
    static func previousTotal(_ items: [(date: Date, value: Double)], _ period: HistoryPeriod,
                              now: Date, calendar cal: Calendar) -> Double {
        let current = edges(period, back: 0, now: now, calendar: cal)
        let previous = edges(period, back: 1, now: now, calendar: cal)
        guard let a = current.first, let b = previous.first else { return 0 }
        let limit = b.addingTimeInterval(now.timeIntervalSince(a))
        return items.filter { $0.date >= b && $0.date < min(limit, a) }.reduce(0) { $0 + $1.value }
    }
}

// MARK: - Productos (Open Food Facts)

struct Product: Equatable {
    var name: String
    /// Valores cada 100 g o 100 ml.
    var kcal: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    var serving: Double?

    func amounts(grams: Double) -> (kcal: Double, protein: Double, carbs: Double, fat: Double) {
        let f = max(grams, 0) / 100
        return ((kcal * f).rounded(), (protein * f).rounded(), (carbs * f).rounded(), (fat * f).rounded())
    }

    /// nil si el producto no está o no tiene calorías cargadas.
    static func parse(_ data: Data) -> Product? {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let p = json["product"] as? [String: Any],
              let n = p["nutriments"] as? [String: Any] else { return nil }
        func number(_ any: Any?) -> Double? {
            (any as? NSNumber)?.doubleValue ?? (any as? String).flatMap { Double($0) }
        }
        guard let kcal = number(n["energy-kcal_100g"]) ?? number(n["energy_100g"]).map({ $0 / 4.184 }) else { return nil }
        let title = ((p["product_name_es"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? p["product_name"] as? String) ?? ""
        let brand = (p["brands"] as? String)?.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        let name = [title, brand].filter { !$0.isEmpty }.joined(separator: " · ")
        return Product(name: name.isEmpty ? "Producto" : name, kcal: kcal, protein: number(n["proteins_100g"]) ?? 0,
                       carbs: number(n["carbohydrates_100g"]) ?? 0, fat: number(n["fat_100g"]) ?? 0,
                       serving: number(p["serving_quantity"]).flatMap { $0 > 0 ? $0 : nil })
    }
}

/// Fecha con la que se guarda una comida.
enum FoodLogic {
    /// Hoy usa la hora actual; en un día anterior, la hora habitual de esa comida.
    static func date(meal: String, day: Date?, now: Date, calendar: Calendar) -> Date {
        guard let day, !calendar.isDate(day, inSameDayAs: now) else { return now }
        let hour = ["Desayuno": 8, "Almuerzo": 13, "Snack": 16, "Merienda": 17, "Cena": 21][meal] ?? 12
        return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
    }
}
