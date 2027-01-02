import SwiftData
import SwiftUI

/// Borra al toque y deja deshacer unos segundos.
@MainActor
enum Trash {
    /// `copies`: lo mismo que se borra, listo para volver a guardarse. `after` corre al borrar y al deshacer.
    static func remove<T: PersistentModel>(_ items: [T], copies: [T], text: String, in context: ModelContext,
                                           after: @escaping @MainActor () -> Void) {
        withAnimation {
            items.forEach { context.delete($0) }
            try? context.save()
        }
        after()
        Router.shared.show(Toast(icon: "refresh", text: text, color: Theme.orange, undo: {
            withAnimation {
                copies.forEach { context.insert($0) }
                try? context.save()
            }
            after()
        }))
    }
}

extension FoodEntry {
    var copy: FoodEntry {
        let c = FoodEntry(date: date, name: name, meal: meal, calories: calories, protein: protein, carbs: carbs, fat: fat,
                          notes: notes, viaClaude: viaClaude, imageData: imageData)
        c.id = id
        return c
    }
}

extension Workout {
    var copy: Workout {
        let c = Workout(kind: kind, startDate: startDate, endDate: endDate, distanceMeters: distanceMeters,
                        movingSeconds: movingSeconds, calories: calories, elevationGain: elevationGain, route: [])
        c.id = id
        c.routeData = routeData
        c.edited = edited
        return c
    }
}

extension GymVisit {
    var copy: GymVisit {
        let c = GymVisit(arrival: arrival, departure: departure, automatic: automatic)
        c.id = id
        c.needsReview = needsReview
        return c
    }
}

extension Routine {
    var copy: Routine {
        let c = Routine(name: name, exercises: exercises, created: created)
        c.id = id
        return c
    }
}

extension GymSession {
    var copy: GymSession {
        let c = GymSession(name: name, start: start, end: end, exercises: exercises)
        c.id = id
        return c
    }
}

extension WeightEntry {
    var copy: WeightEntry {
        let c = WeightEntry(date: date, kg: kg)
        c.id = id
        return c
    }
}

/// Muestra los avisos arriba. Cada hoja que borra cosas necesita el suyo: el de la pantalla principal queda tapado.
struct ToastHost: ViewModifier {
    @ObservedObject private var router = Router.shared

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let t = router.toast {
                    ToastView(toast: t)
                        .padding(.top, 4)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.45, dampingFraction: 0.8), value: router.toast)
    }
}
