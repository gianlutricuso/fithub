import Foundation
import SwiftData

/// Recalcula el resumen del día, se lo pasa a los widgets y reprograma los recordatorios.
enum WidgetBridge {
    private static let lastKey = "widget.last"
    /// El último resumen enviado.
    static var last: FitSnapshot? { UserDefaults.standard.data(forKey: lastKey).map { FitSnapshot.decode($0) } }

    @MainActor
    static func refresh(context: ModelContext) {
        let profile = Profile.shared
        let plan = profile.plan

        let foods = (try? context.fetch(FetchDescriptor<FoodEntry>())) ?? []
        let workouts = (try? context.fetch(FetchDescriptor<Workout>())) ?? []
        let visits = (try? context.fetch(FetchDescriptor<GymVisit>())) ?? []

        let health = HealthService.shared
        var snap = Stats.snapshot(foods: foods, workouts: workouts, visits: visits, goal: plan.kcal,
                                  weight: profile.weight, steps: health.steps, healthActive: health.activeCalories)
        snap.proteinGoal = plan.protein
        snap.carbsGoal = plan.carbs
        snap.fatGoal = plan.fat
        snap.waterMl = profile.waterToday
        snap.waterGoal = profile.waterGoal

        let logged = Set(foods.filter { Calendar.current.isDateInToday($0.date) }.map(\.meal))
        let week = WeekStats.compute(foods: foods, workouts: workouts, visits: visits, plan: plan, steps: health.steps)
        let tips = (Coach.cached() ?? Coach.local(week, goal: profile.goal)).tips

        // Cuando iOS despierta la app en segundo plano todavía no hay pasos leídos: no pisar los que ya había.
        if health.steps == 0, let last {
            snap.steps = last.steps
            snap.caloriesOut = max(snap.caloriesOut, last.caloriesOut)
        }
        addWeek(to: &snap, foods: foods, workouts: workouts, visits: visits)
        addGymAndWeight(to: &snap, visits: visits, context: context)
        if let tip = tips.first {
            snap.tipCategory = tip.category
            snap.tipTitle = String(tip.title.prefix(120))
            snap.tipBody = String(tip.body.prefix(260))
        }
        snap.save()
        WidgetFeed.push(snap)
        if let data = try? JSONEncoder().encode(snap) { UserDefaults.standard.set(data, forKey: lastKey) }

        let cfg = profile.reminderConfig(kcalEaten: snap.caloriesIn)
        Task { await Reminders.reschedule(cfg, loggedMeals: logged, tips: tips) }
    }

    private static func addWeek(to snap: inout FitSnapshot, foods: [FoodEntry], workouts: [Workout], visits: [GymVisit]) {
        let cal = Calendar.current
        let profile = Profile.shared
        let arrivals = visits.map(\.arrival)
        let weekStart = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? cal.startOfDay(for: .now)
        snap.gymGoal = profile.gymGoal
        snap.kmGoal = profile.kmGoal
        snap.gymDays = Streak.daysInWeek(arrivals, of: .now, calendar: cal)
        snap.gymStreak = Streak.weeks(arrivals, goal: profile.gymGoal, now: .now, calendar: cal)
        snap.foodStreak = Streak.days(foods.map(\.date), now: .now, calendar: cal)
        snap.kmWeek = workouts.filter { $0.startDate >= weekStart }.reduce(0) { $0 + $1.distanceMeters } / 1000
        let from = cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: .now)) ?? .now
        snap.days = Dictionary(grouping: foods.filter { $0.date >= from }) { cal.startOfDay(for: $0.date) }
            .map { FitSnapshot.Day(date: $0.key, kcal: $0.value.reduce(0) { $0 + $1.calories }.rounded()) }
            .sorted { $0.date < $1.date }
    }

    @MainActor
    private static func addGymAndWeight(to snap: inout FitSnapshot, visits: [GymVisit], context: ModelContext) {
        snap.gymStart = visits.first { $0.departure == nil }?.arrival
        // Toca la rutina que hace más que no hacés.
        let routines = (try? context.fetch(FetchDescriptor<Routine>(sortBy: [SortDescriptor(\.created)]))) ?? []
        let sessions = (try? context.fetch(FetchDescriptor<GymSession>())) ?? []
        func lastDone(_ r: Routine) -> Date {
            sessions.filter { Strength.same($0.name, r.name) }.map(\.start).max() ?? .distantPast
        }
        snap.nextRoutine = routines.min { lastDone($0) < lastDone($1) }.map { String($0.name.prefix(40)) }

        let entries = (try? context.fetch(FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.date)]))) ?? []
        snap.weights = entries.suffix(10).map(\.kg)
        let recent = entries.filter { $0.date > Date().addingTimeInterval(-28 * 86400) }
        snap.kgPerWeek = WeightTrend.kgPerWeek(recent.map { WeightPoint(date: $0.date, kg: $0.kg) })
    }

    /// Agua sumada desde un widget o el Centro de control.
    @MainActor
    static func addWater(_ ml: Int, context: ModelContext) async {
        Profile.shared.addWater(ml)
        await HealthService.shared.refreshToday()
        refresh(context: context)
    }
}
