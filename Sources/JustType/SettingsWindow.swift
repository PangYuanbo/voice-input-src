import AppKit

final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    static let shared = SettingsWindowController()

    private let baseURLField = NSTextField()
    private let apiKeyField = NSSecureTextField()
    private let modelField = NSTextField()
    private let statusLabel = NSTextField(labelWithString: "")

    private convenience init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 260),
            styleMask: [.titled, .closable],
            backing: .buffered, defer: false
        )
        window.title = "LLM Settings"
        window.center()
        self.init(window: window)
        window.delegate = self
        buildUI()
        loadValues()
    }

    func show() {
        loadValues()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func buildUI() {
        guard let content = window?.contentView else { return }
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.edgeInsets = NSEdgeInsets(top: 18, left: 20, bottom: 18, right: 20)
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])

        stack.addArrangedSubview(row(title: "API Base URL", field: baseURLField, placeholder: "https://api.openai.com/v1"))
        stack.addArrangedSubview(row(title: "API Key", field: apiKeyField, placeholder: "sk-..."))
        stack.addArrangedSubview(row(title: "Model", field: modelField, placeholder: "gpt-4o-mini"))

        statusLabel.font = NSFont.systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byTruncatingTail
        stack.addArrangedSubview(statusLabel)

        let buttonRow = NSStackView()
        buttonRow.orientation = .horizontal
        buttonRow.spacing = 10
        let testButton = NSButton(title: "Test", target: self, action: #selector(test))
        let saveButton = NSButton(title: "Save", target: self, action: #selector(save))
        saveButton.keyEquivalent = "\r"
        buttonRow.addArrangedSubview(testButton)
        buttonRow.addArrangedSubview(saveButton)
        stack.addArrangedSubview(buttonRow)
    }

    private func row(title: String, field: NSTextField, placeholder: String) -> NSView {
        let label = NSTextField(labelWithString: title)
        label.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        field.placeholderString = placeholder
        field.translatesAutoresizingMaskIntoConstraints = false
        field.widthAnchor.constraint(equalToConstant: 420).isActive = true

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        stack.addArrangedSubview(label)
        stack.addArrangedSubview(field)
        return stack
    }

    private func loadValues() {
        let p = Preferences.shared
        baseURLField.stringValue = p.llmBaseURL
        apiKeyField.stringValue = p.llmAPIKey
        modelField.stringValue = p.llmModel
        statusLabel.stringValue = ""
    }

    @objc private func save() {
        let p = Preferences.shared
        p.llmBaseURL = baseURLField.stringValue.trimmingCharacters(in: .whitespaces)
        p.llmAPIKey = apiKeyField.stringValue
        p.llmModel = modelField.stringValue.trimmingCharacters(in: .whitespaces)
        p.notifyLLMConfigChanged()
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.stringValue = "Saved."
    }

    @objc private func test() {
        let refiner = LLMRefiner(
            baseURL: baseURLField.stringValue.trimmingCharacters(in: .whitespaces),
            apiKey: apiKeyField.stringValue,
            model: modelField.stringValue.trimmingCharacters(in: .whitespaces)
        )
        let target = Preferences.shared.target
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.stringValue = "Testing…"
        Task { @MainActor in
            do {
                let out = try await refiner.convert("wo yao chi fan", target: target, timeout: 12)
                statusLabel.textColor = .systemGreen
                statusLabel.stringValue = "OK: wo yao chi fan → \(out)"
            } catch {
                statusLabel.textColor = .systemRed
                statusLabel.stringValue = "Failed: \(error.localizedDescription)"
            }
        }
    }
}
