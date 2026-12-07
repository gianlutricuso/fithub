import WidgetKit
import SwiftUI
import AppIntents

/// Ajuste del widget (mantener apretado → Editar widget).
struct FitWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "FitHub"
    static var description = IntentDescription("Pegá el código de la app para ver tus datos.")

    @Parameter(title: "Código de la app")
    var code: String?
}

struct FitEntry: TimelineEntry {
    let date: Date
    let snap: FitSnapshot
    /// Si no es nil, el widget no está recibiendo datos de la app.
    var problem: String? = nil
}

/// De dónde saca los datos el widget: del iPhone si la firma lo permite; si no, de tu cuenta.
enum WidgetData {
    private static let codeKey = "widget.code"
    private static let dataKey = "widget.data"

    static func entry(code typed: String?) async -> FitEntry {
        if let local = SharedStore.read() { return FitEntry(date: .now, snap: .decode(local)) }

        let store = UserDefaults.standard
        let clean = (typed ?? "").lowercased().filter(\.isHexDigit)
        // Se pega una sola vez: los demás widgets usan el código guardado.
        var codes = clean.count == 32 ? [clean] : []
        if let saved = store.string(forKey: codeKey), saved != clean { codes.append(saved) }
        guard !codes.isEmpty else {
            return empty(clean.isEmpty ? "Pegá el código" : "Código incompleto")
        }

        var rejected = 0
        for code in codes {
            guard let url = URL(string: Server.url + "/v1/widget") else { break }
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
            request.setValue("Widget \(code)", forHTTPHeaderField: "Authorization")
            guard let (data, response) = try? await URLSession.shared.data(for: request) else { break }
            switch (response as? HTTPURLResponse)?.statusCode {
            case 200:
                store.set(code, forKey: codeKey)
                store.set(data, forKey: dataKey)
                return FitEntry(date: .now, snap: .decode(data))
            case 404:
                store.set(code, forKey: codeKey)
                return empty("Abrí FitHub")
            case 401:
                rejected += 1
            default:
                break
            }
        }
        if rejected == codes.count {
            store.removeObject(forKey: codeKey)
            store.removeObject(forKey: dataKey)
            return empty("Código vencido")
        }
        if let cached = store.data(forKey: dataKey) { return FitEntry(date: .now, snap: .decode(cached)) }
        return empty("Sin internet")
    }

    private static func empty(_ problem: String) -> FitEntry {
        FitEntry(date: .now, snap: FitSnapshot(), problem: problem)
    }
}

/// Cada 15 minutos, y a medianoche para reiniciar el día.
private func nextRefresh() -> Date {
    let midnight = Calendar.current.startOfDay(for: Date().addingTimeInterval(86400))
    return min(Date().addingTimeInterval(15 * 60), midnight.addingTimeInterval(5))
}

struct FitProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> FitEntry {
        FitEntry(date: .now, snap: .preview)
    }

    func snapshot(for configuration: FitWidgetIntent, in context: Context) async -> FitEntry {
        if context.isPreview { return FitEntry(date: .now, snap: .preview) }
        return await WidgetData.entry(code: configuration.code)
    }

    func timeline(for configuration: FitWidgetIntent, in context: Context) async -> Timeline<FitEntry> {
        let entry = await WidgetData.entry(code: configuration.code)
        return Timeline(entries: [entry], policy: .after(nextRefresh()))
    }
}

/// Para el widget de la cámara, que no muestra datos.
struct PlainProvider: TimelineProvider {
    func placeholder(in context: Context) -> FitEntry { FitEntry(date: .now, snap: .preview) }

    func getSnapshot(in context: Context, completion: @escaping (FitEntry) -> Void) {
        completion(FitEntry(date: .now, snap: .preview))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FitEntry>) -> Void) {
        completion(Timeline(entries: [FitEntry(date: .now, snap: .preview)], policy: .never))
    }
}
