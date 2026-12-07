import Foundation

/// Comida guardada para sumarla de nuevo con un toque, siempre con los mismos números.
struct SavedMeal: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    var used: Date = .now
}

final class SavedMeals: ObservableObject {
    static let shared = SavedMeals()

    private static let key = "meals.saved"

    /// La usada más recientemente va primero.
    @Published private(set) var all: [SavedMeal] = []

    private init() {
        if Demo.active {
            all = [
                SavedMeal(name: "Rapiditas con jamón, queso y huevo", calories: 500, protein: 29, carbs: 34, fat: 27),
                SavedMeal(name: "Avena con banana y miel", calories: 380, protein: 12, carbs: 66, fat: 8)
            ]
        } else if let data = UserDefaults.standard.data(forKey: Self.key),
                  let saved = try? JSONDecoder().decode([SavedMeal].self, from: data) {
            all = saved
        }
    }

    /// Si ya había una con el mismo nombre, se actualiza.
    func keep(name: String, calories: Double, protein: Double, carbs: Double, fat: Double) {
        let id = all.first { same($0.name, name) }?.id ?? UUID()
        all.removeAll { $0.id == id }
        all.insert(SavedMeal(id: id, name: name, calories: calories, protein: protein, carbs: carbs, fat: fat), at: 0)
        persist()
    }

    func contains(_ name: String) -> Bool { all.contains { same($0.name, name) } }

    func markUsed(_ meal: SavedMeal) {
        guard let i = all.firstIndex(where: { $0.id == meal.id }) else { return }
        var m = all.remove(at: i)
        m.used = .now
        all.insert(m, at: 0)
        persist()
    }

    func remove(_ meal: SavedMeal) {
        all.removeAll { $0.id == meal.id }
        persist()
    }

    /// Para el respaldo: agrega las que faltan sin pisar las de este iPhone.
    func merge(_ others: [SavedMeal]) {
        let new = others.filter { o in !all.contains { $0.id == o.id || same($0.name, o.name) } }
        guard !new.isEmpty else { return }
        all = (all + new).sorted { $0.used > $1.used }
        persist()
    }

    private func same(_ a: String, _ b: String) -> Bool {
        a.trimmingCharacters(in: .whitespaces).localizedCaseInsensitiveCompare(b.trimmingCharacters(in: .whitespaces)) == .orderedSame
    }

    private func persist() {
        guard !Demo.active, let data = try? JSONEncoder().encode(all) else { return }
        UserDefaults.standard.set(data, forKey: Self.key)
    }
}
