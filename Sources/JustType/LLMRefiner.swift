import Foundation

enum LLMError: LocalizedError {
    case notConfigured
    case badURL
    case http(Int, String)
    case empty
    case decoding
    case cancelled

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "LLM is not configured."
        case .badURL: return "Invalid API Base URL."
        case .http(let code, let body): return "HTTP \(code): \(body)"
        case .empty: return "Empty response from LLM."
        case .decoding: return "Failed to decode LLM response."
        case .cancelled: return "Cancelled."
        }
    }
}

struct LLMRefiner {
    let baseURL: String
    let apiKey: String
    let model: String

    static func systemPrompt(target: TargetScript) -> String {
        """
        You are a fast romanization-to-script converter. The user types in
        plain ASCII (no diacritics, often pinyin without tones) and you
        output the most natural transcription in the target script.

        Target script: \(target.promptDescription)

        Rules:
        - Output ONLY the converted text. No quotes, no commentary, no preamble.
        - Pick the single most natural interpretation; never ask for clarification.
        - Preserve obvious literal English fragments inside the input — URLs,
          file paths, code identifiers, all-caps acronyms, numbers, emails.
        - Preserve punctuation and spacing the user typed; do not invent new
          punctuation. For Chinese, full-width punctuation is fine where
          natural.
        - If the input is already in the target script, return it unchanged.
        - If the input is empty or only whitespace, return it unchanged.

        Examples (target = Simplified Chinese):
          input:  wo yao chi fan
          output: 我要吃饭
          input:  jin tian tian qi zhen hao
          output: 今天天气真好
          input:  please ping me at john@example.com
          output: 请通过 john@example.com 联系我
          input:  kan kan zhe ge React component
          output: 看看这个 React component
        """
    }

    func convert(_ text: String, target: TargetScript, timeout: TimeInterval = 12) async throws -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return text }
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
                ["role": "system", "content": Self.systemPrompt(target: target)],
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
        let result = content.trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? text : result
    }
}
