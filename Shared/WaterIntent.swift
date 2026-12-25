import ActivityKit
import AppIntents
import Foundation
import WidgetKit

/// Suma agua desde un widget o desde el Centro de control, sin abrir la app.
/// Al ser LiveActivityIntent, iOS lo ejecuta en la app (en segundo plano), que es la que guarda los datos.
struct AddWaterIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Sumar agua"
    static var description = IntentDescription("Suma agua a tu día en FitHub.")

    @Parameter(title: "Mililitros", default: 250) var ml: Int

    init() {}
    init(ml: Int) { self.ml = ml }

    /// Lo define la app al abrirse; en el widget queda vacío.
    @MainActor static var handler: ((Int) async -> Void)?

    @MainActor
    func perform() async throws -> some IntentResult {
        if let handler = Self.handler {
            await handler(ml)
        } else {
            WaterQueue.add(ml)
        }
        return .result()
    }
}

/// Plan B si se ejecuta en el widget: actualiza lo que se ve y lo deja anotado para la app.
enum WaterQueue {
    private static let key = "water.pending"

    static func add(_ ml: Int) {
        guard let shared = AppGroup.defaults else { return }
        shared.set(shared.integer(forKey: key) + ml, forKey: key)
        var snap = FitSnapshot.load()
        snap.waterMl += ml
        snap.save()
    }

    static func take() -> Int {
        guard let shared = AppGroup.defaults else { return 0 }
        let ml = shared.integer(forKey: key)
        if ml > 0 { shared.removeObject(forKey: key) }
        return ml
    }
}
