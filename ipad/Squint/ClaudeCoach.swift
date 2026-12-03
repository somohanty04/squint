import Foundation
import Security

/// Sends both photos plus the app's measurements to Claude and gets back structured coach notes.
/// Swift has no official Anthropic SDK, so this uses the Messages API over HTTPS.
enum ClaudeCoach {
    struct Reply: Decodable {
        struct Item: Decodable {
            let title: String
            let `where`: String
            let fix: String
        }
        struct DrillReply: Decodable {
            let name: String
            let minutes: Int
            let steps: [String]
        }
        let working: String
        let notes: [Item]
        let drill: DrillReply
    }

    struct CoachError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    private static let schema: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["working", "notes", "drill"],
        "properties": [
            "working": ["type": "string"],
            "notes": [
                "type": "array",
                "items": [
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["title", "where", "fix"],
                    "properties": ["title": ["type": "string"], "where": ["type": "string"], "fix": ["type": "string"]]
                ]
            ],
            "drill": [
                "type": "object",
                "additionalProperties": false,
                "required": ["name", "minutes", "steps"],
                "properties": [
                    "name": ["type": "string"],
                    "minutes": ["type": "integer"],
                    "steps": ["type": "array", "items": ["type": "string"]]
                ]
            ]
        ]
    ]

    static func request(apiKey: String, jpegs: [Data], prompt: String) async throws -> Reply {
        var content: [[String: Any]] = jpegs.map {
            ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": $0.base64EncodedString()]]
        }
        content.append(["type": "text", "text": prompt])
        let body: [String: Any] = [
            "model": "claude-opus-5-5",
            "max_tokens": 16000,
            "fallbacks": "default",
            "output_config": ["effort": "medium", "format": ["type": "json_schema", "schema": schema]],
            "messages": [["role": "user", "content": content]]
        ]
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 180
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        req.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        req.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        req.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data: Data, resp: URLResponse
        do {
            (data, resp) = try await URLSession.shared.data(for: req)
        } catch is CancellationError {
            throw CancellationError()
        } catch let e as URLError where e.code == .cancelled {
            throw CancellationError()
        } catch {
            throw CoachError(message: "Couldn't reach Claude. Check your internet connection and try again.")
        }
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard status == 200 else {
            let apiMsg = (json?["error"] as? [String: Any])?["message"] as? String
            switch status {
            case 401, 403: throw CoachError(message: "Your API key wasn't accepted. Check it in Settings.")
            case 429: throw CoachError(message: "Too many requests right now. Try again in a minute.")
            case 500...599: throw CoachError(message: "Claude is busy right now. Try again in a minute.")
            default: throw CoachError(message: apiMsg ?? "The request failed (status \(status)).")
            }
        }
        if (json?["stop_reason"] as? String) == "refusal" {
            throw CoachError(message: "Claude couldn't comment on these photos. Try a different photo.")
        }
        let blocks = json?["content"] as? [[String: Any]] ?? []
        let text = blocks.filter { ($0["type"] as? String) == "text" }.compactMap { $0["text"] as? String }.joined()
        guard let d = text.data(using: .utf8), let reply = try? JSONDecoder().decode(Reply.self, from: d) else {
            throw CoachError(message: "Claude's answer came back in an unexpected shape. Try again.")
        }
        return reply
    }
}

/// Stores the user's Anthropic API key in the iOS Keychain (never in plain files).
enum KeyStore {
    private static let service = "Squint"
    private static let account = "anthropic-api-key"

    static func load() -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account, kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    @discardableResult
    static func save(_ key: String) -> Bool {
        delete()
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account, kSecValueData as String: Data(key.utf8),
                                kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func delete() {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                kSecAttrAccount as String: account]
        SecItemDelete(q as CFDictionary)
    }
}
