import Foundation
import UIKit
import SwiftUI
import UserNotifications

/// Recordatorios locales: comidas, agua y Coach IA. (El gimnasio avisa desde GymMonitor.)
enum Reminders {
    static let center = UNUserNotificationCenter.current()
    private static let prefix = "fh."

    static func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func registerCategories() {
        let addWater = UNNotificationAction(identifier: "ADD_WATER", title: "Sumar 250 ml", options: [])
        let photo = UNNotificationAction(identifier: "OPEN_FOOD", title: "Sacar foto", options: [.foreground])
        center.setNotificationCategories([
            UNNotificationCategory(identifier: "WATER", actions: [addWater], intentIdentifiers: []),
            UNNotificationCategory(identifier: "MEAL", actions: [photo], intentIdentifiers: []),
            UNNotificationCategory(identifier: "GYM_END", actions: [
                UNNotificationAction(identifier: "VISIT_OK", title: "Está bien", options: []),
                UNNotificationAction(identifier: "VISIT_EDIT", title: "Corregir", options: [.foreground]),
                UNNotificationAction(identifier: "VISIT_LOG", title: "¿Qué entrenaste?", options: [.foreground])
            ], intentIdentifiers: [])
        ])
    }

    /// Rehace todos los recordatorios pendientes. `loggedMeals`: comidas ya cargadas hoy.
    static func reschedule(_ cfg: ReminderConfig, loggedMeals: Set<String>, tips: [CoachTip]) async {
        let pending = await center.pendingNotificationRequests()
        let ids = pending.map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ids)

        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }

        let cal = Calendar.current
        let now = Date()
        let today = cal.startOfDay(for: now)

        // Comidas: los próximos 7 días (así podemos saltear la de hoy si ya la cargaste).
        if cfg.meals {
            for offset in 0..<7 {
                guard let day = cal.date(byAdding: .day, value: offset, to: today) else { continue }
                for meal in Meal.allCases {
                    let mins = cfg.mealMinutes[meal] ?? meal.defaultMinutes
                    guard let date = cal.date(byAdding: .minute, value: mins, to: day), date > now else { continue }
                    if offset == 0 && cfg.onlyIfMissing && loggedMeals.contains(meal.rawValue) { continue }
                    let body = offset == 0
                        ? "Cuando tengas el plato, sacale una foto y te calculo las calorías. Te quedan \(cfg.kcalLeft) kcal hoy."
                        : "Cuando tengas el plato, sacale una foto y te calculo las calorías."
                    add(id: "\(prefix)meal.\(meal.rawValue).\(offset)",
                        title: "Hora de \(meal.verb)", body: body,
                        action: "food", category: "MEAL",
                        trigger: UNCalendarNotificationTrigger(
                            dateMatching: cal.dateComponents([.year, .month, .day, .hour, .minute], from: date),
                            repeats: false))
                }
            }
        }

        // Agua: todos los días, cada N horas entre las 10 y las 22.
        if cfg.water {
            for hour in stride(from: 10, through: 22, by: max(cfg.waterEvery, 1)) {
                var comps = DateComponents()
                comps.hour = hour
                comps.minute = 0
                add(id: "\(prefix)water.\(hour)",
                    title: "Tomá un vaso de agua",
                    body: "Tu meta de hoy es \(cfg.waterGoal) ml. Tocá Sumar 250 ml para registrarlo.",
                    action: "water", category: "WATER",
                    trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: true))
            }
        }

        // Coach IA: un tip por día a las 10:30 y el resumen los domingos a las 20.
        if cfg.coach {
            let list = tips.isEmpty
                ? [CoachTip(category: "Comida", title: "Cargá tus comidas", body: "Con una foto alcanza.")]
                : tips
            for offset in 0..<7 {
                guard let day = cal.date(byAdding: .day, value: offset, to: today),
                      let date = cal.date(bySettingHour: 10, minute: 30, second: 0, of: day), date > now else { continue }
                let tip = list[offset % list.count]
                add(id: "\(prefix)coach.\(offset)",
                    title: "Coach IA · tip del día", body: "\(tip.title). Tocá para ver cómo.",
                    action: "coach", category: nil,
                    trigger: UNCalendarNotificationTrigger(
                        dateMatching: cal.dateComponents([.year, .month, .day, .hour, .minute], from: date),
                        repeats: false))
            }
            var sunday = DateComponents()
            sunday.weekday = 1
            sunday.hour = 20
            sunday.minute = 0
            add(id: "\(prefix)coach.week", title: "Tu resumen de la semana",
                body: "El Coach IA analizó tu comida y tus entrenamientos. Mirá qué mejorar la semana que viene.",
                action: "coach", category: nil,
                trigger: UNCalendarNotificationTrigger(dateMatching: sunday, repeats: true))
        }
    }

    /// Notificación de prueba (aparece en 2 segundos, también con la app abierta).
    static func test(_ kind: String, cfg: ReminderConfig, tip: CoachTip?) {
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        switch kind {
        case "meal":
            let meal = nextMeal(cfg)
            add(id: "test.meal", title: "Hora de \(meal.verb)",
                body: "Cuando tengas el plato, sacale una foto y te calculo las calorías. Te quedan \(cfg.kcalLeft) kcal hoy.",
                action: "food", category: "MEAL", trigger: trigger)
        case "water":
            add(id: "test.water", title: "Tomá un vaso de agua",
                body: "Vas \(cfg.waterMl) de \(cfg.waterGoal) ml. Tocá Sumar 250 ml para registrarlo.",
                action: "water", category: "WATER", trigger: trigger)
        case "coach":
            add(id: "test.coach", title: "Coach IA · tip del día",
                body: "\(tip?.title ?? "Registrá todo lo que comés"). Tocá para ver cómo.",
                action: "coach", category: nil, trigger: trigger)
        default:
            add(id: "test.gym", title: "Llegaste al gimnasio",
                body: "Empecé a contar tu tiempo. Buen entreno.", action: "gym", category: nil, trigger: trigger)
        }
    }

    static func nextMeal(_ cfg: ReminderConfig) -> Meal {
        let c = Calendar.current.dateComponents([.hour, .minute], from: .now)
        let now = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        return Meal.allCases.first { (cfg.mealMinutes[$0] ?? $0.defaultMinutes) > now } ?? .breakfast
    }

    static func add(id: String, title: String, body: String, action: String,
                    category: String?, trigger: UNNotificationTrigger) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        content.userInfo = ["action": action]
        if let category { content.categoryIdentifier = category }
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}

// MARK: - Navegación desde notificaciones, widgets y links

final class Router: ObservableObject {
    static let shared = Router()

    enum Tab: Int, CaseIterable {
        case today, train, food, gym, account
        var title: String { ["Hoy", "Entrenar", "Comida", "Gimnasio", "Cuenta"][rawValue] }
        var icon: String {
            ["today", "run", "food", "dumbbell", "user"][rawValue]
        }
    }

    @Published var tab: Tab = .today
    @Published var showAddFood = false
    /// Día al que se suma la comida; vacío = hoy.
    @Published var foodDay: Date?
    @Published var showCoach = false
    /// Pantallas que abren los widgets.
    @Published var openScanner = false
    @Published var openWeight = false
    /// Visita para corregir y visita a la que querés cargarle el entrenamiento (desde la notificación).
    @Published var editVisit: UUID?
    @Published var logVisit: UUID?
    @Published var toast: Toast?

    func handle(_ action: String) {
        switch action {
        case "food", "add", "camera":
            tab = .today
            showAddFood = true
        case "water":
            Profile.shared.addWater(250)
            tab = .today
            show(Toast(icon: "drop", text: "Sumaste 250 ml de agua", color: Theme.blue))
        case "coach":
            tab = .today
            showCoach = true
        case "gym":
            tab = .gym
        case "scan":
            tab = .today
            openScanner = true
            showAddFood = true
        case "weight":
            tab = .account
            openWeight = true
        case "train":
            tab = .train
        case "today":
            tab = .today
        default:
            break
        }
    }

    func show(_ t: Toast) {
        toast = t
        UIAccessibility.post(notification: .announcement, argument: t.undo == nil ? t.text : "\(t.text). Podés deshacer.")
        // Con VoiceOver hace falta más tiempo para llegar al botón.
        let seconds = t.undo == nil ? 2.6 : UIAccessibility.isVoiceOverRunning ? 20 : 6
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            if self?.toast == t { self?.toast = nil }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Reminders.registerCategories()
        ActivityDetector.registerBackground()
        ActivityDetector.scheduleBackground()
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let action = response.notification.request.content.userInfo["action"] as? String ?? ""
        let visit = (response.notification.request.content.userInfo["visit"] as? String).flatMap { UUID(uuidString: $0) }
        let id = response.actionIdentifier
        DispatchQueue.main.async {
            if id == "ADD_WATER" {
                Profile.shared.addWater(250)
            } else if id == "VISIT_OK" {
                if let visit { GymMonitor.shared.confirm(visit) }
            } else if id == UNNotificationDismissActionIdentifier {
                return
            } else if let visit {
                Router.shared.tab = .gym
                if id == "VISIT_LOG" { Router.shared.logVisit = visit } else { Router.shared.editVisit = visit }
            } else {
                Router.shared.handle(action)
            }
        }
        completionHandler()
    }
}
