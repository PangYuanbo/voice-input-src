import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menuBar: MenuBarController!
    private let hotkey = HotkeyMonitor()
    private let speech = SpeechService()
    private let panel = FloatingPanel()
    private var isRecording = false
    private var lastFinalText: String = ""
    private var pendingLLMTask: Task<Void, Never>?

    func applicationDidFinishLaunching(_ notification: Notification) {
        menuBar = MenuBarController()
        ensureAccessibilityPrompt()

        speech.requestAuthorization { [weak self] granted in
            guard let self else { return }
            if !granted {
                self.showAlert(title: "Speech Recognition Disabled",
                               message: "Enable Speech Recognition for VoiceInput in System Settings → Privacy & Security → Speech Recognition.")
            }
            self.requestMicrophone()
        }

        speech.onPartialText = { [weak self] text in
            guard let self, self.isRecording else { return }
            self.panel.setText(text)
        }
        speech.onFinalText = { [weak self] text in
            guard let self else { return }
            self.lastFinalText = text
            // If user already released and we are awaiting final, finalize now.
            if !self.isRecording {
                self.finalize(with: text)
            }
        }
        speech.onAudioLevel = { [weak self] level in
            self?.panel.updateAudioLevel(level)
        }
        speech.onError = { [weak self] error in
            NSLog("VoiceInput speech error: %@", error.localizedDescription)
            self?.panel.setStatusText("Error")
        }

        hotkey.onPress = { [weak self] in self?.startRecording() }
        hotkey.onRelease = { [weak self] in self?.stopRecording() }
        hotkey.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotkey.stop()
        speech.stop()
    }

    private func ensureAccessibilityPrompt() {
        let opts: NSDictionary = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        let trusted = AXIsProcessTrustedWithOptions(opts)
        if !trusted {
            NSLog("VoiceInput: Accessibility permission required for global Fn-key monitoring.")
        }
    }

    private func requestMicrophone() {
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            if !granted {
                DispatchQueue.main.async {
                    self.showAlert(title: "Microphone Access Required",
                                   message: "Enable Microphone for VoiceInput in System Settings → Privacy & Security → Microphone.")
                }
            }
        }
    }

    private func startRecording() {
        guard !isRecording else { return }
        isRecording = true
        lastFinalText = ""
        pendingLLMTask?.cancel()
        pendingLLMTask = nil

        panel.setStatusText("")
        panel.setText("")
        panel.presentAtBottomCenter()
        speech.start(localeIdentifier: Preferences.shared.language.rawValue)
    }

    private func stopRecording() {
        guard isRecording else { return }
        isRecording = false

        let interimTranscript = speech.finish()
        let fallback = !interimTranscript.isEmpty ? interimTranscript : lastFinalText

        // The final SF callback often arrives a moment later. Wait briefly,
        // then use whichever is freshest.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self else { return }
            let text = !self.lastFinalText.isEmpty ? self.lastFinalText : fallback
            self.finalize(with: text)
        }
    }

    private func finalize(with rawText: String) {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            speech.stop()
            panel.dismissAnimated()
            return
        }

        speech.stop()

        let prefs = Preferences.shared
        if prefs.llmEnabled && prefs.llmConfigured {
            panel.setStatusText("Refining…")
            let refiner = LLMRefiner(baseURL: prefs.llmBaseURL,
                                     apiKey: prefs.llmAPIKey,
                                     model: prefs.llmModel)
            pendingLLMTask = Task { @MainActor [weak self] in
                guard let self else { return }
                let final: String
                do {
                    final = try await refiner.refine(text)
                } catch {
                    NSLog("VoiceInput LLM error: %@", error.localizedDescription)
                    final = text
                }
                if Task.isCancelled { return }
                self.panel.dismissAnimated {
                    TextInjector.inject(final)
                }
            }
        } else {
            panel.dismissAnimated {
                TextInjector.inject(text)
            }
        }
    }

    private func showAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.runModal()
    }
}

import AVFoundation
