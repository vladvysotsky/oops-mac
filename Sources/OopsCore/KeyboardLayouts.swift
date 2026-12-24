import Foundation

/// A physical key: its virtual key code, and whether Shift is held.
public struct KeyStroke: Hashable {
    public let keyCode: UInt16
    public let shift: Bool

    public init(keyCode: UInt16, shift: Bool) {
        self.keyCode = keyCode
        self.shift = shift
    }
}

/// A layout as a map "key ↔ character".
///
/// Conversion between layouts is POSITIONAL: the character is looked up on a key
/// of the source layout, and what the same key gives in the target layout is
/// taken. That is exactly what the hard-coded ЙЦУКЕН↔QWERTY table used to be,
/// except the map for any installed layout is now built from the system itself
/// (`UCKeyTranslate` over every `TISInputSource`, in the platform layer), and
/// the hard-coded table stays as the built-in pair for when the system layouts
/// cannot be read — and for the tests, which run with no Mac APIs at all.
///
/// The length is preserved by construction: one character always becomes one
/// character. The whole erase arithmetic in `ScopeEditor` rests on that.
public final class KeyboardLayout {

    private var keyOf: [Character: KeyStroke] = [:]
    private var charAt: [KeyStroke: Character] = [:]

    /// - Parameters:
    ///   - id: how the layout is written into the settings. For system layouts
    ///     it is the input source id, e.g. `com.apple.keylayout.Russian`.
    ///   - language: ISO 639-1 ("ru", "en", "uk"). The language model is chosen by it.
    ///   - displayName: how to show the layout to a person.
    ///   - keys: every printable key of the layout, with and without Shift.
    public init(id: String, language: String, displayName: String, keys: [(key: KeyStroke, character: Character)]) {
        self.id = id
        self.language = language
        self.displayName = displayName
        for (key, character) in keys {
            if charAt[key] == nil { charAt[key] = character }
            // A character two keys can produce is bound to the first one seen:
            // the walk goes from letters to punctuation, and a letter's "real"
            // key comes first.
            if keyOf[character] == nil { keyOf[character] = key }
        }
    }

    public let id: String
    public let language: String
    public let displayName: String

    /// Does this layout produce the character at all?
    public func produces(_ character: Character) -> Bool {
        keyOf[character] != nil
    }

    /// How many letters of the word this layout can actually type.
    public func letters(of word: String) -> Int {
        var count = 0
        for character in word where character.isLetter && keyOf[character] != nil {
            count += 1
        }
        return count
    }

    /// Text typed in this layout, as it would have come out in `target`.
    /// A character this layout does not have, or one whose key gives nothing
    /// there, is left exactly as it was.
    public func convert(_ text: String, to target: KeyboardLayout) -> String {
        var result = ""
        result.reserveCapacity(text.count)
        for character in text {
            if let key = keyOf[character], let converted = target.charAt[key] {
                result.append(converted)
            } else {
                result.append(character)
            }
        }
        return result
    }

    /// One character, for the places that ask about a single symbol.
    public func convert(_ character: Character, to target: KeyboardLayout) -> Character {
        guard let key = keyOf[character], let converted = target.charAt[key] else { return character }
        return converted
    }
}

extension KeyboardLayout: Equatable {
    /// Identity, not content: the program compares "is this the same layout",
    /// and two different layouts can share a lot of keys.
    public static func == (lhs: KeyboardLayout, rhs: KeyboardLayout) -> Bool {
        lhs === rhs
    }
}

/// The two layouts the program converts text between.
///
/// A pair, not "everything installed": with three layouts (RU, UA, EN) a word
/// typed in Latin has two candidates, and choosing between them is exactly the
/// guessing this program refuses to do. The pair is chosen by the user in the
/// settings; by default it is English and Russian.
public final class LayoutPair {

    public let first: KeyboardLayout
    public let second: KeyboardLayout

    public init(first: KeyboardLayout, second: KeyboardLayout) {
        self.first = first
        self.second = second
    }

    /// Which layout the word was typed in and where to convert it, or nil when
    /// the word holds no letters of either. Only letters are counted: digits and
    /// punctuation exist in both layouts and get no vote — otherwise "2024 (!!!)"
    /// would decide the fate of the words around it. On a tie the first layout wins.
    public func directionOf(_ word: String) -> (from: KeyboardLayout, to: KeyboardLayout)? {
        let firstCount = first.letters(of: word)
        let secondCount = second.letters(of: word)
        if firstCount == 0 && secondCount == 0 { return nil }
        return firstCount >= secondCount ? (first, second) : (second, first)
    }

    /// The direction for a piece with NO letters that was still typed on letter
    /// keys: "2-[" is "2-х", "," is "б". `directionOf` stays silent on those —
    /// there are no letters of either layout — and such a piece used not to be
    /// converted at all.
    ///
    /// Only symbols that give a LOWERCASE letter on the same key of the other
    /// layout are counted, i.e. unshifted keys. Shifted ones would turn smileys
    /// and signs into capitals: ":)" → "Ж)", "<3" → "Б3".
    public func letterKeyDirectionOf(_ word: String) -> (from: KeyboardLayout, to: KeyboardLayout)? {
        let firstCount = LayoutPair.letterKeys(from: first, to: second, word: word)
        let secondCount = LayoutPair.letterKeys(from: second, to: first, word: word)
        if firstCount == 0 && secondCount == 0 { return nil }
        return firstCount >= secondCount ? (first, second) : (second, first)
    }

    private static func letterKeys(from: KeyboardLayout, to: KeyboardLayout, word: String) -> Int {
        var count = 0
        for character in word {
            if character.isLetter || !from.produces(character) { continue }
            let converted = from.convert(character, to: to)
            if converted.isLetter && converted.isLowercase { count += 1 }
        }
        return count
    }

    /// Which pair to take from the installed layouts.
    ///
    /// The one chosen in the settings — if both layouts are still installed and
    /// they are two different layouts. Otherwise the default pair: English and
    /// Russian when they are there, and the first two in order when they are
    /// not. A layout can be removed from the system after it was chosen, and the
    /// program must not fall silent because of that.
    ///
    /// nil — fewer than two layouts installed, nothing to convert between.
    public static func choose(installed: [KeyboardLayout], firstId: String?, secondId: String?) -> LayoutPair? {
        if installed.count < 2 { return nil }

        let chosenFirst = installed.first { $0.id == firstId }
        let chosenSecond = installed.first { $0.id == secondId }
        if let a = chosenFirst, let b = chosenSecond, a != b { return LayoutPair(first: a, second: b) }

        let defaultFirst = installed.first { $0.language == "en" } ?? installed[0]
        let defaultSecond = installed.first { $0.language == "ru" && $0 != defaultFirst }
            ?? installed.first { $0 != defaultFirst }
        guard let second = defaultSecond else { return nil }
        return LayoutPair(first: defaultFirst, second: second)
    }

    /// The built-in EN↔RU pair from the hard-coded table. Used when the system
    /// layouts could not be read, and in the tests, where there is no Mac.
    public static let builtIn: LayoutPair = LayoutPair.buildBuiltIn()

    private static func buildBuiltIn() -> LayoutPair {
        // The key here is nominal — the index of the pair in the table. The
        // built-in pair needs no real key codes: all that matters is that both
        // layouts point at the same "key".
        var en: [(key: KeyStroke, character: Character)] = []
        var ru: [(key: KeyStroke, character: Character)] = []

        func add(_ pairs: [(en: Character, ru: Character)], shift: Bool) {
            for (offset, pair) in pairs.enumerated() {
                let key = KeyStroke(keyCode: UInt16(offset), shift: shift)
                en.append((key, pair.en))
                ru.append((key, pair.ru))
            }
        }
        add(LayoutConverter.pairsLower, shift: false)
        add(LayoutConverter.pairsUpper, shift: true)

        return LayoutPair(
            first: KeyboardLayout(id: "builtin-en", language: "en", displayName: "English", keys: en),
            second: KeyboardLayout(id: "builtin-ru", language: "ru", displayName: "Русский", keys: ru)
        )
    }
}
