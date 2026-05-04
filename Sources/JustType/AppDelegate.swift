import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, FloatingPanelDelegate {
    private var menuBar: MenuBarController!
    private let hotkey = HotkeyMonitor()
    private let panel = FloatingPanel()

    private var previousApp: NSRunningApplication?
    private var pauseTimer: Timer?
    private var conversionTask: Task<Void, Never>?
    private var lastConvertedSource: String = ""
    private var inflightSource: String = ""

    func applicationDidFinishLaunching(_ notification: Notification) {
        menuBar = MenuBarController()
        ensureAccessibilityPrompt()

        panel.inputDelegate = self

        hotkey.onTap = { [weak self] in self?.handleTap() }
        hotkey.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkey.stop()
        pauseTimer?.invalidate()
        conversionTask?.cancel()
    }

    private func ensureAccessibilityPrompt() {
        let opts: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        let trusted = AXIsProcessTrustedWithOptions(opts)
        if !trusted {
            NSLog("JustType: Accessibility permission required for global hotkey.")
        }
    }

    // MARK: - Tap → toggle

    private func handleTap() {
        if panel.isVisible {
            cancelAndHide()
        } else {
            openPanel()
        }
    }

    private func openPanel() {
        previousApp = NSWorkspace.shared.frontmostApplication
        lastConvertedSource = ""
        inflightSource = ""
        cancelPendingConversion()
        panel.clearAndShow()
        NSApp.activate(ignoringOtherApps: true)
    }

    private func cancelAndHide() {
        cancelPendingConversion()
        panel.dismissAnimated()
        restorePreviousApp()
    }

    // MARK: - Pause-to-convert

    private func schedulePauseConversion(for text: String) {
        pauseTimer?.invalidate()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        // Avoid converting non-ASCII (already converted) text.
        guard isLikelyASCII(trimmed) else { return }
        // Skip if we'd just be re-converting the same source.
        if trimmed == lastConvertedSource || trimmed == inflightSource { return }

        let interval = TimeInterval(Preferences.shared.pauseMillis) / 1000.0
        pauseTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            self?.runConversion()
        }
    }

    private func runConversion() {
        let source = panel.currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !source.isEmpty, isLikelyASCII(source) else { return }
        let prefs = Preferences.shared
        guard prefs.llmConfigured else {
            panel.setState(.error, message: "configure LLM")
            return
        }
        cancelPendingConversion()
        inflightSource = source
        panel.setState(.converting)

        let refiner = LLMRefiner(
            baseURL: prefs.llmBaseURL,
            apiKey: prefs.llmAPIKey,
            model: prefs.llmModel
        )
        let target = prefs.target

        conversionTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let converted = try await refiner.convert(source, target: target)
                if Task.isCancelled { return }
                guard self.inflightSource == source else { return } // stale
                // Only apply if user hasn't typed something different in the meantime.
                let current = self.panel.currentText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard current == source else { return }
                self.lastConvertedSource = source
                self.inflightSource = ""
                self.panel.applyConversion(converted, original: source)
            } catch {
                if Task.isCancelled { return }
                self.inflightSource = ""
                NSLog("JustType conversion error: %@", error.localizedDescription)
                self.panel.setState(.error, message: "LLM error")
            }
        }
    }

    private func cancelPendingConversion() {
        pauseTimer?.invalidate()
        pauseTimer = nil
        conversionTask?.cancel()
        conversionTask = nil
    }

    private func isLikelyASCII(_ s: String) -> Bool {
        for scalar in s.unicodeScalars where scalar.value > 0x7F {
            return false
        }
        return true
    }

    // MARK: - FloatingPanelDelegate

    func panelTextDidChange(_ text: String) {
        schedulePauseConversion(for: text)
    }

    func panelDidPressEnter() {
        switch panel.state {
        case .typing:
            // Maybe user just typed and hit enter without waiting for pause.
            // Run conversion immediately if the text looks like ASCII pinyin.
            let source = panel.currentText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !source.isEmpty && isLikelyASCII(source) && Preferences.shared.llmConfigured {
                runConversion()
            } else {
                // Already non-ASCII or LLM not configured — go straight to accepted.
                panel.setState(.accepted)
            }
        case .converting:
            // Ignore enter while converting.
            return
        case .suggested:
            // First Enter: accept.
            panel.setState(.accepted)
        case .accepted:
            // Second Enter: paste & dismiss.
            submit()
        case .error:
            // Retry conversion.
            runConversion()
        }
    }

    func panelDidCancel() {
        cancelAndHide()
    }

    private func submit() {
        let text = panel.currentText
        cancelPendingConversion()
        panel.dismissAnimated { [weak self] in
            guard let self else { return }
            self.restorePreviousApp()
            // Tiny delay so the previous app is frontmost when Cmd+V fires.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                TextInjector.inject(text)
            }
        }
    }

    private func restorePreviousApp() {
        guard let app = previousApp else { return }
        app.activate()
        previousApp = nil
    }
}
