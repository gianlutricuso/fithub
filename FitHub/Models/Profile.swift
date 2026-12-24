import Foundation

// MARK: - Objetivo y actividad

enum FitGoal: String, CaseIterable, Identifiable {
    case lose, recomp, muscle, strength, keep
    var id: String { rawValue }

    var title: String {
        switch self {
        case .lose: return "Perder grasa"
        case .recomp: return "Perder grasa y ganar músculo"
        case .muscle: return "Ganar músculo"
        case .strength: return "Ganar fuerza"
        case .keep: return "Mantener mi peso"
        }
    }
    var detail: String {
        switch self {
        case .lose: return "Déficit moderado de 20%"
        case .recomp: return "Recomposición · déficit leve"
        case .muscle: return "Superávit de 10%"
        case .strength: return "Superávit leve de 5%"
        case .keep: return "Calorías de mantenimiento"
        }
    }
    /// Ajuste sobre el gasto total.
    var adjustment: Double {
        switch self {
        case .lose: return -0.20
        case .recomp: return -0.10
        case .muscle: return 0.10
        case .strength: return 0.05
        case .keep: return 0
        }
    }
    var proteinPerKg: Double {
        switch self {
        case .lose, .recomp: return 2.2
        case .muscle, .strength: return 2.0
        case .keep: return 1.8
        }
    }
    var icon: String {
        switch self {
        case .lose: return "flame"
        case .recomp: return "balance"
        case .muscle: return "muscle"
        case .strength: return "trophy"
        case .keep: return "leaf"
        }
    }
    var isCut: Bool { self == .lose || self == .recomp }
    var isBulk: Bool { self == .muscle || self == .strength }
}

enum ActivityLevel: Int, CaseIterable, Identifiable {
    case sedentary, light, moderate, high, veryHigh
    var id: Int { rawValue }

    var factor: Double { [1.2, 1.375, 1.55, 1.725, 1.9][rawValue] }
    var title: String { ["Sedentario", "Ligero", "Moderado", "Alto", "Muy alto"][rawValue] }
    var detail: String {
        ["Poco o nada de ejercicio", "1–3 días por semana", "3–5 días por semana",
         "6–7 días por semana", "Doble turno o trabajo físico"][rawValue]
    }
}

struct Plan: Equatable {
    var kcal: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    var bmr: Double = 0
    var tdee: Double = 0
}

enum Meal: String, CaseIterable, Identifiable {
    case breakfast = "Desayuno", lunch = "Almuerzo", snack = "Merienda", dinner = "Cena"
    var id: String { rawValue }
    var verb: String {
        switch self {
        case .breakfast: return "desayunar"
        case .lunch: return "almorzar"
        case .snack: return "merendar"
        case .dinner: return "cenar"
        }
    }
    var defaultMinutes: Int {
        switch self {
        case .breakfast: return 8 * 60 + 30
        case .lunch: return 13 * 60
        case .snack: return 17 * 60
        case .dinner: return 21 * 60
        }
    }
    var icon: String {
        switch self {
        case .breakfast: return "food"
        case .lunch: return "food"
        case .snack: return "food"
        case .dinner: return "moon"
        }
    }
}

/// Lo que necesitan los recordatorios, copiado en el hilo principal.
struct ReminderConfig {
    var meals: Bool
    var mealMinutes: [Meal: Int]
    var onlyIfMissing: Bool
    var water: Bool
    var waterEvery: Int
    var coach: Bool
    var kcalLeft: Int
    var waterMl: Int
    var waterGoal: Int
}

// MARK: - Perfil (se guarda en el iPhone)

final class Profile: ObservableObject {
    static let shared = Profile()
    private let d = UserDefaults.standard

    @Published var name: String { didSet { d.set(name, forKey: "p.name") } }
    @Published var isMale: Bool { didSet { d.set(isMale, forKey: "p.male") } }
    @Published var age: Int { didSet { d.set(age, forKey: "p.age") } }
    @Published var height: Int { didSet { d.set(height, forKey: "p.height") } }
    /// "weightKg" también lo usa el GPS para estimar calorías.
    @Published var weight: Double { didSet { d.set(weight, forKey: "weightKg") } }
    @Published var activity: ActivityLevel { didSet { d.set(activity.rawValue, forKey: "p.act") } }
    @Published var goal: FitGoal { didSet { d.set(goal.rawValue, forKey: "p.goal") } }

    @Published var manual: Bool { didSet { d.set(manual, forKey: "p.manual") } }
    @Published var customKcal: Double { didSet { d.set(customKcal, forKey: "p.cK") } }
    @Published var customProtein: Double { didSet { d.set(customProtein, forKey: "p.cP") } }
    @Published var customCarbs: Double { didSet { d.set(customCarbs, forKey: "p.cC") } }
    @Published var customFat: Double { didSet { d.set(customFat, forKey: "p.cF") } }

    @Published var model: String { didSet { d.set(model, forKey: "aiModel") } }

    @Published private(set) var waterMl: Int { didSet { d.set(waterMl, forKey: "w.ml") } }
    @Published private(set) var waterDay: Date { didSet { d.set(waterDay, forKey: "w.day") } }

    /// Metas de la semana: días de gimnasio y kilómetros.
    @Published var gymGoal: Int { didSet { d.set(gymGoal, forKey: "g.gym") } }
    @Published var kmGoal: Int { didSet { d.set(kmGoal, forKey: "g.km") } }

    @Published var remindMeals: Bool { didSet { d.set(remindMeals, forKey: "n.meals") } }
    @Published var mealMinutes: [String: Int] { didSet { d.set(mealMinutes, forKey: "n.times") } }
    @Published var onlyIfMissing: Bool { didSet { d.set(onlyIfMissing, forKey: "n.missing") } }
    @Published var remindWater: Bool { didSet { d.set(remindWater, forKey: "n.water") } }
    @Published var waterEvery: Int { didSet { d.set(waterEvery, forKey: "n.waterEvery") } }
    @Published var remindCoach: Bool { didSet { d.set(remindCoach, forKey: "n.coach") } }
    @Published var remindGym: Bool { didSet { d.set(remindGym, forKey: "n.gym") } }

    private init() {
        let d = UserDefaults.standard
        func dbl(_ k: String, _ def: Double) -> Double { (d.object(forKey: k) as? Double) ?? def }
        func int(_ k: String, _ def: Int) -> Int { (d.object(forKey: k) as? Int) ?? def }
        func bool(_ k: String, _ def: Bool) -> Bool { (d.object(forKey: k) as? Bool) ?? def }

        name = d.string(forKey: "p.name") ?? ""
        isMale = bool("p.male", true)
        age = int("p.age", 27)
        height = int("p.height", 175)
        weight = dbl("weightKg", 75)
        activity = ActivityLevel(rawValue: int("p.act", 2)) ?? .moderate
        goal = FitGoal(rawValue: d.string(forKey: "p.goal") ?? "") ?? .recomp
        manual = bool("p.manual", false)
        customKcal = dbl("p.cK", 2200)
        customProtein = dbl("p.cP", 150)
        customCarbs = dbl("p.cC", 230)
        customFat = dbl("p.cF", 65)
        let savedModel = d.string(forKey: "aiModel") ?? ClaudeService.defaultModel
        model = savedModel
        waterMl = int("w.ml", 0)
        waterDay = (d.object(forKey: "w.day") as? Date) ?? .distantPast
        gymGoal = int("g.gym", 4)
        kmGoal = int("g.km", 10)
        remindMeals = bool("n.meals", true)
        var times: [String: Int] = [:]
        for m in Meal.allCases { times[m.rawValue] = m.defaultMinutes }
        if let saved = d.dictionary(forKey: "n.times") as? [String: Int] {
            for (k, v) in saved { times[k] = v }
        }
        mealMinutes = times
        onlyIfMissing = bool("n.missing", true)
        remindWater = bool("n.water", true)
        waterEvery = int("n.waterEvery", 2)
        remindCoach = bool("n.coach", true)
        remindGym = bool("n.gym", true)
    }

    // MARK: Cálculo (Mifflin-St Jeor)

    private var bmr: Double { 10 * weight + 6.25 * Double(height) - 5 * Double(age) + (isMale ? 5 : -161) }

    var computed: Plan { plan(tdee: bmr * activity.factor) }

    /// Plan para un gasto diario dado (el de la fórmula, o el real medido con tu peso).
    func plan(tdee: Double) -> Plan {
        let kcal = (tdee * (1 + goal.adjustment) / 10).rounded() * 10
        let protein = (goal.proteinPerKg * weight).rounded()
        let fat = (kcal * 0.27 / 9).rounded()
        let carbs = max(0, ((kcal - protein * 4 - fat * 9) / 4).rounded())
        return Plan(kcal: kcal, protein: protein, carbs: carbs, fat: fat, bmr: bmr.rounded(), tdee: tdee.rounded())
    }

    var plan: Plan {
        manual ? Plan(kcal: customKcal, protein: customProtein, carbs: customCarbs, fat: customFat) : computed
    }

    func startManual() {
        let c = computed
        customKcal = c.kcal; customProtein = c.protein; customCarbs = c.carbs; customFat = c.fat
        manual = true
    }

    func use(_ plan: Plan) {
        customKcal = plan.kcal; customProtein = plan.protein; customCarbs = plan.carbs; customFat = plan.fat
        manual = true
    }

    // MARK: Agua

    var waterGoal: Int { max(1500, Int((weight * 35 / 250).rounded()) * 250) }
    var waterToday: Int { Calendar.current.isDateInToday(waterDay) ? waterMl : 0 }

    func addWater(_ ml: Int = 250) {
        let current = waterToday
        waterDay = .now
        waterMl = min(max(current + ml, 0), waterGoal + 2000)
    }

    func restoreWater(_ ml: Int, day: Date) {
        waterDay = day
        waterMl = ml
    }

    // MARK: Recordatorios

    func minutes(for meal: Meal) -> Int { mealMinutes[meal.rawValue] ?? meal.defaultMinutes }

    func setMinutes(_ m: Int, for meal: Meal) { mealMinutes[meal.rawValue] = m }

    func reminderConfig(kcalEaten: Double) -> ReminderConfig {
        var times: [Meal: Int] = [:]
        for m in Meal.allCases { times[m] = minutes(for: m) }
        return ReminderConfig(meals: remindMeals, mealMinutes: times, onlyIfMissing: onlyIfMissing,
                              water: remindWater, waterEvery: waterEvery, coach: remindCoach,
                              kcalLeft: max(Int(plan.kcal - kcalEaten), 0),
                              waterMl: waterToday, waterGoal: waterGoal)
    }
}
