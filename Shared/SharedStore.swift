import Foundation
import Security

/// Pasa el resumen del día de la app a los widgets.
/// Primero prueba la carpeta compartida (App Group); si la firma no la dio,
/// usa un elemento del llavero compartido entre la app y su widget.
enum SharedStore {
    private static let key = "fit.snapshot.v2"

    /// Guarda y devuelve cómo les llegan los datos a los widgets.
    @discardableResult
    static func write(_ data: Data) -> Bool {
        AppGroup.defaults?.set(data, forKey: key)
        let keychain = SharedKeychain.save(data) == errSecSuccess
        return AppGroup.id != nil || keychain
    }

    static func read() -> Data? {
        AppGroup.defaults?.data(forKey: key) ?? SharedKeychain.load().data
    }

    /// Texto para la pantalla Cuenta.
    static var status: (ok: Bool, text: String) {
        if AppGroup.id != nil { return (true, "Widgets: conectados con la app.") }
        let code = SharedKeychain.save(read() ?? Data("{}".utf8))
        if code == errSecSuccess {
            return (true, "Widgets: conectados por el llavero. Si no cambian, quitalos y agregalos de nuevo.")
        }
        return (false, "Widgets: sin conexión (código \(code)). Mandá una captura de este mensaje.")
    }

    /// Para el widget: por qué no recibe datos.
    static var problem: String? {
        guard read() == nil else { return nil }
        let code = SharedKeychain.load().status
        return code == errSecItemNotFound ? "Abrí FitHub" : "Sin conexión (\(code))"
    }
}

private enum SharedKeychain {
    private static let service = "com.fithub.widgets"
    private static let account = "snapshot"

    /// Prefijo del equipo con el que se firmó (cambia según quién firme).
    private static let team: String? = {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.fithub.probe",
            kSecAttrAccount as String: "probe",
            kSecReturnAttributes as String: true
        ]
        var out: AnyObject?
        var status = SecItemCopyMatching(query as CFDictionary, &out)
        if status == errSecItemNotFound {
            var add = query
            add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            status = SecItemAdd(add as CFDictionary, &out)
        }
        guard status == errSecSuccess,
              let attributes = out as? [String: Any],
              let group = attributes[kSecAttrAccessGroup as String] as? String,
              let prefix = group.split(separator: ".").first else { return nil }
        return String(prefix)
    }()

    private static var query: [String: Any]? {
        guard let team else { return nil }
        return [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessGroup as String: "\(team).com.fithub.shared"
        ]
    }

    static func save(_ data: Data) -> OSStatus {
        guard let query else { return errSecMissingEntitlement }
        let values: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        let status = SecItemUpdate(query as CFDictionary, values as CFDictionary)
        guard status == errSecItemNotFound else { return status }
        return SecItemAdd(query.merging(values) { $1 } as CFDictionary, nil)
    }

    static func load() -> (data: Data?, status: OSStatus) {
        guard var query else { return (nil, errSecMissingEntitlement) }
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &out)
        return (out as? Data, status)
    }
}
