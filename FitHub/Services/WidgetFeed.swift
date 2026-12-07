import Foundation
import UIKit
import WidgetKit

/// Sube el resumen del día para los widgets que no pueden leerlo del iPhone.
@MainActor
enum WidgetFeed {
    private static var pending: Data?
    private static var sending = false

    static func push(_ snap: FitSnapshot) {
        guard !Demo.active, Keychain.get("widget.code") != nil, Keychain.get("backup.token") != nil else { return }
        var copy = snap
        // Solo importa el día: así no se vuelve a subir si nada cambió.
        copy.updated = Calendar.current.startOfDay(for: snap.updated)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(copy),
              data != UserDefaults.standard.data(forKey: "widget.sent") else { return }
        pending = data
        if !sending { send() }
    }

    private static func send() {
        guard let token = Keychain.get("backup.token"), let url = URL(string: Server.url + "/v1/widget") else { return }
        sending = true
        let app = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        let finish = {
            if task != .invalid { app.endBackgroundTask(task); task = .invalid }
        }
        task = app.beginBackgroundTask(expirationHandler: finish)
        Task {
            while let data = pending {
                pending = nil
                var request = URLRequest(url: url, timeoutInterval: 15)
                request.httpMethod = "PUT"
                request.httpBody = data
                request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
                guard let (_, response) = try? await URLSession.shared.data(for: request),
                      (response as? HTTPURLResponse)?.statusCode == 200 else { break }
                UserDefaults.standard.set(data, forKey: "widget.sent")
                WidgetCenter.shared.reloadAllTimelines()
            }
            sending = false
            finish()
        }
    }
}
