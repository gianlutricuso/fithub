import Foundation
import UIKit
import Security
import MapKit

// MARK: - Formato

enum Fmt {
    static let locale = Locale(identifier: "es_AR")

    static func clock(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
    /// "Hoy", "Ayer", el día de la semana o la fecha corta.
    static func day(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Hoy" }
        if cal.isDateInYesterday(d) { return "Ayer" }
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: .now)).day ?? 99
        let style: Date.FormatStyle = days < 7 ? .dateTime.weekday(.wide) : .dateTime.weekday(.abbreviated).day().month()
        return d.formatted(style.locale(locale)).capitalizedFirst
    }

    static func duration(_ s: TimeInterval) -> String {
        let t = Int(max(s, 0))
        let h = t / 3600, m = (t % 3600) / 60, sec = t % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", m, sec)
    }
    static func km(_ meters: Double) -> String { String(format: "%.2f", meters / 1000) }
    static func pace(_ secPerKm: Double?) -> String {
        guard let p = secPerKm, p.isFinite, p > 0, p < 3600 else { return "--:--" }
        return String(format: "%d:%02d", Int(p) / 60, Int(p) % 60)
    }
    static func kcal(_ v: Double) -> String { "\(Int(v.rounded()))" }
    /// "3h 5m"
    static func short(_ m: Double) -> String {
        let t = Int(m.rounded())
        return t >= 60 ? "\(t / 60)h \(t % 60)m" : "\(t) min"
    }
    static func minutes(_ m: Double) -> String {
        let t = Int(m.rounded())
        return t >= 60 ? "\(t / 60) h \(t % 60) min" : "\(t) min"
    }
}

// MARK: - Keychain (para la API key de Claude)

enum Keychain {
    private static let service = "com.fithub.app"

    static func set(_ value: String, for account: String) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(base as CFDictionary)
        guard !value.isEmpty else { return }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func get(_ account: String) -> String? {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

// MARK: - Imágenes

extension UIImage {
    /// Reduce y comprime a JPEG (también normaliza la orientación).
    func resizedJPEG(maxSide: CGFloat, quality: CGFloat) -> Data? {
        let scale = min(1, maxSide / max(size.width, size.height))
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let img = UIGraphicsImageRenderer(size: newSize, format: format).image { _ in
            self.draw(in: CGRect(origin: .zero, size: newSize))
        }
        return img.jpegData(compressionQuality: quality)
    }
}

// MARK: - Mapas

func mapRect(for coords: [CLLocationCoordinate2D]) -> MKMapRect {
    var rect = MKMapRect.null
    for c in coords {
        let p = MKMapPoint(c)
        rect = rect.union(MKMapRect(x: p.x, y: p.y, width: 0.1, height: 0.1))
    }
    if rect.isNull { return .world }
    return rect.insetBy(dx: -max(rect.width * 0.25, 2000), dy: -max(rect.height * 0.25, 2000))
}
