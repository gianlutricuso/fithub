import Foundation

// Pruebas de FitLogic. Se corren en GitHub con:
//   swiftc FitHub/Models/FitLogic.swift Shared/SnapshotData.swift Tests/main.swift -o /tmp/pruebas && /tmp/pruebas

var failures = 0
func check(_ ok: Bool, _ what: String) {
    print(ok ? "ok     \(what)" : "FALLA  \(what)")
    if !ok { failures += 1 }
}
func near(_ a: Double, _ b: Double, _ tolerance: Double = 0.01) -> Bool { abs(a - b) <= tolerance }

var cal = Calendar(identifier: .gregorian)
cal.timeZone = TimeZone(identifier: "America/Argentina/Buenos_Aires")!
cal.firstWeekday = 2
func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
    cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

// Visitas
let arrival = date(2026, 12, 1, 18)
func after(_ minutes: Double) -> Date { arrival.addingTimeInterval(minutes * 60) }
do {
    let normal = VisitLogic.close(arrival: arrival, now: after(70), lastInside: arrival, exitEvent: true)
    check(normal.end == after(70) && !normal.review, "salida normal de 70 min queda como está")
    let late = VisitLogic.close(arrival: arrival, now: after(1200), lastInside: arrival, exitEvent: true)
    check(late.end == after(90) && late.review, "aviso de salida 20 h tarde: 90 min y a revisar")
    let seen = VisitLogic.close(arrival: arrival, now: after(1200), lastInside: after(65), exitEvent: true)
    check(seen.end == after(65) && seen.review, "20 h con última lectura adentro a los 65 min: usa esa")
    let outside = VisitLogic.close(arrival: arrival, now: after(180), lastInside: after(60), exitEvent: false)
    check(outside.end == after(60) && outside.review, "te encuentra afuera 2 h después: a revisar")
    let short = VisitLogic.close(arrival: arrival, now: after(50), lastInside: arrival, exitEvent: false)
    check(short.end == after(50) && short.review, "la salida estimada nunca queda en el futuro")
    check(!VisitLogic.canCheckIn(closedAt: after(0), now: after(30), entry: false), "terminaste a mano y seguís adentro: no remarca")
    check(!VisitLogic.canCheckIn(closedAt: after(0), now: after(30), entry: true), "rebote de entrada a los 30 min: no remarca")
    check(VisitLogic.canCheckIn(closedAt: after(0), now: after(24 * 60), entry: true), "al otro día marca de nuevo")
    check(VisitLogic.canCheckIn(closedAt: nil, now: after(0), entry: false), "sin cierre a mano marca siempre")
}

// Fuerza
do {
    check(near(Strength.oneRepMax(kg: 100, reps: 1), 100), "1RM de una repetición es el mismo peso")
    check(near(Strength.oneRepMax(kg: 60, reps: 10), 80), "60 kg x 10 estima 80 kg")
    let plan = RoutineExercise(name: "Press", sets: 3, reps: 10)
    let fresh = Strength.start(plan, last: nil)
    check(fresh.sets.count == 3 && fresh.sets.allSatisfy { $0.kg == 0 && $0.reps == 10 && !$0.done }, "primera vez arranca en cero")
    let last = SessionExercise(name: "Press", sets: [SetLog(reps: 8, kg: 50, done: true), SetLog(reps: 6, kg: 55, done: true),
                                                     SetLog(reps: 5, kg: 99, done: false)])
    let next = Strength.start(plan, last: last)
    check(next.sets.map(\.kg) == [50, 55, 55] && next.sets.allSatisfy { !$0.done }, "repite los kilos de la última vez, sin las series no hechas")
    check(near(Strength.volume([last]), 50 * 8 + 55 * 6), "volumen cuenta solo series hechas")
    check(Strength.same("Remo con barra ", "remo CON barra") && Strength.same("Elevación", "elevacion"), "nombres iguales sin importar acentos")
}

// Rachas (la semana empieza el lunes; 9/12/2026 es miércoles)
do {
    let now = date(2026, 12, 9)
    check(Streak.days([date(2026, 12, 8), date(2026, 12, 7), date(2026, 12, 5)], now: now, calendar: cal) == 2, "racha de días sin contar hoy vacío")
    check(Streak.days([date(2026, 12, 9), date(2026, 12, 8)], now: now, calendar: cal) == 2, "racha de días con hoy")
    check(Streak.days([], now: now, calendar: cal) == 0, "sin datos no hay racha")
    let visits = [date(2026, 12, 7), date(2026, 12, 7, 20), date(2026, 12, 1), date(2026, 12, 3), date(2026, 11, 24), date(2026, 11, 26), date(2026, 11, 16)]
    check(Streak.daysInWeek(visits, of: now, calendar: cal) == 1, "dos visitas el mismo día cuentan una vez")
    check(Streak.weeks(visits, goal: 2, now: now, calendar: cal) == 2, "semana en curso incompleta no corta la racha")
}

// Peso
do {
    let start = date(2026, 11, 1)
    let points = (0..<5).map { WeightPoint(date: start.addingTimeInterval(Double($0) * 5 * 86400), kg: 80 - Double($0) * 5 * 0.1) }
    check(near(WeightTrend.kgPerWeek(points) ?? 0, -0.7), "baja de 100 g por día son 0,7 kg por semana")
    check(near(WeightTrend.realExpenditure(points: points, dailyKcal: Array(repeating: 2000, count: 12)) ?? 0, 2770, 1), "gasto real: 2000 + 770")
    check(WeightTrend.realExpenditure(points: points, dailyKcal: Array(repeating: 2000, count: 5)) == nil, "con pocos días de comida no opina")
    check(WeightTrend.kgPerWeek(Array(points.prefix(1))) == nil, "un solo registro no da tendencia")
}

// Historial
do {
    let now = date(2026, 12, 9)
    let week = HistoryLogic.edges(.week, back: 0, now: now, calendar: cal)
    check(week.count == 8 && week[6] == cal.startOfDay(for: now), "semana: 7 barras y la última es hoy")
    let year = HistoryLogic.edges(.year, back: 0, now: now, calendar: cal)
    check(year.count == 13 && year[0] == cal.startOfDay(for: date(2026, 1, 1)), "año: 12 meses desde enero")
    let items: [(date: Date, value: Double)] = [(now, 3), (date(2026, 12, 3), 2), (date(2026, 12, 2, 20), 10), (date(2026, 12, 2, 8), 5)]
    check(near(HistoryLogic.buckets(items, edges: week).reduce(0) { $0 + $1.value }, 5), "suma solo lo del período")
    check(near(HistoryLogic.previousTotal(items, .week, now: now, calendar: cal), 5), "compara con el período anterior a la misma hora")
}

// Productos
do {
    let json = #"{"status":1,"product":{"product_name":"Galletitas","brands":"Marca, Otra","serving_quantity":"30","nutriments":{"energy-kcal_100g":480,"proteins_100g":"6.5","carbohydrates_100g":68,"fat_100g":20}}}"#
    let p = Product.parse(Data(json.utf8))
    check(p?.name == "Galletitas · Marca" && p?.serving == 30 && near(p?.protein ?? 0, 6.5), "lee números sueltos o como texto")
    check(p?.amounts(grams: 30).kcal == 144, "30 g de 480 kcal/100 g son 144 kcal")
    let kj = #"{"product":{"product_name":"X","nutriments":{"energy_100g":418.4}}}"#
    check(near(Product.parse(Data(kj.utf8))?.kcal ?? 0, 100), "convierte kJ a kcal")
    check(Product.parse(Data(#"{"status":0}"#.utf8)) == nil, "producto inexistente")
    check(Product.parse(Data(#"{"product":{"product_name":"X","nutriments":{}}}"#.utf8)) == nil, "producto sin calorías")
}

// Resumen para los widgets (9/12/2026 es miércoles)
do {
    let noon = date(2026, 12, 9)
    let seconds = noon.timeIntervalSinceReferenceDate
    let old = FitSnapshot.decode(Data(#"{"caloriesIn":900,"calorieGoal":2100,"steps":4000,"updated":\#(seconds)}"#.utf8), now: noon, calendar: cal)
    check(old.caloriesIn == 900 && old.steps == 4000 && old.gymGoal == 4, "entiende lo que guardó la versión anterior")

    var s = FitSnapshot.preview
    s.updated = noon
    s.gymStart = date(2026, 12, 9, 11)
    let data = try! JSONEncoder().encode(s)
    let back = FitSnapshot.decode(data, now: noon, calendar: cal)
    check(back.waterMl == 1250 && back.weights == s.weights && back.gymStart == s.gymStart && back.tipTitle == s.tipTitle && back.days == s.days, "ida y vuelta sin perder datos")

    let tomorrow = s.rolled(to: date(2026, 12, 10, 0, 0), calendar: cal)
    check(tomorrow.caloriesIn == 0 && tomorrow.waterMl == 0 && tomorrow.steps == 0, "a medianoche lo diario vuelve a cero")
    check(tomorrow.gymDays == 3 && tomorrow.calorieGoal == 2460 && tomorrow.weights == s.weights, "y se conservan metas, semana y peso")
    check(tomorrow.gymStart == nil, "una visita abierta de 13 h no sigue contando")
    check(s.rolled(to: date(2026, 12, 14, 9), calendar: cal).gymDays == 0, "el lunes arranca la semana en cero")

    s.days = [FitSnapshot.Day(date: date(2026, 12, 8), kcal: 2000), FitSnapshot.Day(date: date(2026, 12, 1), kcal: 999)]
    let week = s.lastWeek(now: noon, calendar: cal)
    check(week.map(\.kcal) == [0, 0, 0, 0, 0, 2000, 0], "barras de 7 días, vacías en cero")

    s.tipTitle = String(repeating: "ñ", count: 120); s.tipBody = String(repeating: "ñ", count: 260)
    s.nextRoutine = String(repeating: "ñ", count: 40); s.weights = Array(repeating: 78.123456789, count: 10)
    s.days = (0..<7).map { FitSnapshot.Day(date: noon.addingTimeInterval(Double($0) * 86400.123), kcal: 2345) }
    let size = (try! JSONEncoder().encode(s)).count
    check(size < 4000, "entra en el límite del servidor: \(size) de 4000 bytes")
}

// Series sin marcar y comidas de otro día
do {
    let e = SessionExercise(name: "Press", sets: [SetLog(reps: 8, kg: 60, done: true), SetLog(reps: 8, kg: 62.5), SetLog(reps: 0, kg: 0)])
    check(Strength.pending([e]) == 1, "cuenta la serie cargada sin marcar, no la vacía")
    check(Strength.pending(Strength.allDone([e])) == 0, "marcar todas no deja pendientes")
    check(Strength.volume(Strength.allDone([e])) == 8 * 60 + 8 * 62.5, "y no se pierden los kilos")

    let now = date(2026, 12, 9, 10)
    check(FoodLogic.date(meal: "Cena", day: nil, now: now, calendar: cal) == now, "una comida de hoy usa la hora actual")
    check(FoodLogic.date(meal: "Cena", day: date(2026, 12, 9, 0), now: now, calendar: cal) == now, "hoy nunca queda en el futuro")
    check(FoodLogic.date(meal: "Cena", day: date(2026, 12, 7, 0), now: now, calendar: cal) == date(2026, 12, 7, 21), "la cena de otro día va a las 21")
}

print(failures == 0 ? "Todas las pruebas pasaron." : "\(failures) pruebas fallaron.")
exit(failures == 0 ? 0 : 1)
