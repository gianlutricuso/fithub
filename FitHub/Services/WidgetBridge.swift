import Foundation
import SwiftData

/// Recalcula el resumen del día y se lo pasa a los widgets.
enum WidgetBridge {
    @MainActor
    static func refresh(context: ModelContext) {
        let d = UserDefaults.standard
        let goal = (d.object(forKey: "calorieGoal") as? Double) ?? 2200
        let weight = (d.object(forKey: "weightKg") as? Double) ?? 75

        let foods = (try? context.fetch(FetchDescriptor<FoodEntry>())) ?? []
        let workouts = (try? context.fetch(FetchDescriptor<Workout>())) ?? []
        let visits = (try? context.fetch(FetchDescriptor<GymVisit>())) ?? []

        let health = HealthService.shared
        Stats.snapshot(foods: foods, workouts: workouts, visits: visits, goal: goal, weight: weight,
                       steps: health.steps, healthActive: health.activeCalories).save()
    }
}
