import WidgetKit
import SwiftUI
import Security

struct FitEntry: TimelineEntry {
    var date: Date
    var snap: FitSnapshot
    /// Código que hay que escribir en la app para vincular este widget.
    var pairing: String? = nil
    /// Si no es nil, el widget no está recibiendo datos de la app.
    var problem: String? = nil
}

/// De dónde saca los datos el widget: del iPhone si la firma lo permite; si no, de tu cuenta.
enum WidgetData {
    private static let dataKey = "widget.data"

    static func entry() async -> FitEntry {
        if let local = SharedStore.read() { return FitEntry(date: .now, snap: .decode(local)) }

        let store = UserDefaults.standard
        let code = self.code
        if let url = URL(string: Server.url + "/v1/widget") {
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
            request.setValue("Widget \(code)", forHTTPHeaderField: "Authorization")
            if let (data, response) = try? await URLSession.shared.data(for: request) {
                switch (response as? HTTPURLResponse)?.statusCode {
                case 200:
                    store.set(data, forKey: dataKey)
                    return FitEntry(date: .now, snap: .decode(data))
                case 401:
                    // Todavía no se vinculó (o se cerró la sesión).
                    store.removeObject(forKey: dataKey)
                    return FitEntry(date: .now, snap: FitSnapshot(), pairing: pretty(code))
                case 404:
                    return FitEntry(date: .now, snap: FitSnapshot(), problem: "Abrí FitHub")
                default:
                    break
                }
            }
        }
        if let cached = store.data(forKey: dataKey) { return FitEntry(date: .now, snap: .decode(cached)) }
        return FitEntry(date: .now, snap: FitSnapshot(), problem: "Sin internet")
    }

    private static func pretty(_ code: String) -> String {
        "\(code.prefix(5))-\(code.suffix(5))"
    }

    /// Código propio del widget: se crea una vez y lo comparten todos los widgets de FitHub.
    private static var code: String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.fithub.widgets",
            kSecAttrAccount as String: "pairing"
        ]
        func saved() -> String? {
            var read = query
            read[kSecReturnData as String] = true
            var out: AnyObject?
            guard SecItemCopyMatching(read as CFDictionary, &out) == errSecSuccess,
                  let data = out as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        }
        if let code = saved() ?? UserDefaults.standard.string(forKey: "widget.pairing") { return code }

        let letters = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789") // sin las que se confunden
        let new = String((0..<10).map { _ in letters.randomElement()! })
        var add = query
        add[kSecValueData as String] = Data(new.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(add as CFDictionary, nil)
        if status == errSecSuccess { return new }
        if let other = saved() { return other } // otro widget lo creó al mismo tiempo
        UserDefaults.standard.set(new, forKey: "widget.pairing")
        return new
    }
}

/// Cada 15 minutos (5 si falta vincular), y a medianoche para reiniciar el día.
private func nextRefresh(_ entry: FitEntry) -> Date {
    let midnight = Calendar.current.startOfDay(for: Date().addingTimeInterval(86400))
    let wait: TimeInterval = entry.pairing == nil && entry.problem == nil ? 15 * 60 : 5 * 60
    return min(Date().addingTimeInterval(wait), midnight.addingTimeInterval(5))
}

struct FitProvider: TimelineProvider {
    func placeholder(in context: Context) -> FitEntry {
        FitEntry(date: .now, snap: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (FitEntry) -> Void) {
        if context.isPreview { return completion(FitEntry(date: .now, snap: .preview)) }
        Task { completion(await WidgetData.entry()) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FitEntry>) -> Void) {
        Task {
            let entry = await WidgetData.entry()
            // La de medianoche ya va lista: el día arranca en cero aunque iOS no despierte al widget a tiempo.
            let midnight = Calendar.current.startOfDay(for: Date().addingTimeInterval(86400))
            var tomorrow = entry
            tomorrow.date = midnight
            tomorrow.snap = entry.snap.rolled(to: midnight)
            completion(Timeline(entries: [entry, tomorrow], policy: .after(nextRefresh(entry))))
        }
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

/// Lo que se ve mientras falta vincular el widget.
struct PairingView: View {
    @Environment(\.widgetFamily) private var family
    let code: String

    var body: some View {
        switch family {
        case .accessoryInline:
            Text(verbatim: "FitHub \(code)")
        case .accessoryCircular:
            Text(verbatim: code.replacingOccurrences(of: "-", with: "\n"))
                .font(.system(size: 11, weight: .bold).monospaced())
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Text("Código FitHub").font(.caption)
                Text(verbatim: code).font(.system(size: 17, weight: .bold).monospaced())
            }
        default:
            VStack(spacing: 6) {
                Text("Escribí en la app").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                Text(verbatim: code)
                    .font(.system(size: 22, weight: .heavy).monospaced())
                    .foregroundStyle(Theme.green)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text("Cuenta → Respaldo en la nube")
                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
                    .multilineTextAlignment(.center)
            }
        }
    }
}
