import Foundation

/// What to look for, what to put in its place, and how to search.
public struct ReplaceRule: Equatable {
    /// What we look for: a substring or a regular expression.
    public var find: String
    /// What we replace it with. In regex mode $1, $2… work.
    public var replace: String
    /// Search with a regular expression rather than as a substring.
    public var regex: Bool
    /// Tell capitals from lower case.
    public var caseSensitive: Bool
    /// Whole words only.
    public var wholeWord: Bool

    public init(find: String, replace: String, regex: Bool = false,
                caseSensitive: Bool = false, wholeWord: Bool = false) {
        self.find = find
        self.replace = replace
        self.regex = regex
        self.caseSensitive = caseSensitive
        self.wholeWord = wholeWord
    }
}

/// The outcome of a replacement: the text, how many times it fired, and the
/// error in the expression.
public struct ReplaceResult: Equatable {
    /// The result. On an error — the original text, unchanged.
    public let text: String
    /// How many matches were replaced.
    public let count: Int
    /// The text of a parse error, otherwise nil.
    public let error: String?

    public init(text: String, count: Int, error: String?) {
        self.text = text
        self.count = count
        self.error = error
    }

    public var failed: Bool { error != nil }
}

/// Replacement in the selected text — plain, and by regular expression.
///
/// The expression is written by the user, so the search has a timeout: `(a+)+$`
/// on a long line backtracks for hours, and without a limit the application
/// would hang as a whole — together with the keyboard tap, that is, with input
/// across the whole system.
///
/// A parse error is not thrown outwards: an invalid expression is the normal
/// state of the field while it is being typed, and falling over on every other
/// character is not an option.
public enum TextReplacer {

    /// The ceiling on search time. A second is a noticeable delay but still
    /// "waited a moment" rather than "hung".
    public static let timeout: TimeInterval = 1

    /// The message for a search that ran out of time. Set by the app from the
    /// localisation table; the core carries a plain default so it is never empty.
    public static var timeoutMessage = "The search took too long and was stopped."

    public static func apply(_ input: String, rule: ReplaceRule) -> ReplaceResult {
        if rule.find.isEmpty { return ReplaceResult(text: input, count: 0, error: nil) }

        let regex: NSRegularExpression
        do {
            regex = try build(rule)
        } catch {
            // An invalid expression, or a reference to a group that does not exist.
            return ReplaceResult(text: input, count: 0, error: message(for: error))
        }

        // ICU gives no way to interrupt a single match attempt, and catastrophic
        // backtracking happens inside one. So the work runs on a thread of its
        // own and we stop waiting for it: the runaway thread burns one core
        // until ICU returns, but the application — and the keyboard tap with it —
        // stays alive. That is the whole point of the limit.
        let box = ResultBox()
        let finished = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            box.value = replaceAll(input, regex: regex, rule: rule)
            finished.signal()
        }

        if finished.wait(timeout: .now() + timeout) == .timedOut {
            return ReplaceResult(text: input, count: 0, error: timeoutMessage)
        }
        return box.value ?? ReplaceResult(text: input, count: 0, error: nil)
    }

    /// Checking the expression to highlight the field, without replacing anything.
    public static func validate(_ rule: ReplaceRule) -> String? {
        if !rule.regex || rule.find.isEmpty { return nil }
        do {
            _ = try build(rule)
            return nil
        } catch {
            return message(for: error)
        }
    }

    private static func message(for error: Error) -> String {
        let text = (error as NSError).localizedDescription
        return text.isEmpty ? "\(error)" : text
    }

    private static func replaceAll(_ input: String, regex: NSRegularExpression,
                                   rule: ReplaceRule) -> ReplaceResult {
        let text = input as NSString
        let matches = regex.matches(in: input, options: [],
                                    range: NSRange(location: 0, length: text.length))
        if matches.isEmpty { return ReplaceResult(text: input, count: 0, error: nil) }

        var result = ""
        var cursor = 0
        for match in matches {
            if match.range.location < cursor { continue }
            result += text.substring(with: NSRange(location: cursor,
                                                   length: match.range.location - cursor))
            if rule.regex {
                // In regex mode the template is honoured, so $1 means the first group.
                result += regex.replacementString(for: match, in: input, offset: 0,
                                                  template: rule.replace)
            } else {
                // In plain mode the replacement goes in as it is: somebody
                // searching for "$5" does not mean the fifth group.
                result += rule.replace
            }
            cursor = match.range.location + match.range.length
        }
        result += text.substring(from: cursor)
        return ReplaceResult(text: result, count: matches.count, error: nil)
    }

    private static func build(_ rule: ReplaceRule) throws -> NSRegularExpression {
        // In plain mode everything is escaped: the full stop in "конец." has to
        // mean a full stop, not "any character".
        var pattern = rule.regex ? rule.find : NSRegularExpression.escapedPattern(for: rule.find)

        // Word boundaries go around the whole expression rather than inside it:
        // "\bfoo|bar\b" does not mean what the person has in mind.
        if rule.wholeWord { pattern = "\\b(?:\(pattern))\\b" }

        var options: NSRegularExpression.Options = [.anchorsMatchLines]
        if !rule.caseSensitive { options.insert(.caseInsensitive) }
        return try NSRegularExpression(pattern: pattern, options: options)
    }

    /// A building block for the wizard: a piece of an expression and a human
    /// name for it. The wizard assembles the expression out of these rather than
    /// making anyone remember the syntax.
    public struct Block {
        public let titleKey: String
        public let pattern: String

        public init(titleKey: String, pattern: String) {
            self.titleKey = titleKey
            self.pattern = pattern
        }
    }

    public static let blocks: [Block] = [
        Block(titleKey: "regex.block.digits", pattern: "\\d+"),
        Block(titleKey: "regex.block.letters", pattern: "\\w+"),
        Block(titleKey: "regex.block.spaces", pattern: "\\s+"),
        Block(titleKey: "regex.block.any", pattern: ".+"),
        Block(titleKey: "regex.block.lineStart", pattern: "^"),
        Block(titleKey: "regex.block.lineEnd", pattern: "$"),
        Block(titleKey: "regex.block.group", pattern: "(...)"),
        Block(titleKey: "regex.block.optional", pattern: "?"),
        Block(titleKey: "regex.block.either", pattern: "|")
    ]

    /// Ready-made rules: what the replace dialog is most often opened for. The
    /// names describe the task ("remove double spaces"), not the expression.
    public struct Recipe {
        public let titleKey: String
        public let rule: ReplaceRule

        public init(titleKey: String, rule: ReplaceRule) {
            self.titleKey = titleKey
            self.rule = rule
        }
    }

    public static let recipes: [Recipe] = [
        Recipe(titleKey: "regex.recipe.doubleSpaces",
               rule: ReplaceRule(find: "[ \\t]{2,}", replace: " ", regex: true)),
        Recipe(titleKey: "regex.recipe.trimLines",
               rule: ReplaceRule(find: "[ \\t]+$", replace: "", regex: true)),
        Recipe(titleKey: "regex.recipe.blankLines",
               rule: ReplaceRule(find: "(\\r?\\n){3,}", replace: "\n\n", regex: true)),
        Recipe(titleKey: "regex.recipe.lineBreaks",
               rule: ReplaceRule(find: "\\r?\\n", replace: " ", regex: true)),
        Recipe(titleKey: "regex.recipe.quotes",
               rule: ReplaceRule(find: "\"([^\"]*)\"", replace: "«$1»", regex: true)),
        Recipe(titleKey: "regex.recipe.dashes",
               rule: ReplaceRule(find: " - ", replace: " — ")),
        Recipe(titleKey: "regex.recipe.htmlTags",
               rule: ReplaceRule(find: "<[^>]+>", replace: "", regex: true)),
        Recipe(titleKey: "regex.recipe.emails",
               rule: ReplaceRule(find: "[\\w.+-]+@[\\w-]+\\.[\\w.]+", replace: "", regex: true))
    ]
}

/// A box the worker thread writes its answer into. The semaphore orders the two
/// accesses: nothing reads it before `signal`, nothing writes after.
private final class ResultBox {
    var value: ReplaceResult?
}
