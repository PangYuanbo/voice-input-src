import Foundation

enum SupportedLanguage: String, CaseIterable {
    case zhCN = "zh-CN"
    case zhTW = "zh-TW"
    case enUS = "en-US"
    case jaJP = "ja-JP"
    case koKR = "ko-KR"

    var displayName: String {
        switch self {
        case .zhCN: return "简体中文"
        case .zhTW: return "繁體中文"
        case .enUS: return "English"
        case .jaJP: return "日本語"
        case .koKR: return "한국어"
        }
    }
}

final class Preferences {
    static let shared = Preferences()

    private enum Keys {
        static let language = "VoiceInput.language"
        static let llmEnabled = "VoiceInput.llm.enabled"
        static let llmBaseURL = "VoiceInput.llm.baseURL"
        static let llmAPIKey = "VoiceInput.llm.apiKey"
        static let llmModel = "VoiceInput.llm.model"
    }

    static let languageDidChange = Notification.Name("VoiceInput.languageDidChange")
    static let llmConfigDidChange = Notification.Name("VoiceInput.llmConfigDidChange")

    private let defaults = UserDefaults.standard

    var language: SupportedLanguage {
        get {
            if let raw = defaults.string(forKey: Keys.language),
               let lang = SupportedLanguage(rawValue: raw) {
                return lang
            }
            return .zhCN
        }
        set {
            defaults.set(newValue.rawValue, forKey: Keys.language)
            NotificationCenter.default.post(name: Self.languageDidChange, object: nil)
        }
    }

    var llmEnabled: Bool {
        get { defaults.bool(forKey: Keys.llmEnabled) }
        set {
            defaults.set(newValue, forKey: Keys.llmEnabled)
            NotificationCenter.default.post(name: Self.llmConfigDidChange, object: nil)
        }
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
