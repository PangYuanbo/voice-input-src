import Foundation

enum TargetScript: String, CaseIterable {
    case simplifiedChinese = "zh-Hans"
    case traditionalChinese = "zh-Hant"
    case japanese = "ja"
    case korean = "ko"

    var displayName: String {
        switch self {
        case .simplifiedChinese: return "简体中文"
        case .traditionalChinese: return "繁體中文"
        case .japanese: return "日本語"
        case .korean: return "한국어"
        }
    }

    var promptDescription: String {
        switch self {
        case .simplifiedChinese: return "Simplified Chinese (汉字, 简体)"
        case .traditionalChinese: return "Traditional Chinese (漢字, 繁體)"
        case .japanese: return "Japanese (mix of kanji, hiragana, katakana as natural)"
        case .korean: return "Korean (한글)"
        }
    }
}

final class Preferences {
    static let shared = Preferences()

    private enum Keys {
        static let target = "JustType.targetScript"
        static let pauseMS = "JustType.pauseMillis"
        static let llmBaseURL = "JustType.llm.baseURL"
        static let llmAPIKey = "JustType.llm.apiKey"
        static let llmModel = "JustType.llm.model"
    }

    static let targetDidChange = Notification.Name("JustType.targetDidChange")
    static let llmConfigDidChange = Notification.Name("JustType.llmConfigDidChange")

    private let defaults = UserDefaults.standard

    var target: TargetScript {
        get {
            if let raw = defaults.string(forKey: Keys.target),
               let v = TargetScript(rawValue: raw) {
                return v
            }
            return .simplifiedChinese
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.target)
            NotificationCenter.default.post(name: Self.targetDidChange, object: nil)
        }
    }

    var pauseMillis: Int {
        get {
            let v = defaults.integer(forKey: Keys.pauseMS)
            return v == 0 ? 700 : v
        }
        set { defaults.set(newValue, forKey: Keys.pauseMS) }
    }

    var llmBaseURL: String {
        get { defaults.string(forKey: Keys.llmBaseURL) ?? "https://api.openai.com/v1" }
        set { defaults.set(newValue, forKey: Keys.llmBaseURL) }
    }

    var llmAPIKey: String {
        get { defaults.string(forKey: Keys.llmAPIKey) ?? "" }
        set { defaults.set(newValue, forKey: Keys.llmAPIKey) }
    }

    var llmModel: String {
        get { defaults.string(forKey: Keys.llmModel) ?? "gpt-4o-mini" }
        set { defaults.set(newValue, forKey: Keys.llmModel) }
    }

    var llmConfigured: Bool {
        !llmBaseURL.isEmpty && !llmAPIKey.isEmpty && !llmModel.isEmpty
    }

    func notifyLLMConfigChanged() {
        NotificationCenter.default.post(name: Self.llmConfigDidChange, object: nil)
    }
}
