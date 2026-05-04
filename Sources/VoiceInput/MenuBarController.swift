import AppKit

final class MenuBarController: NSObject {
    private let statusItem: NSStatusItem
    private let menu = NSMenu()
    private let languageMenu = NSMenu()
    private let llmMenu = NSMenu()

    override init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        configure()
        NotificationCenter.default.addObserver(self, selector: #selector(refresh),
                                               name: Preferences.languageDidChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(refresh),
                                               name: Preferences.llmConfigDidChange, object: nil)
    }

    private func configure() {
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "mic.fill", accessibilityDescription: "VoiceInput")
            button.toolTip = "VoiceInput — hold Fn to dictate"
        }

        let header = NSMenuItem(title: "VoiceInput", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        let hint = NSMenuItem(title: "Hold Fn to record", action: nil, keyEquivalent: "")
        hint.isEnabled = false
        menu.addItem(hint)

        menu.addItem(.separator())

        let langItem = NSMenuItem(title: "Language", action: nil, keyEquivalent: "")
        langItem.submenu = languageMenu
        menu.addItem(langItem)
        rebuildLanguageMenu()

        let llmItem = NSMenuItem(title: "LLM Refinement", action: nil, keyEquivalent: "")
        llmItem.submenu = llmMenu
        menu.addItem(llmItem)
        rebuildLLMMenu()

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit VoiceInput", action: #selector(quit), keyEquivalent: "q"))
        menu.items.last?.target = self

        statusItem.menu = menu
    }

    private func rebuildLanguageMenu() {
        languageMenu.removeAllItems()
        let current = Preferences.shared.language
        for lang in SupportedLanguage.allCases {
            let item = NSMenuItem(title: lang.displayName,
                                  action: #selector(selectLanguage(_:)),
                                  keyEquivalent: "")
            item.target = self
            item.representedObject = lang.rawValue
            item.state = (lang == current) ? .on : .off
            languageMenu.addItem(item)
        }
    }

    private func rebuildLLMMenu() {
        llmMenu.removeAllItems()
        let p = Preferences.shared
        let toggle = NSMenuItem(title: "Enable LLM Refinement",
                                action: #selector(toggleLLM),
                                keyEquivalent: "")
        toggle.target = self
        toggle.state = p.llmEnabled ? .on : .off
        llmMenu.addItem(toggle)

        let settings = NSMenuItem(title: "Settings…",
                                  action: #selector(openSettings),
                                  keyEquivalent: ",")
        settings.target = self
        llmMenu.addItem(settings)

        llmMenu.addItem(.separator())
        let status: String
        if !p.llmConfigured {
            status = "Not configured"
        } else if p.llmEnabled {
            status = "Active · \(p.llmModel)"
        } else {
            status = "Disabled · \(p.llmModel)"
        }
        let info = NSMenuItem(title: status, action: nil, keyEquivalent: "")
        info.isEnabled = false
        llmMenu.addItem(info)
    }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let lang = SupportedLanguage(rawValue: raw) else { return }
        Preferences.shared.language = lang
    }

    @objc private func toggleLLM() {
        Preferences.shared.llmEnabled.toggle()
    }

    @objc private func openSettings() {
        SettingsWindowController.shared.show()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    @objc private func refresh() {
        rebuildLanguageMenu()
        rebuildLLMMenu()
    }
}
