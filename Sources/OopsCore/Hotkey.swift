import Foundation

/// A shortcut: modifiers plus an optional main key.
///
/// `key == 0` means a **modifier-only chord** — ⌃⌘ with nothing else. Those are
/// the defaults here, as they are on Windows: a chord of modifiers cannot
/// collide with what the application underneath does with a letter, and a
/// program that fixes the layout of text you are in the middle of typing must
/// not steal a letter.
///
/// Unlike Windows, a modifier-only chord on a Mac can also be HELD: modifiers do
/// not auto-repeat here, so a hold is a single event pair (down and up). That is
/// what makes push-to-talk dictation possible, and it is the one place where
/// this port deliberately behaves better than the original.
public struct Hotkey: Codable, Equatable {

    public var control: Bool
    public var option: Bool
    public var shift: Bool
    public var command: Bool

    /// The virtual key code; 0 means there is no main key (a modifier-only chord).
    public var key: Int

    public init(control: Bool = false, option: Bool = false, shift: Bool = false,
                command: Bool = false, key: Int = 0) {
        self.control = control
        self.option = option
        self.shift = shift
        self.command = command
        self.key = key
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        control = (try? container.decode(Bool.self, forKey: .control)) ?? false
        option = (try? container.decode(Bool.self, forKey: .option)) ?? false
        shift = (try? container.decode(Bool.self, forKey: .shift)) ?? false
        command = (try? container.decode(Bool.self, forKey: .command)) ?? false
        key = (try? container.decode(Int.self, forKey: .key)) ?? 0
    }

    public var keyCode: UInt16? {
        key == 0 ? nil : UInt16(truncatingIfNeeded: key)
    }

    public var isModifierOnly: Bool { key == 0 }

    public var modifierCount: Int {
        [control, option, shift, command].filter { $0 }.count
    }

    // MARK: - Defaults
    //
    // The Windows defaults with Win read as Command, which is how every chord
    // translates between the two systems. What had to change is noted on each.

    /// Fix the layout — ⌃⌘ (modifier-only).
    public static let layoutDefault = Hotkey(control: true, command: true)

    /// Switch the case — ⌥⌘ (modifier-only).
    public static let caseDefault = Hotkey(option: true, command: true)

    /// Translate — ⌃⌥⌘ (modifier-only, three keys).
    public static let translateDefault = Hotkey(control: true, option: true, command: true)

    /// Dictation — ⌃⇧⌘ (modifier-only), held: press, speak, release.
    public static let voiceDefault = Hotkey(control: true, shift: true, command: true)

    /// Replace in the selection — ⌥⇧⌘ (modifier-only).
    public static let replaceDefault = Hotkey(option: true, shift: true, command: true)

    /// The snippet list — ⌃⇧Space.
    ///
    /// Not modifier-only: with five chords taken there is nothing sensible left.
    /// Not ⌃Space or ⌃⌥Space either — those are the system's own "select the
    /// previous / next input source", which is precisely the kind of shortcut
    /// this program must never fight with.
    public static let snippetsDefault = Hotkey(control: true, shift: true, key: Int(KeyCode.space))

    // MARK: - Matching

    /// The same combination (regardless of being the same object).
    public func sameCombo(_ other: Hotkey) -> Bool {
        control == other.control && option == other.option
            && shift == other.shift && command == other.command && key == other.key
    }

    /// Does this press complete the chord?
    ///
    /// - Parameters:
    ///   - keyCode: the key that was just pressed.
    ///   - control/option/shift/command: which modifiers are held, taken from the
    ///     event stream itself rather than from the system's idea of the
    ///     keyboard state — our own swallowed presses never reach the system, so
    ///     asking it would give the wrong answer.
    public func matches(keyCode: UInt16, control: Bool, option: Bool,
                        shift: Bool, command: Bool) -> Bool {
        if self.control != control { return false }
        if self.option != option { return false }
        if self.shift != shift { return false }
        if self.command != command { return false }
        if key == 0 {
            // A modifier-only chord fires on the modifier that completed it.
            return KeyCode.isModifier(keyCode)
        }
        return Int(keyCode) == key
    }

    // MARK: - Showing it to a person

    /// Written the way macOS writes shortcuts: ⌃⌥⇧⌘ in that order, then the key.
    public var display: String {
        var text = ""
        if control { text += "⌃" }
        if option { text += "⌥" }
        if shift { text += "⇧" }
        if command { text += "⌘" }
        if let keyCode { text += KeyCode.name(keyCode) }
        return text.isEmpty ? "—" : text
    }

    // MARK: - What cannot be assigned

    /// Why this combination cannot be used, or nil when it can.
    ///
    /// The Windows rule is "Alt+Shift must not be assigned" — the system layout
    /// switch there. The macOS equivalents are ⌃Space and ⌃⌥Space ("select the
    /// previous / next input source") and ⌘Space (Spotlight): the system takes
    /// them before we see them, and a shortcut that never arrives is
    /// indistinguishable from a broken program.
    ///
    /// A chord of one single modifier is refused as well: it would fire on every
    /// press of ⌘ or ⌃ anywhere in the system.
    public var refusalKey: String? {
        if modifierCount == 0 && key == 0 { return "hotkey.err.empty" }
        if key == 0 && modifierCount < 2 { return "hotkey.err.oneModifier" }
        if keyCode == KeyCode.space && !shift && !option && (control || command) {
            return "hotkey.err.inputSourceSwitch"
        }
        if keyCode == KeyCode.space && control && option && !command && !shift {
            return "hotkey.err.inputSourceSwitch"
        }
        if keyCode == KeyCode.tab && command { return "hotkey.err.systemShortcut" }
        if keyCode == KeyCode.escape && command { return "hotkey.err.systemShortcut" }
        return nil
    }

    public var isAssignable: Bool { refusalKey == nil }
}
