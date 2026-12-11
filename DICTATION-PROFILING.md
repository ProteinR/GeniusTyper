# Diktant: memory and CPU

Measured 2026-10-26 on macOS 26.6.2 (M-series), Diktant 0.1.0, footprint as Activity Monitor
shows it (`phys_footprint`).

## Baseline: TypeWhisper

~113 MB (`TypeWhisper`) + ~30 MB (`TypeWhisperWidgetExtension`) idle, from `ps` RSS.

## Diktant

| State | Diktant | DiktantEngine |
|---|---|---|
| Idle after launch | 15 MB, 0.0 % CPU, 0 idle wake-ups (`top -l 4 -s 10`) | not running |
| Settings window open (any page) | 27–33 MB | — |
| Model loaded, dictating | ~17 MB | ~35–37 MB |
| After unload | back to the previous figure | exited |

Model: load 0.17–0.27 s from a warm cache (helper start included in the 0.27–0.39 s of the first
transcription); 7 s of speech in 0.07 s, 20.7 s in 0.28 s. Settings pages open in 11–213 ms
(`general` is the slowest, first opening).

`--stress-test` (3 rounds of all pages + model load/run/unload): flat across rounds, no leak.

## Lesson: the model in a separate process

First version loaded Parakeet in Diktant itself. Footprint after one load + unload stayed at
54 MB (31 MB before), in every round. `heap` showed only 11 MB live; `vmmap` showed
DefaultMallocZone 40.8 MB dirty with 76 % fragmentation, and `malloc_zone_pressure_relief`
returned 0 KB: freed small blocks from CoreML/FluidAudio loading, interleaved with live ones, that
macOS never takes back from a running process. Moving FluidAudio into the `DiktantEngine` helper,
which exits on unload, brought Diktant back to 15–17 MB idle after dictation, and its binary from
~40 MB to 2.3 MB.

## Telegram voices popup (0.1.3; the feature was removed on 2026-12-11)

Popup open: 20 MB (Diktant) + the helper while the model is loaded. 9 s voice message transcribed
in 0.46 s (model start included), 3 s in 0.05 s; reopening shows cached text at once.

## Genius Typer 0.13.1: everything after the merge (2026-10-26)

Profiling build (`PROFILE=1 scripts/install.sh`), M1-series, macOS 26.6.

| Check | Result |
|---|---|
| Idle after launch (`scripts/profile.py 30`) | 23 MB, 0.03 % CPU, 0 wake-ups/s |
| `--stress-test` (panel ×10 + clipboard history ×10, 3 rounds) | 41.6 → 38.9 → 41.7 MB; live heap 13.20 → 13.23 MB after rounds 1 and 3 (`heap`) |
| `--dictation-stress-test` (all settings pages + model load/run/unload, 3 rounds) | 41.1 → 41.4 → 41.4 MB, helper 34.5–34.7 MB and exits on unload; pages open in 40–118 ms (first `general` 275 ms) |
| `leaks` | 286 objects, 14 KB, all inside macOS (`NSXPCConnection` "com.apple.linkd.autoShortcut" cycles of App Intents), none of ours |
| `--transcribe-file` (10 s of `say -v Milena`) | exact text; 0.35 s with the helper start, 0.08 s warm; app 20 MB + helper 36 MB |

After the settings window has been opened once the app stays at ~41 MB instead of 23: +6 MB of
live one-time runtime caches (Swift metadata, method caches, SwiftUI type descriptors; they do not
grow on reopening) and ~13 MB of freed but fragmented malloc pages that
`malloc_zone_pressure_relief` cannot return (the same effect as with the model in-process, see
above). Not a leak; moving the settings window into its own process would be the only cure.

### Dictation pill and animations (`--indicator-test`)

12 s per animation (10 s of steady speech, 2 s quiet), CPU of the app, two rounds:

| | Before (APNG, layer shadow) | 0.13.1 (`.frames`, baked shadow) |
|---|---|---|
| Pill only (the default) | 1.2–1.9 % | 1.2–1.3 % |
| Monkey | 4.9–5.4 % | 3.2–3.3 % |
| Grey cat | 3.8–4.9 % | 2.7–3.2 % |
| Cat in a wig | 4.5–4.8 % | 2.9–3.2 % |
| Bruce | 6.0–7.1 % | 3.6–5.2 % |
| Footprint while shown | 24.8–26.1 MB | 23.6–24.1 MB |

#### 0.13.12: level styles (2026-10-26)

`--indicator-test` now runs each level style without an animation, then each animation with the
bars, at the owner's speech levels (0.15–0.36, random, 12 a second) instead of a steady 0.6, two
rounds. WindowServer measured from outside with `ps -o time=` over the same 12 s. The machine was
busier than for the table above (WindowServer 43.8 % with no pill at all), so the pill numbers
are higher than 1.2 % there; compare the rows with each other.

| | App CPU | WindowServer | Footprint |
|---|---|---|---|
| Nothing shown (idle) | 0.1 % | 43.8 % (baseline) | — |
| Полоски | 2.3–2.4 % | 43.6–43.7 % | 23.8–24.4 MB |
| Плотная волна | 2.3–2.7 % | 44.2 % | 23.9–24.7 MB |
| Линия (60 fps) | 9.3–9.6 % | 43.8–44.9 % | 24.0–24.8 MB |
| Полоски + monkey | 4.7–4.9 % | 44.6–45.2 % | 24.0–25.7 MB |
| Полоски + grey cat | 4.0–4.2 % | 44.4–44.6 % | 23.8–23.9 MB |
| Полоски + cat in a wig | 4.1–4.2 % | 44.4–44.8 % | 23.8–23.9 MB |
| Полоски + Bruce | 5.5–5.6 % | 44.4–45.3 % | 24.0–24.3 MB |

The line is the only style that redraws on its own (60 times a second, the speed of the preview
the owner chose); the bars and the wave redraw only when a level arrives (~12 a second).

**0.13.13: the line on a `CAShapeLayer`.** Each frame now only builds a 40-point `CGPath` and
hands it to a shape layer (actions off); Core Animation draws it, the view is never redrawn, and
once the line is flat in silence nothing is sent at all. Same speed and look (recorded). Re-run,
WindowServer baseline 43.6 %:

| | App CPU | WindowServer |
|---|---|---|
| Полоски | 2.2–2.4 % | 43.4–43.6 % |
| Плотная волна | 2.5 % | 43.3–44.1 % |
| Линия (60 fps) | **3.2–3.4 %** (was 9.3–9.6 %) | 43.5–43.7 % |
| Полоски + monkey / grey cat / cat in a wig / Bruce | 4.8–5.2 / 4.3 / 4.6–4.7 / 5.7 % | 43.8–44.4 % |
WindowServer stays within ~1.5 % of its baseline for all of them. Footprint does not grow
between rounds.

What `sample` showed: with the pill alone the app is asleep nearly all the time (the level
bars, now their own view, redraw ~12 times a second; the text twice a second). With an animation
the time went into PNG decoding (zlib inflate + PNG filters, ~1 ms a frame at 12–15 fps).
Measured per frame: APNG 0.8–1.5 ms, the same frames as HEIC ~4 ms, raw RGBA with LZFSE 0.15 ms,
LZ4 0.05 ms (1.3× bigger than LZFSE). Now `scripts/make-mascot-frames.swift` stores the frames at
the size they are shown (96 pt high at 2×) with the shadow baked in (Core Animation blurred a
layer shadow for every new frame, in WindowServer), LZFSE-compressed, memory-mapped (clean
pages, not in the footprint): 16 MB in the bundle instead of 19 MB.
What is left of an animation's cost: LZFSE decoding, and Core Animation converting each frame
from sRGB to the screen's colours (vImage, ~40 % of it). Tagging the frames with the screen's
colour space would remove that, but colours would be slightly off on the P3 built-in screen; kept
correct. WindowServer's own CPU could not be measured: it was at ~42 % from the rest of the screen.

**0.14.0: the bars and the wave on layers (2026-10-27).** Each bar is a `CALayer` (background
colour, corner radius) whose frame is set when a level arrives, actions off, so the bars jump as
before; the flat line before the first sound is one more layer. The view has no `draw(_:)` left at
all, for any style. Same look (screenshots of the demo). `--indicator-test`, one run before, two
after (WindowServer ~44–45 % with or without the pill, within the resolution of `ps`):

| | App CPU before (drawn) | After (layers) |
|---|---|---|
| Полоски | 2.2 % | **1.1–1.4 %** |
| Плотная волна | 2.3–2.4 % | **1.2–1.8 %** |
| Линия (unchanged) | 2.9 % | 2.8–3.1 % |
| Полоски + monkey | 4.3 % | 3.4–3.9 % |
| Полоски + grey cat | 3.8–3.9 % | 2.8–3.0 % |
| Полоски + cat in a wig | 3.9–4.0 % | 3.1–3.4 % |
| Полоски + Bruce | 5.0 % | 3.9–4.8 % (one 7.2 % while the machine was busy) |
| Footprint | 23.7–25.5 MB | 23.3–25.7 MB |

Drawing 5 rounded rectangles 12 times a second was cheap, but each redraw also meant AppKit
display passes and a new backing image for the view; setting a few layer frames costs about half.

**Same day: bars and wave glide at 60 fps.** The owner found the wave late and jerky next to the
line (a pause showed only after ~1 s). Now they move on the line's 60 fps timer: a steady glide,
the newest bar following a smoothed level, the wave crossing in ~0.65 s instead of 1.3 s; frozen
once quiet and evenly placed. The cost is the line's:

| | Jumping, 12/s (layers) | Gliding, 60 fps |
|---|---|---|
| Полоски | 1.1–1.4 % | 2.6–3.0 % |
| Плотная волна | 1.2–1.8 % | 2.9–3.2 % |
| Линия (unchanged) | 2.8–3.1 % | 2.8–3.0 % |
| Полоски + animations | 2.8–4.8 % | 4.4–7.3 % |

Footprint 23.8–26.3 MB, not growing between rounds.

**No timer in the pill (2026-10-27).** The clock is gone and the level row took its place (14
bars, 28 thin ones, a 75-point line); the pill no longer redraws twice a second while recording.

## 0.14.0 check-up (2026-10-27, the line style)

`scripts/profile.py` (footprint, CPU, idle wake-ups), `--indicator-test` (line rows only),
`--transcribe-file` on 10 s of synthesized Russian speech:

| | Genius Typer | Engine helper | CPU |
|---|---|---|---|
| Idle, just launched | 22 MB | not running | 0.03 %, 0 wake-ups/s |
| Pill with the line, 12 s | 22.5–23.9 MB | — | 2.8 % (WindowServer within noise) |
| Transcribing (model loaded in 0.18 s, 10 s of speech in 0.08–0.32 s) | 19.7 MB | 36.0–36.8 MB | — |
| Idle right after, helper still loaded | 24 MB | 36 MB | ~0 % |
| Idle after the owner's own use for a while, helper loaded | 31 MB | 41 MB | 0.07 %, 2.4 wake-ups/s |

The helper leaves after `unloadAfterMinutes` (5) without dictation, so idle is ~22–31 MB in all.
The pill test feeds levels without the microphone: a real dictation adds `AVAudioEngine`'s capture.

**Soft ends and a faint glow (2026-10-27).** A gradient mask fades both ends of the level row and
a white shadow (radius 3) makes it glow. `--indicator-test`, two rounds: Полоски 2.6 %, Плотная
волна 2.7–2.8 %, Линия 2.7 % (2.8 % before), footprint 23.0–23.9 MB; WindowServer 43–44 % against a
45.8 % baseline, so within noise: the mask and the blur of a 100 × 30 pt layer cost nothing visible.

## Words on the fly (0.27.2, 2026-12-11)

`--live-text-test <audio>` (new): the audio played as a live dictation, looped, in four ways,
logging the app's and the helper's CPU and footprint; `-liveTextTestSeconds 60`,
`-liveTextTestRounds 1`, `-liveTextTestMode <prefix>` pick the length, rounds and one mode.
Audio: 30 s of `say -v Milena` Russian. WindowServer sampled with `top` alongside. M-series,
macOS 26.

Model cost per preview, by length of the audio (the helper alone, 5 runs each): 2 s 32 ms of
CPU, 10 s 104 ms, 20 s 270 ms, 30 s 366 ms, 60 s 594 ms, 90 s 848 ms. Every preview used to
transcribe the whole recording every ~0.6 s, so a minute of dictation kept a core busy.

| 25 s unless said | App CPU | Helper CPU | WindowServer | App footprint |
|---|---|---|---|---|
| Old pill (bars) | 2.0–3.1 % | — | ~2 % | 27 MB |
| New pill, no words | 1.9–3.0 % | — | 1.7 % | 27 MB |
| New pill + words (no model), before | 14.9 % | — | 2.9 % | 30 MB |
| … after | 3.1–3.7 % | — | — | 30 MB |
| Model on the whole recording, 60 s (before) | 3.3 % | 57 % | — | 120–188 MB |
| Tail since a pause, 10 s limit, 60 s | 3.6 % | 21 % | — | 33 MB |
| … 6 s limit (kept), 60 s | 3.7 % | 18.4 % | — | 33 MB |

- **Words drawing** (`sample`): the blue → white of every letter was an animation of the text
  layers' `foregroundColor`, three layers a letter: Core Animation redrew their glyphs in the app
  every frame (`-[CATextLayer drawInContext:]` under `display_if_needed`). Now the letter's
  colour layers fade in by opacity from the blue's share of their channel, and a settled word is
  white with a blue copy over it fading out: render-server work only. The pill's shadow path is
  set only when its size changes.
- **Model**: `PreviewWindow` / `LivePreviewer` transcribe only the tail since the latest pause
  (cut once longer than 6 s, at the quietest place past 20 s without one); the speech before it is
  transcribed once and kept as text. No preview while nothing new was said (no level 4 dB over
  the background), so pauses cost nothing (the looped test audio has none of those).
- **Memory**: `AudioRecorder.snapshot()` handed out the whole array, so the recorder's next append
  copied all of it, and each preview made new large blocks; macOS kept ~90 MB of freed large
  blocks (`MALLOC_LARGE (empty)`) that `malloc_zone_pressure_relief` did not return. Now only the
  parts needed are copied (`samples(_:)`): 33 MB after a minute, the same after the second round.
