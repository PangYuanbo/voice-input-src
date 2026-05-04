import AppKit

final class MenuBarController: NSObject {
    private let statusItem: NSStatusItem
    private let menu = NSMenu()
    private let targetMenu = NSMenu()

    override init() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()
        configure()
        NotificationCenter.default.addObserver(self, selector: #selector(refresh),
                                               name: Preferences.targetDidChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(refresh),
                                               name: Preferences.llmConfigDidChange, object: nil)
    }

    private func configure() {
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "character.cursor.ibeam", accessibilityDescription: "JustType")
            button.toolTip = "JustType — tap Right Option to type"
        }

        let header = NSMenuItem(title: "JustType", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        let hint = NSMenuItem(title: "Tap Right ⌥ to open input", action: nil, keyEquivalent: "")
        hint.isEnabled = false
        menu.addItem(hint)

        menu.addItem(.separator())

        let targetItem = NSMenuItem(title: "Target Script", action: nil, keyEquivalent: "")
        targetItem.submenu = targetMenu
        menu.addItem(targetItem)
        rebuildTargetMenu()

        let llmItem = NSMenuItem(title: "LLM Settings…",
                                 action: #selector(openSettings),
                                 keyEquivalent: ",")
        llmItem.target = self
        menu.addItem(llmItem)

        menu.addItem(.separator())
        let status = NSMenuItem(title: statusLine(), action: nil, keyEquivalent: "")
        status.isEnabled = false
        status.tag = 99
        menu.addItem(status)

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit JustType", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        statusItem.menu = menu
    }

    private func rebuildTargetMenu() {
        targetMenu.removeAllItems()
        let current = Preferences.shared.target
        for t in TargetScript.allCases {
            let item = NSMenuItem(title: t.displayName,
                                  action: #selector(selectTarget(_:)),
                                  keyEquivalent: "")
            item.target = self
            item.representedObject = t.rawValue
            item.state = (t == current) ? .on : .off
            targetMenu.addItem(item)
        }
    }

    private func statusLine() -> String {
        let p = Preferences.shared
        if !p.llmConfigured { return "LLM not configured" }
        return "\(p.target.displayName) · \(p.llmModel)"
    }

    @objc private func selectTarget(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let t = TargetScript(rawValue: raw) else { return }
        Preferences.shared.target = t
    }

    @objc private func openSettings() {
        SettingsWindowController.shared.show()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    @objc private func refresh() {
        rebuildTargetMenu()
        if let item = menu.item(withTag: 99) {
            item.title = statusLine()
        }
    }
}
