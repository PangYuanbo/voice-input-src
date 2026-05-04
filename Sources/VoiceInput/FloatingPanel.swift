import AppKit

final class FloatingPanel: NSPanel {
    private let containerView = NSVisualEffectView()
    private let waveform = WaveformView()
    private let label = NSTextField(labelWithString: "")
    private var widthConstraint: NSLayoutConstraint!
    private let minWidth: CGFloat = 160
    private let maxWidth: CGFloat = 560
    private let panelHeight: CGFloat = 56
    private let cornerRadius: CGFloat = 28
    private let waveSize = NSSize(width: 44, height: 32)

    init() {
        let initialFrame = NSRect(x: 0, y: 0, width: 240, height: 56)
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
        ignoresMouseEvents = true
        isMovableByWindowBackground = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        animationBehavior = .none

        setupContent()
    }

    private func setupContent() {
        let content = NSView(frame: NSRect(origin: .zero, size: NSSize(width: 240, height: panelHeight)))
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

        waveform.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(waveform)

        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = NSFont.systemFont(ofSize: 15, weight: .medium)
        label.textColor = .white
        label.lineBreakMode = .byTruncatingHead
        label.maximumNumberOfLines = 1
        label.alignment = .left
        label.cell?.usesSingleLineMode = true
        containerView.addSubview(label)

        widthConstraint = content.widthAnchor.constraint(equalToConstant: 240)

        NSLayoutConstraint.activate([
            content.heightAnchor.constraint(equalToConstant: panelHeight),
            widthConstraint,

            containerView.topAnchor.constraint(equalTo: content.topAnchor),
            containerView.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            containerView.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            containerView.trailingAnchor.constraint(equalTo: content.trailingAnchor),

            waveform.leadingAnchor.constraint(equalTo: containerView.leadingAnchor, constant: 16),
            waveform.centerYAnchor.constraint(equalTo: containerView.centerYAnchor),
            waveform.widthAnchor.constraint(equalToConstant: waveSize.width),
            waveform.heightAnchor.constraint(equalToConstant: waveSize.height),

            label.leadingAnchor.constraint(equalTo: waveform.trailingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: containerView.trailingAnchor, constant: -20),
            label.centerYAnchor.constraint(equalTo: containerView.centerYAnchor),
        ])
    }

    func setText(_ text: String) {
        label.stringValue = text
        let measured = measuredWidth(for: text)
        let newWidth = max(minWidth, min(maxWidth, measured))
        guard abs(widthConstraint.constant - newWidth) > 0.5 else { return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.25
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            ctx.allowsImplicitAnimation = true
            widthConstraint.animator().constant = newWidth
            updateFrameForWidth(newWidth, animated: true)
            contentView?.layoutSubtreeIfNeeded()
        }
    }

    func setStatusText(_ text: String) {
        label.stringValue = text
    }

    func updateAudioLevel(_ level: Float) {
        waveform.setLevel(level)
    }

    func presentAtBottomCenter() {
        let initialWidth: CGFloat = max(minWidth, 240)
        widthConstraint.constant = initialWidth
        updateFrameForWidth(initialWidth, animated: false)

        // Spring in: scale + fade
        alphaValue = 0
        contentView?.layer?.setAffineTransform(CGAffineTransform(scaleX: 0.9, y: 0.9))
        orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.35
            ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.34, 1.56, 0.64, 1.0)
            ctx.allowsImplicitAnimation = true
            animator().alphaValue = 1
            contentView?.layer?.setAffineTransform(.identity)
        }
    }

    func dismissAnimated(completion: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.22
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

    private func measuredWidth(for text: String) -> CGFloat {
        let font = label.font ?? NSFont.systemFont(ofSize: 15, weight: .medium)
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        let displayText = text.isEmpty ? " " : text
        let textWidth = (displayText as NSString)
            .size(withAttributes: attrs).width
        // padding: 16 left + waveform 44 + gap 12 + right padding 20 = 92
        return ceil(textWidth) + 92 + 8
    }

    private func updateFrameForWidth(_ width: CGFloat, animated: Bool) {
        guard let screen = NSScreen.main else { return }
        let screenFrame = screen.visibleFrame
        let x = screenFrame.midX - width / 2
        let y = screenFrame.minY + 80
        let newFrame = NSRect(x: x, y: y, width: width, height: panelHeight)
        setFrame(newFrame, display: true, animate: animated)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
