import Foundation
import WidgetKit

/// Carpeta compartida entre la app y los widgets.
/// Al firmar con una cuenta gratuita, Sideloadly o SideStore le cambian el nombre,
/// así que hay que averiguar cuál quedó realmente.
enum AppGroup {
    private static let base = "group.com.fithub.app"

    /// `nil` si la firma no le dio a la app ningún grupo compartido.
    static let id: String? = {
        var found = [base]
        found += Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] ?? []
        found += provisioned()
        let usable = Set(found).filter {
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil
        }
        // Mismo orden en la app y en el widget, para que los dos elijan el mismo.
        return usable.sorted().first { $0.contains("com.fithub.app") } ?? usable.sorted().first
    }()

    static var defaults: UserDefaults? { id.flatMap { UserDefaults(suiteName: $0) } }

    /// Grupos que figuran en el perfil con el que se firmó.
    private static func provisioned() -> [String] {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8)),
              start.lowerBound < end.upperBound,
              let plist = try? PropertyListSerialization.propertyList(
                from: data.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any]
        else { return [] }
        return entitlements["com.apple.security.application-groups"] as? [String] ?? []
    }
}

extension FitSnapshot {
    static func load() -> FitSnapshot { decode(SharedStore.read()) }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        SharedStore.write(data)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
