# oops for macOS

> `ghjdthrf njuj rfr 'nj hf,jnftn` → **oops** → `проверка того как это работает`

A native macOS port of [oops](https://github.com/vladvysotsky/oops) — a utility
that fixes text typed in the wrong keyboard layout (RU ↔ EN) and switches its
case, anywhere in the system.

**Work in progress, and not yet verified on a Mac.** The core is under test; the
platform layer has been written but not yet built or run — see Status.

## Status

| Part | State |
|---|---|
| Layout table, typing ribbon, expanding scope | ported, under test |
| Language model (real words are not broken) | ported, under test |
| Snippets, find and replace, settings, strings | ported, under test |
| Keyboard tap, typing emulation, selection, input sources | written, not yet built |
| Menu bar, settings window, first-run wizard | written, not yet built |
| Translation (Apple Translation, macOS 15) | written, not yet built |
| Dictation: hotkey, recording, live text | written, not yet built |
| Dictation: the whisper.cpp engine itself | not linked — see below |
| Signing, notarisation, releases | not started |

## The core idea

The program **never guesses** where the wrong layout began. The user sets the
boundary with repeated hotkey presses: the first fixes the last word, the second
fixes everything typed. Every step is a 1-to-1 transformation of a clearly
delimited piece, and correct text outside it is never touched.

Two things keep that from being blunt. The direction is chosen **per word**, so
a phrase where some words went one way and some the other is repaired as a
whole. And a word is converted only when the result looks **more like a word**
of the target language than the original does of the source one — which is why
`password` stays `password` instead of becoming `зфыыцщкв`, while `Anderson` and
`Helsinki`, in no word list at all, pass through untouched. That judgement is
letter-pair frequencies, 1156 and 784 bytes of them: not the dictionary that was
removed.

That model, and the reasons behind every decision in it, are documented in the
Windows repository's [CLAUDE.md](https://github.com/vladvysotsky/oops/blob/main/CLAUDE.md).
It is the source of truth for both ports — this one keeps only what is specific
to macOS, in its own [CLAUDE.md](CLAUDE.md).

## Default shortcuts

| | |
|---|---|
| Fix the layout | **⌃⌘** |
| Switch the case | **⌥⌘** |
| Translate the selection | **⌃⌥⌘** |
| Dictation (hold) | **⌃⇧⌘** |
| Replace in the selection | **⌥⇧⌘** |
| Snippet list | **⌃⇧Space** |

All of them can be changed. ⌃Space, ⌃⌥Space, ⌘Space and ⌘Tab are refused: the
system keeps those for itself, and a shortcut that never arrives is
indistinguishable from a broken program.

## Building and testing

`OopsCore` depends on nothing but Foundation, so it builds and tests without
Xcode and without any system permissions:

```bash
swift test                    # core and application
OOPS_CORE_ONLY=1 swift test   # the core alone, in seconds
```

That is deliberate. The interesting part of this program is glue against system
APIs that cannot be tested off the machine, so everything that *can* be pure
logic is kept pure and covered by tests.

To run the program, build the bundle rather than the bare executable:

```bash
tools/make-app.sh             # → build/Oops.app
open build/Oops.app
```

macOS grants Accessibility to a bundle with a stable signature, not to an
executable file: run the bare binary and the permission goes to the terminal it
was started from, and it is gone at the next launch. The script signs the bundle
ad-hoc, which is enough for the permission to survive a rebuild on your own
machine.

## Dictation needs two more lines

The hotkey, the recording and the live rewriting of the text are here; the
recognition engine is not linked. whisper.cpp ships its own SwiftPM package, and
adding it means pinning a tag and building a large C++ target — which has to be
done and verified on a Mac. In `Package.swift`:

```swift
dependencies: [.package(url: "https://github.com/ggml-org/whisper.cpp", from: "<tag>")]
// … and "whisper" in the dependencies of the OopsApp target
```

The model's SHA-256 in `ModelCatalog` is empty on purpose: a checksum cannot be
invented or taken from the same answer as the file. `tools/model-hash.sh <url>`
downloads it and prints the line to paste in; until it is filled in, the store
refuses to install a file it cannot verify.

## What it does not do

No dictionaries, no guessing where the wrong layout began, no correction while
you type, no typography. All of that existed in the Windows version and was
removed — the reasons are in its `CLAUDE.md`, and they have not changed.

Nothing is sent anywhere. What you type lives in memory only: it is not logged
(the log holds key codes, never characters), not written to disk, and the fixed
text never reaches the clipboard. The settings file is the only thing that
touches the disk.

## Requirements

- macOS 13 for the base features.
- macOS 15 for translation (Apple's on-device Translation framework). On 13 and
  14 the feature says what it needs.
- Dictation works from 13 — whisper.cpp builds natively with Metal.

## License

MIT — see [LICENSE](LICENSE).
