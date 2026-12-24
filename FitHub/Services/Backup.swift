import Foundation
import SwiftData
import CoreLocation
import CommonCrypto
import CryptoKit
import UIKit

// MARK: - Lo que se guarda en la nube
// No incluye las fotos de comida (ocupan mucho) ni la clave de la API de Claude.

private struct BackupFile: Codable {
    var settings: BackupSettings
    var workouts: [BackupWorkout]
    var visits: [BackupVisit]
    var foods: [BackupFood]
    var saved: [SavedMeal]? // opcional: los respaldos viejos no la tienen
    var routines: [BackupRoutine]?
    var sessions: [BackupSession]?
    var weights: [BackupWeight]?
}

private struct BackupRoutine: Codable {
    var id: UUID, name: String, created: Date, exercises: Data
}

private struct BackupSession: Codable {
    var id: UUID, name: String, start: Date, end: Date, exercises: Data
}

private struct BackupWeight: Codable {
    var id: UUID, date: Date, kg: Double
}

private struct BackupSettings: Codable {
    var name: String, isMale: Bool, age: Int, height: Int, weight: Double
    var activity: Int, goal: String
    var manual: Bool, customKcal: Double, customProtein: Double, customCarbs: Double, customFat: Double
    var model: String
    var waterMl: Int, waterDay: Date
    var remindMeals: Bool, mealMinutes: [String: Int], onlyIfMissing: Bool
    var remindWater: Bool, waterEvery: Int, remindCoach: Bool, remindGym: Bool
    var gymName: String, gymLat: Double?, gymLon: Double?, gymRadius: Double
    var gymGoal: Int?, kmGoal: Int?
}

private struct BackupWorkout: Codable {
    var id: UUID, kind: String, start: Date, end: Date
    var meters: Double, seconds: Double, calories: Double, elevation: Double
    var route: Data
    var edited: Bool?
}

private struct BackupVisit: Codable {
    var id: UUID, arrival: Date, departure: Date, automatic: Bool
}

private struct BackupFood: Codable {
    var id: UUID, date: Date, name: String, meal: String
    var calories: Double, protein: Double, carbs: Double, fat: Double
    var notes: String, viaClaude: Bool
}

struct BackupError: LocalizedError {
    let message: String
    var status = 0
    var errorDescription: String? { message }
}

// MARK: - Cuenta y respaldo

@MainActor
final class Backup: ObservableObject {
    static let shared = Backup()

    static let server = Server.url

    static var enabled: Bool { !server.isEmpty || Demo.active }

    @Published private(set) var email: String?
    @Published private(set) var lastBackup: Date?
    @Published private(set) var busy = false
    @Published var message: String?

    private let d = UserDefaults.standard
    private var token: String?

    private init() {
        token = Keychain.get("backup.token")
        email = token == nil ? nil : Keychain.get("backup.email")
        lastBackup = d.object(forKey: "backup.date") as? Date
    }

    // MARK: Cuenta

    func signIn(email: String, password: String, create: Bool, context: ModelContext) async {
        let mail = email.trimmingCharacters(in: .whitespaces).lowercased()
        guard mail.contains("@"), password.count >= 8 else {
            message = "Escribí un email y una contraseña de 8 caracteres o más."
            return
        }
        await run {
            let key = await Self.key(email: mail, password: password)
            let reply = try await self.request("POST", create ? "/v1/register" : "/v1/login",
                                               body: JSONEncoder().encode(["email": mail, "key": key]))
            guard let token = try JSONDecoder().decode([String: String].self, from: reply)["token"] else {
                throw BackupError(message: "Respuesta inesperada del servidor.")
            }
            self.token = token
            self.email = mail
            Keychain.set(token, for: "backup.token")
            Keychain.set(mail, for: "backup.email")
            self.forgetSync()
            try await self.sync(context: context)
        }
    }

    func signOut() async {
        _ = try? await request("POST", "/v1/logout")
        closeSession()
        message = nil
    }

    func deleteAccount(password: String, context: ModelContext) async {
        guard let mail = email else { return }
        await run {
            let key = await Self.key(email: mail, password: password)
            _ = try await self.request("DELETE", "/v1/account",
                                       body: JSONEncoder().encode(["email": mail, "key": key]))
            self.closeSession()
            self.message = "Cuenta borrada. Los datos siguen en este iPhone."
        }
    }

    /// Vincula el código que muestra el widget para que pueda leer el resumen del día.
    func linkWidget(_ typed: String, context: ModelContext) async -> Bool {
        let code = typed.uppercased().filter { $0.isLetter || $0.isNumber }
        guard code.count == 10 else {
            message = "El código del widget tiene 10 letras y números."
            return false
        }
        var linked = false
        await run {
            _ = try await self.request("POST", "/v1/widget/link", body: JSONEncoder().encode(["code": code]))
            linked = true
        }
        guard linked else { return false }
        Keychain.set(code, for: "widget.code")
        d.removeObject(forKey: "widget.sent")
        WidgetBridge.refresh(context: context)
        return true
    }

    private func closeSession() {
        token = nil
        email = nil
        Keychain.set("", for: "backup.token")
        Keychain.set("", for: "backup.email")
        Keychain.set("", for: "widget.code")
        d.removeObject(forKey: "widget.sent")
        forgetSync()
    }

    private func forgetSync() {
        for k in ["backup.version", "backup.hash", "backup.date"] { d.removeObject(forKey: k) }
        lastBackup = nil
    }

    // MARK: Respaldo

    func backUpNow(context: ModelContext) async {
        await run { try await self.sync(context: context) }
    }

    /// Al salir o volver a la app: solo sube si algo cambió.
    func automatic(context: ModelContext) {
        guard token != nil, !busy, !Demo.active, !Self.server.isEmpty else { return }
        let app = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        let finish = {
            if task != .invalid { app.endBackgroundTask(task); task = .invalid }
        }
        task = app.beginBackgroundTask(expirationHandler: finish)
        Task {
            await backUpNow(context: context)
            finish()
        }
    }

    private func run(_ work: @escaping () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        message = nil
        defer { busy = false }
        do {
            try await work()
        } catch let error as BackupError {
            if error.status == 401 && token != nil && error.message.contains("sesión") { closeSession() }
            message = error.message
        } catch {
            message = "No se pudo conectar. Revisá tu internet."
        }
    }

    /// Si la nube tiene algo que este iPhone todavía no vio, primero lo trae; después sube.
    /// Así una instalación nueva (vacía) nunca pisa tu respaldo.
    private func sync(context: ModelContext) async throws {
        struct Info: Decodable { let version: Int; let parts: Int }
        let info = try JSONDecoder().decode(Info.self, from: await request("GET", "/v1/backup"))
        let seen = d.integer(forKey: "backup.version")

        if info.version > 0 && info.version != seen {
            var packed = Data()
            for part in 0..<info.parts {
                packed += try await request("GET", "/v1/backup/\(info.version)/\(part)")
            }
            let raw = try (packed as NSData).decompressed(using: .lzfse) as Data
            let file = try JSONDecoder().decode(BackupFile.self, from: raw)
            // Los ajustes se toman de la nube solo la primera vez en esta instalación.
            try merge(file, context: context, settings: seen == 0)
            d.set(info.version, forKey: "backup.version")
        }

        let raw = try snapshot(context: context)
        let hash = SHA256.hash(data: raw).map { String(format: "%02x", $0) }.joined()
        if info.version > 0 && hash == d.string(forKey: "backup.hash") {
            saved()
            return
        }
        let packed = try (raw as NSData).compressed(using: .lzfse) as Data
        struct Saved: Decodable { let version: Int }
        let reply = try await request("PUT", "/v1/backup?base=\(info.version)", body: packed)
        d.set(try JSONDecoder().decode(Saved.self, from: reply).version, forKey: "backup.version")
        d.set(hash, forKey: "backup.hash")
        saved()
    }

    private func saved() {
        lastBackup = .now
        d.set(lastBackup, forKey: "backup.date")
    }

    private func snapshot(context: ModelContext) throws -> Data {
        let p = Profile.shared
        let gym = GymMonitor.shared
        let settings = BackupSettings(
            name: p.name, isMale: p.isMale, age: p.age, height: p.height, weight: p.weight,
            activity: p.activity.rawValue, goal: p.goal.rawValue,
            manual: p.manual, customKcal: p.customKcal, customProtein: p.customProtein,
            customCarbs: p.customCarbs, customFat: p.customFat,
            model: p.model, waterMl: p.waterMl, waterDay: p.waterDay,
            remindMeals: p.remindMeals, mealMinutes: p.mealMinutes, onlyIfMissing: p.onlyIfMissing,
            remindWater: p.remindWater, waterEvery: p.waterEvery, remindCoach: p.remindCoach, remindGym: p.remindGym,
            gymName: gym.gymName, gymLat: gym.gymCoordinate?.latitude, gymLon: gym.gymCoordinate?.longitude,
            gymRadius: gym.radius, gymGoal: p.gymGoal, kmGoal: p.kmGoal)

        // Si la base de datos falla, no subimos nada (mejor que subir un respaldo vacío).
        let workouts = try context.fetch(FetchDescriptor<Workout>()).map {
            BackupWorkout(id: $0.id, kind: $0.kindRaw, start: $0.startDate, end: $0.endDate,
                          meters: $0.distanceMeters, seconds: $0.movingSeconds, calories: $0.calories,
                          elevation: $0.elevationGain, route: $0.routeData, edited: $0.edited ? true : nil)
        }
        let visits = try context.fetch(FetchDescriptor<GymVisit>()).compactMap { v -> BackupVisit? in
            guard let out = v.departure else { return nil } // la visita en curso se sube al terminar
            return BackupVisit(id: v.id, arrival: v.arrival, departure: out, automatic: v.automatic)
        }
        let foods = try context.fetch(FetchDescriptor<FoodEntry>()).map {
            BackupFood(id: $0.id, date: $0.date, name: $0.name, meal: $0.meal, calories: $0.calories,
                       protein: $0.protein, carbs: $0.carbs, fat: $0.fat, notes: $0.notes, viaClaude: $0.viaClaude)
        }

        let routines = try context.fetch(FetchDescriptor<Routine>()).map {
            BackupRoutine(id: $0.id, name: $0.name, created: $0.created, exercises: $0.exercisesData)
        }
        let sessions = try context.fetch(FetchDescriptor<GymSession>()).compactMap { s -> BackupSession? in
            guard let end = s.end else { return nil }
            return BackupSession(id: s.id, name: s.name, start: s.start, end: end, exercises: s.exercisesData)
        }
        let weights = try context.fetch(FetchDescriptor<WeightEntry>()).map {
            BackupWeight(id: $0.id, date: $0.date, kg: $0.kg)
        }

        let file = BackupFile(settings: settings,
                              workouts: workouts.sorted { $0.id.uuidString < $1.id.uuidString },
                              visits: visits.sorted { $0.id.uuidString < $1.id.uuidString },
                              foods: foods.sorted { $0.id.uuidString < $1.id.uuidString },
                              saved: SavedMeals.shared.all.sorted { $0.id.uuidString < $1.id.uuidString },
                              routines: routines.sorted { $0.id.uuidString < $1.id.uuidString },
                              sessions: sessions.sorted { $0.id.uuidString < $1.id.uuidString },
                              weights: weights.sorted { $0.id.uuidString < $1.id.uuidString })
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(file)
    }

    /// Agrega lo que falta sin borrar ni duplicar nada de lo que ya está en el iPhone.
    private func merge(_ file: BackupFile, context: ModelContext, settings: Bool) throws {
        let haveWorkouts = Set(try context.fetch(FetchDescriptor<Workout>()).map(\.id))
        for w in file.workouts where !haveWorkouts.contains(w.id) {
            let new = Workout(kind: ActivityKind(rawValue: w.kind) ?? .walk, startDate: w.start, endDate: w.end,
                              distanceMeters: w.meters, movingSeconds: w.seconds, calories: w.calories,
                              elevationGain: w.elevation, route: [])
            new.id = w.id
            new.routeData = w.route
            new.edited = w.edited ?? false
            context.insert(new)
        }
        let haveVisits = Set(try context.fetch(FetchDescriptor<GymVisit>()).map(\.id))
        for v in file.visits where !haveVisits.contains(v.id) {
            let new = GymVisit(arrival: v.arrival, departure: v.departure, automatic: v.automatic)
            new.id = v.id
            context.insert(new)
        }
        let haveFoods = Set(try context.fetch(FetchDescriptor<FoodEntry>()).map(\.id))
        for f in file.foods where !haveFoods.contains(f.id) {
            let new = FoodEntry(date: f.date, name: f.name, meal: f.meal, calories: f.calories, protein: f.protein,
                                carbs: f.carbs, fat: f.fat, notes: f.notes, viaClaude: f.viaClaude, imageData: nil)
            new.id = f.id
            context.insert(new)
        }
        let haveRoutines = Set(try context.fetch(FetchDescriptor<Routine>()).map(\.id))
        for r in file.routines ?? [] where !haveRoutines.contains(r.id) {
            let new = Routine(name: r.name, exercises: [], created: r.created)
            new.id = r.id
            new.exercisesData = r.exercises
            context.insert(new)
        }
        let haveSessions = Set(try context.fetch(FetchDescriptor<GymSession>()).map(\.id))
        for s in file.sessions ?? [] where !haveSessions.contains(s.id) {
            let new = GymSession(name: s.name, start: s.start, end: s.end, exercises: [])
            new.id = s.id
            new.exercisesData = s.exercises
            context.insert(new)
        }
        let haveWeights = Set(try context.fetch(FetchDescriptor<WeightEntry>()).map(\.id))
        for w in file.weights ?? [] where !haveWeights.contains(w.id) {
            let new = WeightEntry(date: w.date, kg: w.kg)
            new.id = w.id
            context.insert(new)
        }
        try context.save()
        SavedMeals.shared.merge(file.saved ?? [])

        if settings {
            let s = file.settings
            let p = Profile.shared
            p.name = s.name; p.isMale = s.isMale; p.age = s.age; p.height = s.height; p.weight = s.weight
            p.activity = ActivityLevel(rawValue: s.activity) ?? p.activity
            p.goal = FitGoal(rawValue: s.goal) ?? p.goal
            p.manual = s.manual; p.customKcal = s.customKcal; p.customProtein = s.customProtein
            p.customCarbs = s.customCarbs; p.customFat = s.customFat
            p.model = s.model
            p.remindMeals = s.remindMeals; p.mealMinutes = s.mealMinutes; p.onlyIfMissing = s.onlyIfMissing
            p.remindWater = s.remindWater; p.waterEvery = s.waterEvery
            p.remindCoach = s.remindCoach; p.remindGym = s.remindGym
            p.gymGoal = s.gymGoal ?? p.gymGoal; p.kmGoal = s.kmGoal ?? p.kmGoal
            p.restoreWater(s.waterMl, day: s.waterDay)
            var coordinate: CLLocationCoordinate2D?
            if let lat = s.gymLat, let lon = s.gymLon { coordinate = CLLocationCoordinate2D(latitude: lat, longitude: lon) }
            GymMonitor.shared.restore(name: s.gymName, coordinate: coordinate, radius: s.gymRadius)
        }
        GymMonitor.shared.refreshOpenVisit()
        WidgetBridge.refresh(context: context)
    }

    // MARK: Red

    private func request(_ method: String, _ path: String, body: Data? = nil) async throws -> Data {
        guard !Self.server.isEmpty, let url = URL(string: Self.server + path) else {
            throw BackupError(message: "El servidor todavía no está configurado.")
        }
        var r = URLRequest(url: url, timeoutInterval: 30)
        r.httpMethod = method
        r.httpBody = body
        if let token { r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await URLSession.shared.data(for: r)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            let text = (try? JSONDecoder().decode([String: String].self, from: data))?["error"]
            throw BackupError(message: text ?? "El servidor respondió \(status).", status: status)
        }
        return data
    }

    /// La contraseña no sale del iPhone: se envía una clave derivada de ella.
    private static func key(email: String, password: String) async -> String {
        await Task.detached(priority: .userInitiated) {
            let salt = Array("fithub:\(email)".utf8)
            var out = [UInt8](repeating: 0, count: 32)
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), password, password.utf8.count,
                                 salt, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                                 210_000, &out, out.count)
            return out.map { String(format: "%02x", $0) }.joined()
        }.value
    }
}
