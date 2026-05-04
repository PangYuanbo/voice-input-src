import AppKit
import CoreGraphics

/// Watches for a "tap" of the Right Option key — pressed and released
/// quickly (< 0.4s) without any other key being pressed in between.
final class HotkeyMonitor {
    var onTap: (() -> Void)?

    private static let rightOptionKeycode: Int64 = 0x3D

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var rightOptionDown = false
    private var pressTimestamp: CFTimeInterval = 0
    private var otherKeyPressedDuringHold = false
    private let tapMaxDuration: CFTimeInterval = 0.4

    func start() {
        let mask: CGEventMask =
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.keyDown.rawValue)
        let userInfo = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let monitor = Unmanaged<HotkeyMonitor>.fromOpaque(refcon).takeUnretainedValue()
                return monitor.handle(type: type, event: event)
            },
            userInfo: userInfo
        ) else {
            NSLog("JustType: failed to create CGEvent tap; ensure Accessibility permission is granted.")
            return
        }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.eventTap = tap
        self.runLoopSource = source
    }

    func stop() {
        if let tap = eventTap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        switch type {
        case .flagsChanged:
            let keycode = event.getIntegerValueField(.keyboardEventKeycode)
            if keycode == Self.rightOptionKeycode {
                rightOptionDown.toggle()
                if rightOptionDown {
                    pressTimestamp = CACurrentMediaTime()
                    otherKeyPressedDuringHold = false
                } else {
                    let elapsed = CACurrentMediaTime() - pressTimestamp
                    if !otherKeyPressedDuringHold && elapsed < tapMaxDuration {
                        DispatchQueue.main.async { [weak self] in self?.onTap?() }
                    }
                }
            }
        case .keyDown:
            if rightOptionDown { otherKeyPressedDuringHold = true }
        default:
            break
        }
        return Unmanaged.passUnretained(event)
    }
}
