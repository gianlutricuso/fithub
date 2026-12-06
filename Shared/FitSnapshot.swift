import Foundation
import WidgetKit

/// Resumen del día que la app escribe y los widgets leen (vía App Group).
struct FitSnapshot: Codable {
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

    static let appGroup = "group.com.fithub.app"
    private static let key = "fit.snapshot.v2"

    var progress: Double { calorieGoal > 0 ? caloriesIn / calorieGoal : 0 }
    var remaining: Double { calorieGoal - caloriesIn }
    var proteinProgress: Double { proteinGoal > 0 ? protein / proteinGoal : 0 }
    var carbsProgress: Double { carbsGoal > 0 ? carbs / carbsGoal : 0 }
    var fatProgress: Double { fatGoal > 0 ? fat / fatGoal : 0 }

    static func load() -> FitSnapshot {
        guard let data = UserDefaults(suiteName: appGroup)?.data(forKey: key),
              let snap = try? JSONDecoder().decode(FitSnapshot.self, from: data)
        else { return FitSnapshot() }
        // Si el dato es de otro día, reiniciamos los contadores diarios y mantenemos las metas.
        if !Calendar.current.isDateInToday(snap.updated) {
            var fresh = FitSnapshot()
            fresh.calorieGoal = snap.calorieGoal
            fresh.proteinGoal = snap.proteinGoal
            fresh.carbsGoal = snap.carbsGoal
            fresh.fatGoal = snap.fatGoal
            fresh.waterGoal = snap.waterGoal
            fresh.gymMinutesWeek = snap.gymMinutesWeek
            return fresh
        }
        return snap
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults(suiteName: FitSnapshot.appGroup)?.set(data, forKey: FitSnapshot.key)
        WidgetCenter.shared.reloadAllTimelines()
    }

    static let preview = FitSnapshot(
        caloriesIn: 1340, calorieGoal: 2460, caloriesOut: 520, steps: 7845,
        distanceKm: 5.4, protein: 96, carbs: 142, fat: 41,
        proteinGoal: 172, carbsGoal: 277, fatGoal: 74, waterMl: 1250, waterGoal: 2750, gymMinutesWeek: 185
    )
}
