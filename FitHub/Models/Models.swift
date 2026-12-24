import Foundation
import SwiftData
import CoreLocation
import HealthKit

// MARK: - Tipo de actividad

enum ActivityKind: String, Codable, CaseIterable, Identifiable {
    case walk, run, bike
    var id: String { rawValue }

    var title: String {
        switch self {
        case .walk: return "Caminata"
        case .run: return "Carrera"
        case .bike: return "Bici"
        }
    }
    var icon: String {
        switch self {
        case .walk: return "walk"
        case .run: return "run"
        case .bike: return "bike"
        }
    }
    var activityType: CLActivityType {
        self == .bike ? .otherNavigation : .fitness
    }
    var hkType: HKWorkoutActivityType {
        switch self {
        case .walk: return .walking
        case .run: return .running
        case .bike: return .cycling
        }
    }
    /// MET aproximado según velocidad (km/h), basado en el Compendio de Actividades Físicas.
    func met(speedKmh v: Double) -> Double {
        switch self {
        case .walk: return v < 4 ? 2.8 : (v < 5.5 ? 3.5 : 4.3)
        case .run:  return max(v * 1.0, 6.0)
        case .bike: return v < 16 ? 6.8 : (v < 20 ? 8.0 : 10.0)
        }
    }
}

struct RoutePoint: Codable {
    var lat: Double
    var lon: Double
    var alt: Double
    var t: Double
}

// MARK: - SwiftData

@Model
final class Workout {
    var id: UUID
    var kindRaw: String
    var startDate: Date
    var endDate: Date
    var distanceMeters: Double
    var movingSeconds: Double
    var calories: Double
    var elevationGain: Double
    @Attribute(.externalStorage) var routeData: Data
    /// La distancia la corregiste a mano.
    var edited: Bool = false

    init(kind: ActivityKind, startDate: Date, endDate: Date, distanceMeters: Double,
         movingSeconds: Double, calories: Double, elevationGain: Double, route: [RoutePoint]) {
        self.id = UUID()
        self.kindRaw = kind.rawValue
        self.startDate = startDate
        self.endDate = endDate
        self.distanceMeters = distanceMeters
        self.movingSeconds = movingSeconds
        self.calories = calories
        self.elevationGain = elevationGain
        self.routeData = (try? JSONEncoder().encode(route)) ?? Data()
    }

    var kind: ActivityKind { ActivityKind(rawValue: kindRaw) ?? .walk }
    var route: [RoutePoint] { (try? JSONDecoder().decode([RoutePoint].self, from: routeData)) ?? [] }
    var coordinates: [CLLocationCoordinate2D] {
        route.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
    }
    /// El iPhone no mide distancia en bici: sin GPS ni corrección, es una estimación.
    var estimatedDistance: Bool { kind == .bike && !edited && coordinates.isEmpty }
    var paceSecPerKm: Double? {
        distanceMeters > 50 ? movingSeconds / (distanceMeters / 1000) : nil
    }
    var speedKmh: Double {
        movingSeconds > 0 ? distanceMeters / movingSeconds * 3.6 : 0
    }
}

@Model
final class GymVisit {
    var id: UUID
    var arrival: Date
    var departure: Date?
    var automatic: Bool
    /// La app cerró la visita sola porque no detectó la salida: conviene revisar la hora.
    var needsReview: Bool = false

    init(arrival: Date, departure: Date? = nil, automatic: Bool) {
        self.id = UUID()
        self.arrival = arrival
        self.departure = departure
        self.automatic = automatic
    }

    var minutes: Double { max((departure ?? .now).timeIntervalSince(arrival) / 60, 0) }
    /// Estimación: entrenamiento de fuerza/mixto ≈ 4 MET.
    func kcal(weight: Double) -> Double { minutes / 60 * 4.0 * weight }
}

@Model
final class FoodEntry {
    var id: UUID
    var date: Date
    var name: String
    var meal: String
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    var notes: String
    var viaClaude: Bool
    @Attribute(.externalStorage) var imageData: Data?

    init(date: Date = .now, name: String, meal: String, calories: Double, protein: Double,
         carbs: Double, fat: Double, notes: String, viaClaude: Bool, imageData: Data?) {
        self.id = UUID()
        self.date = date
        self.name = name
        self.meal = meal
        self.calories = calories
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.notes = notes
        self.viaClaude = viaClaude
        self.imageData = imageData
    }
}

// MARK: - Estadísticas del día (compartidas por Hoy y los widgets)

enum Stats {
    static func snapshot(foods: [FoodEntry], workouts: [Workout], visits: [GymVisit],
                         goal: Double, weight: Double, steps: Int, healthActive: Double) -> FitSnapshot {
        let cal = Calendar.current
        let todayFoods = foods.filter { cal.isDateInToday($0.date) }
        let todayWorkouts = workouts.filter { cal.isDateInToday($0.startDate) }
        let todayVisits = visits.filter { cal.isDateInToday($0.arrival) }
        let weekStart = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? cal.startOfDay(for: .now)
        let weekMinutes = visits.filter { $0.arrival >= weekStart }.reduce(0.0) { $0 + $1.minutes }

        let appBurn = todayWorkouts.reduce(0.0) { $0 + $1.calories }
            + todayVisits.reduce(0.0) { $0 + $1.kcal(weight: weight) }

        var s = FitSnapshot()
        s.caloriesIn = todayFoods.reduce(0.0) { $0 + $1.calories }
        s.protein = todayFoods.reduce(0.0) { $0 + $1.protein }
        s.carbs = todayFoods.reduce(0.0) { $0 + $1.carbs }
        s.fat = todayFoods.reduce(0.0) { $0 + $1.fat }
        s.calorieGoal = goal
        // Apple Salud ya incluye lo que guardamos de nuestros entrenos: tomamos el mayor para no duplicar.
        s.caloriesOut = max(healthActive, appBurn)
        s.steps = steps
        s.distanceKm = todayWorkouts.reduce(0.0) { $0 + $1.distanceMeters } / 1000
        s.gymMinutesWeek = Int(weekMinutes)
        s.updated = .now
        return s
    }
}
