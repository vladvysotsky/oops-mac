import Foundation

/// Mac virtual key codes, as plain numbers.
///
/// They live in `Carbon.HIToolbox` as `kVK_*`, but the core may not import a
/// system framework — and it does not need to: a key code is a number, and
/// these numbers have not changed since the first Mac. The platform layer passes
/// what `CGEvent` gives it; the decisions are made here, where they can be
/// tested without a Mac.
public enum KeyCode {
    public static let returnKey: UInt16 = 36
    public static let tab: UInt16 = 48
    public static let space: UInt16 = 49
    public static let backspace: UInt16 = 51          // kVK_Delete — the key to the left
    public static let escape: UInt16 = 53
    public static let command: UInt16 = 55
    public static let shift: UInt16 = 56
    public static let capsLock: UInt16 = 57
    public static let option: UInt16 = 58
    public static let control: UInt16 = 59
    public static let rightCommand: UInt16 = 54
    public static let rightShift: UInt16 = 60
    public static let rightOption: UInt16 = 61
    public static let rightControl: UInt16 = 62
    public static let function: UInt16 = 63
    public static let keypadEnter: UInt16 = 76
    public static let help: UInt16 = 114
    public static let home: UInt16 = 115
    public static let pageUp: UInt16 = 116
    public static let forwardDelete: UInt16 = 117
    public static let end: UInt16 = 119
    public static let pageDown: UInt16 = 121
    public static let leftArrow: UInt16 = 123
    public static let rightArrow: UInt16 = 124
    public static let downArrow: UInt16 = 125
    public static let upArrow: UInt16 = 126

    /// Is this key a modifier? A modifier-only chord fires on exactly these, and
    /// — unlike every other key — they must NOT clear the typing ribbon.
    public static func isModifier(_ keyCode: UInt16) -> Bool {
        switch keyCode {
        case command, rightCommand, shift, rightShift, option, rightOption,
             control, rightControl, capsLock, function:
            return true
        default:
            return false
        }
    }

    /// Human-readable name of a key, for the hotkey display. Only the keys a
    /// shortcut can reasonably use; anything else comes back as "key N", which
    /// is still better on screen than nothing at all.
    public static func name(_ keyCode: UInt16) -> String {
        if let name = names[keyCode] { return name }
        if let character = printable[keyCode] { return character.uppercased() }
        return "key \(keyCode)"
    }

    private static let names: [UInt16: String] = [
        returnKey: "Return", tab: "Tab", space: "Space", backspace: "Delete",
        escape: "Esc", keypadEnter: "Enter", help: "Help", home: "Home",
        pageUp: "Page Up", forwardDelete: "Forward Delete", end: "End",
        pageDown: "Page Down", leftArrow: "←", rightArrow: "→",
        downArrow: "↓", upArrow: "↑",
        command: "Command", rightCommand: "Command", shift: "Shift",
        rightShift: "Shift", option: "Option", rightOption: "Option",
        control: "Control", rightControl: "Control", capsLock: "Caps Lock",
        function: "Fn",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6",
        98: "F7", 100: "F8", 101: "F9", 109: "F10", 103: "F11", 111: "F12"
    ]

    /// The ANSI letter and digit keys, by position on a US keyboard. Used only
    /// to name a key in the interface — never to decide what a keystroke typed,
    /// which is what the layout maps are for.
    private static let printable: [UInt16: String] = [
        0: "a", 1: "s", 2: "d", 3: "f", 4: "h", 5: "g", 6: "z", 7: "x", 8: "c",
        9: "v", 11: "b", 12: "q", 13: "w", 14: "e", 15: "r", 16: "y", 17: "t",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9",
        26: "7", 27: "-", 28: "8", 29: "0", 30: "]", 31: "o", 32: "u", 33: "[",
        34: "i", 35: "p", 37: "l", 38: "j", 39: "'", 40: "k", 41: ";", 42: "\\",
        43: ",", 44: "/", 45: "n", 46: "m", 47: ".", 50: "`"
    ]
}

/// What a key press means for the typing ribbon.
public enum KeyEffect: Equatable {
    /// Clears the ribbon: the caret moved, or the application did something to
    /// the text that we cannot follow.
    case reset
    /// One character gone from the end.
    case backspace
    /// A character typed — the platform layer supplies which one.
    case character
    /// Nothing to do: a bare modifier. It must NOT clear the ribbon —
    /// modifier-only hotkeys fire on exactly those presses.
    case ignore
}

public enum KeyClassifier {

    /// What this key press does to the ribbon.
    ///
    /// - Parameters:
    ///   - keyCode: the virtual key code from the event.
    ///   - characters: what the key typed, as the system resolved it, or nil.
    ///   - command: ⌘ is held.
    ///   - control: ⌃ is held.
    ///   - option: ⌥ is held.
    ///
    /// Any chord with ⌘ or ⌃ (other than bare modifiers) clears the ribbon: it
    /// is a command to the application and may change the text in any way.
    /// ⌘A especially — without a reset the ribbon stays non-empty, the scope
    /// path is taken, and the very first Backspace eats the whole selection.
    ///
    /// ⌥ alone does not clear it: on a Mac ⌥ is how half of the punctuation and
    /// every accented letter is typed, so ⌥-chords produce ordinary characters.
    public static func effect(keyCode: UInt16, characters: String?,
                              command: Bool, control: Bool, option: Bool) -> KeyEffect {
        if KeyCode.isModifier(keyCode) { return .ignore }
        if keyCode == KeyCode.backspace { return command || option ? .reset : .backspace }
        if command || control { return .reset }
        if resetKeys.contains(keyCode) { return .reset }
        guard let characters, !characters.isEmpty else { return .reset }
        // A control character that still reached us is not something we can
        // follow on screen either.
        if characters.unicodeScalars.allSatisfy({ $0.properties.generalCategory == .control }) {
            return .reset
        }
        return .character
    }

    /// Keys that move the caret or change the text in a way the ribbon cannot
    /// follow. ⌘⌫ (delete to the start of the line) is covered by the chord rule.
    private static let resetKeys: Set<UInt16> = [
        KeyCode.returnKey, KeyCode.keypadEnter, KeyCode.tab, KeyCode.escape,
        KeyCode.forwardDelete, KeyCode.home, KeyCode.end,
        KeyCode.pageUp, KeyCode.pageDown, KeyCode.help,
        KeyCode.leftArrow, KeyCode.rightArrow, KeyCode.upArrow, KeyCode.downArrow,
        122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111   // F1…F12
    ]
}
