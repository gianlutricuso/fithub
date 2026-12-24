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
    case truncated
    case refused
    case api(Int, String)

    var errorDescription: String? {
        switch self {
        case .noKey: return "Falta la API key de Claude. Cargala en la pestaña Cuenta."
        case .badResponse: return "Respuesta inesperada del servidor."
        case .parse: return "No pude interpretar la respuesta de Claude. Probá de nuevo o agregá más detalle."
        case .truncated: return "La respuesta de Claude quedó cortada. Probá de nuevo."
        case .refused: return "Claude no quiso responder este pedido. Probá describirlo de otra forma."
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
    Estimá el TOTAL de lo que se comió. El usuario está en Argentina. Reglas para calcular:
    - Los datos que da el usuario (gramos, unidades, marca, calorías del paquete, método de cocción) mandan sobre cualquier supuesto.
    - Si no sabés el tamaño, asumí una porción casera normal, ni grande ni inflada. No redondees para arriba ni sumes margen "por las dudas".
    - Sumá aceites, salsas y bebidas solo si se ven o se mencionan, o si la preparación los lleva sí o sí. Si dice "sin aceite", no sumes aceite.
    - "Cada uno con..." significa que los ingredientes se multiplican por la cantidad de unidades.
    - Separá cada ingrediente en un item, con el total de gramos y calorías de todas sus unidades. Calculá cada item como gramos × calorías por gramo.
    - En productos de paquete (galletitas, alfajores, snacks) usá el peso real de cada unidad según la marca, que suele ser chico. \
    Ante la duda, tomá el tamaño menor y aclaralo en notes.
    Referencias por unidad cuando no haya otro dato (si se ve o se dice otra cosa, usá eso):
    tortilla tipo rapidita 30 g = 90 kcal; feta de queso de máquina 20 g = 65 kcal; feta de jamón cocido 20 g = 25 kcal; \
    huevo 50 g = 70 kcal (sin aceite); rebanada de pan lactal 25 g = 65 kcal; cucharada de aceite 13 g = 115 kcal; galletita Pepitos (chips) 8,5 g = 39 kcal.
    Respondé SOLO con un objeto JSON válido (sin markdown, sin texto extra) con este esquema exacto:
    {"name": string (nombre corto del plato o comida, en español),
     "items": [{"name": string, "grams": number|null, "calories": number}],
     "calories": number (kcal totales, igual a la suma de items),
     "protein_g": number, "carbs_g": number, "fat_g": number,
     "confidence": "baja"|"media"|"alta",
     "notes": string (1-2 frases en español con los gramos o tamaños que supusiste)}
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
            "max_tokens": maxTokens,
            "system": systemPrompt,
            // El formato obliga a que la respuesta sea JSON con estos campos.
            "output_config": ["effort": "medium", "format": ["type": "json_schema", "schema": foodSchema]],
            "messages": [["role": "user", "content": content]]
        ]
        let reply = try await send(body: body, key: key)
        return try decodeJSON(FoodAnalysis.self, from: reply)
    }

    /// Tope de la respuesta. Incluye lo que el modelo "piensa" antes de escribir,
    /// así que un tope chico la deja cortada o vacía.
    private static let maxTokens = 16000

    private static var foodSchema: [String: Any] {
        func object(_ properties: [String: Any]) -> [String: Any] {
            ["type": "object", "properties": properties,
             "required": Array(properties.keys), "additionalProperties": false]
        }
        let text: [String: Any] = ["type": "string"]
        let number: [String: Any] = ["type": "number"]
        let grams: [String: Any] = ["anyOf": [number, ["type": "null"]]]
        let item = object(["name": text, "grams": grams, "calories": number])
        return object([
            "name": text,
            "items": ["type": "array", "items": item],
            "calories": number, "protein_g": number, "carbs_g": number, "fat_g": number,
            "confidence": ["type": "string", "enum": ["baja", "media", "alta"]],
            "notes": text
        ])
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
    static func complete(system: String, user: String, model: String) async throws -> String {
        guard let key = Keychain.get(keyName), !key.isEmpty else { throw ClaudeError.noKey }
        let body: [String: Any] = [
            "model": model, "max_tokens": maxTokens, "system": system,
            "output_config": ["effort": "medium"],
            "messages": [["role": "user", "content": user]]
        ]
        return try await send(body: body, key: key)
    }

    /// Charla con el Coach. `turns` va en orden y empieza con un mensaje del usuario.
    static func chat(system: String, turns: [(mine: Bool, text: String)], model: String) async throws -> String {
        guard let key = Keychain.get(keyName), !key.isEmpty else { throw ClaudeError.noKey }
        let body: [String: Any] = [
            "model": model, "max_tokens": maxTokens, "system": system,
            "output_config": ["effort": "medium"],
            "messages": turns.map { ["role": $0.mine ? "user" : "assistant", "content": $0.text] }
        ]
        let reply = try await send(body: body, key: key)
        guard !reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ClaudeError.badResponse }
        return reply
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
        let stop = json?["stop_reason"] as? String
        if stop == "refusal" { throw ClaudeError.refused }
        // La prueba de conexión usa un tope mínimo: que se corte no es un error.
        if stop == "max_tokens", (body["max_tokens"] as? Int) == maxTokens { throw ClaudeError.truncated }
        return blocks.compactMap { $0["text"] as? String }.joined()
    }
}
