import CoreGraphics
import Foundation
import OopsCore

/// Which of the program's actions a shortcut asks for.
enum HotkeyAction: String, CaseIterable {
    case layout, letterCase, translate, voice, replace, snippets

    /// The localisation key for the action's name. Not the raw value: the case is
    /// `letterCase` because `case` is a keyword, and the string is "hotkey.case".
    var titleKey: String {
        switch self {
        case .layout: return "hotkey.layout"
        case .letterCase: return "hotkey.case"
        case .translate: return "hotkey.translate"
        case .voice: return "hotkey.voice"
        case .replace: return "hotkey.replace"
        case .snippets: return "hotkey.snippets"
        }
    }
}

/// What the keyboard monitor needs from the application. **Every method here
/// runs on the input thread**, so each one may only decide something and hand
/// the work on; anything it touches has to be thread-safe.
protocol KeyboardMonitorDelegate: AnyObject {
    func hotkeyPressed(_ action: HotkeyAction)
    /// The chord was released — only dictation cares, and only in hold mode.
    func hotkeyReleased(_ action: HotkeyAction)
    func keyTyped(_ character: Character)
    func keyBackspace()
    func keyReset()
    /// Space was pressed. Returns true when a snippet took it: the Space itself
    /// must then be swallowed, because the expansion types its own.
    func spaceConsumedBySnippet() -> Bool
    /// Everything that reached the program, for the probe card in the settings.
    func probe(keyCode: UInt16, modifiers: String, matched: HotkeyAction?)
}

/// Turns tap events into the program's decisions: which chord fired, what the
/// typing ribbon becomes, and whether the key has to be swallowed.
final class KeyboardMonitor {

    weak var delegate: KeyboardMonitorDelegate?

    private let lock = NSLock()
    private var hotkeys: [HotkeyAction: Hotkey] = [:]
    /// The chord currently held, so a hold fires once and its release is noticed.
    private var heldAction: HotkeyAction?
    /// Keys held down, with the moment they went down. A key-up does not always
    /// arrive — a secure input prompt, a session switch, a screen lock eat it —
    /// and a modifier considered held forever makes every chord stop matching.
    private var heldKeys: [UInt16: Date] = [:]
    /// Hotkeys off, ribbon on: used while a settings field is recording a chord.
    var hotkeysSuspended = false
    /// Everything off: the pause from the menu.
    var paused = false
    /// Report every press to the probe card.
    var probing = false

    init() {}

    func apply(settings: AppSettings) {
        lock.lock()
        defer { lock.unlock() }
        hotkeys = [
            .layout: settings.layoutHotkey,
            .letterCase: settings.caseHotkey,
            .translate: settings.translateHotkey,
            .voice: settings.voiceHotkey,
            .replace: settings.replaceHotkey,
            .snippets: settings.snippetsHotkey
        ]
    }

    /// A key that has been "held" for longer than a minute is not held at all: a
    /// live chord can never last that long, and the stuck one stops every
    /// shortcut from matching until the program is restarted.
    func dropStuckKeys(now: Date = Date()) {
        lock.lock()
        defer { lock.unlock() }
        heldKeys = heldKeys.filter { now.timeIntervalSince($0.value) < 60 }
    }

    // MARK: - The tap callback

    func handle(event: CGEvent, type: CGEventType) -> EventTap.Decision {
        let keyCode = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags
        let control = flags.contains(.maskControl)
        let option = flags.contains(.maskAlternate)
        let shift = flags.contains(.maskShift)
        let command = flags.contains(.maskCommand)

        if paused { return .pass }

        switch type {
        case .flagsChanged:
            track(keyCode: keyCode, down: isModifierDown(keyCode: keyCode, flags: flags))
            return modifierChord(keyCode: keyCode, control: control, option: option,
                                 shift: shift, command: command)

        case .keyDown:
            track(keyCode: keyCode, down: true)
            let repeated = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            return keyChord(event: event, keyCode: keyCode, repeated: repeated,
                            control: control, option: option, shift: shift, command: command)

        case .keyUp:
            track(keyCode: keyCode, down: false)
            return .pass

        default:
            return .pass
        }
    }

    private func track(keyCode: UInt16, down: Bool) {
        lock.lock()
        defer { lock.unlock() }
        if down {
            if heldKeys[keyCode] == nil { heldKeys[keyCode] = Date() }
        } else {
            heldKeys.removeValue(forKey: keyCode)
        }
    }

    /// `flagsChanged` says nothing about up or down by itself — the key code and
    /// the new flags together do.
    private func isModifierDown(keyCode: UInt16, flags: CGEventFlags) -> Bool {
        switch keyCode {
        case KeyCode.command, KeyCode.rightCommand: return flags.contains(.maskCommand)
        case KeyCode.shift, KeyCode.rightShift: return flags.contains(.maskShift)
        case KeyCode.option, KeyCode.rightOption: return flags.contains(.maskAlternate)
        case KeyCode.control, KeyCode.rightControl: return flags.contains(.maskControl)
        case KeyCode.capsLock: return flags.contains(.maskAlphaShift)
        case KeyCode.function: return flags.contains(.maskSecondaryFn)
        default: return false
        }
    }

    // MARK: - Chords

    /// A chord of modifiers only.
    ///
    /// **A modifier event is never swallowed.** On Windows the key that completes
    /// the chord is swallowed, and that is the source of its worst class of bugs:
    /// the system never sees the press, its idea of the keyboard state goes stale
    /// and the next chord does not come together. Here there is nothing to gain
    /// from swallowing — ⌃⌘ on its own does nothing in any application — and
    /// passing it through keeps the system's own state honest.
    private func modifierChord(keyCode: UInt16, control: Bool, option: Bool,
                               shift: Bool, command: Bool) -> EventTap.Decision {
        guard KeyCode.isModifier(keyCode) else { return .pass }

        lock.lock()
        let table = hotkeys
        let currentlyHeld = heldAction
        let suspended = hotkeysSuspended
        lock.unlock()

        // Which modifier-only chord does the current set of modifiers make?
        var matched: HotkeyAction?
        for action in HotkeyAction.allCases {
            guard let hotkey = table[action], hotkey.isModifierOnly else { continue }
            if hotkey.matches(keyCode: keyCode, control: control, option: option,
                              shift: shift, command: command) {
                matched = action
                break
            }
        }

        if probing {
            delegate?.probe(keyCode: keyCode, modifiers: describe(control, option, shift, command),
                            matched: matched)
        }

        if let currentlyHeld, currentlyHeld != matched {
            // The chord fell apart — for dictation held down that is the signal
            // to stop and type what was said.
            lock.lock(); heldAction = nil; lock.unlock()
            if !suspended { delegate?.hotkeyReleased(currentlyHeld) }
        }

        guard let matched, matched != currentlyHeld else { return .pass }

        lock.lock(); heldAction = matched; lock.unlock()
        if !suspended { delegate?.hotkeyPressed(matched) }
        return .pass
    }

    /// A chord with a real key — ⌃⇧Space and anything the user assigns. This one
    /// IS swallowed: the key would otherwise reach the application as well, and a
    /// space or a letter appearing out of nowhere is exactly what a shortcut must
    /// not do.
    private func keyChord(event: CGEvent, keyCode: UInt16, repeated: Bool,
                          control: Bool, option: Bool, shift: Bool,
                          command: Bool) -> EventTap.Decision {
        lock.lock()
        let table = hotkeys
        let suspended = hotkeysSuspended
        lock.unlock()

        var matched: HotkeyAction?
        if !repeated {
            for action in HotkeyAction.allCases {
                guard let hotkey = table[action], !hotkey.isModifierOnly else { continue }
                if hotkey.matches(keyCode: keyCode, control: control, option: option,
                                  shift: shift, command: command) {
                    matched = action
                    break
                }
            }
        }

        if probing {
            delegate?.probe(keyCode: keyCode, modifiers: describe(control, option, shift, command),
                            matched: matched)
        }

        if let matched, !suspended {
            delegate?.hotkeyPressed(matched)
            return .swallow
        }

        // Not a shortcut: the press belongs to the ribbon.
        return ribbon(event: event, keyCode: keyCode, control: control,
                      option: option, command: command)
    }

    // MARK: - The ribbon

    private func ribbon(event: CGEvent, keyCode: UInt16, control: Bool,
                        option: Bool, command: Bool) -> EventTap.Decision {
        let characters = unicodeString(of: event)
        let effect = KeyClassifier.effect(keyCode: keyCode, characters: characters,
                                         command: command, control: control, option: option)

        switch effect {
        case .ignore:
            return .pass

        case .reset:
            delegate?.keyReset()
            return .pass

        case .backspace:
            delegate?.keyBackspace()
            return .pass

        case .character:
            guard let characters, !characters.isEmpty else { return .pass }

            // A snippet fires on Space, and the Space it was closed with has to
            // be swallowed: the expansion types its own.
            if keyCode == KeyCode.space, let delegate, delegate.spaceConsumedBySnippet() {
                return .swallow
            }

            for character in characters { delegate?.keyTyped(character) }
            return .pass
        }
    }

    /// What the key actually typed, as the system resolved it — with the current
    /// input source, the dead keys and everything else. We never work this out
    /// ourselves: the layout maps are for converting text, not for reading it.
    private func unicodeString(of event: CGEvent) -> String? {
        var length = 0
        var buffer = [UniChar](repeating: 0, count: 8)
        event.keyboardGetUnicodeString(maxStringLength: buffer.count,
                                       actualStringLength: &length,
                                       unicodeString: &buffer)
        if length <= 0 { return nil }
        return String(utf16CodeUnits: buffer, count: min(length, buffer.count))
    }

    private func describe(_ control: Bool, _ option: Bool, _ shift: Bool, _ command: Bool) -> String {
        var text = ""
        if control { text += "⌃" }
        if option { text += "⌥" }
        if shift { text += "⇧" }
        if command { text += "⌘" }
        return text.isEmpty ? "—" : text
    }
}
