import Foundation

/// A snippet: the abbreviation, and what it expands into.
public struct Snippet: Codable, Equatable, Identifiable {
    public var id: UUID
    public var trigger: String
    public var text: String

    public init(id: UUID = UUID(), trigger: String, text: String) {
        self.id = id
        self.trigger = trigger
        self.text = text
    }

    private enum CodingKeys: String, CodingKey {
        case id, trigger, text
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // An id is not worth refusing a settings file over: it only identifies
        // a row in the editor.
        id = (try? container.decode(UUID.self, forKey: .id)) ?? UUID()
        trigger = (try? container.decode(String.self, forKey: .trigger)) ?? ""
        text = (try? container.decode(String.self, forKey: .text)) ?? ""
    }
}

/// Looking a snippet up by the word that was just typed.
///
/// The abbreviation is matched WITHOUT REGARD TO LAYOUT OR CASE: "!ee", "!уу"
/// and "!EE" are the same thing, because they are the same keys. Otherwise a
/// snippet would fall silent exactly when the layout is wrong — which is this
/// program's whole job.
///
/// This is not guessing: the abbreviation was defined by the user, the program
/// only recognises it.
public final class SnippetMatcher {

    private let pair: LayoutPair
    private var byKey: [String: String] = [:]

    public init(snippets: [Snippet], pair: LayoutPair) {
        self.pair = pair
        for snippet in snippets {
            if !SnippetMatcher.isValidTrigger(snippet.trigger) || snippet.text.isEmpty { continue }
            // Two snippets on the same keys — the first one wins: the editor
            // does not allow it, but the file could have been written by hand.
            let key = SnippetMatcher.key(snippet.trigger, pair: pair)
            if byKey[key] == nil { byKey[key] = snippet.text }
        }
    }

    public static let empty = SnippetMatcher(snippets: [], pair: LayoutPair.builtIn)

    public var isEmpty: Bool { byKey.isEmpty }

    /// Is the string fit to be an abbreviation? It cannot hold whitespace:
    /// expansion fires on Space, and a two-word abbreviation could never be
    /// typed.
    public static func isValidTrigger(_ trigger: String?) -> Bool {
        guard let trigger, !trigger.isEmpty else { return false }
        return !trigger.contains(where: { $0.isWhitespace })
    }

    /// The canonical form — by keys, not by letters. A character of the pair's
    /// first layout stays as it is, a character of the second is mapped to the
    /// same key of the first, and everything is lower-cased. A character neither
    /// layout has is compared as it is.
    public static func key(_ text: String, pair: LayoutPair) -> String {
        var result = ""
        result.reserveCapacity(text.count)
        for character in text {
            var mapped = character
            if !pair.first.produces(character) && pair.second.produces(character) {
                mapped = pair.second.convert(character, to: pair.first)
            }
            result += mapped.lowercased()
        }
        return result
    }

    /// The snippet for a word, or nil.
    public func match(_ word: String) -> String? {
        if word.isEmpty || isEmpty { return nil }
        return byKey[SnippetMatcher.key(word, pair: pair)]
    }

    /// Does the snippet fit the search string in the picker: the text as it is,
    /// case-insensitively; the abbreviation also by keys, the way it is typed,
    /// so "!уу" finds "!ee".
    public static func fits(_ snippet: Snippet, query: String, pair: LayoutPair) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }
        if snippet.text.range(of: trimmed, options: .caseInsensitive) != nil { return true }
        if snippet.trigger.range(of: trimmed, options: .caseInsensitive) != nil { return true }
        return key(snippet.trigger, pair: pair).contains(key(trimmed, pair: pair))
    }

    /// The last word of the ribbon — what was typed after the last space. If the
    /// ribbon ends in whitespace there is no word: the person has finished it.
    public static func lastWord(_ buffer: String) -> String {
        guard let last = buffer.last, !last.isWhitespace else { return "" }
        let characters = Array(buffer)
        var start = characters.count
        while start > 0 && !characters[start - 1].isWhitespace { start -= 1 }
        return String(characters[start...])
    }
}
