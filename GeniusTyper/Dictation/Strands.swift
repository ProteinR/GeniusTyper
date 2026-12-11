import CoreGraphics
import Foundation

/// The "Нити" level style: a smooth braid of two strands on a glass drum (asked 2026-11-21/22,
/// from two iPhone videos of the owner's; every verdict is in `STRANDS-FEEDBACK.md`, read it
/// before changing this).
///
/// - Two smooth strands cross a slowly bending middle with slightly different wavelengths, so the
///   lenses differ in size and the crossings sit high or low, like ropes (one strand mirroring the
///   other around a straight line looked "primitive").
/// - They are drawn on a drum turning at one steady speed: the middle is magnified, the edges
///   squeezed and darker, the lenses speed up towards the middle as on a turning disc (the
///   owner's idea, "hypnotic"). The speed never changes: a speed following the speech either
///   lagged or jerked.
/// - The voice sets how open the braid is, at once: loudness in the middle now, spreading to the
///   ends within ~0.3 s, so each syllable and a sudden sound ("д", "т") run out from the middle as
///   a swell. Hiss ("с", "ш") brightens the strands. Silence is a flat line.
///
/// `StrandsMotion` is the motion, pure and tested; `StrandsPainter` draws one frame into a bitmap
/// (one layer's contents).
struct StrandsMotion {
    /// Turns a second of the drum (waves passing a point a second): slow in silence, faster
    /// with each syllable, following it within ~0.12 s (never a jump: a sudden speed-up read as
    /// a jerk; a speed following the speech rate over seconds lagged).
    static let silentTurn: CGFloat = 0.3
    static let voiceTurn: CGFloat = 0.8
    /// Sine periods across the drum's front.
    static let waves: CGFloat = 2
    /// Seconds a swell takes from the middle to an end.
    static let spread: CFTimeInterval = 0.3
    /// How far apart the strands stand in silence, 0…1 of the half height.
    static let silentHeight: CGFloat = 0.04

    /// A sudden sound: the fast envelope this far above the slow one (0…1 of the amplitude scale).
    static let hitThreshold: CGFloat = 0.3
    static let hitGain: CGFloat = 2

    private var fast: CGFloat = 0
    private var slow: CGFloat = 0
    private var swell: CGFloat = 0
    private var body: CGFloat = 0
    /// The syllables smoothed a little more: the drum's speed and how far the strands slide
    /// against each other.
    private(set) var voice: CGFloat = 0
    private(set) var turn: CGFloat = StrandsMotion.silentTurn
    private var shift: CGFloat = 0
    private var lastHit: CFTimeInterval = -1
    private var now: CFTimeInterval = 0
    /// How open the braid was, newest last, for the swells running out from the middle.
    private var history: [(time: CFTimeInterval, value: CGFloat)] = []
    private(set) var phase: CGFloat = 0
    /// The voice's loudness (quick up, slower down), 0…1.
    private(set) var open: CGFloat = 0
    /// A sudden sound, 1 at once, then fading.
    private(set) var burst: CGFloat = 0
    /// Hiss now, 0…1.
    private(set) var fizz: CGFloat = 0
    private(set) var hits = 0

    /// One frame. `loudness` is the bars' loudness on the microphone's `LevelScale`, `amplitude`
    /// the line's (swings with each syllable; ~48 a second from the microphone's detail), `hiss`
    /// how much of the sound is hiss (`AudioRecorder.hiss`).
    mutating func step(loudness: CGFloat, amplitude: CGFloat, hiss: CGFloat = 0, elapsed: CGFloat, now: CFTimeInterval) {
        let dt = max(0.001, min(0.05, elapsed))
        let loudness = min(1, max(0, loudness)), amplitude = min(1, max(0, amplitude))
        self.now = now
        open += (loudness - open) * (1 - exp(-dt / (loudness > open ? 0.06 : 0.3)))
        fast = amplitude > fast ? amplitude : fast + (amplitude - fast) * (1 - exp(-dt / 0.05))
        slow += (amplitude - slow) * (1 - exp(-dt / 0.28))
        // The syllables, smoothed only enough to take out the microphone's raggedness.
        swell += (amplitude - swell) * (1 - exp(-dt / (amplitude > swell ? 0.03 : 0.08)))
        burst *= exp(-dt / 0.25)
        let onset = fast - slow
        if onset > Self.hitThreshold, now - lastHit > 0.12 {
            let strength = min(1, (onset - Self.hitThreshold * 0.5) * Self.hitGain)
            if strength > 0.5 { hits += 1 }
            burst = max(burst, strength)
            lastHit = now
        }
        let hiss = min(1, max(0, hiss))
        fizz += (hiss - fizz) * (1 - exp(-dt / (hiss > fizz ? 0.05 : 0.15)))
        // Rounded once more: a quick step drew a corner that ran along the strands ("crooked").
        // Mostly the syllable now (asked 2026-11-22: with the loudness under it the braid stayed
        // nearly full through speech, "a smooth line that shows no dynamics").
        body += (min(1, 0.1 * open + 0.85 * swell + 0.35 * burst) - body) * (1 - exp(-dt / 0.05))
        voice += (swell - voice) * (1 - exp(-dt / 0.12))
        turn = Self.silentTurn + Self.voiceTurn * min(1, voice * 1.3)
        shift += dt * 2 * .pi * 0.35 * voice
        history.append((now, body))
        if let first = history.first, now - first.time > Self.spread + 0.3 {
            history.removeFirst(history.firstIndex { now - $0.time <= Self.spread + 0.1 } ?? 0)
        }
        phase = (phase + dt * 2 * .pi * turn).truncatingRemainder(dividingBy: 2 * .pi * 1000)
    }

    /// Counting starts again (tests count hits after the scale has learnt the levels).
    mutating func resetHits() { hits = 0 }

    /// How open the braid was `delay` seconds ago.
    private func body(delay: CFTimeInterval) -> CGFloat {
        guard var index = history.indices.last else { return 0 }
        let time = now - delay
        while index > 0, history[index].time > time { index -= 1 }
        guard index < history.count - 1, history[index].time <= time else { return history[index].value }
        let a = history[index], b = history[index + 1]
        let t = CGFloat((time - a.time) / max(0.0001, b.time - a.time))
        return a.value + (b.value - a.value) * min(1, t)
    }

    /// How far the strands may stand apart at `u` (0…1 along the drum), 0…1 of the half height:
    /// the voice now in the middle, a moment ago towards the ends.
    func height(at u: CGFloat) -> CGFloat {
        let distance = abs(u - 0.5) * 2
        let taper = pow(max(0, sin(.pi * u)), 0.6)
        // Averaged over a moment, so the swell's front is a soft slope, never a kink.
        let delay = Self.spread * CFTimeInterval(distance)
        let open = (-2...2).reduce(CGFloat(0)) { $0 + body(delay: max(0, delay + 0.015 * CFTimeInterval($1))) } / 5
        return Self.silentHeight + (1 - Self.silentHeight) * open * taper
    }

    /// The two strands' heights from the middle at `u`, in points, for a half height `half`.
    func offsets(at u: CGFloat, half: CGFloat) -> (CGFloat, CGFloat) {
        let height = self.height(at: u) * half
        let x = 2 * .pi * u
        let axis = 0.3 * sin(0.8 * x - 0.55 * phase + 1.1)
        let first = 0.58 * sin(Self.waves * 0.9 * x - phase)
        // The second strand slides against the first while one speaks, so the lenses change shape.
        let second = 0.58 * sin(Self.waves * 1.05 * x - 1.12 * phase + 0.8 + shift)
        return (height * (axis + first), height * (axis - second))
    }
}

/// Draws `StrandsMotion` into a reused bitmap: the lens between the strands filled softly, each
/// strand an antialiased 1.5 pt line, brighter while the braid is open. No halo: on the owner's
/// monitor anything soft around the lines read as blur.
/// ~90 points a strand, well under a millisecond a frame.
final class StrandsPainter {
    static let lineWidth: CGFloat = 1.5
    static let samples = 120

    let size: CGSize
    private let scale: CGFloat
    private let context: CGContext?
    private let shade: CGGradient
    /// Alpha across the drum, as cos of its angle (raised so the edges stay visible).
    private static let shading: [CGFloat] = stride(from: 0, through: 16, by: 1).flatMap { step -> [CGFloat] in
        let angle = asin(CGFloat(step) / 8 - 1)
        return [0, 0, 0, 0.3 + 0.7 * cos(angle)]
    }
    private var top: [CGPoint]
    private var bottom: [CGPoint]

    init(size: CGSize, scale: CGFloat) {
        self.size = size
        self.scale = scale
        context = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8,
                            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.scaleBy(x: scale, y: scale)
        context?.setLineCap(.round)
        context?.setLineJoin(.round)
        shade = CGGradient(colorSpace: CGColorSpaceCreateDeviceRGB(), colorComponents: Self.shading, locations: nil,
                           count: Self.shading.count / 4)!
        top = Array(repeating: .zero, count: Self.samples + 1)
        bottom = top
    }

    func image(_ motion: StrandsMotion, now: CFTimeInterval) -> CGImage? {
        guard let context else { return nil }
        context.clear(CGRect(origin: .zero, size: size))
        let mid = size.height / 2, half = size.height / 2 - Self.lineWidth
        for index in 0...Self.samples {
            // A glass drum (the owner's idea, 2026-11-22): the trace is drawn on a cylinder seen
            // from the front, so a point at screen position x shows the trace at the drum's angle
            // there. The middle is magnified, the edges squeezed, and marks speed up towards the
            // middle and slow down at the edges, as on a turning disc. The middle also stands a
            // little taller, as under a lens.
            let x = CGFloat(index) / CGFloat(Self.samples)
            let angle = asin(max(-1, min(1, 2 * x - 1)))
            let u = angle / .pi + 0.5
            let lens = 0.72 + 0.28 * cos(angle)
            let (a, b) = motion.offsets(at: u, half: half * lens)
            top[index] = CGPoint(x: x * size.width, y: mid + a)
            bottom[index] = CGPoint(x: x * size.width, y: mid + b)
        }
        // The lens: a soft fill, a little brighter while open.
        // One outline (two `addLines` made two shapes closed along the middle: a seam showed there).
        let lens = CGMutablePath()
        lens.move(to: top[0])
        for point in top.dropFirst() { lens.addLine(to: point) }
        for point in bottom.reversed() { lens.addLine(to: point) }
        lens.closeSubpath()
        context.addPath(lens)
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 0.05 + 0.2 * motion.voice)
        context.fillPath()
        // The strands: one path each (pieces with round caps doubled the light at every joint),
        // dimmer while they lie flat, full while the braid is open.
        context.setLineWidth(Self.lineWidth)
        context.setStrokeColor(red: 0.97, green: 0.97, blue: 1, alpha: min(1, 0.55 + 0.3 * motion.open + 0.3 * motion.voice + 0.2 * motion.burst + 0.2 * motion.fizz))
        for points in [top, bottom] {
            context.addLines(between: points)
        }
        context.strokePath()
        // The drum's shading: full light in the middle, darker towards the edges where its
        // surface turns away.
        context.saveGState()
        context.setBlendMode(.destinationIn)
        context.drawLinearGradient(shade, start: .zero, end: CGPoint(x: size.width, y: 0), options: [])
        context.restoreGState()
        return context.makeImage()
    }
}
