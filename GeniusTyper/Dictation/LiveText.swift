import AppKit

/// Words of the dictation as they are spoken (asked 2026-12-11, "as in Telegram on the iPhone"):
/// while recording, the local model transcribes what was said so far every ~0.6 s
/// (`Dictation.previewLoop`), and the pill (`LivePillView`) shows the last two lines. New words are
/// written letter by letter, each letter born split into red, green and blue that converge, as
/// through a prism (chosen 2026-12-11 from web mockups, `docs/mockups/live-text-prism.html`, № 4;
/// the whole-word prism, a prism wave and Telegram's blur were tried in the app and dropped). Only a
/// preview: the text pasted is still the transcription of the whole recording.
///
/// `LiveWords` is the comparison of two transcripts, pure and tested; `LiveTextView` draws.
enum LiveWords {
    static func split(_ text: String) -> [String] {
        text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }

    /// A word for comparing: lower case, е for ё, no punctuation (the model adds a comma or a
    /// capital as the phrase goes on: the word stays, its text is just updated).
    static func key(_ word: String) -> String {
        word.lowercased().replacingOccurrences(of: "ё", with: "е")
            .unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }
            .map(String.init).joined()
    }

    /// How many words at the start of `old` the new transcript keeps; the rest are new.
    static func kept(_ old: [String], _ new: [String]) -> Int {
        var count = 0
        while count < old.count, count < new.count, key(old[count]) == key(new[count]) { count += 1 }
        return count
    }
}

/// The words inside the pill (no background of its own: `LivePillView` draws the pill). Its frame
/// is the text area; the lines hang from its top. Core Animation only, nothing redrawn while it moves: a settled word is
/// one `CATextLayer`; a letter coming in is three, its red, green and blue, laid over each other
/// with the screen blend (together they make its colour) and moved apart and back. When a word's
/// letters are all in, they become one layer again, so a long dictation keeps one layer a word.
final class LiveTextView: NSView {
    static let maxLines = 2
    static let lineHeight: CGFloat = 18
    /// From the pill's top to the first line; a line scrolled up fades out in it.
    static let paddingY: CGFloat = 10
    private static let font = NSFont.systemFont(ofSize: 13, weight: .medium)
    private static let white = NSColor(white: 0.95, alpha: 1)
    /// A word the model may still change: Telegram's blue, lighter for the dark card.
    private static let blue = NSColor(red: 0.42, green: 0.69, blue: 1, alpha: 1)
    /// A word stays blue this long after it came in, then turns white (`fade`). It was 1 s and
    /// 0.6 s: while dictating on, nearly every word in the narrow pill was blue (2026-12-11).
    private static let hold: CFTimeInterval = 0.3
    private static let fade: CFTimeInterval = 0.4
    /// How far apart a letter's colours start (points; the vertical shift is a quarter of it), and
    /// how long they take to converge: ~2–3 letters behind the writing edge.
    private static let letterOffset: CGFloat = 10
    private static let letterConverge: CFTimeInterval = 0.25
    /// Letters written a second, more when the speech is ahead.
    private static let letterRate: Double = 22

    private struct Word {
        var text: String
        let layer: CALayer
        var size: CGSize
        /// When it was (or will be) first seen: its blue → white counts from there.
        var shown: CFTimeInterval
        /// Still three layers per letter until then.
        var settlesAt: CFTimeInterval
        var isSettled = false
        /// Where it is set (top-left in `content`) and on which line.
        var origin = CGPoint.zero
        var line = 0
        /// When its letters appear: the first at `letterStart`, then one every `letterInterval`;
        /// `letterXs` are where they start.
        var letterStart: CFTimeInterval = 0
        var letterInterval: Double = 0
        var letterXs: [CGFloat] = []
    }

    private var words: [Word] = []
    private let clip = CALayer()
    private let content = CALayer()
    private let topFade = CAGradientLayer()
    private var lines = 1
    /// How far the lines are scrolled up (only the last `maxLines` are shown).
    private var scroll: CGFloat = 0
    /// The text is cut this far below the pill's top: a line scrolled up goes under it, not into
    /// the pill's top padding.
    private static let topCut = paddingY - 2
    private var scale: CGFloat = 2
    /// When the next letter may appear.
    private var writingEdge: CFTimeInterval = 0
    private var settleWork: DispatchWorkItem?

    /// Where the lines wrap.
    let lineWidth: CGFloat

    var isEmpty: Bool { words.isEmpty }

    init(lineWidth: CGFloat) {
        self.lineWidth = lineWidth
        super.init(frame: NSRect(x: 0, y: 0, width: lineWidth, height: 38))
        wantsLayer = true
        // The prism's screen blend is a Core Image compositing filter.
        layerUsesCoreImageFilters = true
        clip.masksToBounds = true
        clip.isGeometryFlipped = true
        clip.addSublayer(content)
        topFade.colors = [NSColor.black.cgColor, NSColor.black.cgColor, NSColor.clear.cgColor]
        clip.mask = topFade
        layer?.addSublayer(clip)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        scale = window?.backingScaleFactor ?? 2
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // A little wider than the text, so the colours of a letter at an end are not cut.
        clip.frame = CGRect(x: -6, y: 0, width: bounds.width + 12, height: max(0, bounds.height - Self.topCut))
        content.frame.origin = CGPoint(x: 6, y: -scroll - Self.topCut)
        topFade.frame = clip.bounds
        // The mask is not flipped with the clip: location 1 is its top. The top 4 pt fade.
        topFade.locations = [0, NSNumber(value: Double(1 - 4 / max(1, clip.bounds.height))), 1]
        CATransaction.commit()
    }

    /// The newest transcript so far. Words it keeps stay where they are (their text updated when
    /// only a comma or a capital changed), the rest go, the new ones are written letter by letter.
    func update(_ text: String) {
        let new = LiveWords.split(text)
        let kept = LiveWords.kept(words.map(\.text), new)
        let now = CACurrentMediaTime()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for word in words[kept...] { disappear(word.layer) }
        words.removeSubrange(kept...)
        for index in words.indices where words[index].text != new[index] {
            words[index].text = new[index]
            words[index].size = Self.size(of: new[index])
            // Its letters are redrawn as one settled layer with the new text.
            settle(index, now: now)
        }
        let firstNew = words.count
        for text in new[kept...] {
            words.append(Word(text: text, layer: CALayer(), size: Self.size(of: text), shown: now, settlesAt: now))
            content.addSublayer(words[words.count - 1].layer)
        }
        CATransaction.commit()

        let positions = layoutWords()
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.2)
        for (index, word) in words.enumerated() {
            words[index].origin = positions[index].point
            words[index].line = positions[index].line
            let frame = CGRect(origin: positions[index].point, size: word.size)
            if index < firstNew {
                word.layer.frame = frame
            } else {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                word.layer.frame = frame
                CATransaction.commit()
            }
        }
        // Only the last lines are shown: the rest scroll up, under the faded top.
        scroll = CGFloat(max(0, lines - Self.maxLines)) * Self.lineHeight
        content.frame = CGRect(x: 6, y: -scroll - Self.topCut, width: lineWidth, height: CGFloat(lines) * Self.lineHeight + 2 * Self.paddingY)
        CATransaction.commit()

        // The speech may run ahead of the writing: it catches up faster then.
        let pending = new[kept...].reduce(0) { $0 + $1.count + 1 }
        let interval = 1 / min(60, Self.letterRate + 1.5 * Double(pending))
        if writingEdge < now { writingEdge = now }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for index in firstNew..<words.count {
            appearLetters(index, from: writingEdge, interval: interval)
            writingEdge += Double(words[index].text.count + 1) * interval
        }
        CATransaction.commit()
        scheduleSettle()
    }

    /// The first letters wait until then (the pill's bars are erased first).
    func delayWriting(until time: CFTimeInterval) {
        writingEdge = max(writingEdge, time)
    }

    /// How far the letters shown at `now` reach on the last line with any (points, from the text
    /// area's left), and how many lines they take: the pill grows with them.
    func shown(at now: CFTimeInterval) -> (width: CGFloat, lines: Int) {
        var width: CGFloat = 0, line = -1
        for word in words where word.letterStart <= now {
            let count = word.letterInterval > 0 ? min(word.letterXs.count, Int((now - word.letterStart) / word.letterInterval) + 1) : word.letterXs.count
            let right = word.origin.x + (count >= word.letterXs.count ? word.size.width : word.letterXs[count])
            if word.line > line { line = word.line; width = 0 }
            if word.line == line { width = max(width, right) }
        }
        return (width, line + 1)
    }

    /// The recording is over: no word changes any more, the blue ones turn white now and the
    /// letters still to come appear at once.
    func settle() {
        let now = CACurrentMediaTime()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for index in words.indices where words[index].settlesAt > now || now - words[index].shown < Self.hold + Self.fade {
            // Its blue → white starts now.
            words[index].shown = now - Self.hold
            settle(index, now: now)
        }
        CATransaction.commit()
    }

    // MARK: - Layout

    /// Where each word goes (top-left, in `content`, flipped) and on which line, wrapping at
    /// `lineWidth`; sets `lines`.
    private func layoutWords() -> [(point: CGPoint, line: Int)] {
        let space = Self.size(of: " ").width
        var x: CGFloat = 0, line = 0
        var positions: [(point: CGPoint, line: Int)] = []
        for word in words {
            if x > 0, x + word.size.width > lineWidth {
                line += 1
                x = 0
            }
            positions.append((CGPoint(x: x, y: Self.paddingY + CGFloat(line) * Self.lineHeight), line))
            x += word.size.width + space
        }
        lines = line + 1
        return positions
    }

    // MARK: - Layers

    private func glyphs(_ text: String, color: NSColor) -> CATextLayer {
        let layer = CATextLayer()
        layer.string = text
        layer.font = Self.font
        layer.fontSize = Self.font.pointSize
        layer.foregroundColor = color.cgColor
        layer.contentsScale = scale
        layer.truncationMode = .none
        layer.frame = CGRect(origin: .zero, size: Self.size(of: text))
        return layer
    }

    /// One colour of `color`: red, green or blue alone.
    private static func channel(_ color: NSColor, _ k: Int) -> CGColor {
        let c = color.usingColorSpace(.sRGB) ?? color
        return CGColor(srgbRed: k == 0 ? c.redComponent : 0, green: k == 1 ? c.greenComponent : 0,
                       blue: k == 2 ? c.blueComponent : 0, alpha: 1)
    }

    /// Blue → white from `shown`, on a layer of the whole colour or of one channel.
    private func addColor(_ layer: CATextLayer, shown: CFTimeInterval, channel k: Int? = nil) {
        let pick = { (color: NSColor) in k.map { Self.channel(color, $0) } ?? color.cgColor }
        layer.foregroundColor = pick(Self.white)
        let color = CABasicAnimation(keyPath: "foregroundColor")
        color.fromValue = pick(Self.blue)
        color.toValue = pick(Self.white)
        color.beginTime = shown + Self.hold
        color.duration = Self.fade
        color.fillMode = .backwards
        layer.add(color, forKey: "color")
    }

    /// `text` as three layers, red, green and blue, screened together at `origin` in `parent`;
    /// each starts `offset` apart (red right and up, blue left and down) and converges from `time`.
    private func prism(_ text: String, in parent: CALayer, at origin: CGPoint, shown: CFTimeInterval,
                       offset: CGFloat, time: CFTimeInterval, duration: CFTimeInterval) {
        for k in 0..<3 {
            let layer = glyphs(text, color: Self.white)
            layer.frame.origin = origin
            layer.compositingFilter = "screenBlendMode"
            addColor(layer, shown: shown, channel: k)
            if k != 1 {
                let sign: CGFloat = k == 0 ? 1 : -1
                let move = CABasicAnimation(keyPath: "transform.translation")
                move.fromValue = NSValue(size: NSSize(width: sign * offset, height: -sign * offset * 0.25))
                move.toValue = NSValue(size: .zero)
                move.beginTime = time
                move.duration = duration
                move.fillMode = .backwards
                // Fast at first, then settling, as the mockup's (1 − t)².
                move.timingFunction = CAMediaTimingFunction(controlPoints: 0.25, 0.9, 0.3, 1)
                layer.add(move, forKey: "prism")
            }
            parent.addSublayer(layer)
        }
    }

    /// Letters appear one by one from `start`, each split into colours that converge.
    private func appearLetters(_ index: Int, from start: CFTimeInterval, interval: Double) {
        let word = words[index]
        words[index].shown = start
        let letters = Self.letters(word.text)
        words[index].letterStart = start
        words[index].letterInterval = interval
        words[index].letterXs = letters.map(\.0)
        var time = start
        for (x, letter) in letters {
            let holder = CALayer()
            holder.frame = word.layer.bounds
            prism(letter, in: holder, at: CGPoint(x: x, y: 0), shown: start, offset: Self.letterOffset,
                  time: time, duration: Self.letterConverge)
            let show = CABasicAnimation(keyPath: "opacity")
            show.fromValue = 0
            show.toValue = 0
            show.beginTime = start - 0.001
            show.duration = time - start + 0.001
            show.fillMode = .backwards
            holder.add(show, forKey: "in")
            word.layer.addSublayer(holder)
            time += interval
        }
        words[index].settlesAt = time + Self.letterConverge
    }

    /// The letters of `text` with where each starts (points), as the word is set.
    private static func letters(_ text: String) -> [(CGFloat, String)] {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        return text.indices.map { index in
            let offset = text.utf16.distance(from: text.utf16.startIndex, to: index.samePosition(in: text.utf16) ?? text.utf16.startIndex)
            return (CTLineGetOffsetForStringIndex(line, offset, nil), String(text[index]))
        }
    }

    /// The word as one layer again: its animation is over, or its text changed.
    private func settle(_ index: Int, now: CFTimeInterval) {
        let word = words[index]
        word.layer.sublayers?.forEach { $0.removeFromSuperlayer() }
        word.layer.removeAnimation(forKey: "in")
        let glyphs = glyphs(word.text, color: Self.white)
        if now - word.shown < Self.hold + Self.fade { addColor(glyphs, shown: word.shown) }
        word.layer.addSublayer(glyphs)
        words[index].settlesAt = now
        words[index].isSettled = true
        // All of it shows now (its letters may have been still to come).
        words[index].letterStart = min(words[index].letterStart, now)
        words[index].letterInterval = 0
    }

    /// Words become one layer each once their letters are all in.
    private func scheduleSettle() {
        settleWork?.cancel()
        guard let next = words.map(\.settlesAt).filter({ $0 > CACurrentMediaTime() }).max() else {
            settleAll()
            return
        }
        let work = DispatchWorkItem { [weak self] in self?.settleAll() }
        settleWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (next - CACurrentMediaTime()) + 0.05, execute: work)
    }

    private func settleAll() {
        let now = CACurrentMediaTime()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for index in words.indices where words[index].settlesAt <= now && !words[index].isSettled {
            settle(index, now: now)
        }
        CATransaction.commit()
    }

    /// A word the model took back: fades out quickly, then goes.
    private func disappear(_ layer: CALayer) {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = layer.presentation()?.opacity ?? 1
        fade.toValue = 0
        fade.duration = 0.15
        layer.opacity = 0
        layer.add(fade, forKey: "out")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { layer.removeFromSuperlayer() }
    }

    private static func size(of text: String) -> CGSize {
        let size = NSAttributedString(string: text, attributes: [.font: font]).size()
        return CGSize(width: ceil(size.width) + 1, height: lineHeight)
    }
}
