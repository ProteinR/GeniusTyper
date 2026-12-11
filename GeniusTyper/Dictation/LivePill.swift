import AppKit

/// The dictation pill with the words in it (chosen 2026-12-11 from web mockups,
/// `docs/mockups/live-text-dot.html` № 6, `live-text-wait.html` № 2 and `live-text-erase.html`):
/// one dark pill, a red dot that breathes with the voice, and the words beside it.
///
/// - Before the first word: seven small bars run in a quick wave ("you can speak"), and follow
///   the voice once it is heard.
/// - The first word: the bars are erased right to left at the letters' rate, through the prism
///   the other way round (their red and blue part and fade), then the word is written left to
///   right (`LiveTextView`).
/// - The pill grows with the letters up to `maxWidth`, then into a second line (taller); older
///   lines scroll up.
/// - "Распознаю…": the dot turns grey, the words turn white; with no words yet, the text
///   "Распознаю…" takes the bars' place.
///
/// Used while recording and transcribing when the words are on and the local model makes them
/// (`Indicator`); otherwise the pill with the chosen level style. Core Animation layers only; one
/// 60 fps timer while shown moves the dot, the bars and the pill's size, nothing is redrawn.
@MainActor
final class LivePillView: NSView {
    static let maxWidth: CGFloat = 200
    static let oneLine: CGFloat = 38
    static let twoLines: CGFloat = 56
    /// Room around the pill for its shadow.
    static let margin: CGFloat = 12
    static var size: NSSize { NSSize(width: maxWidth + 2 * margin, height: twoLines + 2 * margin) }

    private static let padLeft: CGFloat = 12
    private static let dotBox: CGFloat = 12
    private static let gap: CGFloat = 8
    private static let padRight: CGFloat = 14
    private static var textLeft: CGFloat { padLeft + dotBox + gap }
    private static var lineWidth: CGFloat { maxWidth - textLeft - padRight }
    private static let barCount = 7
    private static let barStep: CGFloat = 4
    private static let barWidth: CGFloat = 2
    private static var barsWidth: CGFloat { CGFloat(barCount - 1) * barStep + barWidth }
    /// The bars are erased at the letters' rate.
    private static let eraseRate: Double = 22
    private static let eraseDuration: CFTimeInterval = 0.25
    private static let white = NSColor(white: 0.95, alpha: 1).cgColor
    private static let red = NSColor.systemRed.cgColor
    private static let font = NSFont.systemFont(ofSize: 13, weight: .medium)

    private let body = CALayer()
    private let dot = CALayer()
    private var bars: [CALayer] = []
    private let text = LiveTextView(lineWidth: LivePillView.lineWidth)
    private var status: CATextLayer?
    private var timer: Timer?
    private var width: CGFloat
    private var height = LivePillView.oneLine
    private var level: CGFloat = 0
    private var target: CGFloat = 0
    /// When the bars started to be erased (the first words came); nil before.
    private var erasedAt: CFTimeInterval?
    private var transcribing = false
    private let started = CACurrentMediaTime()

    init() {
        width = Self.textLeft + Self.barsWidth + Self.padRight
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        wantsLayer = true
        layerUsesCoreImageFilters = true
        body.backgroundColor = NSColor(white: 0.09, alpha: 0.96).cgColor
        body.borderWidth = 1
        body.borderColor = NSColor(white: 1, alpha: 0.12).cgColor
        body.shadowColor = NSColor.black.cgColor
        body.shadowOpacity = 0.35
        body.shadowRadius = 7
        body.shadowOffset = CGSize(width: 0, height: -3)
        layer?.addSublayer(body)
        dot.backgroundColor = Self.red
        dot.bounds = CGRect(x: 0, y: 0, width: 7, height: 7)
        dot.cornerRadius = 3.5
        dot.shadowColor = Self.red
        dot.shadowOffset = .zero
        body.addSublayer(dot)
        for _ in 0..<Self.barCount {
            let bar = CALayer()
            bar.backgroundColor = Self.white
            bar.cornerRadius = Self.barWidth / 2
            body.addSublayer(bar)
            bars.append(bar)
        }
        addSubview(text)
        layout(now: CACurrentMediaTime())
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.step() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    required init?(coder: NSCoder) { fatalError() }

    /// The timer holds this view weakly but must be stopped when the pill goes.
    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// The voice's loudness on the bars' scale, 0…1 (`LevelScale.loudness`).
    func push(_ loudness: CGFloat) {
        target = transcribing ? 0 : loudness
    }

    /// What was said so far.
    func update(_ words: String) {
        guard !words.isEmpty else { return }
        let now = CACurrentMediaTime()
        if erasedAt == nil {
            erasedAt = now
            eraseBars(from: now)
            text.delayWriting(until: now + Double(Self.barCount) / Self.eraseRate + 0.06)
        }
        text.update(words)
    }

    /// The recording is over: the words turn white, the dot grey; no words yet → "Распознаю…".
    func transcribe() {
        transcribing = true
        target = 0
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.3)
        dot.backgroundColor = NSColor(white: 0.8, alpha: 1).cgColor
        dot.shadowOpacity = 0
        CATransaction.commit()
        text.settle()
        guard text.isEmpty else { return }
        bars.forEach { $0.removeFromSuperlayer() }
        bars.removeAll()
        let label = CATextLayer()
        label.string = String(localized: "Распознаю…")
        label.font = Self.font
        label.fontSize = Self.font.pointSize
        label.foregroundColor = NSColor(white: 0.95, alpha: 0.75).cgColor
        label.contentsScale = window?.backingScaleFactor ?? 2
        let size = NSAttributedString(string: String(localized: "Распознаю…"), attributes: [.font: Self.font]).size()
        label.bounds = CGRect(x: 0, y: 0, width: ceil(size.width) + 1, height: ceil(size.height))
        body.addSublayer(label)
        status = label
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        status?.contentsScale = window?.backingScaleFactor ?? 2
    }

    // MARK: - Every frame

    private func step() {
        let now = CACurrentMediaTime()
        // Quick up, slower down, as the mockup's.
        level += (target - level) * (1 - exp(-1.0 / 60 / (target > level ? 0.03 : 0.09)))
        layout(now: now)
    }

    private func layout(now: CFTimeInterval) {
        let shown = text.shown(at: now)
        let wantWidth: CGFloat
        let wantHeight: CGFloat
        if let status {
            wantWidth = Self.textLeft + status.bounds.width + Self.padRight
            wantHeight = Self.oneLine
        } else if shown.width > 0 {
            wantWidth = shown.lines > 1 ? Self.maxWidth : min(Self.maxWidth, Self.textLeft + shown.width + Self.padRight)
            wantHeight = shown.lines > 1 ? Self.twoLines : Self.oneLine
        } else {
            wantWidth = Self.textLeft + Self.barsWidth + Self.padRight
            wantHeight = Self.oneLine
        }
        width += (wantWidth - width) * (1 - exp(-1.0 / 60 / 0.06))
        height += (wantHeight - height) * (1 - exp(-1.0 / 60 / 0.1))
        if abs(wantWidth - width) < 0.2 { width = wantWidth }
        if abs(wantHeight - height) < 0.2 { height = wantHeight }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let frame = CGRect(x: ((bounds.width - width) / 2).rounded(), y: Self.margin, width: width.rounded(), height: height.rounded())
        if body.frame != frame {
            body.frame = frame
            body.cornerRadius = min(frame.height, Self.oneLine) / 2
            body.shadowPath = CGPath(roundedRect: body.bounds, cornerWidth: body.cornerRadius, cornerHeight: body.cornerRadius, transform: nil)
        }
        let midY = frame.height / 2
        // The dot breathes: bigger and glowing with the voice.
        dot.position = CGPoint(x: Self.padLeft + Self.dotBox / 2, y: midY)
        if !transcribing {
            dot.transform = CATransform3DMakeScale(1 + 0.6 * level, 1 + 0.6 * level, 1)
            dot.shadowOpacity = Float(0.9 * level)
            dot.shadowRadius = 3 + 7 * level
        }
        // The bars: a running wave in silence, the voice when heard; frozen while erased.
        if erasedAt == nil {
            let voice = min(1, level * 3)
            let t = now - started
            for (i, bar) in bars.enumerated() {
                let run = 0.5 + 0.5 * sin(t * 11 - Double(i) * 0.85)
                let idle = 2.5 + 7 * run
                let loud = 3 + 15 * Double(level) * (0.55 + 0.45 * sin(t * (9 + Double(i) * 2.3) + Double(i)))
                let h = max(2, idle * (1 - voice) + loud * voice)
                bar.frame = CGRect(x: Self.textLeft + CGFloat(i) * Self.barStep, y: midY - h / 2, width: Self.barWidth, height: h)
            }
        }
        status?.position = CGPoint(x: Self.textLeft + (status?.bounds.width ?? 0) / 2, y: midY)
        CATransaction.commit()
        // The text area is the pill's right part; its lines hang from the pill's top.
        let textFrame = NSRect(x: frame.minX + Self.textLeft, y: frame.minY, width: Self.lineWidth, height: frame.height)
        if text.frame != textFrame { text.frame = textFrame }
    }

    /// Right to left, one bar every letter's time: its red and blue part, it fades, it goes.
    private func eraseBars(from start: CFTimeInterval) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (i, bar) in bars.enumerated() {
            let time = start + Double(Self.barCount - 1 - i) / Self.eraseRate
            for k in 0..<3 {
                let part = CALayer()
                part.frame = bar.frame
                part.cornerRadius = bar.cornerRadius
                part.backgroundColor = CGColor(srgbRed: k == 0 ? 0.95 : 0, green: k == 1 ? 0.95 : 0, blue: k == 2 ? 0.95 : 0, alpha: 1)
                part.compositingFilter = "screenBlendMode"
                part.opacity = 0
                let sign: CGFloat = k == 0 ? 1 : k == 2 ? -1 : 0
                let move = CABasicAnimation(keyPath: "transform.translation")
                move.fromValue = NSValue(size: .zero)
                move.toValue = NSValue(size: NSSize(width: sign * 10, height: -sign * 2.5))
                // As a letter's colours converge, the other way round: slow at first, then apart.
                move.timingFunction = CAMediaTimingFunction(controlPoints: 0.7, 0, 0.75, 0.1)
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = 1
                fade.toValue = 0
                let group = CAAnimationGroup()
                group.animations = [move, fade]
                group.beginTime = time
                group.duration = Self.eraseDuration
                part.add(group, forKey: "erase")
                body.addSublayer(part)
            }
            // The white bar itself goes the moment its colours start to part.
            let hide = CABasicAnimation(keyPath: "opacity")
            hide.fromValue = 1
            hide.toValue = 1
            hide.duration = time - start
            bar.opacity = 0
            bar.add(hide, forKey: "wait")
        }
        CATransaction.commit()
        let parts = body.sublayers?.filter { $0.animation(forKey: "erase") != nil } ?? []
        let bars = self.bars
        self.bars = []
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(Self.barCount) / Self.eraseRate + Self.eraseDuration + 0.1) {
            parts.forEach { $0.removeFromSuperlayer() }
            bars.forEach { $0.removeFromSuperlayer() }
        }
    }
}
