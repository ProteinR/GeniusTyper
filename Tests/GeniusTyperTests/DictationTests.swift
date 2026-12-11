import Carbon.HIToolbox
import CommonCrypto
import XCTest
@testable import GeniusTyper

final class HybridPressTests: XCTestCase {
    func testHoldIsPushToTalk() {
        var press = HybridPress()
        XCTAssertEqual(press.keyDown(at: 0), .start)
        XCTAssertEqual(press.keyUp(at: 2), .stop)
        XCTAssertFalse(press.isRecording)
    }

    func testTapTogglesUntilNextTap() {
        var press = HybridPress()
        XCTAssertEqual(press.keyDown(at: 0), .start)
        XCTAssertEqual(press.keyUp(at: 0.1), .none)
        XCTAssertTrue(press.isRecording)
        // Second tap stops on the press, its release does nothing.
        XCTAssertEqual(press.keyDown(at: 5), .stop)
        XCTAssertEqual(press.keyUp(at: 5.1), .none)
        XCTAssertFalse(press.isRecording)
    }

    func testLongSecondPressInToggleModeStopsOnce() {
        var press = HybridPress()
        _ = press.keyDown(at: 0)
        _ = press.keyUp(at: 0.1)
        XCTAssertEqual(press.keyDown(at: 3), .stop)
        XCTAssertEqual(press.keyUp(at: 5), .none)
        // And the next press starts again.
        XCTAssertEqual(press.keyDown(at: 6), .start)
    }

    func testTapDuringSlowMicrophoneStartKeepsRecording() {
        var press = HybridPress()
        XCTAssertEqual(press.keyDown(at: 0), .start)
        // The microphone took 0.9 s to start; the release (at 0.1) is handled only after it.
        press.recordingStarted(at: 0.9)
        XCTAssertEqual(press.keyUp(at: 0.92), .none)
        XCTAssertTrue(press.isRecording)
    }

    func testHoldAfterSlowMicrophoneStartIsPushToTalk() {
        var press = HybridPress()
        _ = press.keyDown(at: 0)
        press.recordingStarted(at: 0.9)
        XCTAssertEqual(press.keyUp(at: 2), .stop)
    }

    func testRecordingStartedAfterReleaseChangesNothing() {
        var press = HybridPress()
        _ = press.keyDown(at: 0)
        _ = press.keyUp(at: 0.1)
        press.recordingStarted(at: 0.9)
        XCTAssertEqual(press.keyDown(at: 3), .stop)
    }

    func testKeyRepeatIgnored() {
        var press = HybridPress()
        XCTAssertEqual(press.keyDown(at: 0), .start)
        XCTAssertEqual(press.keyDown(at: 0.5), .none)
        XCTAssertEqual(press.keyUp(at: 1), .stop)
    }

    func testResetAfterCancel() {
        var press = HybridPress()
        _ = press.keyDown(at: 0)
        press.reset()
        XCTAssertEqual(press.keyUp(at: 2), .none)
        XCTAssertEqual(press.keyDown(at: 3), .start)
    }
}

final class ShortcutTests: XCTestCase {
    func testTitles() {
        // In the language the tests run in (English on CI, Russian here).
        XCTAssertEqual(Shortcut.rightOption.title, String(localized: "Правый ⌥"))
        XCTAssertTrue(Shortcut.rightOption.isModifierOnly)
        let combo = Shortcut(keyCode: UInt16(kVK_ANSI_D), modifiers: NSEvent.ModifierFlags([.control, .option]).rawValue)
        XCTAssertEqual(combo.title, "⌃⌥D")
        XCTAssertFalse(combo.isModifierOnly)
        XCTAssertEqual(Shortcut(keyCode: UInt16(kVK_Function)).title, "Fn")
    }

    func testSaveAndLoad() {
        let defaults = UserDefaults(suiteName: "DictationTests-\(UUID())")!
        XCTAssertEqual(Shortcut.load(from: defaults), .rightOption)
        let combo = Shortcut(keyCode: UInt16(kVK_F5))
        combo.save(to: defaults)
        XCTAssertEqual(Shortcut.load(from: defaults), combo)
    }

    func testUsableAlone() {
        XCTAssertTrue(Shortcut.isUsableAlone(UInt16(kVK_F5)))
        XCTAssertFalse(Shortcut.isUsableAlone(UInt16(kVK_F18))) // Caps Lock in Genius Switcher
        XCTAssertFalse(Shortcut.isUsableAlone(UInt16(kVK_ANSI_A)))
    }
}

final class WordsTests: XCTestCase {
    func testCount() {
        XCTAssertEqual(Words.count("Привет, мир — это тест"), 4)
        XCTAssertEqual(Words.count("  "), 0)
        XCTAssertEqual(Words.count("asset-ы в метод save 2 раза"), 6)
    }
}

final class HistoryTests: XCTestCase {
    private var url: URL!
    private var history: History!

    override func setUp() {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("diktant-\(UUID()).sqlite")
        history = History(url: url)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: url)
    }

    func testAddPageSearchDelete() {
        let now = Date()
        history.add(text: "Первая запись", duration: 2, appBundle: "a", appName: "Telegram", model: "Parakeet v3", date: now.addingTimeInterval(-60))
        history.add(text: "Вторая ЗАПИСЬ про Ёлку", duration: 3, appBundle: "b", appName: "Claude", model: "Parakeet v3", date: now)
        let page = history.page(offset: 0, limit: 10)
        XCTAssertEqual(page.map(\.text), ["Вторая ЗАПИСЬ про Ёлку", "Первая запись"])
        XCTAssertEqual(page.first?.words, 4)
        XCTAssertEqual(page.first?.appBundle, "b")
        // Case-insensitive for Cyrillic.
        XCTAssertEqual(history.page(search: "запись", offset: 0, limit: 10).count, 2)
        XCTAssertEqual(history.page(search: "ёлку", offset: 0, limit: 10).count, 1)
        XCTAssertEqual(history.page(offset: 1, limit: 1).map(\.text), ["Первая запись"])
        history.delete(id: page[0].id)
        XCTAssertEqual(history.page(offset: 0, limit: 10).count, 1)
    }

    func testCountAndPrune() {
        let now = Date()
        history.add(text: "старая", duration: 1, appBundle: "a", appName: "A", model: "m", date: now.addingTimeInterval(-40 * 86_400))
        history.add(text: "новая", duration: 1, appBundle: "a", appName: "A", model: "m", date: now.addingTimeInterval(-86_400))
        XCTAssertEqual(history.count(), 2)
        history.prune(keepDays: 0, now: now)  // forever
        XCTAssertEqual(history.count(), 2)
        history.prune(keepDays: 30, now: now)
        XCTAssertEqual(history.page(offset: 0, limit: 10).map(\.text), ["новая"])
        XCTAssertGreaterThan(history.bytes, 0)
    }

    func testStats() {
        let now = Date()
        history.add(text: "раз два три", duration: 6, appBundle: "a", appName: "Telegram", model: "Parakeet v3", date: now)
        history.add(text: "четыре пять", duration: 4, appBundle: "b", appName: "Claude", model: "Groq", date: now)
        history.add(text: "старое", duration: 1, appBundle: "b", appName: "Claude", model: "Groq", date: now.addingTimeInterval(-40 * 86400))
        let all = history.stats(since: nil, now: now)
        XCTAssertEqual(all.words, 6)
        XCTAssertEqual(all.count, 3)
        XCTAssertEqual(all.daysActive, 2)
        XCTAssertEqual(all.byApp.first?.name, "Telegram")
        XCTAssertEqual(all.perDay.count, 41)
        XCTAssertEqual(all.perDay.last?.words, 5)
        let week = history.stats(since: Calendar.current.date(byAdding: .day, value: -6, to: Calendar.current.startOfDay(for: now)), now: now)
        XCTAssertEqual(week.words, 5)
        XCTAssertEqual(week.perDay.count, 7)
        XCTAssertEqual(week.wordsPerMinute, 30) // 5 words in 10 s
    }

    func testTimeSaved() {
        var stats = Stats()
        stats.words = 21164
        stats.duration = 21164.0 / 85 * 60
        // TypeWhisper showed 3 h 43 min for the same words and speed.
        XCTAssertEqual(stats.timeSaved / 60, 221, accuracy: 3)
    }
}

final class WAVTests: XCTestCase {
    func testHeader() {
        let data = WAV.encode([0, 0.5, -0.5, 1], sampleRate: 16000)
        XCTAssertEqual(data.count, 44 + 8)
        XCTAssertEqual(String(data: data.prefix(4), encoding: .ascii), "RIFF")
        XCTAssertEqual(String(data: data[8..<12], encoding: .ascii), "WAVE")
    }
}

final class LevelBarsTests: XCTestCase {
    /// The levels of the owner's recorded voice (`scripts/audio-levels.swift`; the audio is not kept).
    private func ownerLevels() throws -> [CGFloat] {
        let url = Bundle(for: Self.self).url(forResource: "owner-speech-levels", withExtension: "txt")!
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").compactMap { Double($0) }.map { CGFloat($0) }
    }

    func testSilenceIsFlat() throws {
        let silence = try ownerLevels().filter { $0 < 0.01 }
        XCTAssertGreaterThan(silence.count, 50)
        XCTAssertTrue(silence.allSatisfy { LevelBars.loudness($0) == 0 })
    }

    func testAverageSpeechFillsMostOfTheHeight() throws {
        let speech = try ownerLevels().filter { $0 >= 0.1 }.map(LevelBars.loudness).sorted()
        XCTAssertGreaterThan(speech.count, 150)
        let median = speech[speech.count / 2]
        XCTAssertGreaterThan(median, 0.6)
        XCTAssertLessThan(median, 0.85)
        XCTAssertGreaterThan(speech[speech.count / 10], 0.4)
    }

    func testLoudSpeechReachesTheTopWithoutStickingThere() throws {
        let speech = try ownerLevels().filter { $0 >= 0.1 }.map(LevelBars.loudness)
        XCTAssertEqual(speech.max(), 1)
        XCTAssertLessThan(Double(speech.filter { $0 >= 1 }.count) / Double(speech.count), 0.1)
    }
}

final class LevelScaleTests: XCTestCase {
    private func ownerLevels() throws -> [CGFloat] {
        let url = Bundle(for: Self.self).url(forResource: "owner-speech-levels", withExtension: "txt")!
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").compactMap { Double($0) }.map { CGFloat($0) }
    }

    /// Runs the levels (12 a second) through `scale` and returns the bar heights.
    private func heights(_ levels: [CGFloat], _ scale: inout LevelScale) -> [CGFloat] {
        levels.map { level in
            scale.update(level, elapsed: 1.0 / 12)
            return scale.loudness(level)
        }
    }

    /// Median and share at the top of the bars that show something.
    private func shape(_ heights: [CGFloat]) -> (median: CGFloat, full: Double) {
        let shown = heights.filter { $0 > 0.05 }.sorted()
        return (shown[shown.count / 2], Double(shown.filter { $0 >= 1 }.count) / Double(shown.count))
    }

    func testStandardIsTheFixedScale() {
        for level in stride(from: CGFloat(0), through: 0.6, by: 0.01) {
            XCTAssertEqual(LevelScale.standard.loudness(level), LevelBars.loudness(level), accuracy: 0.001)
        }
    }

    /// As recorded, 10 dB louder over room noise (AirPods), 4 dB quieter: once the scale has
    /// learnt the microphone (one pass), the bars look alike, and silence stays flat.
    func testBarsLookAlikeOnLouderAndQuieterMicrophones() throws {
        let own = try ownerLevels()
        let cases: [(String, [CGFloat])] = [
            ("as recorded", own),
            ("louder, room noise", own.map { $0 > 0 ? $0 + 0.25 : 0.1 }),
            ("quieter", own.map { $0 > 0 ? max(0, $0 - 0.1) : 0 }),
        ]
        for (name, levels) in cases {
            var scale = LevelScale.standard
            _ = heights(levels, &scale)
            let bars = heights(levels, &scale)
            let (median, full) = shape(bars)
            XCTAssertGreaterThan(median, 0.6, name)
            XCTAssertLessThan(median, 0.85, name)
            XCTAssertLessThanOrEqual(full, 0.12, name)
            let silence = zip(own, bars).filter { $0.0 == 0 }.map(\.1)
            XCTAssertTrue(silence.allSatisfy { $0 == 0 }, name)
        }
        // The fixed scale on the louder microphone: mostly at the top.
        XCTAssertGreaterThan(shape(cases[1].1.map(LevelBars.loudness)).full, 0.4)
    }

    /// The line's amplitude on the same microphones: ordinary speech swings about half way, quiet
    /// syllables hardly at all, few reach the top; the bars' loudness puts speech near the top.
    func testLineSwingsWithLoudAndQuietSpeech() throws {
        let own = try ownerLevels()
        let cases: [(String, [CGFloat])] = [
            ("as recorded", own),
            ("louder, room noise", own.map { $0 > 0 ? $0 + 0.25 : 0.1 }),
            ("quieter", own.map { $0 > 0 ? max(0, $0 - 0.1) : 0 }),
        ]
        for (name, levels) in cases {
            var scale = LevelScale.standard
            _ = heights(levels, &scale)
            var swings: [CGFloat] = []
            var bars: [CGFloat] = []
            for level in levels {
                scale.update(level, elapsed: 1.0 / 12)
                swings.append(scale.amplitude(level))
                bars.append(scale.loudness(level))
            }
            let shown = swings.filter { $0 > 0.05 }.sorted()
            let median = shown[shown.count / 2]
            XCTAssertGreaterThan(median, 0.35, name)
            XCTAssertLessThan(median, 0.6, name)
            XCTAssertLessThan(shown[shown.count / 10], 0.2, name)
            XCTAssertLessThanOrEqual(Double(shown.filter { $0 >= 0.9 }.count) / Double(shown.count), 0.2, name)
            XCTAssertLessThan(median, shape(bars).median - 0.2, name)
            XCTAssertTrue(zip(own, swings).filter { $0.0 == 0 }.allSatisfy { $0.1 == 0 }, name)
        }
    }

    /// A pause does not lower the scale: the next word is not blown up.
    func testPausesKeepTheScale() {
        var scale = LevelScale(floor: 0.1, peak: 0.7)
        for _ in 0..<120 { scale.update(0.1, elapsed: 1.0 / 12) }
        XCTAssertEqual(scale.peak, 0.7, accuracy: 0.001)
        XCTAssertEqual(scale.loudness(0.1), 0)
    }

    /// A peak far above the voice (0.91 was kept for the MacBook microphone, 2026-10-27, and the
    /// line stayed flat): within the first seconds of speech the voice shows again, and it counts
    /// as speech all along, so the corrected scale is kept.
    func testScaleFarAboveTheVoiceComesDown() throws {
        var scale = LevelScale(floor: 0, peak: 0.91)
        let own = try ownerLevels()
        let first = Array(own.prefix(12 * 3))
        XCTAssertGreaterThan(first.filter { scale.isSpeech($0) }.count, first.count / 3)
        let bars = heights(first, &scale)
        XCTAssertGreaterThan(bars.suffix(24).filter { $0 > 0.3 }.count, 3)
        XCTAssertLessThan(scale.peak, 0.75)
        // From then on the voice shows at about the usual height.
        XCTAssertGreaterThan(shape(heights(own, &scale)).median, 0.5)
    }

    /// A noisy room raises the floor; its hiss shows no bars.
    func testNoiseIsFlat() {
        var scale = LevelScale.standard
        for _ in 0..<(12 * 20) { scale.update(0.25, elapsed: 1.0 / 12) }
        XCTAssertEqual(scale.floor, 0.25, accuracy: 0.001)
        XCTAssertEqual(scale.loudness(0.25), 0)
        XCTAssertGreaterThan(scale.loudness(0.45), 0.5)
    }

    func testStoredAsJSON() throws {
        let scales = ["AirPods": LevelScale(floor: 0.1, peak: 0.7)]
        XCTAssertEqual(try JSONDecoder().decode([String: LevelScale].self, from: JSONEncoder().encode(scales)), scales)
    }
}

final class CloudModelsTests: XCTestCase {
    func testOnlySpeechModelsRecommendedFirst() {
        let groq = ["llama-3.3-70b-versatile", "whisper-large-v3", "whisper-large-v3-turbo", "playai-tts"]
        XCTAssertEqual(CloudModels.speechModels(groq, for: .groq), ["whisper-large-v3-turbo", "whisper-large-v3"])
        let openAI = ["gpt-5", "whisper-1", "gpt-4o-mini-transcribe", "gpt-4o-transcribe", "gpt-4o-transcribe-diarize", "tts-1",
                      "gpt-4o-mini-transcribe", "gpt-live-transcribe", "gpt-realtime-whisper"]
        XCTAssertEqual(CloudModels.speechModels(openAI, for: .openAI), ["gpt-4o-transcribe", "gpt-4o-mini-transcribe", "whisper-1"])
        // OpenRouter is asked for transcription models only; another service's list is taken as it is.
        XCTAssertEqual(CloudModels.speechModels(["b", "a"], for: .custom), ["a", "b"])
    }

    func testOldV3ChoiceIsGone() {
        XCTAssertNil(EngineID(rawValue: "parakeetV3"))
        XCTAssertEqual(EngineID.local, [.parakeetUltra])
    }
}

/// The "Нити" style's motion (`StrandsMotion`), at 60 frames a second on levels held between the
/// ~12 a second the microphone gives, through the bars' `LevelScale`, as in the app.
final class StrandsMotionTests: XCTestCase {
    private func ownerLevels() throws -> [CGFloat] {
        let url = Bundle(for: Self.self).url(forResource: "owner-speech-levels", withExtension: "txt")!
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").compactMap { Double($0) }.map { CGFloat($0) }
    }

    private struct Run {
        var motion = StrandsMotion()
        var scale = LevelScale.standard
        var now: CFTimeInterval = 0
        var open: [CGFloat] = []
        var burst: [CGFloat] = []

        mutating func feed(_ levels: [CGFloat], record: Bool = true) {
            for level in levels {
                scale.update(level, elapsed: 1.0 / 12)
                for _ in 0..<5 {
                    now += 1.0 / 60
                    motion.step(loudness: scale.loudness(level), amplitude: scale.amplitude(level), elapsed: 1.0 / 60, now: now)
                    if record { open.append(motion.open); burst.append(motion.burst) }
                }
            }
        }
    }

    /// The levels three times (the first pass learns the scale), hits counted over the last two.
    private func run(_ levels: [CGFloat]) -> (run: Run, seconds: Double) {
        var run = Run()
        run.feed(levels, record: false)
        run.motion.resetHits()
        run.feed(levels)
        run.feed(levels)
        return (run, Double(levels.count) / 12 * 2)
    }

    private func median(_ values: [CGFloat]) -> CGFloat { values.sorted()[values.count / 2] }

    func testSilenceIsAFlatLine() {
        let result = run(Array(repeating: 0, count: 120))
        XCTAssertLessThan(result.run.open.max() ?? 1, 0.01)
        XCTAssertEqual(result.run.burst.max(), 0)
        for u in stride(from: CGFloat(0), through: 1, by: 0.1) {
            XCTAssertLessThanOrEqual(result.run.motion.height(at: u), StrandsMotion.silentHeight + 0.001)
        }
    }

    /// A held vowel (2 s, after some speech so the scale knows the voice): the braid open, no hits.
    func testHeldVowelIsOpen() throws {
        var run = Run()
        run.feed(try ownerLevels(), record: false)
        run.feed(Array(repeating: 0, count: 6), record: false)
        run.feed(Array(repeating: 0.3, count: 6), record: false)
        run.motion.resetHits()
        run.feed((0..<24).map { 0.3 + 0.005 * sin(CGFloat($0)) })
        XCTAssertGreaterThan(run.open.min() ?? 0, 0.5)
        XCTAssertGreaterThan(run.motion.height(at: 0.5), 0.5)
        XCTAssertEqual(run.motion.hits, 0)
    }

    /// A sound shows at once in the middle and reaches the ends a moment later; silence closes it.
    func testSoundOpensFromTheMiddle() {
        var run = Run()
        run.feed(Array(repeating: 0, count: 24))
        run.feed(Array(repeating: 0.36, count: 2)) // 0.17 s
        XCTAssertGreaterThan(run.motion.height(at: 0.5), 0.3)
        XCTAssertLessThan(run.motion.height(at: 0.2), run.motion.height(at: 0.5) * 0.7)
        run.feed(Array(repeating: 0.36, count: 4)) // 0.33 s more
        XCTAssertGreaterThan(run.motion.height(at: 0.2), 0.3)
        run.feed(Array(repeating: 0, count: 24)) // 2 s of silence
        XCTAssertLessThan(run.motion.height(at: 0.5), 0.1)
    }

    /// The drum turns faster with the syllables, but its speed never jumps (a sudden speed-up
    /// read as a jerk, `STRANDS-FEEDBACK.md`).
    func testDrumSpeedFollowsTheVoiceSmoothly() throws {
        var run = Run()
        var last = run.motion.turn, jump: CGFloat = 0, fastest: CGFloat = 0
        for level in try ownerLevels() {
            run.scale.update(level, elapsed: 1.0 / 12)
            for _ in 0..<5 {
                run.now += 1.0 / 60
                run.motion.step(loudness: run.scale.loudness(level), amplitude: run.scale.amplitude(level), elapsed: 1.0 / 60, now: run.now)
                jump = max(jump, abs(run.motion.turn - last))
                fastest = max(fastest, run.motion.turn)
                last = run.motion.turn
            }
        }
        XCTAssertGreaterThan(fastest, StrandsMotion.silentTurn + 0.4)
        XCTAssertLessThan(jump, 0.1)
    }

    /// No trembling (asked 2026-11-21: "a shaking dog", "jelly"): with a held vowel whose detail
    /// is ragged as the microphone's (a new value every 21 ms) and hiss coming and going, the
    /// braid's size in the middle does not jitter.
    func testRaggedVoiceDoesNotTremble() {
        var run = Run()
        run.feed(Array(repeating: 0.3, count: 24), record: false)
        // The same ragged voice every run (random numbers made the test flaky).
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        func random() -> CGFloat {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat(seed >> 11) / CGFloat(1 << 53)
        }
        var amplitude: CGFloat = 0.5, nextDetail: CFTimeInterval = 0
        var heights: [CGFloat] = []
        for frame in 0..<240 {
            run.now += 1.0 / 60
            if run.now >= nextDetail {
                amplitude = 0.38 + 0.24 * random()
                nextDetail = run.now + 0.021
            }
            run.motion.step(loudness: 0.7, amplitude: amplitude, hiss: frame % 20 < 6 ? 1 : 0, elapsed: 1.0 / 60, now: run.now)
            heights.append(run.motion.height(at: 0.5))
        }
        // The jitter: how far the size strays from its own average over a tenth of a second,
        // in points of a 13 pt half height. Under half a point it does not show.
        var jitter: CGFloat = 0
        for index in 3..<(heights.count - 3) {
            let average = heights[(index - 3)...(index + 3)].reduce(0, +) / 7
            jitter = max(jitter, abs(heights[index] - average) * 13)
        }
        XCTAssertLessThan(jitter, 0.5)
    }

    /// Hiss makes the strands shimmer, and stops with it.
    func testHissShimmers() {
        var run = Run()
        run.feed(Array(repeating: 0.3, count: 12))
        XCTAssertEqual(run.motion.fizz, 0)
        for _ in 0..<12 {
            run.now += 1.0 / 60
            run.motion.step(loudness: 0.7, amplitude: 0.5, hiss: 1, elapsed: 1.0 / 60, now: run.now)
        }
        XCTAssertGreaterThan(run.motion.fizz, 0.9)
        run.feed(Array(repeating: 0.3, count: 12))
        XCTAssertLessThan(run.motion.fizz, 0.05)
    }

    /// The microphone's hiss measure: a voice-like tone is none, noise (as "с") is hiss.
    func testHissMeasure() {
        let tone = (0..<340).map { Float(0.1 * sin(2 * Double.pi * 180 * Double($0) / 16_000)) }
        var generator = SystemRandomNumberGenerator()
        let noise = (0..<340).map { _ in Float.random(in: -0.1...0.1, using: &generator) }
        XCTAssertLessThan(tone.withUnsafeBufferPointer { AudioRecorder.hiss(of: $0) }, 0.05)
        XCTAssertGreaterThan(noise.withUnsafeBufferPointer { AudioRecorder.hiss(of: $0) }, 0.8)
        XCTAssertEqual((tone + tone + tone + tone).withUnsafeBufferPointer { AudioRecorder.details(of: $0) }.count, 4)
    }

    /// "Д-д-д": every sudden sound sends a pulse.
    func testEachConsonantHits() {
        let result = run((0..<120).map { $0 % 4 == 0 ? 0.36 : 0.05 })
        XCTAssertGreaterThan(Double(result.run.motion.hits) / result.seconds, 2)
        XCTAssertGreaterThan(result.run.burst.max() ?? 0, 0.6)
    }

    /// The owner's speech: the braid open through it, pulses now and then, not on every syllable.
    func testOwnerSpeechKeepsTheBraidOpen() throws {
        for levels in [try ownerLevels(), try ownerLevels().map { $0 > 0 ? $0 + 0.25 : 0.1 }] {
            let result = run(levels)
            let perSecond = Double(result.run.motion.hits) / result.seconds
            XCTAssertGreaterThan(perSecond, 0.2)
            XCTAssertLessThan(perSecond, 1.5)
            XCTAssertGreaterThan(median(result.run.open), 0.4)
        }
    }

    /// The voice's dynamics show (asked 2026-11-22: "too smooth, doesn't show the dynamics"):
    /// through the owner's speech the braid's size in the middle swings widely with the
    /// syllables, not just open while speaking.
    func testSyllablesShow() throws {
        var run = Run()
        run.feed(try ownerLevels(), record: false)
        var heights: [CGFloat] = []
        for level in try ownerLevels() {
            run.scale.update(level, elapsed: 1.0 / 12)
            for _ in 0..<5 {
                run.now += 1.0 / 60
                run.motion.step(loudness: run.scale.loudness(level), amplitude: run.scale.amplitude(level), elapsed: 1.0 / 60, now: run.now)
                if level > 0.1 { heights.append(run.motion.height(at: 0.5)) }
            }
        }
        let sorted = heights.sorted()
        let spread = sorted[sorted.count * 9 / 10] - sorted[sorted.count / 10]
        XCTAssertGreaterThan(spread, 0.55)
    }

    func testPainterDrawsTheField() {
        var motion = StrandsMotion()
        motion.step(loudness: 0.7, amplitude: 0.5, elapsed: 1.0 / 60, now: 0)
        let image = StrandsPainter(size: CGSize(width: 120, height: 30), scale: 2).image(motion, now: 0)
        XCTAssertEqual(image?.width, 240)
        XCTAssertEqual(image?.height, 60)
    }
}

final class LiveWordsTests: XCTestCase {
    func testMatchIgnoresPunctuationCaseAndYo() {
        let old = LiveWords.split("привет это проверка ещё")
        let new = LiveWords.split("Привет, это проверка еще раз.")
        XCTAssertEqual(LiveWords.match(old, new), [0, 1, 2, 3, nil])
    }

    func testChangedWordAloneIsRewritten() {
        // The model changed a word in the middle: the words after it stay.
        let old = LiveWords.split("это проверка живого текста")
        let new = LiveWords.split("это проверку живого текста сейчас")
        XCTAssertEqual(LiveWords.match(old, new), [0, nil, 2, 3, nil])
        // A word taken back, one added before the others.
        XCTAssertEqual(LiveWords.match(LiveWords.split("слова появ"), LiveWords.split("слова появляются прямо")), [0, nil, nil])
        XCTAssertEqual(LiveWords.match(LiveWords.split("а б в"), LiveWords.split("я а б в")), [nil, 0, 1, 2])
        XCTAssertEqual(LiveWords.match([], LiveWords.split("два слова")), [nil, nil])
        XCTAssertEqual(LiveWords.match(LiveWords.split("два слова"), []), [])
    }

    func testSplitDropsExtraSpaces() {
        XCTAssertEqual(LiveWords.split("  два\n слова "), ["два", "слова"])
    }

    @MainActor func testDemoTextGrows() {
        XCTAssertEqual(Indicator.demoText(0), "")
        XCTAssertEqual(LiveWords.split(Indicator.demoText(2)).count, 2)
        XCTAssertGreaterThan(LiveWords.split(Indicator.demoText(10)).count, 10)
    }
}

final class PreviewWindowTests: XCTestCase {
    private let rate = PreviewWindow.rate

    /// Speech at 0.3 with pauses (0.0) at the given seconds, `seconds` long.
    private func levels(_ seconds: Double, pausesAt pauses: [Double]) -> [Float] {
        (0..<Int(seconds * rate)).map { i in
            let t = Double(i) / rate
            return pauses.contains { abs($0 - t) < 0.2 } ? 0 : 0.3
        }
    }

    func testShortTailIsNotCut() {
        let l = levels(5.5, pausesAt: [4])
        XCTAssertNil(PreviewWindow.cut(l, from: 0, background: 0))
    }

    func testLongTailIsCutAtTheLatestPause() {
        let l = levels(12, pausesAt: [5, 8])
        let cut = PreviewWindow.cut(l, from: 0, background: 0)
        XCTAssertNotNil(cut)
        XCTAssertEqual(Double(cut!) / rate, 8, accuracy: 0.25)
        XCTAssertEqual(l[cut!], 0)
    }

    func testNoPauseIsCutOnlyPastTheHardLimit() {
        XCTAssertNil(PreviewWindow.cut(levels(15, pausesAt: []), from: 0, background: 0))
        XCTAssertNotNil(PreviewWindow.cut(levels(21, pausesAt: []), from: 0, background: 0))
    }

    func testPauseTooNearTheStartOrEndIsNotUsed() {
        XCTAssertNil(PreviewWindow.cut(levels(12, pausesAt: [2, 11.5]), from: 0, background: 0))
    }

    func testSilenceHasNoSpeech() {
        let quiet: [Float] = [0.05, 0.08, 0.06, 0.07]
        XCTAssertFalse(PreviewWindow.hasSpeech(quiet[...], background: 0.05))
        XCTAssertTrue(PreviewWindow.hasSpeech(([0.05, 0.3] as [Float])[...], background: 0.05))
    }
}
