import AppKit

protocol FloatingPanelDelegate: AnyObject {
    func panelTextDidChange(_ text: String)
    func panelDidPressEnter()
    func panelDidCancel()
}

/// State of the editable input.
enum PanelState {
    case typing      // user is typing ASCII
    case converting  // waiting for LLM
    case suggested   // converted text shown, awaiting first ↩ to accept
    case accepted    // user accepted, awaiting second ↩ to send
    case error
}

final class FloatingPanel: NSPanel, NSTextFieldDelegate {
    weak var inputDelegate: FloatingPanelDelegate?

    private let containerView = NSVisualEffectView()
    private let iconView = NSImageView()
    private let textField = EditableTextField()
    private let statusLabel = NSTextField(labelWithString: "")

    private var widthConstraint: NSLayoutConstraint!
    private let minWidth: CGFloat = 280
    private let maxWidth: CGFloat = 720
    private let panelHeight: CGFloat = 56
    private let cornerRadius: CGFloat = 28

    private(set) var state: PanelState = .typing
    private var lastSuggestionForOriginal: String?
    private var originalASCIIBeforeSuggestion: String = ""

    init() {
        let initialFrame = NSRect(x: 0, y: 0, width: 320, height: 56)
        super.init(
            contentRect: initialFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .statusBar
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        ignoresMouseEvents = false
        isMovableByWindowBackground = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        animationBehavior = .none
        setupContent()
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override var acceptsFirstResponder: Bool { true }

    private func setupContent() {
        let content = NSView(frame: NSRect(origin: .zero, size: NSSize(width: 320, height: panelHeight)))
        content.wantsLayer = true
        contentView = content

        containerView.translatesAutoresizingMaskIntoConstraints = false
        containerView.material = .hudWindow
        containerView.blendingMode = .behindWindow
        containerView.state = .active
        containerView.wantsLayer = true
        containerView.layer?.cornerRadius = cornerRadius
        containerView.layer?.masksToBounds = true
        content.addSubview(containerView)

        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconView.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: nil)
        iconView.contentTintColor = NSColor.white.withAlphaComponent(0.85)
        iconView.imageScaling = .scaleProportionallyUpOrDown
        containerView.addSubview(iconView)

        textField.translatesAutoresizingMaskIntoConstraints = false
        textField.isBordered = false
        textField.drawsBackground = false
        textField.backgroundColor = .clear
        textField.focusRingType = .none
        textField.isEditable = true
        textField.isSelectable = true
        textField.font = NSFont.systemFont(ofSize: 17, weight: .medium)
        textField.textColor = .white
        textField.placeholderAttributedString = NSAttributedString(
            string: "type pinyin, pause to convert",
            attributes: [
                .font: NSFont.systemFont(ofSize: 17, weight: .medium),
                .foregroundColor: NSColor.white.withAlphaComponent(0.45)
            ]
        )
        textField.maximumNumberOfLines = 1
        textField.cell?.usesSingleLineMode = true
        textField.cell?.wraps = false
        textField.cell?.isScrollable = true
        textField.delegate = self
        containerView.addSubview(textField)

        statusLabel.translatesAutoresizingMaskIntoConstraints = false
        statusLabel.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        statusLabel.textColor = NSColor.white.withAlphaComponent(0.55)
        statusLabel.alignment = .right
        statusLabel.lineBreakMode = .byTruncatingTail
        statusLabel.cell?.usesSingleLineMode = true
        statusLabel.stringValue = "↩ to send"
        containerView.addSubview(statusLabel)

        widthConstraint = content.widthAnchor.constraint(equalToConstant: 320)

        NSLayoutConstraint.activate([
            content.heightAnchor.constraint(equalToConstant: panelHeight),
            widthConstraint,

            containerView.topAnchor.constraint(equalTo: content.topAnchor),
            containerView.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            containerView.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            containerView.trailingAnchor.constraint(equalTo: content.trailingAnchor),

            iconView.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 18),
            iconView.centerYAnchor.constraint(equalTo: containerView.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 22),
            iconView.heightAnchor.constraint(equalToConstant: 22),

            textField.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 12),
            textField.trailingAnchor.constraint(equalTo: statusLabel.leadingAnchor, constant: -12),
            textField.centerYAnchor.constraint(equalTo: containerView.centerYAnchor),

            statusLabel.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -18),
            statusLabel.centerYAnchor.constraint(equalTo: containerView.centerYAnchor),
            statusLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 100),
        ])
    }

    // MARK: - Public API

    var currentText: String { textField.stringValue }

    func clearAndShow() {
        textField.stringValue = ""
        lastSuggestionForOriginal = nil
        originalASCIIBeforeSuggestion = ""
        setState(.typing)
        recomputeWidth(animated: false)
        present()
    }

    func setState(_ newState: PanelState, message: String? = nil) {
        state = newState
        switch newState {
        case .typing:
            statusLabel.textColor = NSColor.white.withAlphaComponent(0.45)
            statusLabel.stringValue = message ?? "pause to convert"
            iconView.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: nil)
            iconView.contentTintColor = NSColor.white.withAlphaComponent(0.55)
        case .converting:
            statusLabel.textColor = NSColor.white.withAlphaComponent(0.7)
            statusLabel.stringValue = message ?? "converting…"
            iconView.image = NSImage(systemSymbolName: "ellipsis.circle.fill", accessibilityDescription: nil)
            iconView.contentTintColor = NSColor.systemYellow
        case .suggested:
            statusLabel.textColor = NSColor.white.withAlphaComponent(0.85)
            statusLabel.stringValue = message ?? "↩ accept"
            iconView.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: nil)
            iconView.contentTintColor = NSColor.systemGreen
        case .accepted:
            statusLabel.textColor = NSColor.white.withAlphaComponent(0.95)
            statusLabel.stringValue = message ?? "↩ send"
            iconView.image = NSImage(systemSymbolName: "return", accessibilityDescription: nil)
            iconView.contentTintColor = NSColor.systemBlue
        case .error:
            statusLabel.textColor = NSColor.systemRed
            statusLabel.stringValue = message ?? "error"
            iconView.image = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: nil)
            iconView.contentTintColor = NSColor.systemRed
        }
    }

    func applyConversion(_ converted: String, original: String) {
        originalASCIIBeforeSuggestion = original
        lastSuggestionForOriginal = converted
        textField.stringValue = converted
        setState(.suggested)
        recomputeWidth(animated: true)
    }

    /// User types after a suggestion was shown — drop suggestion state.
    private func invalidateSuggestion() {
        lastSuggestionForOriginal = nil
        originalASCIIBeforeSuggestion = ""
    }

    // MARK: - Presentation

    private func present() {
        recomputeWidth(animated: false)
        alphaValue = 0
        contentView?.layer?.setAffineTransform(CGAffineTransform(scaleX: 0.92, y: 0.92))
        makeKeyAndOrderFront(nil)
        // Ensure the field editor receives input.
        makeFirstResponder(textField)

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.32
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.34, 1.56, 0.64, 1.0)
            ctx.allowsImplicitAnimation = true
            animator().alphaValue = 1
            contentView?.layer?.setAffineTransform(.identity)
        }
    }

    func dismissAnimated(completion: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.20
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            ctx.allowsImplicitAnimation = true
            animator().alphaValue = 0
            contentView?.layer?.setAffineTransform(CGAffineTransform(scaleX: 0.92, y: 0.92))
        }, completionHandler: { [weak self] in
            self?.orderOut(nil)
            self?.contentView?.layer?.setAffineTransform(.identity)
            completion?()
        })
    }

    private func recomputeWidth(animated: Bool) {
        let measured = measuredWidth(for: textField.stringValue)
        let target = max(minWidth, min(maxWidth, measured))
        guard abs(widthConstraint.constant - target) > 0.5 else {
            updateFrameForWidth(widthConstraint.constant, animated: false)
            return
        }
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                ctx.allowsImplicitAnimation = true
                widthConstraint.animator().constant = target
                updateFrameForWidth(target, animated: true)
                contentView?.layoutSubtreeIfNeeded()
            }
        } else {
            widthConstraint.constant = target
            updateFrameForWidth(target, animated: false)
        }
    }

    private func measuredWidth(for text: String) -> CGFloat {
        let font = textField.font ?? NSFont.systemFont(ofSize: 17, weight: .medium)
        let display = text.isEmpty ? "type pinyin, pause to convert" : text
        let textWidth = (display as NSString).size(withAttributes: [.font: font]).width
        // 18 left + 22 icon + 12 gap + 12 gap + ~80 status + 18 right = ~162
        return ceil(textWidth) + 162 + 16
    }

    private func updateFrameForWidth(_ width: CGFloat, animated: Bool) {
        guard let screen = NSScreen.main else { return }
        let screenFrame = screen.visibleFrame
        let x = screenFrame.midX - width / 2
        let y = screenFrame.minY + 96
        let newFrame = NSRect(x: x, y: y, width: width, height: panelHeight)
        setFrame(newFrame, display: true, animate: animated)
    }

    // MARK: - NSTextFieldDelegate

    func controlTextDidChange(_ obj: Notification) {
        // If user edits while a suggestion is showing, drop suggestion state.
        if state == .suggested || state == .accepted {
            invalidateSuggestion()
            setState(.typing)
        }
        recomputeWidth(animated: true)
        inputDelegate?.panelTextDidChange(textField.stringValue)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            inputDelegate?.panelDidPressEnter()
            return true
        }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            inputDelegate?.panelDidCancel()
            return true
        }
        return false
    }
}

/// NSTextField subclass that shows a visible insertion-point caret on the
/// dark capsule background.
private final class EditableTextField: NSTextField {
    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok, let editor = currentEditor() as? NSTextView {
            editor.insertionPointColor = .white
            editor.selectedTextAttributes = [
                .backgroundColor: NSColor.white.withAlphaComponent(0.25),
                .foregroundColor: NSColor.white
            ]
        }
        return ok
    }
}
