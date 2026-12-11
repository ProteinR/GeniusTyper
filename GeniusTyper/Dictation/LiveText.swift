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

/// Which audio the next preview transcribes (pure, tested). Each preview cost ~10 ms of CPU per
/// second recorded (measured 2026-12-11: 10 s 0.1 s, 60 s 0.6 s): a minute of dictation kept a
/// core busy. So the model sees only the tail since a pause: once the tail is longer than
/// `tailLimit`, the speech up to the latest pause in it is transcribed once more and kept as
/// text, and the previews go on from that pause. No preview while nothing new was said.
/// Works on the recording's levels (`AudioRecorder.levels`, one per `levelChunk`, ~85 ms).
enum PreviewWindow {
    /// Chunks a second.
    static let rate = AudioRecorder.sampleRate / Double(AudioRecorder.levelChunk)
    /// The tail is cut at a pause once longer than this (seconds).
    static let tailLimit = 6.0
    /// … and at its quietest place once longer than this, pause or not.
    static let hardLimit = 20.0
    /// Over the background by this much is speech (4 dB on the levels' 40 dB scale, as
    /// `LevelScale.isSpeech`).
    static let speech: Float = 0.1

    /// The background: the quietest tenth of the recording.
    static func background(_ levels: [Float]) -> Float {
        guard !levels.isEmpty else { return 0 }
        let sorted = levels.sorted()
        return sorted[sorted.count / 10]
    }

    /// Whether anything was said in these chunks.
    static func hasSpeech(_ levels: ArraySlice<Float>, background: Float) -> Bool {
        levels.contains { $0 > background + speech }
    }

    /// Where to cut the tail that starts at chunk `start` (a chunk index), or nil: not yet. The
    /// latest pause (3 quiet chunks, ~0.25 s) at least 4 s after `start` and 1 s before the end,
    /// cut in its middle; past `hardLimit` without a pause, the quietest place.
    static func cut(_ levels: [Float], from start: Int, background: Float) -> Int? {
        let end = levels.count
        guard Double(end - start) > tailLimit * rate else { return nil }
        let low = start + Int(3 * rate), high = end - Int(rate) - 3
        guard low <= high else { return nil }
        let quiet = background + speech
        for i in stride(from: high, through: low, by: -1) where levels[i..<i + 3].allSatisfy({ $0 <= quiet }) {
            return i + 1
        }
        guard Double(end - start) > hardLimit * rate else { return nil }
        let quietest = (low...high).min { levels[$0..<$0 + 3].reduce(0, +) < levels[$1..<$1 + 3].reduce(0, +) }
        return quietest.map { $0 + 1 }
    }
}

/// Runs the previews of one dictation: what `PreviewWindow` says, through the local model.
@MainActor
final class LivePreviewer {
    private var levels: [Float] = []
    private var sent = 0
    /// The text of the audio before `keptEnd` (samples), transcribed once.
    private var kept = ""
    private var keptEnd = 0

    /// The text so far, or nil: nothing new to show (too little new audio, or silence). `count`
    /// samples are recorded; `read` gives a part of them (only the parts needed are copied).
    func next(count: Int, read: (Range<Int>) -> [Float]) async -> String? {
        guard count - sent >= Int(AudioRecorder.sampleRate * 0.3) else { return nil }
        let chunk = AudioRecorder.levelChunk
        let from = levels.count
        if count / chunk > from {
            levels += AudioRecorder.levels(of: read(from * chunk..<count / chunk * chunk))
        }
        let background = PreviewWindow.background(levels)
        let fresh = levels[min(levels.count, sent / chunk)...]
        sent = count
        guard PreviewWindow.hasSpeech(fresh, background: background) else { return nil }
        if let cut = PreviewWindow.cut(levels, from: keptEnd / chunk, background: background) {
            let end = cut * chunk
            guard let text = await EngineStore.shared.preview(read(keptEnd..<end)) else { return nil }
            kept = [kept, text.trimmingCharacters(in: .whitespacesAndNewlines)].filter { !$0.isEmpty }.joined(separator: " ")
            keptEnd = end
        }
        guard let tail = await EngineStore.shared.preview(read(keptEnd..<count)) else { return nil }
        return [kept, tail.trimmingCharacters(in: .whitespacesAndNewlines)].filter { !$0.isEmpty }.joined(separator: " ")
    }
}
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

    /// For each word of `new`, the word of `old` it keeps (nil: a new word). The longest run of
    /// words both have in the same order: a word the model changed in the middle is rewritten
    /// alone, the words after it stay (comparing only the start redrew the whole rest, 2026-12-11).
    static func match(_ old: [String], _ new: [String]) -> [Int?] {
        let a = old.map(key), b = new.map(key)
        guard !a.isEmpty, !b.isEmpty else { return Array(repeating: nil, count: b.count) }
        // lengths[i][j]: the longest common run of a[i...] and b[j...].
        var lengths = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in stride(from: a.count - 1, through: 0, by: -1) {
            for j in stride(from: b.count - 1, through: 0, by: -1) {
                lengths[i][j] = a[i] == b[j] ? lengths[i + 1][j + 1] + 1 : max(lengths[i + 1][j], lengths[i][j + 1])
            }
        }
        var result = [Int?](repeating: nil, count: b.count)
        var i = 0, j = 0
        while i < a.count, j < b.count {
            if a[i] == b[j] {
                result[j] = i
                i += 1
                j += 1
            } else if lengths[i + 1][j] >= lengths[i][j + 1] {
                i += 1
            } else {
                j += 1
            }
        }
        return result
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
    /// Nothing is written before then (`delayWriting`).
    private var holdUntil: CFTimeInterval = 0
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
        let matches = LiveWords.match(words.map(\.text), new)
        let now = CACurrentMediaTime()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let reused = Set(matches.compactMap { $0 })
        for (index, word) in words.enumerated() where !reused.contains(index) { disappear(word.layer) }
        let old = words
        words = []
        var fresh: [Int] = []
        for (index, text) in new.enumerated() {
            if let from = matches[index] {
                words.append(old[from])
                if old[from].text != text {
                    words[index].text = text
                    words[index].size = Self.size(of: text)
                    // Only a comma or a capital changed: redrawn as one settled layer.
                    settle(index, now: now)
                }
            } else {
                words.append(Word(text: text, layer: CALayer(), size: Self.size(of: text), shown: now, settlesAt: now))
                content.addSublayer(words[index].layer)
                fresh.append(index)
            }
        }
        CATransaction.commit()

        let positions = layoutWords()
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.2)
        for (index, word) in words.enumerated() {
            words[index].origin = positions[index].point
            words[index].line = positions[index].line
            let frame = CGRect(origin: positions[index].point, size: word.size)
            if !fresh.contains(index) {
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
        let pending = fresh.reduce(0) { $0 + words[$1].text.count + 1 }
        let interval = 1 / min(60, Self.letterRate + 1.5 * Double(pending))
        // The letters wait only for those of the words still there: time kept for words the model
        // took back left an empty place before the new ones (2026-12-11).
        let busy = words.map { $0.letterInterval > 0 ? $0.letterStart + Double($0.letterXs.count + 1) * $0.letterInterval : 0 }.max() ?? 0
        writingEdge = max(now, min(writingEdge, busy), holdUntil)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for index in fresh {
            appearLetters(index, from: writingEdge, interval: interval)
            writingEdge += Double(words[index].text.count + 1) * interval
        }
        CATransaction.commit()
        scheduleSettle()
    }

    /// The first letters wait until then (the pill's bars are erased first).
    func delayWriting(until time: CFTimeInterval) {
        holdUntil = time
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

    private func glyphs(_ text: String, color: NSColor, channel: Int? = nil) -> CATextLayer {
        let layer = CATextLayer()
        layer.string = text
        layer.font = Self.font
        layer.fontSize = Self.font.pointSize
        layer.foregroundColor = channel.map { Self.channel(color, $0) } ?? color.cgColor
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

    /// Blue → white from `shown`. Only opacity is animated: animating a text layer's
    /// `foregroundColor` redraws its glyphs in the app every frame (three layers a letter: ~13 %
    /// of a core while dictating, 2026-12-11), opacity is the render server's alone.
    /// A channel layer (`channel` 0, 1, 2) goes from the blue's share of that channel to all of it.
    private func addFade(_ layer: CALayer, from: Float, shown: CFTimeInterval) {
        guard from < 1 else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = from
        fade.toValue = 1
        fade.beginTime = shown + Self.hold
        fade.duration = Self.fade
        fade.fillMode = .backwards
        layer.add(fade, forKey: "color")
    }

    /// How much of each channel of the white the blue has (red, green, blue).
    private static let blueShare: [Float] = {
        let b = blue.usingColorSpace(.sRGB) ?? blue, w = white.usingColorSpace(.sRGB) ?? white
        return [b.redComponent / w.redComponent, b.greenComponent / w.greenComponent, b.blueComponent / w.blueComponent].map { Float(min(1, $0)) }
    }()

    /// `text` as three layers, red, green and blue, screened together at `origin` in `parent`;
    /// each starts `offset` apart (red right and up, blue left and down) and converges from `time`.
    private func prism(_ text: String, in parent: CALayer, at origin: CGPoint, shown: CFTimeInterval,
                       offset: CGFloat, time: CFTimeInterval, duration: CFTimeInterval) {
        for k in 0..<3 {
            let layer = glyphs(text, color: Self.white, channel: k)
            layer.frame.origin = origin
            layer.compositingFilter = "screenBlendMode"
            addFade(layer, from: Self.blueShare[k], shown: shown)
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
        word.layer.addSublayer(glyphs(word.text, color: Self.white))
        if now - word.shown < Self.hold + Self.fade {
            // Blue over the white, fading out: the same blue → white by opacity alone.
            let blue = glyphs(word.text, color: Self.blue)
            blue.opacity = 0
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 1
            fade.toValue = 0
            fade.beginTime = word.shown + Self.hold
            fade.duration = Self.fade
            fade.fillMode = .backwards
            blue.add(fade, forKey: "color")
            word.layer.addSublayer(blue)
        }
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
