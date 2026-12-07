import Foundation
import SwiftData

/// Recalcula el resumen del día, se lo pasa a los widgets y reprograma los recordatorios.
enum WidgetBridge {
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
        snap.save()
        WidgetFeed.push(snap)

        let logged = Set(foods.filter { Calendar.current.isDateInToday($0.date) }.map(\.meal))
        let week = WeekStats.compute(foods: foods, workouts: workouts, visits: visits, plan: plan, steps: health.steps)
        let tips = (Coach.cached() ?? Coach.local(week, goal: profile.goal)).tips
        let cfg = profile.reminderConfig(kcalEaten: snap.caloriesIn)
        Task { await Reminders.reschedule(cfg, loggedMeals: logged, tips: tips) }
    }
}
