import Foundation

/// Which way the text was converted. Reported back so the caller can switch the
/// system input source to match — the user carries on typing right after.
///
/// The case is `unchanged` rather than `none` on purpose: `.none` on a
/// non-optional enum collides with `Optional.none` the moment the value ends up
/// inside an optional, and the compiler picks the wrong one without a word.
public enum LayoutDirection: Equatable {
    case unchanged
    case toRussian
    case toEnglish
}

/// Conversion of text between two layouts — the active `pair`.
///
/// The pair comes from the layouts installed in the system and is chosen in the
/// settings; by default it is English and Russian. The ЙЦУКЕН↔QWERTY table
/// below is the built-in pair for when the system layouts cannot be read (and
/// for the tests), and `toRussian`/`toEnglish` work straight off it.
///
/// The table is built by physical key position, not by meaning: `q` and `й` sit
/// on the same key, so one replaces the other. There are no dictionaries and no
/// guessing here, and there must not be — that was tried and removed.
public enum LayoutConverter {

    public static let pairsLower: [(en: Character, ru: Character)] = [
        ("q", "й"), ("w", "ц"), ("e", "у"), ("r", "к"), ("t", "е"), ("y", "н"),
        ("u", "г"), ("i", "ш"), ("o", "щ"), ("p", "з"), ("[", "х"), ("]", "ъ"),
        ("a", "ф"), ("s", "ы"), ("d", "в"), ("f", "а"), ("g", "п"), ("h", "р"),
        ("j", "о"), ("k", "л"), ("l", "д"), (";", "ж"), ("'", "э"),
        ("z", "я"), ("x", "ч"), ("c", "с"), ("v", "м"), ("b", "и"), ("n", "т"),
        ("m", "ь"), (",", "б"), (".", "ю"), ("/", "."),
        ("`", "ё")
    ]

    public static let pairsUpper: [(en: Character, ru: Character)] = [
        ("Q", "Й"), ("W", "Ц"), ("E", "У"), ("R", "К"), ("T", "Е"), ("Y", "Н"),
        ("U", "Г"), ("I", "Ш"), ("O", "Щ"), ("P", "З"), ("{", "Х"), ("}", "Ъ"),
        ("A", "Ф"), ("S", "Ы"), ("D", "В"), ("F", "А"), ("G", "П"), ("H", "Р"),
        ("J", "О"), ("K", "Л"), ("L", "Д"), (":", "Ж"), ("\"", "Э"),
        ("Z", "Я"), ("X", "Ч"), ("C", "С"), ("V", "М"), ("B", "И"), ("N", "Т"),
        ("M", "Ь"), ("<", "Б"), (">", "Ю"), ("?", ","),
        ("~", "Ё"),
        // Shift+digit gives different characters on the two layouts. Mapped by
        // position, like everything else here.
        ("@", "\""),   // Shift+2
        ("#", "№"),    // Shift+3
        ("$", ";"),    // Shift+4
        ("^", ":"),    // Shift+6
        ("&", "?"),    // Shift+7
        ("|", "/")     // Shift+\
    ]

    private static let enToRu: [Character: Character] = {
        var map: [Character: Character] = [:]
        for pair in pairsLower + pairsUpper { map[pair.en] = pair.ru }
        return map
    }()

    private static let ruToEn: [Character: Character] = {
        var map: [Character: Character] = [:]
        for pair in pairsLower + pairsUpper { map[pair.ru] = pair.en }
        return map
    }()

    /// EN → RU. Characters outside both layouts are left alone.
    public static func toRussian(_ text: String) -> String {
        String(text.map { enToRu[$0] ?? $0 })
    }

    /// RU → EN. Characters outside both layouts are left alone.
    public static func toEnglish(_ text: String) -> String {
        String(text.map { ruToEn[$0] ?? $0 })
    }

    // MARK: - The active pair and the smart pass

    private static let state = ConverterState()

    /// Which layouts we convert between. The app sets it from the settings and
    /// from the list of input sources.
    ///
    /// The default is the built-in pair, and it is handed out LAZILY: the
    /// built-in pair is itself built from this type's tables, and two static
    /// initialisers referring to each other would leave one of them empty
    /// depending on which type is touched first.
    public static var pair: LayoutPair {
        get { state.pair ?? LayoutPair.builtIn }
        set { state.pair = newValue }
    }

    /// Skip words that already look like real words of their own language. On
    /// by default; switched off by the setting for when the model gets it wrong
    /// and the hotkey falls silent where it should not.
    public static var smartWordSelection: Bool {
        get { state.smartWordSelection }
        set { state.smartWordSelection = newValue }
    }

    /// Called with the NUMBER of words left alone as already plausible. Only the
    /// number: typed text never reaches the log.
    public static var onSkippedWords: ((Int) -> Void)? {
        get { state.onSkippedWords }
        set { state.onSkippedWords = newValue }
    }

    /// How much more plausible the result has to look than the original for a
    /// word to be converted. The margin is biased towards leaving a word alone:
    /// breaking a correct word is worse than not finishing the job — a broken
    /// word can be forced with another press, a corrupted one in mid-phrase has
    /// to be retyped by hand.
    private static let plausibilityMargin = 0.5

    /// Conversion, reporting the layout to switch to. The direction is chosen
    /// **for every word separately**.
    ///
    /// Otherwise the ordinary mixed case cannot be fixed: in
    /// "Z djn [jxe gjckfnm уьфшд" the first words were typed in the English
    /// layout when Russian was meant, and the last one the other way round. With
    /// one direction for the whole piece the majority of letters wins (16 Latin
    /// against 9), everything goes EN→RU, and the Cyrillic word simply does not
    /// appear in that table and passes through untouched. No number of presses
    /// fixed such text.
    ///
    /// This is NOT the return of per-word conversion **while typing** from the
    /// removed list: there the program decided by itself what was broken. Here
    /// the boundary is still set by a person — by the selection or by the step
    /// of the scope — and only the side of the conversion is picked per word
    /// inside the piece they already pointed at.
    ///
    /// - Parameter literal: convert EVERY word without asking the language
    ///   model. That is how a selection works: it has no second press.
    ///   The whole plausibility margin rests on a refusal being recoverable —
    ///   the word can be forced by pressing again. For a selection that is not
    ///   true: the next press reads the same selection and reaches the same
    ///   verdict, which left "я думаю надо предусмотреть такую inere? потомму"
    ///   with no way at all to fix it. A bigram model sometimes cannot see the
    ///   difference: "inere" as English scores 4.6, "штуку" as Russian 6.7.
    ///   The price is known and accepted: a real foreign word inside a selection
    ///   is converted too. The direction is still chosen PER WORD, so mixed text
    ///   does not break.
    public static func convert(_ text: String, literal: Bool = false) -> (result: String, target: KeyboardLayout?) {
        if text.isEmpty { return (text, nil) }

        let pair = self.pair
        let runs = split(text)
        let smart = smartWordSelection && !literal

        let words = runs.filter { !$0.isSpace }
        let single = words.count == 1
        let lettered = words.filter { word in word.text.contains(where: { $0.isLetter }) }
        // Everything typed in capitals is CapsLock, not abbreviations:
        // "GHBDTN RFR LTKF" has to become "ПРИВЕТ КАК ДЕЛА".
        let capsScope = !lettered.isEmpty && lettered.allSatisfy { isAllCaps($0.text) }

        // First pass: every word is judged on its own, with the full margin.
        var previousWord: Run?
        for run in runs {
            if run.isSpace { continue }
            var direction = pair.directionOf(run.text)
            if direction == nil {
                direction = pair.letterKeyDirectionOf(run.text)
                run.letterKeysOnly = direction != nil
            }
            guard let d = direction else { previousWord = run; continue }

            let converted = keepNumbers(original: run.text, converted: d.from.convert(run.text, to: d.to))
            // "5,5", "12:30": a sign between digits is not converted, and the
            // piece comes out identical — there is nothing in it to convert.
            if converted == run.text {
                run.letterKeysOnly = false
                previousWord = run
                continue
            }
            run.from = d.from
            run.to = d.to
            run.converted = converted

            // A piece made only of signs is decided later, by its neighbours:
            // the model has nothing to judge it by.
            if run.letterKeysOnly { previousWord = run; continue }
            run.gain = plausibilityGain(original: run.text, converted: run.converted, from: d.from, to: d.to)

            // An abbreviation: the model cannot judge it. "УФНС" as Russian and
            // "EAYC" as English look equally unlike words, and on measurements
            // real Russian abbreviations gain up to +3.2 ("ПДД") while English
            // ones typed in the Russian layout run from −2.7 to +6.4. The ranges
            // overlap and no threshold separates them. So it is decided not by
            // the model but by what the person pointed at: one word — convert,
            // a word in mid-phrase — leave alone.
            let acronym = isAllCaps(run.text)
            if single && acronym {
                run.convert = true
            } else if smart && !single
                        && ((acronym && !capsScope) || isUnitAfter(previousWord, run.text) || isGluedUnit(run.text)) {
                run.convert = false
                run.isProtected = true
            } else {
                run.convert = !smart || run.gain > plausibilityMargin
            }

            previousWord = run
        }

        // Second pass: the margin is not always needed.
        //
        // The margin protects BYSTANDERS — words the person did not point at.
        // Breaking those is worse than leaving work undone: a broken word is
        // forced with another press, a corrupted one in mid-phrase is retyped by
        // hand. But where there are no bystanders, or they are plainly broken
        // too, there is nobody to protect, and only the bare threshold remains:
        // the result must simply look more plausible than the original.
        //
        // The trouble is short words: three letters hold too few pairs to earn
        // the full margin. "rfr" gains 0.35 against 0.5 — and "привет rfr дела"
        // stayed exactly the mush the model was added to remove, while a lone
        // press on "rfr" did nothing at all.
        //
        // Dropping the margin is safe: on measurements everything real goes
        // negative — "email" −6.1, "password" −6.0, "online" −4.0,
        // "Anderson" −4.0, "tot" −1.3, "photo.jpg" −0.7,
        // "https://example.com" −0.4, "get" −0.2. The threshold holds them
        // without any margin.
        //
        // Pieces of pure punctuation ("rfr [") do not count as bystanders: the
        // phrase then has a single lettered word, and it was pointed at just as
        // a lone word would be.
        let lettersOutside = runs.filter { !$0.isSpace && !$0.letterKeysOnly }.count
        let singleWord = single || lettersOutside == 1
        if smart {
            for run in runs {
                if run.isSpace || run.to == nil || run.convert { continue }
                if run.isProtected || run.letterKeysOnly { continue }
                // The bare threshold, with no margin — plus the one-letter word,
                // which the model cannot rate at all.
                guard run.gain > 0 || isOneLetter(run.text) else { continue }
                guard singleWord || hasConvertedNeighbour(runs, run) else { continue }
                run.convert = true
            }
        }

        // Third pass: pieces with no letters — "2-[", ",". The model says
        // nothing about them, and on their own in mid-phrase they are ordinary
        // punctuation: a comma in normal text must not become "б". So such a
        // piece is converted only when it was pointed at — it is the whole scope
        // — or when a neighbour converted: "gjckt 2-[ ktn" → "после 2-х лет".
        // The same rule holds inside a selection: a lone comma goes the way the
        // words around it went, or stays as it was.
        for run in runs where run.letterKeysOnly {
            run.convert = single || hasConvertedNeighbour(runs, run)
        }

        // Fourth pass: a sign that stays a sign on the other layout too —
        // Shift+digit and Shift+slash: "&" is "?", "^" is ":", "$" is ";", "@" is
        // "\"". It holds no letters before or after, so neither the model nor the
        // letter-key count sees it, and "xnj nfv c &" kept its "&". It has no
        // direction of its own — "?" sits on different keys in the two layouts —
        // so it takes a neighbour's, and only a neighbour that converted: on its
        // own, "&" in normal text is an ordinary ampersand.
        //
        // If letters would appear in the result the piece is left alone: ":)"
        // would become "Ж)", "<3" would become "Б3".
        for run in runs {
            if run.isSpace || run.to != nil || run.text.contains(where: { $0.isLetter }) { continue }
            guard let neighbour = convertedNeighbour(runs, run),
                  let neighbourFrom = neighbour.from, let neighbourTo = neighbour.to else { continue }
            let converted = keepNumbers(original: run.text,
                                        converted: neighbourFrom.convert(run.text, to: neighbourTo))
            if converted == run.text || converted.contains(where: { $0.isLetter }) { continue }
            run.from = neighbourFrom
            run.to = neighbourTo
            run.converted = converted
            run.convert = true
        }

        var result = ""
        result.reserveCapacity(text.count)
        var target: KeyboardLayout?
        var skipped = 0

        for run in runs {
            if run.isSpace { result += run.text; continue }

            if run.to != nil && !run.convert {
                // The word already looks real — "password", "email", "Anderson".
                // Converting it would have produced "зфыыцщкв".
                result += run.text
                skipped += 1
                continue
            }

            result += run.to != nil ? run.converted : run.text

            // What goes out is the layout of the LAST converted word: the caret
            // is at the end, and the system layout has to be switched to match
            // what the person will type next, not the majority of what was fixed.
            if run.to != nil { target = run.to }
        }

        if skipped > 0 { onSkippedWords?(skipped) }

        return (result, target)
    }

    /// Converts and reports which way it went, in terms of the built-in pair.
    /// Kept for the tests and for the places that only care about RU/EN; the
    /// program itself uses `convert`.
    public static func autoConvert(_ text: String, literal: Bool = false) -> (result: String, direction: LayoutDirection) {
        let (result, target) = convert(text, literal: literal)
        guard let target else { return (result, .unchanged) }
        return (result, target.language == "en" ? .toEnglish : .toRussian)
    }

    /// Conversion with no detail — just the text.
    public static func autoConvertText(_ text: String) -> String {
        convert(text).result
    }

    // MARK: - The pieces a scope is cut into

    private final class Run {
        var text: String = ""
        var isSpace = false
        /// Where from and where to; nil — the word holds no letters of either
        /// layout of the pair.
        var from: KeyboardLayout?
        var to: KeyboardLayout?
        var converted: String = ""
        var gain: Double = 0
        var convert = false
        /// An abbreviation or a unit in mid-phrase: not touched, and no use as a
        /// neighbour either — it says nothing about whether the text around it
        /// is broken.
        var isProtected = false
        /// No letters, but letter keys: "2-[", ",". Decided by the neighbours,
        /// and serves as a neighbour to nobody — like a protected word.
        var letterKeysOnly = false
    }

    /// A one-letter word — "c", "d", "z". The model cannot rate it: it holds a
    /// single "start — letter — end" pair, and Latin "c" scores no worse than
    /// Russian "с". On measurement "xnj nfv c &" kept its "c" as Latin even
    /// though the neighbours converted. So when such a word was pointed at, or
    /// the neighbours converted, no gain is required: it is almost certainly a
    /// Russian preposition typed in the wrong layout.
    private static func isOneLetter(_ word: String) -> Bool {
        word.filter { $0.isLetter }.count == 1
    }

    /// Two letters or more, and all of them capital — "УФНС", "API", "ЬФСИЩЩЛ".
    private static func isAllCaps(_ word: String) -> Bool {
        var letters = 0
        for character in word {
            if !character.isLetter { continue }
            if !character.isUppercase { return false }
            letters += 1
        }
        return letters >= 2
    }

    /// A unit after a number: "5 кг", "100 гб". A short word right after a
    /// number is almost always a unit typed exactly as intended, and conversion
    /// turned "кг" into Latin "ru".
    private static func isUnitAfter(_ previous: Run?, _ word: String) -> Bool {
        guard let previous else { return false }
        if word.filter({ $0.isLetter }).count > 3 { return false }
        let number = previous.text
        return number.contains(where: { $0.isNumber })
            && number.allSatisfy { $0.isNumber || $0 == "." || $0 == "," }
    }

    /// A number and a unit with nothing between them: "5,5кг", "100гб".
    private static func isGluedUnit(_ word: String) -> Bool {
        let characters = Array(word)
        var index = 0
        while index < characters.count
                && (characters[index].isNumber || characters[index] == "." || characters[index] == ",") {
            index += 1
        }
        if index == 0 || !characters[..<index].contains(where: { $0.isNumber }) { return false }
        let letters = characters.count - index
        return letters >= 1 && letters <= 3 && characters[index...].allSatisfy { $0.isLetter }
    }

    /// Digits, and a separator between digits, are never converted.
    /// Positionally "5,5" from the Russian layout is "5?5": the comma on a
    /// Russian keyboard sits where the question mark is on an English one. A
    /// number is typed correctly in either layout; the length does not change.
    private static func keepNumbers(original: String, converted: String) -> String {
        let source = Array(original)
        var result = Array(converted)
        guard source.count == result.count else { return converted }
        for index in 0..<source.count {
            let character = source[index]
            let betweenDigits = index > 0 && index < source.count - 1
                && source[index - 1].isNumber && source[index + 1].isNumber && !character.isLetter
            if character.isNumber || betweenDigits { result[index] = character }
        }
        return String(result)
    }

    private static func split(_ text: String) -> [Run] {
        var runs: [Run] = []
        var current = ""
        var currentIsSpace = false

        for character in text {
            let isSpace = character.isWhitespace
            if current.isEmpty {
                current.append(character)
                currentIsSpace = isSpace
                continue
            }
            if isSpace == currentIsSpace {
                current.append(character)
            } else {
                let run = Run()
                run.text = current
                run.isSpace = currentIsSpace
                runs.append(run)
                current = String(character)
                currentIsSpace = isSpace
            }
        }
        if !current.isEmpty {
            let run = Run()
            run.text = current
            run.isSpace = currentIsSpace
            runs.append(run)
        }
        return runs
    }

    /// Is there a word next to this one that decided to convert on its own, the
    /// same way, with no support at all? The nearest word to the left and to the
    /// right counts as a neighbour; the whitespace between them plays no part.
    private static func hasConvertedNeighbour(_ runs: [Run], _ run: Run) -> Bool {
        guard let at = runs.firstIndex(where: { $0 === run }) else { return false }
        func converted(_ neighbour: Run?) -> Bool {
            guard let neighbour else { return false }
            return neighbour.convert && neighbour.to == run.to
        }
        return converted(nearest(runs, at, -1)) || converted(nearest(runs, at, +1))
    }

    /// The nearest word converted in any direction — to the left, and if there
    /// is none, to the right. A sign with no direction of its own follows it.
    private static func convertedNeighbour(_ runs: [Run], _ run: Run) -> Run? {
        guard let at = runs.firstIndex(where: { $0 === run }) else { return nil }
        if let left = nearest(runs, at, -1), left.convert { return left }
        if let right = nearest(runs, at, +1), right.convert { return right }
        return nil
    }

    /// The nearest word in the `step` direction that is fit to be a neighbour.
    /// Numbers and protected words say nothing about the text around them:
    /// otherwise "rfr 5 кг ltkf" kept its "rfr", whose neighbour turned out to
    /// be "5", which is never converted. Pieces of pure punctuation too.
    private static func nearest(_ runs: [Run], _ at: Int, _ step: Int) -> Run? {
        var index = at + step
        while index >= 0 && index < runs.count {
            let run = runs[index]
            if !(run.isSpace || run.to == nil || run.isProtected || run.letterKeysOnly) { return run }
            index += step
        }
        return nil
    }

    /// How much more plausible the result is than the original: above zero means
    /// the word looks like it was typed in the wrong layout.
    ///
    /// This is the one place where "xtuj" differs from "password". Both are
    /// entirely Latin, and counting letters cannot separate them — the only
    /// difference is that one of them is a word.
    ///
    /// There is no language model for every language. If one is missing for
    /// either side there is nothing to judge by, and the gain is treated as
    /// infinite: the word is converted, exactly as everything was before the
    /// model existed. Going silent on a pair without a model would be worse —
    /// the hotkey would simply stop working there.
    private static func plausibilityGain(original: String, converted: String,
                                         from: KeyboardLayout, to: KeyboardLayout) -> Double {
        if !LanguageModel.supports(from.language) || !LanguageModel.supports(to.language) {
            return .infinity
        }
        // Lower is more plausible, so the gain is positive when the result looks
        // better than the original.
        return LanguageModel.implausibility(original, iso: from.language)
            - LanguageModel.implausibility(converted, iso: to.language)
    }
}

/// The converter's mutable state, behind a lock: the keyboard tap asks for a
/// conversion from its own thread while the settings window writes the pair.
private final class ConverterState {
    private let lock = NSLock()
    private var storedPair: LayoutPair?
    private var storedSmart = true
    private var storedOnSkipped: ((Int) -> Void)?

    var pair: LayoutPair? {
        get { lock.lock(); defer { lock.unlock() }; return storedPair }
        set { lock.lock(); defer { lock.unlock() }; storedPair = newValue }
    }

    var smartWordSelection: Bool {
        get { lock.lock(); defer { lock.unlock() }; return storedSmart }
        set { lock.lock(); defer { lock.unlock() }; storedSmart = newValue }
    }

    var onSkippedWords: ((Int) -> Void)? {
        get { lock.lock(); defer { lock.unlock() }; return storedOnSkipped }
        set { lock.lock(); defer { lock.unlock() }; storedOnSkipped = newValue }
    }
}
