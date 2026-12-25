import Foundation

/// Resumen que la app escribe y los widgets leen.
/// También viaja por el servidor, que acepta hasta 4000 bytes: mantenerlo chico.
struct FitSnapshot: Codable {
    struct Day: Codable, Hashable {
        var date: Date
        var kcal: Double
    }

    var caloriesIn: Double = 0
    var calorieGoal: Double = 2200
    var caloriesOut: Double = 0
    var steps: Int = 0
    var distanceKm: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var proteinGoal: Double = 150
    var carbsGoal: Double = 250
    var fatGoal: Double = 70
    var waterMl: Int = 0
    var waterGoal: Int = 2500
    var gymMinutesWeek: Int = 0
    var updated: Date = .now

    // Semana
    var gymDays: Int = 0
    var gymGoal: Int = 4
    var kmWeek: Double = 0
    var kmGoal: Int = 10
    var gymStreak: Int = 0
    var foodStreak: Int = 0
    var days: [Day] = []
    // Gimnasio
    var gymStart: Date? = nil
    var nextRoutine: String? = nil
    // Peso, del más viejo al más nuevo
    var weights: [Double] = []
    var kgPerWeek: Double? = nil
    // Coach
    var tipCategory: String = ""
    var tipTitle: String = ""
    var tipBody: String = ""

    var progress: Double { calorieGoal > 0 ? caloriesIn / calorieGoal : 0 }
    var remaining: Double { calorieGoal - caloriesIn }
    var proteinProgress: Double { proteinGoal > 0 ? protein / proteinGoal : 0 }
    var carbsProgress: Double { carbsGoal > 0 ? carbs / carbsGoal : 0 }
    var fatProgress: Double { fatGoal > 0 ? fat / fatGoal : 0 }
    var waterProgress: Double { waterGoal > 0 ? Double(waterMl) / Double(waterGoal) : 0 }
    var gymProgress: Double { gymGoal > 0 ? Double(gymDays) / Double(gymGoal) : 0 }
    var kmProgress: Double { kmGoal > 0 ? kmWeek / Double(kmGoal) : 0 }

    static func decode(_ data: Data?, now: Date = .now, calendar: Calendar = .current) -> FitSnapshot {
        guard let data, let snap = try? JSONDecoder().decode(FitSnapshot.self, from: data) else { return FitSnapshot() }
        return snap.rolled(to: now, calendar: calendar)
    }

    /// Cómo se ve en otro momento: un día nuevo pone en cero lo diario, una semana nueva también lo semanal.
    func rolled(to now: Date, calendar cal: Calendar = .current) -> FitSnapshot {
        var s = self
        // Una visita de más de 5 horas seguro perdió la salida.
        if let start = gymStart, now.timeIntervalSince(start) > 5 * 3600 || now < start { s.gymStart = nil }
        guard !cal.isDate(updated, inSameDayAs: now) else { return s }
        s.caloriesIn = 0; s.caloriesOut = 0; s.protein = 0; s.carbs = 0; s.fat = 0
        s.steps = 0; s.distanceKm = 0; s.waterMl = 0
        if !cal.isDate(updated, equalTo: now, toGranularity: .weekOfYear) {
            s.gymDays = 0; s.kmWeek = 0; s.gymMinutesWeek = 0
        }
        s.updated = now
        return s
    }

    /// Los últimos 7 días con hoy al final; los que no tienen comidas valen 0.
    func lastWeek(now: Date = .now, calendar cal: Calendar = .current) -> [Day] {
        (0..<7).reversed().compactMap { (off: Int) -> Day? in
            guard let day = cal.date(byAdding: .day, value: -off, to: cal.startOfDay(for: now)) else { return nil }
            return Day(date: day, kcal: days.first { cal.isDate($0.date, inSameDayAs: day) }?.kcal ?? 0)
        }
    }
}

extension FitSnapshot {
    /// Cada dato que falte usa su valor inicial: así una versión nueva entiende lo que guardó la anterior.
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ value: inout T) {
            if let v = (try? c.decodeIfPresent(T.self, forKey: key)) ?? nil { value = v }
        }
        read(.caloriesIn, &caloriesIn); read(.calorieGoal, &calorieGoal); read(.caloriesOut, &caloriesOut)
        read(.steps, &steps); read(.distanceKm, &distanceKm)
        read(.protein, &protein); read(.carbs, &carbs); read(.fat, &fat)
        read(.proteinGoal, &proteinGoal); read(.carbsGoal, &carbsGoal); read(.fatGoal, &fatGoal)
        read(.waterMl, &waterMl); read(.waterGoal, &waterGoal); read(.gymMinutesWeek, &gymMinutesWeek)
        read(.gymDays, &gymDays); read(.gymGoal, &gymGoal); read(.kmWeek, &kmWeek); read(.kmGoal, &kmGoal)
        read(.gymStreak, &gymStreak); read(.foodStreak, &foodStreak); read(.days, &days)
        read(.weights, &weights)
        read(.tipCategory, &tipCategory); read(.tipTitle, &tipTitle); read(.tipBody, &tipBody)
        gymStart = try? c.decodeIfPresent(Date.self, forKey: .gymStart)
        nextRoutine = try? c.decodeIfPresent(String.self, forKey: .nextRoutine)
        kgPerWeek = try? c.decodeIfPresent(Double.self, forKey: .kgPerWeek)
        // Sin fecha no se sabe de qué día es: se toma como viejo.
        updated = ((try? c.decodeIfPresent(Date.self, forKey: .updated)) ?? nil) ?? .distantPast
    }

    static var preview: FitSnapshot {
        var s = FitSnapshot(
            caloriesIn: 1340, calorieGoal: 2460, caloriesOut: 520, steps: 7845,
            distanceKm: 5.4, protein: 96, carbs: 142, fat: 41,
            proteinGoal: 172, carbsGoal: 277, fatGoal: 74, waterMl: 1250, waterGoal: 2750, gymMinutesWeek: 185)
        s.gymDays = 3; s.kmWeek = 7.5; s.gymStreak = 5; s.foodStreak = 12
        let today = Calendar.current.startOfDay(for: .now)
        s.days = zip([2350.0, 2610, 2280, 2190, 2880, 2420, 1340], (0..<7).reversed()).map {
            Day(date: today.addingTimeInterval(-Double($1) * 86400 + 43200), kcal: $0)
        }
        s.nextRoutine = "Piernas"
        s.weights = [79.5, 79.2, 78.9, 78.8, 78.3, 78]
        s.kgPerWeek = -0.5
        s.tipCategory = "Comida"
        s.tipTitle = "Te faltan unos 27 g de proteína por día"
        s.tipBody = "Sumá una fuente de proteína en la merienda: un yogur griego, 3 huevos o una lata de atún."
        return s
    }
}
