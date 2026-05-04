import AppKit
import QuartzCore

final class WaveformView: NSView {
    private let barCount = 5
    private let weights: [CGFloat] = [0.5, 0.8, 1.0, 0.75, 0.55]
    private var bars: [CALayer] = []
    private var envelopes: [CGFloat]
    private let attack: CGFloat = 0.4
    private let release: CGFloat = 0.15
    private var displayLink: CVDisplayLink?
    private var targetLevel: CGFloat = 0
    private let levelLock = NSLock()

    override init(frame frameRect: NSRect) {
        envelopes = Array(repeating: 0.05, count: 5)
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        buildBars()
        startDisplayLink()
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit {
        if let dl = displayLink {
            CVDisplayLinkStop(dl)
        }
    }

    override func layout() {
        super.layout()
        layoutBars()
    }

    func setLevel(_ value: Float) {
        levelLock.lock()
        targetLevel = CGFloat(max(0, min(1, value)))
        levelLock.unlock()
    }

    private func buildBars() {
        bars.forEach { $0.removeFromSuperlayer() }
        bars.removeAll()
        let color = NSColor.white.withAlphaComponent(0.95).cgColor
        for _ in 0..<barCount {
            let bar = CALayer()
            bar.backgroundColor = color
            bar.cornerRadius = 1.5
            bar.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            layer?.addSublayer(bar)
            bars.append(bar)
        }
        layoutBars()
    }

    private func layoutBars() {
        let w = bounds.width
        let h = bounds.height
        let barWidth: CGFloat = 3
        let spacing = (w - CGFloat(barCount) * barWidth) / CGFloat(barCount + 1)
        for (i, bar) in bars.enumerated() {
            let x = spacing + CGFloat(i) * (barWidth + spacing) + barWidth / 2
            let env = envelopes[i]
            let weight = weights[i]
            let barHeight = max(3, h * env * weight)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            bar.bounds = CGRect(x: 0, y: 0, width: barWidth, height: barHeight)
            bar.position = CGPoint(x: x, y: h / 2)
            CATransaction.commit()
        }
    }

    private func startDisplayLink() {
        var link: CVDisplayLink?
        CVDisplayLinkCreateWithActiveCGDisplays(&link)
        guard let link else { return }
        displayLink = link
        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        CVDisplayLinkSetOutputCallback(link, { _, _, _, _, _, ctx in
            guard let ctx else { return kCVReturnSuccess }
            let view = Unmanaged<WaveformView>.fromOpaque(ctx).takeUnretainedValue()
            DispatchQueue.main.async { view.tick() }
            return kCVReturnSuccess
        }, userInfo)
        CVDisplayLinkStart(link)
    }

    private func tick() {
        levelLock.lock()
        let target = targetLevel
        levelLock.unlock()

        for i in 0..<barCount {
            let jitter = CGFloat.random(in: -0.04...0.04)
            let desired = max(0.05, min(1.0, target + jitter))
            let current = envelopes[i]
            let coeff: CGFloat = desired > current ? attack : release
            envelopes[i] = current + (desired - current) * coeff
        }
        layoutBars()
    }
}
