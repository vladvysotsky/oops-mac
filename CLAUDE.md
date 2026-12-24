# CLAUDE.md — oops for macOS

A native macOS port of [oops](https://github.com/vladvysotsky/oops). Swift +
SwiftUI, no shared code with the Windows version.

**The model is documented once, in the Windows repository's `CLAUDE.md`** —
the expanding scope, what must never come back, and the whole list of traps that
turned out to be bugs. This file holds only what is specific to macOS. When the
two disagree about the model, that one wins.

## Why a rewrite and not shared code

The application is about 90% platform glue: intercepting the keyboard,
emulating input, reading the selection, switching the input source. The only
genuinely portable parts are the layout table and the expanding-scope model —
a few hundred lines. Building a cross-platform abstraction for that would cost
more, forever, than porting it once.

What is shared instead is the **specification**: the tests. Every one of them
describes behaviour that was worked out on real users, and they were ported
before any platform code existed.

## Layout

- `Sources/OopsCore/` — pure logic, **no system frameworks**, Foundation only.
  Builds and tests with `swift test` in seconds, without Xcode and without
  Accessibility permission. Keep it that way: the platform layer cannot be
  tested off a Mac, so everything that can be pure logic must stay pure.
  - `LayoutConverter.swift` — the ЙЦУКЕН↔QWERTY table and the per-word
    conversion with all of its rules.
  - `LanguageModel.swift` — letter-pair frequencies, 1156 and 784 bytes. The
    one thing that tells "xtuj" from "password".
  - `KeyboardLayouts.swift` — a layout as a positional key map, and the pair.
  - `TypingBuffer.swift` — the ribbon of typed characters.
  - `ScopeEditor.swift` — the expanding-scope model.
  - `Engine.swift` — which path a press takes, and what it refuses.
  - `Snippets.swift`, `TextReplacer.swift`, `VoiceText.swift` — the features'
    platform-free halves.
  - `Hotkey.swift`, `KeyCodes.swift` — the chord model and what a key press does
    to the ribbon.
  - `AppSettings.swift`, `JSONValue.swift`, `L10n.swift`, `Changelog.swift`,
    `ModelCatalog.swift` — settings, strings, "what's new", model rules.
- `Sources/OopsApp/` — everything that touches a system framework. Builds only
  on a Mac; **not covered by tests and cannot be**, so it is written in small
  pieces and reviewed by reading.
  - `Platform/` — `EventTap`, `KeyboardMonitor`, `Sender`, `SelectionReader`,
    `InputSources`.
  - `App/` — `Controller` (the coordinator), permissions, log, login item,
    rival switchers, the update check.
  - `Features/` — translation, and dictation with its recorder and model store.
  - `UI/` — the menu, the settings window, the wizard, the dialogs, the HUD.
- `Tests/OopsCoreTests/` — the ported specification.
- `App/Info.plist`, `tools/make-app.sh` — the application bundle. `swift build`
  alone gives a bare executable, and macOS grants permissions to a bundle, not
  to a file.

`swift test` builds the whole package, platform layer included. To check the
core alone — which is the promise above — use `OOPS_CORE_ONLY=1 swift test`:
the manifest then leaves the application out of the build entirely.

## Counted in Characters, not UTF-16

One Backspace removes one grapheme cluster, so the erase arithmetic counts
Swift `Character`s. The C# version counted UTF-16 units and needed an explicit
guard for surrogate pairs; here the guard is not needed, but the invariant is
the same — **a transformation must preserve the character count**, or we no
longer know how much is on screen and must not touch the text at all.

## What the Windows APIs become

| Windows | macOS |
|---|---|
| `WH_KEYBOARD_LL` | `CGEvent.tapCreate`, requires Accessibility permission |
| `SendInput` + `KEYEVENTF_UNICODE` | `CGEvent` + `keyboardSetUnicodeString` |
| reading the selection through Ctrl+C | `AXUIElementCopyAttributeValue(kAXSelectedTextAttribute)` |
| `WM_INPUTLANGCHANGEREQUEST` | `TISSelectInputSource` |
| `NotifyIcon` | `MenuBarExtra` (SwiftUI, macOS 13+) |
| `HKCU\...\Run` | `SMAppService.mainApp.register()` |

Two differences worth knowing before writing the platform layer:

- **The selection is readable properly.** The Accessibility API returns the
  selected text directly, so the clipboard round-trip that the Windows version
  is forced into is only a fallback here, for applications with poor AX support.
- **The tap is disabled on timeout, like the Windows hook** — but macOS says so.
  It delivers `kCGEventTapDisabledByTimeout`, and the tap is brought back with
  `CGEvent.tapEnable`. On Windows the same failure is silent and has to be
  discovered by probing. Do not drop that handler: it is the known cause of
  "the program stopped working at some point". The tap also lives on a thread of
  its own, for the reason the Windows hook does, and the watchdog asks
  `CGEvent.tapIsEnabled` every 20 seconds as well — a tap stopped in a debugger
  is disabled with no event to say so.

- **A modifier event is never swallowed, and that removes a whole class of
  Windows bugs.** There the key completing a modifier-only chord is swallowed,
  the system never sees the press, its idea of the keyboard goes stale, and
  "Alt, then Win" falls apart while "Win, then Alt" works. Here there is nothing
  to gain from swallowing — ⌃⌘ on its own does nothing in any application — so
  the event passes through and the system's own state stays honest. A chord with
  a real key (⌃⇧Space) IS swallowed: a space appearing out of nowhere is exactly
  what a shortcut must not do.

- **Modifiers do not auto-repeat on a Mac**, so a modifier-only chord can be
  HELD: one event down, one event up. That is what makes push-to-talk dictation
  possible, and it is the one place where this port deliberately behaves better
  than the original.

- **Our own synthesised events are marked** with `CGEventSource.userData`, which
  is better than `LLKHF_INJECTED`: another program's synthetic events still look
  like input and clear the ribbon, as they should.

## The model lives in the Windows repository

Both of the changes this port was missing have been carried over: the direction
is chosen **per word** and the scope continues **by content, not only by the
clock**. With them came the language model and the rules around it —
abbreviations and units decided by pointing rather than by the model, digits
never converted, punctuation that follows a converted neighbour, and the literal
mode a selection needs because it has no second press.

Everything about WHY those rules exist is in the Windows repository's
`CLAUDE.md`, and the tests here are the same tests. When something looks
arbitrary, it is written down there — do not re-derive it from the code.

## Translation and dictation, as built

Both took the decisions from [keyboop](https://github.com/iffuno/keyboop), and
both are in.

- **Translation goes through Apple's on-device Translation framework** and
  replaces the selection in place. Nothing to download, nothing to ship, no
  second engine — the Windows version carries Bergamot and ~45 MB of models only
  because Windows has no equivalent. Requires macOS 15; on 13 and 14 the feature
  stays visible and says what it needs, because hiding it leaves somebody
  looking for it with no answer. The framework hands out a session only through
  a SwiftUI task, so there is a one-point-across window that exists for the
  length of one translation. Translation has **no expanding scope**: it does not
  preserve length and is not reversible, so a second press would translate the
  translation.

- **Dictation is push-to-talk**: hold, speak, release — possible here because
  modifiers do not auto-repeat. A toggle stays as a setting for long dictation.
  Recognition is streaming, once a second, and what has already been typed is
  compared with the new text by common prefix: Whisper re-parses the whole chunk
  every time and may change its mind about what it heard. The audio exists in
  memory only.

  **The whisper.cpp engine is not linked yet, and that is deliberate.** Adding
  it means pinning a tag of a large C++ package and building it, which has to be
  done and verified on a Mac. Everything around it is here, and
  `WhisperRecognizer` says plainly that the engine is missing rather than
  failing in a way that reads as a broken shortcut. Two lines in `Package.swift`
  add it; the model's SHA-256 in `ModelCatalog` is **empty on purpose** — a
  checksum cannot be invented or taken from the same answer as the file, so
  `tools/model-hash.sh` measures it, and the store refuses to install a file it
  cannot verify.

  Parakeet through the Neural Engine is faster on Apple Silicon and worth adding
  later as an option, but not as the base: Whisper is the more reliable of the
  two on Russian, and Russian is the primary language here.

## Default shortcuts

The Windows chords with Win read as Command. What had to change is noted.

- Layout: **⌃⌘** (modifier-only).
- Case: **⌥⌘**.
- Translate: **⌃⌥⌘**.
- Dictation: **⌃⇧⌘**, held.
- Replace in selection: **⌥⇧⌘**.
- Snippet list: **⌃⇧Space**. Not ⌃Space or ⌃⌥Space — those are the system's own
  "select the previous / next input source", the macOS equivalent of the
  Windows rule that Alt+Shift must never be assigned. ⌘Space (Spotlight) and
  ⌘Tab are refused for the same reason, and so is a chord of one lone modifier:
  it would fire on every press of that key anywhere in the system.

## Distribution

Gatekeeper is stricter than SmartScreen: an unsigned build is effectively
unusable on current macOS. Shipping needs an Apple Developer account, a
Developer ID signature and notarisation. Plan for it before promising a release.

**Development also goes through the bundle, not through `swift build`.** macOS
grants Accessibility to a bundle with a stable signature, not to an executable
file: run the bare binary and the permission is granted to the terminal it was
started from, and it is gone at the next launch. `tools/make-app.sh` assembles
`Oops.app` and signs it ad-hoc, which is enough for the permission to survive a
rebuild on your own machine.

The first-run wizard walks the user through granting Accessibility — without it
the application receives no key events at all and looks broken, which is exactly
the failure the Windows version's wizard exists to prevent.

**The program does not install updates itself.** On Windows it has to: it
downloads the installer and verifies it against the release's SHA-256, because
nothing else would. On macOS the system checks the signature and the
notarisation of a package itself, and an updater that worked around that would
be the one place in this program where data from the network turns into
executable code. So the check ends with a link, and only the two invariants that
still apply are kept: HTTPS, and github.com only.

## Traps

Found writing the platform layer. Each one is a silent failure, which is the
only kind worth writing down.

- **A window of ours takes focus, so the selection is read BEFORE it opens** and
  the application it belongs to is remembered and brought back before anything
  is typed. Without a pause after the restore the first characters go to the
  still-closing window and vanish. This is the replace dialog and the snippet
  list; the HUD and the voice overlay instead must never become key at all — a
  panel that activates takes away the very field the text is being typed into.

- **Backspace clears the modifiers on EVERY press, not once before the loop.**
  The chord that started the work may still be held, and ⌘⌫ deletes to the start
  of the line while ⌥⌫ deletes a whole word. An interrupted erase must also stop
  everything: typing on top of a remainder leaves the field worse than it was
  found.

- **A runaway rewrite has to be stoppable.** Between chunks the sender checks
  for the three things that mean the text is no longer going where it was aimed:
  the frontmost application changed, Esc is down, or the mouse was clicked (the
  mouse is compared with its state at the start, so a button still held from
  selecting text does not abort instantly). The selection itself is capped at
  2000 characters, and the refusal is said out loud — silence there is
  indistinguishable from a broken program.

- **Dead keys and ligatures are skipped when a layout map is built.** A key whose
  character is not exactly one character would break the invariant the erase
  arithmetic rests on. `UCKeyTranslate` is called with `kUCKeyActionDisplay` and
  the no-dead-keys bit for the same reason the Windows version passes flag 0x4:
  probing a key must not leave a dead key pressed for the person typing next.

- **The keypad is left out of the map.** Its digits would claim the keys of the
  real digit row, and a character has only one key.

- **Our own layout switches are announced** to the tracker, or it takes them for
  manual ones and clears the ribbon — which breaks the expansion on the second
  press. The same bug as on Windows, with the same fix.

- **The regular-expression search cannot be interrupted by ICU**, so it runs on a
  thread of its own and the caller stops waiting after a second. The runaway
  thread burns one core until ICU returns; the application — and the keyboard
  tap with it, that is, input across the whole system — stays alive. That is the
  whole point of the limit.

- **A pause stops a running dictation.** The voice chord is not heard while
  paused, so nothing else could stop it.

- **A chord fires its own subset on the way in.** ⌃⌘ is the layout and ⌃⌥⌘ is
  translation, so pressing ⌃, then ⌘, then ⌥ fixes the layout before it
  translates anything. Windows behaves the same way for the same reason — a
  chord is matched on the key that completes it — and the defaults are chosen so
  that ⌘ comes last, which is also how people hold them. Worth knowing before
  reading it as a bug.

- **There is no macOS equivalent of the Windows conflict check.** There,
  `RegisterHotKey` returning `ERROR_HOTKEY_ALREADY_REGISTERED` gives a definite
  answer for shortcuts registered the same way. Here nothing reports that, so
  the probe card in the settings is the whole answer: it shows what actually
  reached the program and whether it matched. A silent shortcut is otherwise
  indistinguishable from a broken program.

- **Quitting takes the tap down first.** It lives on another thread, and that
  thread has to be let go before the process is. On Windows the equivalent
  mistake left the process alive holding its libraries and an installer stuck on
  a locked file.

## Git

- Commit messages, pull request titles and descriptions are written in English.
- Do not add `Co-Authored-By` trailers.
