import AppKit
import Carbon

enum TextInjector {
    /// Inject text into the focused field by writing to the clipboard and
    /// simulating Cmd+V. CJK input methods are temporarily switched to ABC
    /// so they don't intercept the paste shortcut.
    static func inject(_ text: String) {
        guard !text.isEmpty else { return }

        let pasteboard = NSPasteboard.general
        let savedItems = backupPasteboard(pasteboard)

        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)

        let originalSource = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue()
        let switched = ensureASCIIInputSource()

        // Small delay so the IME finishes any pending state.
        usleep(20_000)
        sendCmdV()

        // Wait for the paste to be consumed before restoring state.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            if switched, let original = originalSource {
                TISSelectInputSource(original)
            }
            restorePasteboard(pasteboard, items: savedItems)
        }
    }

    private static func sendCmdV() {
        let src = CGEventSource(stateID: .combinedSessionState)
        let vKey: CGKeyCode = 0x09 // 'v'
        let down = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    /// If the current input source is CJK, switch to an ASCII-capable source.
    /// Returns true when a switch actually happened.
    @discardableResult
    private static func ensureASCIIInputSource() -> Bool {
        guard let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else {
            return false
        }
        if isASCIICapable(current) { return false }

        guard let asciiSource = findASCIIInputSource() else { return false }
        TISSelectInputSource(asciiSource)
        // Give the IME a moment to release.
        usleep(30_000)
        return true
    }

    private static func isASCIICapable(_ source: TISInputSource) -> Bool {
        if let ptr = TISGetInputSourceProperty(source, kTISPropertyInputSourceIsASCIICapable) {
            let value = Unmanaged<CFBoolean>.fromOpaque(ptr).takeUnretainedValue()
            return CFBooleanGetValue(value)
        }
        return false
    }

    private static func findASCIIInputSource() -> TISInputSource? {
        let filter: CFDictionary = [
            kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as String,
            kTISPropertyInputSourceIsASCIICapable as String: kCFBooleanTrue as Any
        ] as CFDictionary
        guard let cfList = TISCreateInputSourceList(filter, false)?.takeRetainedValue() else {
            return nil
        }
        let count = CFArrayGetCount(cfList)
        for i in 0..<count {
            let raw = CFArrayGetValueAtIndex(cfList, i)
            let src = Unmanaged<TISInputSource>.fromOpaque(raw!).takeUnretainedValue()
            if let idPtr = TISGetInputSourceProperty(src, kTISPropertyInputSourceID) {
                let id = Unmanaged<CFString>.fromOpaque(idPtr).takeUnretainedValue() as String
                if id == "com.apple.keylayout.ABC" || id == "com.apple.keylayout.US" {
                    return src
                }
            }
        }
        // Fallback: first ASCII-capable layout
        if count > 0 {
            let raw = CFArrayGetValueAtIndex(cfList, 0)
            return Unmanaged<TISInputSource>.fromOpaque(raw!).takeUnretainedValue()
        }
        return nil
    }

    private static func backupPasteboard(_ pb: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]] {
        guard let items = pb.pasteboardItems else { return [] }
        return items.map { item -> [NSPasteboard.PasteboardType: Data] in
            var dict: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    dict[type] = data
                }
            }
            return dict
        }
    }

    private static func restorePasteboard(_ pb: NSPasteboard, items: [[NSPasteboard.PasteboardType: Data]]) {
        pb.clearContents()
        let restored = items.map { dict -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in dict {
                item.setData(data, forType: type)
            }
            return item
        }
        if !restored.isEmpty {
            pb.writeObjects(restored)
        }
    }
}
