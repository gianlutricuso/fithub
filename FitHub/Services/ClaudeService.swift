import Foundation
import UIKit

struct FoodAnalysis: Decodable {
    struct Item: Decodable {
        var name: String
        var grams: Double?
        var calories: Double?
    }
    var name: String?
    var items: [Item]?
    var calories: Double?
    var protein_g: Double?
    var carbs_g: Double?
    var fat_g: Double?
    var confidence: String?
    var notes: String?
}

enum ClaudeError: LocalizedError {
    case noKey
    case badResponse
    case parse
    case api(Int, String)

    var errorDescription: String? {
        switch self {
        case .noKey: return "Falta la API key de Claude. Cargala en la pestaña Cuenta."
        case .badResponse: return "Respuesta inesperada del servidor."
        case .parse: return "No pude interpretar la respuesta de Claude. Probá de nuevo o agregá más detalle."
        case .api(let code, let msg): return "Error de la API (\(code)): \(msg)"
        }
    }
}

/// Cliente mínimo de la API Messages de Anthropic (https://api.anthropic.com/v1/messages).
enum ClaudeService {
    /// Haiku alcanza para fotos de comida y tips; Sonnet queda como opción en Cuenta.
    static let defaultModel = "claude-haiku-5-5"
    static let sonnetModel = "claude-sonnet-5-5"
    static let keyName = "claudeAPIKey"
    private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    private static let systemPrompt = """
    Sos un nutricionista deportivo experto en estimar calorías y macros a partir de fotos y descripciones de comida. \
    El usuario puede mandarte una foto, un texto, o ambos (el texto aclara o corrige lo que se ve). \
    Estimá el TOTAL de lo que se comió, considerando el tamaño de las porciones, aceites, salsas y bebidas visibles o mencionadas. \
    Respondé SOLO con un objeto JSON válido (sin markdown, sin texto extra) con este esquema exacto:
    {"name": string (nombre corto del plato o comida, en español),
     "items": [{"name": string, "grams": number|null, "calories": number}],
     "calories": number (kcal totales, igual a la suma de items),
     "protein_g": number, "carbs_g": number, "fat_g": number,
     "confidence": "baja"|"media"|"alta",
     "notes": string (1-2 frases en español con tus supuestos de porción)}
    Si no hay comida identificable, devolvé calories 0 y explicalo en notes.
    """

    static func analyze(text: String, image: UIImage?, model: String) async throws -> FoodAnalysis {
        guard let key = Keychain.get(keyName), !key.isEmpty else { throw ClaudeError.noKey }

        var content: [[String: Any]] = []
        if let img = image, let data = img.resizedJPEG(maxSide: 1568, quality: 0.8) {
            content.append([
                "type": "image",
                "source": ["type": "base64", "media_type": "image/jpeg", "data": data.base64EncodedString()]
            ])
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        content.append([
            "type": "text",
            "text": trimmed.isEmpty ? "Analizá esta comida." : "Lo que comí / aclaraciones: \(trimmed)"
        ])

        let body: [String: Any] = [
            "model": model,
            "max_tokens": 1024,
            "system": systemPrompt,
            "messages": [["role": "user", "content": content]]
        ]
        let reply = try await send(body: body, key: key)
        return try parse(reply)
    }

    /// Prueba rápida de conexión para la pantalla de Ajustes.
    static func ping(model: String) async throws {
        guard let key = Keychain.get(keyName), !key.isEmpty else { throw ClaudeError.noKey }
        let body: [String: Any] = [
            "model": model, "max_tokens": 16,
            "messages": [["role": "user", "content": "Respondé solo: OK"]]
        ]
        _ = try await send(body: body, key: key)
    }

    /// Pedido de texto simple (lo usa el Coach IA). Devuelve el texto de la respuesta.
    static func complete(system: String, user: String, model: String, maxTokens: Int = 1500) async throws -> String {
        guard let key = Keychain.get(keyName), !key.isEmpty else { throw ClaudeError.noKey }
        let body: [String: Any] = [
            "model": model, "max_tokens": maxTokens, "system": system,
            "messages": [["role": "user", "content": user]]
        ]
        return try await send(body: body, key: key)
    }

    /// Extrae el primer objeto JSON de un texto y lo decodifica.
    static func decodeJSON<T: Decodable>(_ type: T.Type, from text: String) throws -> T {
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end,
              let data = String(text[start...end]).data(using: .utf8),
              let result = try? JSONDecoder().decode(T.self, from: data)
        else { throw ClaudeError.parse }
        return result
    }

    static var hasKey: Bool { !(Keychain.get(keyName) ?? "").isEmpty }

    // MARK: Internals

    private static func send(body: [String: Any], key: String) async throws -> String {
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.timeoutInterval = 90
        req.setValue(key, forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse else { throw ClaudeError.badResponse }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]

        guard http.statusCode == 200 else {
            let msg = ((json?["error"] as? [String: Any])?["message"] as? String) ?? "sin detalle"
            throw ClaudeError.api(http.statusCode, msg)
        }
        guard let blocks = json?["content"] as? [[String: Any]] else { throw ClaudeError.badResponse }
        return blocks.compactMap { $0["text"] as? String }.joined()
    }

    private static func parse(_ text: String) throws -> FoodAnalysis {
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end,
              let data = String(text[start...end]).data(using: .utf8),
              let result = try? JSONDecoder().decode(FoodAnalysis.self, from: data)
        else { throw ClaudeError.parse }
        return result
    }
}
