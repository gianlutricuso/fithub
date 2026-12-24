import Foundation
import SwiftUI

// MARK: - Datos de la semana

struct DayStat: Identifiable {
    let date: Date
    let kcal: Double
    let protein: Double
    let logged: Bool
    var id: Date { date }
}

struct WeekStats {
    var days: [DayStat] = []
    var plan = Plan(kcal: 2200, protein: 150, carbs: 230, fat: 65)
    var avgKcal: Double = 0
    var avgProtein: Double = 0
    var overDays = 0
    var inRange = 0
    var loggedDays = 0
    var gymVisits = 0
    var gymMinutes = 0.0
    var workouts = 0
    var km = 0.0
    var stepsToday = 0

    var gymTarget = 4

    /// Puntaje de 0 a 100 de la semana.
    var score: Int {
        let food = Double(inRange) / 7 * 40
        let prot = min(plan.protein > 0 ? avgProtein / plan.protein : 0, 1) * 30
        let gym = min(Double(gymVisits) / Double(max(gymTarget, 1)), 1) * 30
        return Int((food + prot + gym).rounded())
    }

    /// Últimos 7 días completos (sin contar hoy).
    static func compute(foods: [FoodEntry], workouts: [Workout], visits: [GymVisit],
                        plan: Plan, steps: Int) -> WeekStats {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        let start = cal.date(byAdding: .day, value: -7, to: today) ?? today
        var s = WeekStats()
        s.plan = plan
        s.stepsToday = steps
        s.gymTarget = Profile.shared.gymGoal
        s.days = (1...7).reversed().map { (off: Int) -> DayStat in
            let day = cal.date(byAdding: .day, value: -off, to: today) ?? today
            let list = foods.filter { cal.isDate($0.date, inSameDayAs: day) }
            return DayStat(date: day,
                           kcal: list.reduce(0) { $0 + $1.calories },
                           protein: list.reduce(0) { $0 + $1.protein },
                           logged: !list.isEmpty)
        }
        let logged = s.days.filter(\.logged)
        s.loggedDays = logged.count
        if !logged.isEmpty {
            s.avgKcal = (logged.reduce(0) { $0 + $1.kcal } / Double(logged.count)).rounded()
            s.avgProtein = (logged.reduce(0) { $0 + $1.protein } / Double(logged.count)).rounded()
        }
        s.overDays = logged.filter { $0.kcal > plan.kcal * 1.1 }.count
        s.inRange = logged.filter { abs($0.kcal - plan.kcal) <= plan.kcal * 0.1 }.count
        let weekVisits = visits.filter { $0.arrival >= start && $0.arrival < today }
        s.gymVisits = weekVisits.count
        s.gymMinutes = weekVisits.reduce(0) { $0 + $1.minutes }
        let weekWorkouts = workouts.filter { $0.startDate >= start && $0.startDate < today }
        s.workouts = weekWorkouts.count
        s.km = weekWorkouts.reduce(0) { $0 + $1.distanceMeters } / 1000
        return s
    }
}

// MARK: - Tips

struct CoachTip: Codable, Hashable, Identifiable {
    var category: String
    var title: String
    var body: String
    var id: String { category + title }

    var icon: String {
        switch category {
        case "Comida": return "food"
        case "Entrenamiento": return "dumbbell"
        case "Actividad": return "steps"
        case "Recuperación": return "moon"
        default: return "sparkle"
        }
    }
    var color: Color {
        switch category {
        case "Comida": return Theme.pink
        case "Entrenamiento": return Theme.purple
        case "Actividad": return Theme.blue
        case "Recuperación": return Theme.cyan
        default: return Theme.magenta
        }
    }
}

struct CoachReport: Codable {
    var summary: String
    var wins: [String]
    var tips: [CoachTip]
    var byAI = false
    var date = Date()
}

enum Coach {
    // MARK: Reglas locales (funcionan sin IA)

    static func local(_ w: WeekStats, goal: FitGoal) -> CoachReport {
        var tips: [CoachTip] = []
        var wins: [String] = []
        let t = w.plan

        if w.loggedDays == 0 {
            return CoachReport(
                summary: "Todavía no tengo datos de la semana. Cargá tus comidas unos días y te armo un análisis.",
                wins: [],
                tips: [CoachTip(category: "Comida", title: "Registrá todo lo que comés",
                                body: "Con una foto por comida alcanza. Es el hábito que más ayuda a llegar a tu objetivo.")])
        }

        let pPct = t.protein > 0 ? w.avgProtein / t.protein : 1
        if pPct < 0.88 {
            tips.append(CoachTip(category: "Comida",
                                 title: "Te faltan unos \(Int(t.protein - w.avgProtein)) g de proteína por día",
                                 body: "Promediás \(Int(w.avgProtein)) g y tu meta es \(Int(t.protein)) g. Sumá una fuente de proteína en la merienda: un yogur griego, 3 huevos o una lata de atún cubren 25–30 g."))
        } else {
            wins.append("Proteína en línea: promediás \(Int(w.avgProtein)) g por día, el \(Int(pPct * 100))% de tu meta.")
        }
        if goal.isCut && w.overDays >= 2 {
            tips.append(CoachTip(category: "Comida", title: "\(w.overDays) días te pasaste de calorías",
                                 body: "Planificá una sola comida libre por semana y llegá a la cena con un snack proteico para no llegar con tanta hambre."))
        }
        if goal.isBulk && w.avgKcal < t.kcal * 0.95 {
            tips.append(CoachTip(category: "Comida", title: "Comés unas \(Int(t.kcal - w.avgKcal)) kcal menos de lo que necesitás",
                                 body: "Para \(goal.title.lowercased()) hace falta un pequeño superávit. Un batido de leche, banana, avena y mantequilla de maní después de entrenar suma unas 500 kcal."))
        }
        if goal == .keep && abs(w.avgKcal - t.kcal) > t.kcal * 0.08 {
            tips.append(CoachTip(category: "Comida", title: "Tus calorías varían bastante",
                                 body: "Promediás \(Int(w.avgKcal)) kcal y tu mantenimiento es \(Int(t.kcal)). Repetir desayuno y almuerzo durante la semana hace más fácil sostener el peso."))
        }
        if w.inRange >= 4 { wins.append("\(w.inRange) de 7 días comiste cerca de tu meta de calorías.") }

        if goal == .strength {
            tips.append(CoachTip(category: "Entrenamiento", title: "Priorizá los básicos con carga progresiva",
                                 body: "Sentadilla, press de banca, peso muerto y press militar en series de 3 a 5 repeticiones. Anotá los kilos y subí 2,5 kg cuando completes todas las series."))
        } else if (goal.isBulk || goal == .recomp) && w.gymVisits < w.gymTarget {
            tips.append(CoachTip(category: "Entrenamiento",
                                 title: "Llegá a tu meta de \(w.gymTarget) sesiones de fuerza",
                                 body: "Fuiste \(w.gymVisits) veces. Entrenar cada músculo unas 2 veces por semana es lo que mejor funciona para ganar músculo\(goal == .recomp ? " mientras bajás grasa" : "")."))
        }
        if w.gymVisits >= 3 { wins.append("Fuiste \(w.gymVisits) veces al gimnasio esta semana. Buena constancia.") }

        if w.stepsToday > 0 && w.stepsToday < 8000 {
            tips.append(CoachTip(category: "Actividad", title: "Hoy vas \(w.stepsToday) pasos",
                                 body: "Una caminata de 20 minutos después de cenar suma unos 2.500 pasos.\(goal.isCut ? " Es la forma más fácil de aumentar el déficit sin pasar hambre." : " Mejora la recuperación entre entrenamientos.")"))
        }
        if w.workouts > 0 {
            wins.append("Hiciste \(w.workouts) recorridos: \(String(format: "%.1f", w.km)) km entre caminatas, carreras y bici.")
        }
        tips.append(CoachTip(category: "Recuperación", title: "Cuidá el descanso",
                             body: goal.isBulk
                             ? "El músculo crece mientras dormís: apuntá a 7–9 horas. Una cena con proteína y carbohidratos ayuda a recuperar mejor."
                             : "Dormir menos de 7 horas aumenta el hambre al día siguiente. Intentá cenar al menos 2 horas antes de acostarte."))
        if w.loggedDays == 7 { wins.append("Registraste tu comida los 7 días. Es el hábito que más predice resultados.") }

        let main = tips.first?.title ?? ""
        let lower = main.prefix(1).lowercased() + main.dropFirst()
        let summary = w.score >= 80 ? "Gran semana: seguí así."
            : w.score >= 60 ? "Vas bien. Lo que más te va a ayudar ahora: \(lower)."
            : "Hay margen para mejorar. Empezá por esto: \(lower)."
        return CoachReport(summary: summary, wins: wins, tips: tips)
    }

    // MARK: Coach con Claude

    private struct AIReply: Decodable {
        var summary: String
        var wins: [String]?
        var tips: [CoachTip]
    }

    static func ai(_ w: WeekStats, profile: Profile) async throws -> CoachReport {
        let days = w.days.map { d in
            "\(d.date.formatted(.dateTime.weekday(.abbreviated))): \(d.logged ? "\(Int(d.kcal)) kcal, \(Int(d.protein)) g proteína" : "sin registrar")"
        }.joined(separator: "\n")
        let user = """
        Perfil: \(profile.isMale ? "hombre" : "mujer"), \(profile.age) años, \(profile.height) cm, \(Int(profile.weight)) kg. \
        Actividad: \(profile.activity.title.lowercased()). Objetivo: \(profile.goal.title.lowercased()).
        Metas diarias: \(Int(w.plan.kcal)) kcal, \(Int(w.plan.protein)) g proteína, \(Int(w.plan.carbs)) g carbohidratos, \(Int(w.plan.fat)) g grasas.
        Últimos 7 días:
        \(days)
        Promedio: \(Int(w.avgKcal)) kcal y \(Int(w.avgProtein)) g de proteína por día registrado.
        Gimnasio: \(w.gymVisits) visitas (meta \(w.gymTarget) por semana), \(Int(w.gymMinutes)) minutos en total.
        Recorridos: \(w.workouts) (\(String(format: "%.1f", w.km)) km). Pasos de hoy: \(w.stepsToday).
        """
        let system = """
        Sos un coach de nutrición y entrenamiento. Hablás en español rioplatense, directo y amable, sin emojis. \
        Analizá la semana del usuario y devolvé SOLO un JSON válido con este esquema:
        {"summary": string (1-2 frases sobre cómo va la semana),
         "wins": [string] (2-3 cosas que hizo bien, concretas y con números),
         "tips": [{"category": "Comida"|"Entrenamiento"|"Actividad"|"Recuperación", "title": string (corto), "body": string (2-3 frases, accionable y concreto)}] (3 a 5 tips, el más importante primero)}
        Basate en los números. No inventes datos que no tenés.
        """
        let text = try await ClaudeService.complete(system: system, user: user, model: profile.model)
        let r = try ClaudeService.decodeJSON(AIReply.self, from: text)
        return CoachReport(summary: r.summary, wins: r.wins ?? [], tips: r.tips, byAI: true, date: .now)
    }

    // MARK: Último análisis de IA guardado

    private static let cacheKey = "coach.ai.report"

    static func cached() -> CoachReport? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey),
              let r = try? JSONDecoder().decode(CoachReport.self, from: data),
              Date().timeIntervalSince(r.date) < 3 * 24 * 3600 else { return nil }
        return r
    }

    static func store(_ r: CoachReport) {
        if let data = try? JSONEncoder().encode(r) { UserDefaults.standard.set(data, forKey: cacheKey) }
    }
}
