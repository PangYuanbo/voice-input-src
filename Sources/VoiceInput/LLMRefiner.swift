import Foundation

enum LLMError: LocalizedError {
    case notConfigured
    case badURL
    case http(Int, String)
    case empty
    case decoding

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "LLM is not configured."
        case .badURL: return "Invalid API Base URL."
        case .http(let code, let body): return "HTTP \(code): \(body)"
        case .empty: return "Empty response from LLM."
        case .decoding: return "Failed to decode LLM response."
        }
    }
}

struct LLMRefiner {
    let baseURL: String
    let apiKey: String
    let model: String

    static let systemPrompt = """
    You are a strict speech-recognition post-processor. Your only job is to fix obvious recognition errors in the user's transcript, especially:
    - Chinese homophone errors (e.g. 「在」/「再」, 「他」/「她」 when context clearly indicates).
    - English technical terms that were mis-transcribed as Chinese homophones (e.g. 配森 → Python, 杰森 → JSON, 瑞克特 → React, 多克 → Docker).
    - Spacing between Chinese and English words / numbers.

    Hard rules:
    - DO NOT rewrite, polish, summarize, translate, or shorten the text.
    - DO NOT add or remove any content.
    - DO NOT change punctuation style except to insert obviously missing terminal punctuation.
    - If the input already looks correct, return it unchanged.
    - Reply with ONLY the corrected transcript. No quotes, no explanations, no preamble.
    """

    func refine(_ text: String, timeout: TimeInterval = 15) async throws -> String {
        guard !baseURL.isEmpty, !apiKey.isEmpty, !model.isEmpty else {
            throw LLMError.notConfigured
        }
        guard let url = URL(string: baseURL.trimmingCharacters(in: .whitespaces) + "/chat/completions") else {
            throw LLMError.badURL
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = timeout
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let payload: [String: Any] = [
            "model": model,
            "temperature": 0,
            "messages": [
                ["role": "system", "content": Self.systemPrompt],
                ["role": "user", "content": text]
            ]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw LLMError.empty
        }
        if http.statusCode >= 400 {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw LLMError.http(http.statusCode, body)
        }
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = obj["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw LLMError.decoding
        }
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? text : trimmed
    }
}
