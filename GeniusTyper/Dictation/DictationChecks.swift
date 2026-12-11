import AppKit

/// Dictation checks from launch arguments (`--dictation-stress-test`, `--transcribe-file`).
extension AppDelegate {
    /// `--dictation-stress-test`: three rounds of opening every page of the settings window, then loading and
    /// transcribing 5 s of silence with the local model and unloading it, logging the memory
    /// footprint after each step. Growing every round = a leak.
    @MainActor
    func runDictationStressTest() {
        var cycle = 0
        @MainActor func round() {
            guard cycle < 3 else {
                Log.info("Stress test done: footprint \(Self.footprintMB()) MB", "stress")
                return
            }
            cycle += 1
            var pages = SettingsPage.allCases
            @MainActor func nextPage() {
                guard !pages.isEmpty else {
                    SettingsWindow.shared.close()
                    model()
                    return
                }
                let page = pages.removeFirst()
                let start = CACurrentMediaTime()
                SettingsWindow.shared.show(page: page)
                SettingsWindow.shared.layoutNow()
                let took = (CACurrentMediaTime() - start) * 1000
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                    MainActor.assumeIsolated {
                        Log.info(String(format: "Stress round %d: %@ opened in %.0f ms, footprint %@ MB", cycle, page.rawValue, took, Self.footprintMB()), "stress")
                        nextPage()
                    }
                }
            }
            @MainActor func model() {
                guard ParakeetEngine.isDownloaded(.parakeetUltra) else {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { MainActor.assumeIsolated { round() } }
                    return
                }
                Task { @MainActor in
                    let start = Date()
                    let text = (try? await EngineStore.shared.transcribe([Float](repeating: 0, count: 16_000 * 5)))?.text ?? "error"
                    let helper = await EngineStore.shared.parakeet.helperFootprintMB ?? 0
                    Log.info(String(format: "Stress round %d: model loaded and ran in %.2f s (\"%@\"), footprint %@ MB + helper %.1f MB", cycle,
                                    Date().timeIntervalSince(start), text, Self.footprintMB(), helper), "stress")
                    EngineStore.shared.unloadNow()
                    try? await Task.sleep(for: .seconds(4))
                    Log.info("Stress round \(cycle): model unloaded, footprint \(Self.footprintMB()) MB", "stress")
                    round()
                }
            }
            nextPage()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            MainActor.assumeIsolated {
                Log.info("Stress test start: footprint \(Self.footprintMB()) MB", "stress")
                round()
            }
        }
    }

    /// `--indicator-test`: the dictation pill in each level style (no animation), then with each
    /// animation (bars), 10 s of speech at the owner's levels (0.15–0.36, now and then louder, 12
    /// times a second) and 2 s of quiet, logging the CPU time the app used and the footprint for
    /// each; then one more round of all of them (growing = a leak). WindowServer's share is
    /// measured from outside (`ps -o time= -p <WindowServer>`), the log has the times.
    @MainActor
    func runIndicatorTest() {
        let savedMascot = Prefs.mascot, savedStyle = Prefs.levelStyle
        let round = LevelStyle.allCases.map { ($0, Mascot.none) } + Mascot.allCases.filter { $0 != .none }.map { (LevelStyle.bars, $0) }
        var queue = round + round
        func cpuSeconds() -> Double {
            var usage = rusage()
            getrusage(RUSAGE_SELF, &usage)
            return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
        }
        @MainActor func next() {
            guard !queue.isEmpty else {
                Prefs.mascot = savedMascot
                Prefs.levelStyle = savedStyle
                Log.info("Indicator test done: footprint \(Self.footprintMB()) MB", "test")
                return
            }
            let (style, mascot) = queue.removeFirst()
            let name = mascot == .none ? style.rawValue : "\(style.rawValue)+\(mascot.rawValue)"
            Prefs.levelStyle = style.rawValue
            Prefs.mascot = mascot.rawValue
            let cpu = cpuSeconds(), started = Date()
            Log.info("Indicator test \(name) start", "test")
            Indicator.shared.show(.recording(since: started))
            let timer = Timer(timeInterval: 1.0 / 12, repeats: true) { timer in
                MainActor.assumeIsolated {
                    let elapsed = Date().timeIntervalSince(started)
                    guard elapsed < 12 else {
                        timer.invalidate()
                        let used = cpuSeconds() - cpu
                        Log.info(String(format: "Indicator test %@: %.2f s CPU in 12 s (%.1f %%), footprint %@ MB", name,
                                        used, used / 12 * 100, Self.footprintMB()), "test")
                        Indicator.shared.hide()
                        Memory.giveBackSoon()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { MainActor.assumeIsolated { next() } }
                        return
                    }
                    let speech = Float.random(in: 0.15...0.36) + (Float.random(in: 0...1) < 0.15 ? 0.1 : 0)
                    Indicator.shared.level(elapsed < 10 ? speech : 0)
                }
            }
            RunLoop.main.add(timer, forMode: .common)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            MainActor.assumeIsolated {
                Log.info("Indicator test start: footprint \(Self.footprintMB()) MB", "test")
                next()
            }
        }
    }

    /// `--live-text-test <audio>`: the audio played as a live dictation, 25 s in each of three
    /// ways: the old pill (bars), the pill with the words but no model, and the whole of it (the
    /// model previewing every ~0.6 s as `Dictation.previewLoop` does). Logs the app's and the
    /// helper's CPU for each; WindowServer is measured outside (`top`), by the logged times.
    func runLiveTextTest(_ path: String) {
        let savedLive = Prefs.liveText, savedStyle = Prefs.levelStyle, savedMascot = Prefs.mascot
        guard let audio = try? AudioRecorder.samples(fromFile: URL(fileURLWithPath: path)), !audio.isEmpty else {
            Log.warning("Live text test: cannot read \(path)", "test")
            return
        }
        let levels = AudioRecorder.levels(of: audio)
        let seconds = UserDefaults.standard.double(forKey: "liveTextTestSeconds") > 0 ? UserDefaults.standard.double(forKey: "liveTextTestSeconds") : 25
        let rounds = UserDefaults.standard.integer(forKey: "liveTextTestRounds") == 0 ? 2 : UserDefaults.standard.integer(forKey: "liveTextTestRounds")
        let only = UserDefaults.standard.string(forKey: "liveTextTestMode")
        func cpuSeconds() -> Double {
            var usage = rusage()
            getrusage(RUSAGE_SELF, &usage)
            return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1e6
        }
        enum Mode: String, CaseIterable { case oldPill = "old pill (bars)", pillOnly = "new pill, no words", words = "new pill + words, no model", whole = "model on the whole recording", full = "new pill + model previews" }
        Task { @MainActor in
            Prefs.levelStyle = LevelStyle.bars.rawValue
            Prefs.mascot = Mascot.none.rawValue
            // The model loaded first: its loading is not what is measured.
            _ = await EngineStore.shared.preview(Array(audio.prefix(16_000 * 2)))
            // The whole text once: "words, no model" shows it growing as the previews would.
            let transcript = LiveWords.split(await EngineStore.shared.preview(audio) ?? "")
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            Log.info("Live text test start: \(audio.count / 16_000) s of audio, footprint \(Self.footprintMB()) MB", "test")
            for round in 1...2 where round <= rounds {
                for mode in Mode.allCases where only == nil || mode.rawValue.hasPrefix(only!) {
                    Prefs.liveText = mode != .oldPill
                    let started = Date()
                    let cpu = cpuSeconds(), helper = await EngineStore.shared.parakeet.helperCPUSeconds ?? 0
                    Log.info("Live text test \(mode.rawValue) round \(round) start", "test")
                    Indicator.shared.show(.recording(since: started))
                    var previews = 0, busy = 0.0, nextPreview = 0.6, sent = 0
                    let previewer = LivePreviewer()
                    while true {
                        try? await Task.sleep(nanoseconds: 1_000_000_000 / 12)
                        let elapsed = Date().timeIntervalSince(started)
                        if elapsed >= seconds { break }
                        // Played in a loop, as a long dictation.
                        let position = Int(elapsed * 16_000) % audio.count
                        Indicator.shared.level(levels[min(levels.count - 1, position / AudioRecorder.levelChunk)])
                        if mode == .words, elapsed >= nextPreview {
                            nextPreview = elapsed + 0.6
                            let shown = Int(Double(transcript.count) * (elapsed.truncatingRemainder(dividingBy: Double(audio.count) / 16_000)) / (Double(audio.count) / 16_000))
                            Indicator.shared.liveText(transcript.prefix(shown).joined(separator: " "))
                            continue
                        }
                        guard mode == .full || mode == .whole, elapsed >= nextPreview else { continue }
                        let count = Int(elapsed * 16_000)
                        guard count - sent >= 4_800 else { continue }
                        sent = count
                        // Played in a loop: sample i is audio[i % audio.count].
                        let read = { (range: Range<Int>) in range.map { audio[$0 % audio.count] } }
                        let start = Date()
                        let answer = mode == .full ? await previewer.next(count: count, read: read) : await EngineStore.shared.preview(read(0..<count))
                        guard let text = answer else { continue }
                        let took = Date().timeIntervalSince(start)
                        previews += 1
                        busy += took
                        nextPreview = Date().timeIntervalSince(started) + max(0.6, 2 * took)
                        Indicator.shared.liveText(text)
                    }
                    let app = cpuSeconds() - cpu
                    let model = (await EngineStore.shared.parakeet.helperCPUSeconds ?? helper) - helper
                    let helperMB = await EngineStore.shared.parakeet.helperFootprintMB ?? 0
                    Log.info(String(format: "Live text test %@ round %d: app %.1f %%, helper %.1f %% CPU, %d previews, %.2f s of model time, footprint %@ MB + helper %.1f MB",
                                    mode.rawValue, round, app / seconds * 100, model / seconds * 100, previews, busy,
                                    Self.footprintMB(), helperMB), "test")
                    Indicator.shared.hide()
                    Memory.giveBackSoon()
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                    Log.info("Live text test \(mode.rawValue) round \(round): 5 s later footprint \(Self.footprintMB()) MB", "test")
                }
            }
            Prefs.liveText = savedLive
            Prefs.levelStyle = savedStyle
            Prefs.mascot = savedMascot
            Log.info("Live text test done", "test")
        }
    }

    /// `--transcribe-file <audio>`: transcribes a file with the current engine (no microphone, no
    /// paste) and logs the text, the time and the footprint; for checking the model on prepared
    /// speech (`say -v Milena -o test.aiff "…"`).
    @MainActor
    func transcribeFile(_ path: String) {
        Task { @MainActor in
            do {
                let samples = try AudioRecorder.samples(fromFile: URL(fileURLWithPath: path))
                Log.info("Transcribe file: \(path), \(samples.count / 16_000) s, footprint \(Self.footprintMB()) MB", "test")
                for run in 1...2 {
                    let start = Date()
                    let text = try await EngineStore.shared.transcribe(samples).text
                    let helper = await EngineStore.shared.parakeet.helperFootprintMB ?? 0
                    Log.info(String(format: "Transcribe file run %d: %.2f s, footprint %@ MB + helper %.1f MB: %@", run,
                                    Date().timeIntervalSince(start), Self.footprintMB(), helper, text), "test")
                }
            } catch {
                Log.error("Transcribe file failed: \(Log.describe(error))", "test")
            }
        }
    }
}
