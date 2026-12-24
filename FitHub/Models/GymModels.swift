import Foundation
import SwiftData

/// Rutina guardada: nombre y lista de ejercicios.
@Model
final class Routine {
    var id: UUID
    var name: String
    var created: Date
    var exercisesData: Data

    init(name: String, exercises: [RoutineExercise], created: Date = .now) {
        self.id = UUID()
        self.name = name
        self.created = created
        self.exercisesData = (try? JSONEncoder().encode(exercises)) ?? Data()
    }

    var exercises: [RoutineExercise] {
        get { (try? JSONDecoder().decode([RoutineExercise].self, from: exercisesData)) ?? [] }
        set { exercisesData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }
}

/// Entrenamiento de fuerza con sus series. `end` vacío = en curso.
@Model
final class GymSession {
    var id: UUID
    var name: String
    var start: Date
    var end: Date?
    var exercisesData: Data

    init(name: String, start: Date = .now, end: Date? = nil, exercises: [SessionExercise]) {
        self.id = UUID()
        self.name = name
        self.start = start
        self.end = end
        self.exercisesData = (try? JSONEncoder().encode(exercises)) ?? Data()
    }

    var exercises: [SessionExercise] {
        get { (try? JSONDecoder().decode([SessionExercise].self, from: exercisesData)) ?? [] }
        set { exercisesData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }
}

@Model
final class WeightEntry {
    var id: UUID
    var date: Date
    var kg: Double

    init(date: Date = .now, kg: Double) {
        self.id = UUID()
        self.date = date
        self.kg = kg
    }
}

enum GymCatalog {
    static let exercises = [
        "Press de banca", "Press inclinado con mancuernas", "Aperturas", "Fondos", "Flexiones",
        "Press militar", "Elevaciones laterales", "Pájaros", "Face pull",
        "Dominadas", "Jalón al pecho", "Remo con barra", "Remo con mancuerna", "Remo en polea", "Peso muerto",
        "Curl con barra", "Curl con mancuernas", "Curl martillo", "Extensión de tríceps en polea", "Press francés",
        "Sentadilla", "Prensa", "Zancadas", "Sentadilla búlgara", "Peso muerto rumano", "Hip thrust",
        "Extensión de cuádriceps", "Curl femoral", "Gemelos", "Abdominales", "Elevación de piernas"
    ]

    /// Rutinas de ejemplo para empezar; después se editan.
    static let templates: [(name: String, exercises: [RoutineExercise])] = [
        ("Empuje", [ex("Press de banca", 4, 8, 120), ex("Press inclinado con mancuernas", 3, 10), ex("Press militar", 3, 10),
                    ex("Elevaciones laterales", 3, 15, 60), ex("Extensión de tríceps en polea", 3, 12, 60)]),
        ("Tirón", [ex("Jalón al pecho", 4, 10), ex("Remo con barra", 3, 8, 120), ex("Remo en polea", 3, 12),
                   ex("Face pull", 3, 15, 60), ex("Curl con mancuernas", 3, 12, 60)]),
        ("Piernas", [ex("Sentadilla", 4, 8, 150), ex("Peso muerto rumano", 3, 10, 120), ex("Prensa", 3, 12, 120),
                     ex("Curl femoral", 3, 12, 60), ex("Gemelos", 4, 15, 60)])
    ]

    private static func ex(_ name: String, _ sets: Int, _ reps: Int, _ rest: Int = 90) -> RoutineExercise {
        RoutineExercise(name: name, sets: sets, reps: reps, rest: rest)
    }
}
