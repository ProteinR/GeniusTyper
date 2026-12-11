# Genius Typer: agent guide

GitHub: ProteinR/GeniusTyper, public since 2026-10-27 (was ProteinR/GeniusSwitcher; README.md /
README.ru.md, SETTINGS.md, MIT `LICENSE`). App `~/Applications/Genius Typer.app`,
bundle ID `com.dmemruk.GeniusTyper`, module and folder `GeniusTyper`.

Personal macOS menu bar app for everything about typing text: **Genius Switcher** (RU/EN layout
fixing, replaced Caramba Switcher; ё; clipboard history, replaced Maccy) and **Diktant** (voice
dictation, replaced TypeWhisper) merged into one on 2026-10-26: one icon, one login item, one set
of permissions (Input Monitoring, Accessibility, Microphone). Diktant's git history is merged in
(its sources are under `GeniusTyper/Dictation/`, the helper is `GeniusTyperEngine/`). History of
names: "Switcher" → "Genius Switcher" (2026-10-18) → "Genius Typer" (2026-10-26, new bundle ID).
Layouts: ABC + RussianWin.
Icon: `scripts/make-icon.swift`: the "Genius" meme face (`scripts/genius.png`) in a red "no" sign — no more gibberish — plus keycaps "A" / "Я".

**Migration** (`Migration.swift`, first launch only, flag `migratedFromSwitcherAndDiktant`): the
settings of `com.dmemruk.GeniusSwitcher` and `com.dmemruk.Diktant` are copied into
`com.dmemruk.GeniusTyper` (Diktant's `sounds` → `dictationSounds`, `shortcut` →
`dictationShortcut`; window frames and the icon position skipped), `Application Support/GeniusSwitcher/*`
into `Application Support/GeniusTyper/`, `Application Support/Diktant/*` into
`Application Support/GeniusTyper/dictation/` (copied, not moved), dictation stays on if Diktant was
used, and the app registers itself as a login item.

## Menu and settings (designed with the owner on 2026-10-26, from an interactive preview)

- **Left click** (`QuickPanel.swift`): a short menu-like panel under the icon, built on show and
  released on close. Rows only for parts that are on: "История диктовок ›" (column
  on hover, 0.3 s, like a submenu), "Буфер обмена ›" (`ClipboardSide`; "История буфера" until 0.22.1, asked 2026-10-28: the
  30 newest entries, a snapshot taken on opening and on each search, so copying, which moves an
  entry to the top, does not reorder it; search as in the history window; text in 3 lines,
  images as thumbnails; a click copies with formatting, as ⌥⏎; "Вся история…" opens the settings' История → Буфер обмена;
  the entry under the pointer opens the history window's preview on the left of the panel,
  `ClipboardHoverPreview`: after 0.6 s, then at once from row to row; it stays while the pointer is
  on it, so a long text can be scrolled, and goes 0.3 s after the pointer left both).
  The columns have one fixed size (`SideColumn`, 400 × 436 pt, the history's), so switching between them or
  voice texts arriving never resize the panel (it jumped, 2026-10-28), and they look the same
  (asked 2026-10-28: the margins differed): search field, rows of `SideRow` (date line with copy
  and delete, the text under it; a click copies and closes the panel), `SideFooter` (left:
  `AllHistoryButton` "Вся история…" in every column, opening the settings' История on that
  column's tab; right: the shortcut; asked 2026-10-29); then
  **"Исправлять текст"** (= not paused: one switch instead of Genius Switcher's separate "Пауза",
  which confused the owner next to "Автоисправление") and under it "в «app in front»"
  (`autoOffApps`); "Клавиши не видны: защищённый ввод" while macOS Secure Input is on
  (`SecureInput.holder()`, checked on opening: key taps then get only modifiers, so Caps Lock,
  Esc and the auto-fix stop; loginwindow sometimes keeps it after the screen was locked, cure:
  lock and unlock, 2026-10-26); "Нужны разрешения" when one is missing; "Настройки…", "Завершить". Icon hidden:
  the panel opens at the top right (reopening the app from Spotlight/Finder).
- **Right click**: Исправлять текст, Буфер обмена (with its shortcut on the right), История диктовок…,
  Настройки…, Проверить обновления…, Завершить.
- **One look across the app** (0.22.2, asked 2026-11-20 after a mockup: the panel had stayed in the
  old style): every part has one symbol and colour everywhere, `SettingsTile` in the settings'
  sidebar and rows, `MenuIcon` (the same tile at 20 pt) in the left-click panel: История диктовок `clock.fill`
  orange, Буфер обмена `doc.on.clipboard.fill` teal, Исправлять текст `keyboard.fill` blue,
  Настройки `gearshape.fill` gray, Распознавание `bolt.fill` indigo; "Завершить" a plain glyph. One
  name per part ("Буфер обмена", not "История буфера"). The version is only under the settings'
  pages (with the GitHub link, as in MeetRec); the panel's last line is the dictation key alone.
  Раскладка and Буфер обмена have the switch card, then rows with tiles (`TiledLabel`), no
  sub-pages: they have 6 and 3 settings, Диктовка needed pages for ~20.
- **Settings window** (`SettingsWindow.swift`, `SettingsPages.swift`, `Dictation/DictationPage.swift`;
  built on open, released on close): Основное (login, icon and the language on it, all
  permissions with their state), Раскладка, Буфер обмена, Диктовка, История (dictations),
  Статистика (Печать = the journal numbers, `TypingStatsView`; Диктовка = `DictationStatsView`).
  Sidebar (0.22.0, after MeetRec's redesign and an interactive mockup, asked 2026-11-19): each page
  a white symbol on a coloured tile (`SettingsTile`), under the list the version and a link to the
  owner's GitHub (ProteinKit's `AboutFooter` and `Links.author`; may become a landing page later).
  **Диктовка is a list, not one long form**: the switch, then rows (`SettingsLinkRow`: tile, title,
  one-line summary, chevron) Распознавание, Клавиша, Запись и вставка, Индикатор, История диктовок,
  each opening its own page (`DictationSubpage`, kept in `SettingsWindow.Navigation.dictationSub`;
  "‹ Диктовка" or Esc goes back, `SubpageHeader`), so nothing unfolds in place.
  **The rule**: Раскладка, Буфер обмена and Диктовка each start with their own switch
  (`ModuleSwitch`), everything under it is grey and inactive while it is off (`.active(_:)`). The
  sidebar had green dots for the parts that are on; removed 2026-10-29, the owner found them
  unclear. The model and its settings are inside
  Диктовка. "Переключать раскладку клавишей Caps Lock" is its own section in Раскладка and works
  even while fixing is off. Switches are ProteinKit's `LightSwitchStyle(spreads: true)` (the system one took ~100 MB of
  graphics memory), menus are `Menu`, segments are `Segments`, no `TabView`.

## What it does now

- **Caps Lock switches the layout** instantly on every press (`CapsLockSwitch.swift`): Caps Lock is
  remapped to F18 with `hidutil` (session only, removed on quit), F18 in the key tap selects the other
  layout with `TISSelectInputSource`. F18 is swallowed by a small filtering tap (needs
  Accessibility): apps beeped at it on every press (2026-10-19). ⇧ + Caps Lock toggles the real Caps Lock. One rule: Caps Lock
  makes the text be in the other layout. Right after an auto-fix it undoes it; in the middle of a
  word (letters typed, no separator yet) it retypes those letters in the other layout and switches
  (`retypeCurrentWord`, journal `capsFix`), the word goes on as one word, unless the letters already
  are a word as typed (detector `keep`: "пишут" + Caps Lock + ":" stays "пишут:", 2026-10-20);
  otherwise it only switches. **Caps Lock twice** (within 0.4 s, `convertPhrase`, journal
  `phraseFix`/`phraseUndo`): the tracked text since the last line break goes into the layout in
  which more of its words are words (`PhraseFix`; a tie, e.g. names only: the other layout of most
  keys); nothing to change → the second press is a plain one. Caps Lock right after undoes it.
  Competitors use double Shift or Pause for "convert last word"; Caps Lock covers it here.
- **Auto-fix** (`AutoFixer.swift`, Accessibility permission): after a space or punctuation (not
  Enter), a word with verdict `fix` on all its keys is erased and typed in the other layout, and the
  layout is switched. One-letter words right before it go along when they are not a word as typed
  and are one in the other layout (`OneLetterWords`: "z lfdfq" → "я давай", not "z давай"). ⇧+Space ends a word without fixing it (journal `autoSkip`). Caps Lock right
  after a fix (no key in between, 5 s) undoes it. Undo, or ⇧+Space twice for the same word
  (`SkipCounter`, memory only), shows `ExceptionSuggestion`: a non-activating panel in the top right
  ("«rtl» — в исключения?", hides after 8 s, never takes the focus). Off by default in terminals and
  code editors. Genius Typer's own events carry a marker and are ignored by the tap.
  **Edge punctuation** (0.23.0, from the words log 2026-11-21): when every key converted is no
  word, punctuation at the edges stays as typed if its key is a letter in the other layout and
  the letters between are a word there (`LayoutDetector.fix`): "gkfy:" → "план:", not "планЖ";
  a whole conversion that is a word still wins ("kj," → "лоб").
  **Caps Lock after a one-letter word** (0.23.0): Caps Lock right after "f " (nothing typed since)
  retypes the letter in the other layout and switches ("а "), only for a letter that is no word as
  typed and one there (`OneLetterWords.follows`, `retypeLettersBefore`, journal `capsFix`; Caps
  Lock again undoes it). The words log had f/z/d/b/e erased and retyped by hand ~25 times in a
  month, and 23 Caps Lock presses right after "f ".
  **Remote desktops** (`AutoFixRules.remote`: Microsoft Remote Desktop / Windows App, Screen
  Sharing, Parsec, AnyDesk, TeamViewer, RustDesk, Jump, VNC Viewer, Citrix) are always "Не
  исправлять в" and Caps Lock retypes nothing there (it still switches): the remote computer types
  with its own layout ("clear" was judged "сдуфк" 13 times in Remote Desktop).
- **ё** (`Yoficator.swift`, as Caramba's "Ёфикатор"; panel "Ставить ё", on by default): after a
  space or punctuation a Russian word typed with е where ё is always right gets it ("еще" → "ещё",
  "Артем" → "Артём", "ЕЩЕ" → "ЕЩЁ"); also in words the auto-fix turns into Russian. Only the letters
  from the first ё on are retyped. Words with both spellings (все/всё, узнаем/узнаём) are never
  touched. Same rules as the auto-fix: not after Enter, ⇧+Space keeps the word, Caps Lock right
  after puts е back (journal `yoFix` / `yoUndo`) and offers the exceptions (a word there is never
  given ё), off in "Не исправлять в" apps. Dictionary `GeniusTyper/yo.txt`: eyo-kernel's
  `dictionary/safe.txt` (MIT, github.com/hcodes/eyo-kernel, licence in `yo-LICENSE.txt`) expanded
  by `scripts/make-yo-dictionary.py` into ~107 000 sorted forms; memory-mapped and binary-searched,
  no heap. To update: download a newer `safe.txt`, run the script, run the tests.
- **Exceptions window** (`ExceptionsEditor.swift`; panel "Изменить…", right-click "Исключения…"):
  tab "Слова" = `UserExceptions`, words as typed, never fixed, stored as text in the settings
  (`userExceptions`), never in the journal. Only the owner fills it: an agent seeded it on
  2026-10-18 with INVENTIRE abbreviations (rtl, ctx, deps…) the owner never types, and the owner
  deleted them as useless; do not add words on your own. On 2026-10-26 it held len, rec, вифи, ии,
  мд, сиви, смс. Tab "Приложения": "Не исправлять в" (`autoOffApps`) and "Не следить в"
  (`excludedApps`), added from the current app, running apps or Finder. Older undos (before 0.3.0)
  added hashes of the key codes (`FixExceptions`, no text): still honoured, "Сбросить" clears them.
- **Clipboard history** (replaces Maccy, 2026-10-19; `ClipboardStore.swift`, `ClipboardItem.swift`
  = pure rules, tested, `ClipboardWindow.swift`, `HotKey.swift`): ⇧⌘C (Carbon hot key, key code, works
  in any layout) opens a non-activating panel at the pointer: search (also in the wrong layout:
  "ghbdtn" finds "привет"), list with app icons, preview beside it after 1.5 s. **Opening** (0.22.4, asked
  2026-11-20, chosen from four in a preview): the window grows from the pointer, 92 % → 100 %,
  while it fades in, 0.18 s, ease (0.2, 0.8, 0.2, 1); a fade only with Reduce Motion; Esc, ⌘W, a
  click elsewhere and the shortcut again fade it out in 0.1 s (`dismiss`), choosing an entry closes
  at once (`hide`: the ⌘V must reach the app in front). Core Animation on the content layer only
  (render server, GPU, nothing redrawn): measured ~54 ms of CPU per open + close against ~60 ms
  instant, while the window's `alphaValue` cost ~78 ms (AppKit steps it per frame). No window
  shadow (`hasShadow` off, as MeetRec's panel): the window is 28 pt bigger on every side and
  `CardView` draws the card's own shadow (a layer with a shadow path) and a 0.5 pt white 14 %
  hairline, so they grow with it. The WindowServer's shadow stayed full size around the growing
  content, and turned on after the opening its light edge appeared over the window (0.22.4; the
  owner: plainly something added on top). A click in that margin closes the window. ⏎ pastes (⌘V posted
  to the app in front, needs Accessibility), ⌥⏎ copies only, ⇧⏎ without formatting, ⌥1…9 (⌘1…9
  until 0.22.0), ⌥⌫ deletes. **Tabs** "Буфер обмена | Диктовки" while dictation is on (0.22.0,
  asked 2026-11-19: with the icon hidden a dictation pasted nowhere could not be found): it always
  opens on the clipboard; Tab, ⌘1 / ⌘2 switch; the dictations tab shows the newest 500 of the
  history (read on switching, made into text `ClipboardItem`s with the row's app bundle, so search
  and preview are the clipboard's), ⏎ pastes through `Paster` (transient, the clipboard given back),
  ⌥⌫ deletes from the history, the gear opens Диктовка → История диктовок. Polls `changeCount` every 0.5 s. Keeps text (+ RTF/HTML), images (TIFF saved as PNG) and
  files, same content moves to the top; limit in MB (panel: 50/100/200/500, default 100) plus 1000
  entries. Skips password managers, "Не следить в" apps, nspasteboard.org private/transient types
  and seed phrases (Maccy's regex). Stored in `~/Library/Application Support/GeniusTyper/clipboard/`
  (`index.json` with texts + one folder per entry). Measured against Maccy: `MACCY-BASELINE.md`.
  The shortcut is changeable in the panel ("Открывать": click, press a combination with ⌘/⌥/⌃;
  `KeyCombo`, stored as `clipboardHotKey`). As in Maccy, the gear at the bottom right of the
  history opens the panel (its clipboard section), and "Открыть" next to "Открывать" in
  the panel opens the history. Maccy must not run at the same time: both take ⇧⌘C, the
  second registration does not fail and the app registered last gets it; the panel warns while
  Maccy is running.
- **Watches typing, listen-only** (`Observer.swift`, Input Monitoring permission). Clicks, arrows, ⌘/⌃ shortcuts and app switches reset the tracked line.
- `WordTracker.swift` (pure, tested): keys → finished words and *rewrites* (erase, then retype).
  Words are kept as physical keys, so "ghbdtn" and "привет" are the same keys in two layouts.
  The layout of each key is the selected input source at that moment. Not the character in the
  event: after Genius Typer switches the layout itself, events keep carrying characters of the old
  layout while the app types in the new one (2026-10-18: "hello" typed in Russian was judged English).
- `Detector.swift`: detector v0: macOS spell checking in both layouts plus a script
  check (the Russian checker accepts Latin "ok"/"git"). All-caps words of 2–5 letters (RTL, API)
  are abbreviations: skipped. The other side must have a vowel (y counts): the English checker
  accepts "bb", "cvc", "vl" (from ии, смс, мд). The auto-fix (`fixes(_:language:before:)`) also
  keeps a word of ≤4 keys when the two words before it in the line are real words in the same
  layout ("сделай мне ии"); one word is not enough ("ok ns" → "ok ты"). It is a dictionary, not a model: words missing from it are "unknown"
  (letter n-grams are the planned next step, after real journal data; journal before 2026-10-20 is
  mostly the owner's testing). Verdicts: keep / fix / ambiguous / unknown /
  skip.
- `Recorder.swift`: tracker output → journal entries; a manual wrong-layout fix = rewrite with a
  layout change and the same keys retyped (full or prefix). Words flagged "fix" but left alone for
  20 s count as detector false alarms.

## Dictation (was Diktant)

Off by default on a fresh install (`Prefs.dictationEnabled`, the Диктовка switch): off = no key
tap, no hot keys, no microphone, the model unloaded (`Dictation.setEnabled`). **ё in dictated text** (`dictationYo`,
on by default): `Yoficator.restoreText` runs over the transcript before pasting (Parakeet nearly
always writes е). Its hot keys and Genius Typer's clipboard hot key are Carbon hot keys with their
own handlers on the same target: each handler takes only its own signature ("DKTY" / "GSKY") and
returns `eventNotHandledErr` for the others (otherwise the first handler swallows every hot key).


- **Dictation key** (`Shortcut`, `HotkeyMonitor`): right ⌥ by default, changeable in settings
  ("Изменить": a modifier pressed and released alone — right/left ⌥ ⌘ ⌃ ⇧, Fn — a key with ⌃/⌥/⌘,
  or an F-key alone; F18 is excluded, it is Caps Lock). Stored as a key code, so
  layout-independent. **Hybrid** (`HybridPress`, tested): hold = push-to-talk, release stops; a tap
  (< 0.35 s) = toggle, the next press stops. A single modifier is watched by an event tap on
  modifier changes only; a combination is a Carbon hot key (no tap). Every key is watched only while
  recording: Esc cancels (switch, swallowed), another key or modifier while the dictation modifier
  is held cancels silently (it was ⌥+key). Start sound and pill come 0.15 s late for that reason.
- **Recording** (`AudioRecorder`): default microphone via `AVAudioEngine`, converted to 16 kHz
  mono; the engine exists only while recording. Shorter than 0.3 s is dropped. The engine is
  started again on `AVAudioEngineConfigurationChange` and when no buffer came for 0.7 s (at most
  5 times; log "Microphone restarted", "First sound … after"): AirPods switching to their headset
  mode stopped it silently, and 51 dictations held for seconds recorded 0 s (2026-11-02).
- **Engines** (Диктовка → Распознавание, `RecognitionPage.swift`: "На этом Mac | Через интернет"):
  local **Parakeet Ultra** (`parakeetUltra`; Moondream's
  post-trained v3, same architecture and speed, int8 encoder, ~630 MB, folder
  `FluidAudio/Models/parakeet-ultra`; FluidAudio 0.18.5, CoreML on the Neural Engine, 25 European
  languages with automatic detection; RU/EN is what matters). **Parakeet TDT 0.6B v3** was removed
  from the choice in 0.22.0 (the owner: Ultra is better everywhere): a stored `parakeetV3` becomes
  Ultra (downloaded if missing), an old v3 folder gets a "Удалить" row; the helper still accepts
  `v3` but the app always passes `ultra`. Ultra chosen
  on 2026-10-28 after a comparison on the owner's meetings and an English lesson (2 h 15 min, 482
  chunks ≤25 s): same speed (61 vs 65 s) and helper memory; where they differed (21 % of words)
  Whisper turbo sided with Ultra 216 times, with v3 71; Ultra much better on the owner's accented
  English ("gravitate", "communicate" where v3 heard "predicate", "integrate"), a little better on
  Russian (English terms in Latin: "editable", "Inventory List"), fewer uh/um; its slips: rare
  Ukrainian letters (є, і), 6 `<unk>` against 1. Whisper transcripts are no reference (they
  hallucinate in silence, guess wrong languages, smooth speech).
  **Ultra kept on 2026-12-03** after newer models were compared on the owner's microphone track
  (451 chunks, 46 min: two Russian meetings with English terms, an English lesson and meeting;
  the 303 chunks where models differed judged by `openai/gpt-transcribe` via OpenRouter, Whisper
  turbo as a second opinion; word errors on those chunks RU / EN): Ultra 13.0 / 13.7 %;
  **Fluid Speech Pro** (FluidVoice, a fine-tune of Ultra, `FluidVoice-Labs/fluid-speech-pro-coreml`)
  11.9 / 14.3 %, a tie on Russian (the judges disagree), writes near-verbatim ("вот", repeats),
  2.5× the memory (160 MB); **Nemotron Unified ASR 0.6B** (NVIDIA, in FluidAudio since 0.18.0)
  24.4 / 10.7 % with language auto, 13.9 / 10.7 % with `ru`: better English, worse Russian
  ("прот", "Себра Твадцать один"), English terms in Russian speech mangled, half the CPU, 1.2 GB.
  All answer a 4–12 s phrase in ~50 ms. Moving from FluidAudio 0.17.7 to 0.18.5 left Ultra's
  text the same (fillers only, 14 of 451) with 7 % less CPU; the first load after it recompiles
  the encoder for the Neural Engine once (~13 s, then 0.45 s). Pitfall: `AsrModels.load(from:)`
  loads `<parent>/<repo folder>`, not the folder given (it silently downloaded Ultra in place of
  another model); `AsrModels.loadLocal(from:)` reads exactly that folder. The benchmark (chunks,
  the cloud reference, scripts) is kept in a private local folder `asr-bench` next to this
  project, never in this public repository. Cloud ones via
  the OpenAI-compatible `/audio/transcriptions` (0.22.0, asked 2026-11-19): a provider menu (Groq,
  OpenAI, OpenRouter, "Другой сервис" with its own address; no Anthropic: its API has no speech-to-text, so the greyed
  menu item of 0.22.0 was removed in 0.22.1 at the owner's request), the key opened by "Добавить ключ / Заменить" with "Отмена" and "Сохранить и
  проверить" (the old row expanded on choosing and closed only by "Готово", saving what was typed),
  the model from the provider's `/models` (`CloudModels`: Groq's whisper ones, OpenAI's
  transcribe/whisper ones without `-diarize`, OpenRouter asked with `output_modalities=transcription`,
  another service's whole list or a typed name; the recommended one first; kept in `models.<id>`).
  A cloud engine without a key, or one that fails, falls back to Ultra when it is on disk (the
  history names the model that really ran). Keys in the login Keychain (`Keychain`). Tested
  2026-11-19 with the owner's keys on a synthetic Russian phrase with English terms: OpenRouter's
  `/audio/transcriptions` takes the same multipart request and lists 30 models (AssemblyAI,
  ElevenLabs, Google, Mistral, xAI, Moondream's parakeet-ultra, OpenAI…); `openai/gpt-transcribe`
  was the cleanest (recommended), Gemini, Grok and ElevenLabs close, Deepgram nova-3 heard English
  without a language; OpenAI's key listed models but had no credits (429, now "нет денег на счёте
  или лимит"), its `gpt-live-transcribe` / `gpt-realtime-whisper` are filtered out (socket only);
  Anthropic has no `/audio/transcriptions` and its Messages take only PDF documents.
- **The model runs in a helper process** `Contents/MacOS/GeniusTyperEngine` (`GeniusTyperEngine/main.swift`;
  only it links FluidAudio; second argument `v3` or `ultra`). Genius Typer starts it when recording starts (the model loads in ~0.2 s
  while the user speaks), sends samples over stdin, reads JSON lines from stdout, and closes its
  stdin after `Prefs.unloadAfterMinutes` (default 5; 1/5/15/60/never) without dictation, so it
  exits. Why: loading the model in-process left ~30 MB of fragmented malloc memory that
  `malloc_zone_pressure_relief` could not give back (54 MB idle forever after the first
  dictation, `PROFILING.md`). The helper also downloads the model (`download` mode, into
  `~/Library/Application Support/FluidAudio/Models/parakeet-ultra` or `parakeet-tdt-0.6b-v3`; the
  selected one is started automatically on first launch). The first load ever compiles the model for the Neural Engine (one-time, >10 s;
  cached by macOS in `~/Library/Caches/com.apple.e5rt.e5bundlecache`, survives rebuilds).
- **Paste** (`Paster`): text to the clipboard marked `org.nspasteboard.TransientType` (the clipboard history skips it), ⌘V posted, previous clipboard restored 0.5 s after the app
  read the text (a data provider hands it over on request; 5 s if nobody asks) unless something
  else was copied. A fixed 0.6 s pasted the old clipboard when the app was busy (2026-10-27). Needs Accessibility (the key taps need it too); without it the text
  stays on the clipboard and the pill says so.
- **Indicator** (`Indicator`): TypeWhisper's "Overlay" + "Classic": dark pill at the bottom centre
  of the screen with the pointer: red dot and 14 level bars up to 30 pt (no timer since 2026-10-27: the bars took its place) (pill 38 pt high; `LevelBars`: 0.02…0.40
  onto the height with a 0.7 power curve, tuned on the owner's recorded voice
  (silence 0.00, speech mostly 0.15–0.36, peaks ~0.47; only its levels are kept, in
  `Tests/GeniusTyperTests/Fixtures/owner-speech-levels.txt`, the public repository has no voice;
  `LevelBarsTests` keep it; `-saveDictationAudio <file.wav>` records a new sample and logs its level
  percentiles, `scripts/audio-levels.swift` turns it into levels); a flat white line from the first frame until the first sound, then bars to the end of
  the dictation, the quiet ones 10 pt (dots read as "loading"; a line coming back in soft speech
  read as "not hearing"; both seen on recorded dictations) (asked 2026-10-26: 3 pt dots, dim bars and bars
  filling in one by one all read as "wait, loading"); "Распознаю…"; short messages
  (no model, no key, nothing recognised). AppKit-drawn `NSPanel`, built on show, released on hide.
  **Soft ends and glow** (asked 2026-10-27): the level row fades out at both ends through a
  gradient mask on the view's layer (16 pt on the left, 10 pt on the right, where the newest sound
  comes in), and the layer holding the bars or the line has a faint white shadow (radius 3,
  opacity 0.35); the mask is taller than the view so the glow is not cut. No CPU cost measured
  (line 2.7 % against 2.8 %, WindowServer within noise).
  **Adaptive scale** (`LevelScale`, asked 2026-10-27: with AirPods nearly every word filled the
  bar): the bars show a 15 dB window hanging 2 dB below the loud speech of the last seconds (peak:
  up at once, down 0.4 dB/s while speaking, 30 dB/s while the voice is 2 dB below the window,
  frozen in pauses), cut at the background (down at once,
  up 0.8 dB/s), at least 8 dB wide; the mascot's "loud" is on the same scale. Learnt per microphone
  (input name) and kept in `levelScales` when a dictation with ≥1 s of speech (4 dB over the
  background, `isSpeech`, not by the bars) ends, so the next one
  starts calibrated. 2026-10-27: one loud sound kept a peak of 0.91 for the MacBook microphone
  (speech 0.15–0.37), the line stayed flat in every dictation and, as speech was then counted by
  the bars, the scale was never kept again; now the voice shows within ~2 s and the scale heals
  itself. The demo and `--indicator-test` use `LevelScale.standard` (= `LevelBars`) and
  keep nothing. `LevelScaleTests`: the owner's levels as recorded, 10 dB louder over noise and 4 dB
  quieter give alike bars (median 0.6–0.85, ≤12 % at the top; the fixed scale put 48 % of the
  louder ones at the top). The log has "Level scale for <mic>" after each dictation.
  **Level style** (`LevelStyle`, Диктовка → Индикатор, asked 2026-10-26 after an interactive
  preview of six): "Полоски" (above, default), "Плотная волна" (28 thin bars scrolling, a dotted
  line in silence, like Voice Memos) and "Линия" (a smooth oscilloscope line that swings with the
  voice; since 2026-10-27 its crests are 18 pt apart, move left with the sound and keep their
  height, which is the amplitude, `LevelScale.amplitude`, not the bars' loudness: speech swings
  about half way, stressed syllables to the top; asked after a recording and an interactive
  preview against the old line, whose crests ran at their own speed and were nearly all full
  height; 2026-10-29 a line following the level without the sine, to stay up on a held vowel, was
  tried and reverted the same night: the owner found it less beautiful; its own 60 fps timer only while recording, the speed of the preview; a `CAShapeLayer`
  gets a new path each frame and the view is never redrawn: ~3 % CPU, ~9.5 % when it was drawn in
  `draw(_:)`; stopped on hide). The bars and the wave are one `CALayer` per bar, no `draw(_:)`
  either, and since 2026-10-27 move on the same 60 fps timer (asked: jumping once per level, 12
  times a second, the wave looked late and jerky next to the line, and a pause showed only after
  ~1 s): they glide left at a steady speed (62.5 / 86 pt a second; the wave
  used to take 1.3 s for 16 bars), the newest on the right follows a smoothed level (fast rise, a pause shows in ~0.2 s),
  the oldest fades out on the left, the newest fades in; in silence they move on to an even place
  and stop. ~3 % CPU like the line (~1.2 % when they jumped, ~2.3 % drawn;
  `DICTATION-PROFILING.md`). The demo
  ("Показать", `--indicator-demo`) uses the owner's levels.
  **"Нити"** (`strands`, `Strands.swift`; 0.24.0, asked 2026-11-21 after an iPhone dictation
  video, tuned by the owner in an interactive preview; redone in 0.24.1 after the owner saw it
  on the monitor): an LED-like dot matrix (2 pt dots 3 pt apart on whole points, so crisp on a
  1× monitor too; 11 rows, 180 × 32 pt, the pill 44 pt high) on which two mirrored sine strands,
  two dots thick, braid into a chain of three lenses, the band between them lit at a third,
  the rest a faint grid, narrowing and fading to the ends, as in the reference. `StrandsMotion`
  (pure, `StrandsMotionTests`) takes the loudness of the bars' `LevelScale` (learnt per
  microphone): ordinary speech raises the strands and makes them run; a sudden sound (fast
  envelope 0.3 over the slow one: "Д", "Т", the start of a syllable; ~0.8 a second in the
  owner's speech, every one in "д-д-д") makes them jump, part, light two more strands fanning up
  and down for 0.35 s, with a wave from the middle and a brighter flash. Lessons from 0.24.0:
  three thin strands of 1.5 pt dots 2.5 pt apart with a glow, chosen in a preview watched 3.5×
  enlarged, read as a blurred band on the monitor; its own dB scale let the background creep
  into quiet speech, so the strands lay flat while the owner spoke. Judge such styles by a
  real-size render made with the app's code, not an enlarged web preview. Hiss (с, ш) from the
  preview is left out (needs zero crossings, the app gets only levels). Drawn by
  `StrandsPainter` into one reused bitmap a frame, set as one layer's contents (~1 ms a frame),
  never a layer per dot.
  **Animation** (`Mascot`, asked 2026-10-26; Основное → Анимация, "Показать" = 6 s demo, also
  `--indicator-demo`): a cat in a wig or Bruce Almighty above the pill while recording/transcribing,
  typing at full speed while the level is above 0.3 (and 0.2 s after), then slowing down
  smoothly over 1.2 s to a stop (asked 2026-10-26: a hard stop on every pause between words looked
  like stutter). Cut out of the owner's
  GIFs with Vision by `scripts/make-mascots.swift` (largest subject only, frames where the laptop
  got lifted too are dropped; the monkey and the grey cat were removed on 2026-10-27, the owner
  found them poorly cut) into
  `scripts/mascots/*.apng` (the sources, not bundled), which `scripts/make-mascot-frames.swift`
  turns into `GeniusTyper/Dictation/Mascots/*.frames`: 96 pt high at 2×, the shadow baked in, raw
  frames compressed with LZFSE (decoding a PNG frame took ~1 ms, this ~0.15 ms; 2026-10-26,
  `DICTATION-PROFILING.md`). Memory-mapped, one frame decompressed at a time: ~0.3 MB while
  shown, ~3 % CPU while it moves (the pill alone ~1.2 %). After changing an APNG, run the script
  for it. Bruce (replaced 2026-10-26 by the owner's green-screen clip
  `m2-res_480p.mp4`, cut with ffmpeg `chromakey=0x12FF08:0.2:0.05,despill`, 15 fps, 240 px high):
  two views, one picked at random per dictation — front (crop 854:467:0:13; slow 1.0–4.0 s, fast
  4.3–6.3 s) and side (crop 690:460:110:20; slow 6.7–8.9 s, fast 11.55–13.9 s). Each starts slow
  and switches to the fast loop after 3 s of speech; a pause over 1.5 s starts slow again.
- **Words on the fly** (`LiveText.swift`, `LivePill.swift`, 0.25.0, asked 2026-12-11 "as in
  Telegram on the iPhone"; Диктовка → Индикатор → "Показывать слова на лету", `liveText`, on by
  default): while recording, `Dictation.previewLoop` sends everything recorded so far
  (`AudioRecorder.snapshot`) to the local helper every ~0.6 s (then twice as long as the last
  preview took), `EngineStore.preview` (local Ultra only, `previewsLocally`). Only a preview: the
  text pasted is the transcription of the whole recording. Preview requests share the helper with
  the final one: the helper answers in order and `LineReader` reads its lines on one serial queue.
  A new preview is matched to the shown words by the longest run they share (`LiveWords.match`,
  ignoring case, punctuation and ё): a word the model changed is rewritten alone, the rest stay;
  the letters wait only for words still there. (Comparing only the start redrew the whole rest
  and left gaps where taken-back words had kept their time, 2026-12-11.)
  **Cost** (2026-12-11, `DICTATION-PROFILING.md`, `--live-text-test <audio>`): a preview costs
  ~10 ms of CPU per second of audio, so the model sees only the tail since the latest pause
  (`PreviewWindow`, `LivePreviewer`: cut past 6 s, the speech before it transcribed once and kept
  as text) and nothing while no new speech came: a minute of dictation 18 % of a core instead of
  57 %. Only the parts of the recording needed are copied (`AudioRecorder.samples(_:)`: the whole
  array kept ~90 MB of freed large blocks). The blue → white is by opacity, never by a text
  layer's `foregroundColor` (redrawn in the app every frame: 15 % of a core, now ~3.5 %).
  **One pill** (`LivePillView`, 0.27.0, chosen by the owner from web mockups in `docs/mockups/`:
  `live-text-dot.html` № 6, `live-text-wait.html` № 2, `live-text-erase.html`; a card above the
  pill looked bad with it): a red dot that breathes with the voice (bigger, glowing), the words
  beside it. Before the first word seven small bars run in a quick wave and follow the voice once
  heard; the first word erases them right to left at the letters' rate, through the prism the
  other way round, then is written. The pill grows with the letters up to 200 pt, then into a
  second line (38 → 56 pt high); older lines scroll up under the top (`topCut`). "Распознаю…": the
  dot grey, the words white; with no words yet the text "Распознаю…" in the bars' place. Its own
  60 fps timer while shown, layers only, own shadow (the window's is off). With the words off or a
  cloud engine the old pill with the chosen level style is shown (the style menu is greyed while
  the words are on); messages are always the old pill.
  Letters (**Призма по буквам**, chosen 2026-12-11 from `live-text-prism.html` № 4; tried in the app
  and dropped: the whole-word prism, a prism wave and Telegram's blur; rejected earlier: liquid
  glass, a magnifier lens, a letter-sized glass drop) come at ~22 a second, faster when the speech
  is ahead; each starts with red and blue 10 pt apart and converges in 0.25 s (three
  `CATextLayer`s, `compositingFilter` screen; a word becomes one layer when its letters are in).
  New words are blue for 0.3 s, then white over 0.4 s (1 s + 0.6 s left nearly every word blue
  while dictating on, 2026-12-11). The demo ("Показать") shows made-up words (`Indicator.demoText`).
- **История** in the settings (`HistoryPage`) has two tabs (`Segments`, `historyKind`, asked
  2026-10-28, the clipboard added 2026-10-29): "Диктовки" and "Буфер обмена" (a snapshot of `ClipboardStore.items`, thumbnails for
  images; pasting and the preview stay in the ⇧⌘C window). Each tab is laid out the same: an "off"
  line with "Включить…" while its part is off, search, `HistoryRow`s (click unfolds, copy, delete,
  the date line on one line), `HistoryFooter`: count · size on the left, "Хранить: …" and
  "Изменить…" (to the page where it is set) on the right. Dictations are kept forever by default;
  Диктовка → История → "Хранить диктовки" (`dictationKeepDays`: 30/90/365 days or always; a
  shorter period asks first) deletes older ones after each dictation (`History.prune`), their
  statistics with them.
- **History** (`History`, SQLite `~/Library/Application Support/GeniusTyper/dictation/history.sqlite`): text
  only (no audio), forever: date, text, words, duration, app, model. Paged from disk, Cyrillic
  case-insensitive search (`lower_ru`), copy, delete. The left-click panel's column: a click on a
  row copies and closes the panel, the copy button beside it copies and stays (2026-10-27), the
  bin deletes it (2026-10-28).
- **Statistics**: week / month / all time: words, dictations, words per minute, time saved (typing
  at 45 wpm minus speaking time — TypeWhisper's figure), words per day, by app, by model; all
  totals computed by SQLite.
- **Telegram voice messages** were transcribed from the official Telegram app's cache (⌃⌥V, with
  the sender read from Telegram's SQLCipher database by the helper) from 0.13.0; **removed on
  2026-12-11** at the owner's request: Telegram now transcribes voice messages itself, with its
  own model inside the app. Gone with it: `TelegramVoices`, `VoiceTranscripts`, `VoicePanel`,
  `TelegramPostbox`, the helper's `senders` mode, SQLCipher, the `voices*` settings (left unused
  in old defaults) and `voice-texts.json` (left on disk where it was, never read). The owner
  declined importing TypeWhisper's history (2026-10-26).
- **App language** (0.28.0, asked 2026-12-11 so the README's pictures could be in English): Russian
  in the code as the key (`String(localized:)`, `LocalizedStringKey`), English in
  `Localizable.xcstrings` (source ru, 348 keys). `scripts/l10n.py sync` builds into `build/dd-l10n`
  and collects the keys from the `.stringsdata` (delete `build/` after), `merge <file.json>` adds
  translations (`{"ключ": "English"}` or `{"plural": {"en": {"one", "other"}}}`), `check` must say
  0 without English. Основное → Система → Язык (`AppLanguage.swift`, MeetRec's): as the system /
  Русский / English, written to the app's own `AppleLanguages`, "Перезапустить" when it differs.
  Pitfall: `Text(someString)` is verbatim, so a Russian literal passed as a `String` (a `title:`
  parameter, a ternary, `NSMenuItem(title:)`) needs `String(localized:)`, or it stays Russian.
  Check the English UI with `--open-settings … -AppleLanguages "(en)"`.

Not needed (TypeWhisper features left out on purpose): workflows, logins, file transcription,
recorder, speakers, dictionary, snippets, translation, sync, plugins.

### Dictation memory and CPU (Diktant alone, 2026-10-26; details in `DICTATION-PROFILING.md`)

| | Memory | CPU idle |
|---|---|---|
| TypeWhisper | ~113 MB + widget ~30 MB | — |
| Diktant idle (before the merge) | 15 MB, 0 wake-ups | 0.0 % |
| Settings window open | ~32 MB | |
| Dictating (model loaded) | ~17 MB + engine helper ~36 MB | |

Rules kept: nothing polls (one-shot unload timer, timers only while the pill is shown); no Swift
Charts / `Canvas` / system `Toggle` (`LightSwitchStyle`), plain-shape bars, `Menu` not `Picker`,
`sizingOptions` off; `Memory.giveBackSoon()` after windows and dictations.

Dictation checks: - `scripts/test.sh` also runs these unit tests (hybrid key, shortcuts, word count, history and statistics, WAV,
  synthesized speech).
- `--transcribe-file <audio>`: transcribes a file with the current engine twice, logs text, time,
  footprint of the app and the helper (`say -v Milena -o ru.aiff "…"` for Russian speech).
- `--live-text-test <audio>`: the audio played as a live dictation (old pill, new pill, words
  without the model, the model on the whole recording, the real previews), app and helper CPU and
  footprint for each; `-liveTextTestSeconds`, `-liveTextTestRounds`, `-liveTextTestMode <prefix>`.
- `-indicatorScreen builtin`: the pill on the Mac's own screen instead of the one with the pointer
  (for recording the README's pictures on the Retina screen).
- `--indicator-test`: the pill in each level style, then with each animation, 12 s each (speech at
  the owner's levels, then quiet), two rounds; logs the app's CPU and footprint for each.
- `--dictation-stress-test`: three rounds of every settings page plus load/transcribe/unload of the model,
  footprint after each step; growing every round = a leak.
- - `PROFILE=1 scripts/install.sh`: signs with get-task-allow for `heap`/`leaks`/`vmmap`.
- Log: `~/Library/Logs/GeniusTyper/geniustyper.log` (debug lines with `verboseLog` or any `--…-test`).

Sounds: start = own two short bass notes up a fourth (165 → 220 Hz) `GeniusTyper/Dictation/Sounds/start.wav`
(like system Funk, which the owner likes, but rising; Tink was too thin; chosen over a single gliding or flat note), text pasted = own single soft
sine tap at 740 Hz `GeniusTyper/Dictation/Sounds/success.wav` (`scripts/make-sounds.swift`, in the spirit of
Claude's voice-mode sounds; a brighter C6 bell with overtones was too sharp for the owner, and
system Pop sounded like a failure, so Pop now means nothing recognised / error), Esc = Funk.

## README pictures

`docs/images/`: `hero.gif` (16 s: layout fix, dictation, numbers, end card), `dictation.gif`
(Russian then English with a live CPU card), `indicators.gif` (six looks of the pill),
`settings.gif` (English settings pages). Made on 2026-12-11 in the style of a dark product promo
(black, faint glow and grid, kinetic headline words, small mono labels, cards, big counters):
the pill is recorded for real with `screencapture -v` on the Retina screen over a dark backdrop
window (`-indicatorScreen builtin`, `--live-text-test` with `say -v Milena` / `say -v Daniel`
speech, `--indicator-test` for the styles; CPU sampled with `ps` meanwhile), the frames are composed
by a CoreGraphics script at 1280×720 and turned into GIFs with ffmpeg (palettegen, bayer dither,
128 colours, 960 px, 15 fps: 1.5–4 MB each). Settings: `--open-settings <page> [sub]
-AppleLanguages "(en)" -userExceptions ""` (the owner's exception words stay out), captured with
`screencapture -o -l <window>`. Never record the owner's voice, clipboard or history for them; the
scripts are not kept in the repository.

## Public repository

Anyone can read the repository and its history. Never commit the owner's recordings (voice, screen),
clipboard contents, journal or words log, screenshots of the clipboard or dictation history, keys or
personal paths; a test on real data keeps derived numbers only (as `owner-speech-levels.txt`). The
owner's voice sample was removed from the whole history on 2026-10-26. Keep README.md, README.ru.md
and SETTINGS.md in step with features and settings keys. The signing identity is
`GENIUSTYPER_SIGN_IDENTITY` or the first of "Genius Typer Local Code Signing" / "dmemruk Local
Code Signing".

## Privacy rule

The clipboard history is the exception: it stores what was copied (that is its job), locally only.
The second exception, asked for by the owner on 2026-10-26: the **words log**
(`~/Library/Application Support/GeniusTyper/words/YYYY-MM-DD.jsonl`, `WordLogEntry`, 30 days):
only fixes with their words: auto-fix, its undo, ⇧+Space skip, Caps Lock mid-word, Caps Lock twice,
ё, manual wrong-layout fixes (`rewrite`) and detector false alarms (`flagKept`), each as `typed` →
`result`. Plain typing is never written, nor anything in the "Не исправлять в" apps (terminals,
code editors: a password retyped in the other layout must not reach a file). Switch and
"Удалить слова" in the statistics window; "Удалить журнал" deletes it too. Use it to see which
words the detector gets wrong.
The journal never contains text: only layouts, lengths, verdicts, timings and the app bundle ID
(`JournalEntry`; a test checks that words do not reach the JSON). Letters exist only in memory while
a word is typed; the menu shows the last 5 fixes as text from memory only. Password managers are
excluded by default, plus "Не следить в «…»" per app. Secure Input fields are invisible to the tap.

Journal: `~/Library/Application Support/GeniusTyper/journal/YYYY-MM-DD.jsonl`, 90 days.
Log: `~/Library/Logs/GeniusTyper/geniustyper.log`.

## Next

Analyse the journal (how often, which apps, early vs late fixes, auto-fixes undone, detector
caught/missed/false alarms by word length) and improve the detector (letter trigrams); fixing
mid-word; manual exceptions; a "convert last word / selection" hotkey; later possibly merge
MonitorCtl into this app too.

Статистика → Печать (`TypingStatsView.swift`): today or the last 7 days (per day; after midnight
"today" starts empty), last fixes, journal open/delete, the words log switch.

Profiling (as in MXCtl): `--panel-test` (left-click panel 6 times, longest main-thread stall), `--history-test`
(history window, moving down until the preview opens), `--stress-test` (3 rounds of both, footprint
per round: growing every round = a leak); `PROFILE=1 scripts/install.sh` signs with get-task-allow
so `leaks`/`heap`/`malloc_history` can attach; `scripts/profile.py` for memory/CPU/wake-ups under
load. Results and lessons: `MACCY-BASELINE.md`. Keep high-frequency state (`TypingStats`,
`ClipboardStore.items`) out of what the panel observes: the kept panel re-renders even while hidden.

Build and install: `scripts/install.sh`. Tests: `scripts/test.sh` (also removes the Debug app afterwards: a second copy with the same bundle ID steals the permissions).
Both delete `build/` when done (~300 MB of intermediates and caches); `KEEP_BUILD=1` keeps it while
iterating. **When finished, leave no extra copies or caches behind**: only
`~/Applications/Genius Typer.app` (`mdfind "kMDItemCFBundleIdentifier == 'com.dmemruk.GeniusTyper'"`
shows one result), no `build/`, no DerivedData, and delete test screenshots (they show the clipboard).
Launch arguments for screenshots: `--open-settings [general|typing|clipboard|dictation|history|statistics] [recognition|key|recording|indicator|history]`,
`--menu [history|clipboard]` (a running instance ignores them: quit it first).

## Menu bar icon

`StatusItemController.swift` (derived from MonitorCtl's): left click = `QuickPanel`, right click =
menu with "Завершить". Not SwiftUI's `MenuBarExtra`: when the icon is turned off in
System Settings → Menu Bar, a `MenuBarExtra`-only app quits right after launch (MonitorCtl did, so
its keys silently stopped working, and the unit tests' host quit too). With an `NSStatusItem` the
app keeps running; opening it again from Spotlight/Finder shows the panel in a small window.

Genius Typer's icon is drawn in code (`AppDelegate.menuBarImage`): "G" with a text cursor (it
was SF Symbols' "A" with a cursor); a red `mic.fill` while dictating, an ellipsis while the text is
recognised (`MenuBarIcon.dictationPhase`). Основное → "Язык на значке: нет / RU / EN / флаг" + "с иконкой"
(`MenuBarIcon.LanguageMark`, `showsSymbol`): with the icon the language is small at its right
(text ~10.5 pt in the image; a flag is a 14 pt title, emoji flags look smaller than text), without
it the language is the whole icon ("RU" in a frame, or a flag). Meant to replace macOS's own input
menu (System Settings → Keyboard → Input Sources).

## Updates and releases

`Updater.swift` (MXCtl's and MeetRec's scheme, no Sparkle: its framework and XPC services would
cost memory for no extra safety): GitHub `releases/latest` a minute after launch and every 6 h
(`checkForUpdates`, last check `lastUpdateCheck`). A newer one: `UpdateBanner` at the top of the
left-click panel (Обновить · Позже = hidden 24 h, `snoozedUpdateVersion/Until` · Пропустить =
`skippedUpdateVersion`, a newer one shows again). No notification (it would need one more
permission). Основное → Обновления (`UpdateSettings`): check, install automatically
(`installUpdatesAutomatically`, off; waits for 2 min of no input **and no dictation**),
"Проверить сейчас" (also "Проверить обновления…" in the right-click menu), which clears skip and
snooze for the found version. Install: `.zip` next to the app, SHA-256 against the asset's GitHub
`digest`, bundle id, version, newer, designated requirement of the running copy with nested code
(the engine helper), wait for a dictation in progress to finish, swap in place, quit
(Caps Lock given back), a shell reopens it. Only a copy signed "Genius Typer Release Signing"
self-updates; `install.sh` builds (local certificate) say to update the way they were built.

Releases: `.github/workflows/release.yml` on a tag `vX.Y.Z` (= `MARKETING_VERSION`) or by hand
(Actions → Release → Run workflow): `scripts/test.sh`, then `scripts/make-release.sh` (universal
arm64 + x86_64, signed inside out: `GeniusTyperEngine`, the app, not `--deep`;
`GeniusTyper-X.Y.Z.dmg` + `.zip` + `SHA256SUMS`), signed with the secrets `GENIUSTYPER_CERT_P12`
(base64 .p12) and `GENIUSTYPER_CERT_PASSWORD`; notes = commits since the previous tag +
`.github/release-notes.md`. `.github/workflows/ci.yml` runs the tests on every push to main and
every pull request. The certificate must never change (users' permissions are tied to it); the
.p12 (created 2026-11-13, valid to 2046, leaf 788ae44d…) is in `../GeniusTyper-release-signing/`
(its README), the password in the login Keychain ("Genius Typer Release Signing p12 password");
never commit or push either. The owner's own copy switched to releases on 2026-11-13 (one more
round of granting the permissions); `install.sh` over it brings back the local certificate and the
permissions have to be granted again.

## ProteinKit (shared with MeetRec and the other own apps)

`Vendor/ProteinKit` is a copy of the owner's local package `~/development/projects/ProteinKit`
(pieces shared by the own apps, MeetRec's style; see that folder's `AGENTS.md`). Never edit the
copy: change ProteinKit, commit there, then `../ProteinKit/scripts/vendor.sh .` here and commit;
`../ProteinKit/scripts/vendor.sh --check .` tells a hand-edited copy. `project.yml` uses it as
`path: Vendor/ProteinKit`, so GitHub Actions builds need nothing else. From it since 0.22.3:
`LightSwitchStyle`, `AboutFooter`, `Links` (the app's own copies are gone).

## Versions

Every fix or feature bumps the version (`project.yml`). The pre-commit hook
(`scripts/git-hooks/pre-commit`; enable once per clone: `git config core.hooksPath scripts/git-hooks`)
does it when a commit touches the app: `CURRENT_PROJECT_VERSION` +1 and the patch (0.1.0 → 0.1.1).
For a new feature bump the minor by hand before committing (`MARKETING_VERSION: "0.2.0"`); the hook
keeps a hand-made bump. The version is shown under the settings' pages (no longer in the panel since 0.22.2); the log's launch line
also has the build number.
