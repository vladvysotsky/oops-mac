import Foundation

/// Everything the program remembers between launches.
///
/// JSON in `~/Library/Application Support/Oops/settings.json`. Both failures —
/// a save that did not happen and a file that could not be read — are reported
/// to the user. A silent `catch {}` is unacceptable here: on Windows a failed
/// write meant a person closed the window believing their shortcuts had been
/// reassigned, and got the old ones back after a restart.
///
/// **Autostart is deliberately not here.** The system is the single source of
/// truth for it, and a copy of the flag in a settings file once wiped the entry
/// the installer had made.
public struct AppSettings: Codable, Equatable {

    public var enabled = true

    /// "auto", "ru" or "en". "auto" follows the system language.
    public var language = "auto"
    /// "auto", "light" or "dark".
    public var theme = "auto"

    /// Has the first-run wizard been shown? Without the wizard the program looks
    /// as if it does nothing — it has no window, and Accessibility is not
    /// granted — which is exactly how it gets taken for broken.
    public var firstRunCompleted = false

    public var bufferIdleTimeoutSeconds = 30
    public var expandWindowSeconds = 2

    /// Type one character at a time instead of in small batches. The way out for
    /// applications that lose synthesised events.
    public var charByCharTyping = false

    /// The version whose "What's new" has already been shown.
    public var lastSeenVersion = ""

    /// The detailed log. Off by default, and even when on it holds key CODES,
    /// never characters.
    public var verboseLog = false

    /// Ask the language model whether a word already looks real. Off is the way
    /// out for when the model gets it wrong and the hotkey falls silent.
    public var smartWordSelection = true

    public var autoCheckUpdates = true
    public var lastUpdateCheck: Date?

    public var layoutHotkey = Hotkey.layoutDefault
    public var caseHotkey = Hotkey.caseDefault
    public var translateHotkey = Hotkey.translateDefault
    public var voiceHotkey = Hotkey.voiceDefault
    public var replaceHotkey = Hotkey.replaceDefault
    public var snippetsHotkey = Hotkey.snippetsDefault

    /// Translation is off until the user turns it on: on macOS 15 and later it
    /// downloads a language pack on first use, and that is not something to do
    /// behind someone's back.
    public var translationEnabled = false
    /// Which language to translate into when the text is already Russian.
    public var translateFrom = "ru"
    public var translateTo = "en"

    public var voiceMaxSeconds = 120
    /// Type the transcript as it comes, correcting it on the fly, rather than
    /// only at the end of the phrase.
    public var voiceLiveText = true
    /// Hold the chord to dictate (true) or press it once to start and again to
    /// stop (false). Holding is the better way and is possible here because
    /// modifiers do not auto-repeat on a Mac; the toggle stays for long dictation.
    public var voicePushToTalk = true

    /// Which rival layout switchers the user has already been warned about —
    /// some people run two on purpose.
    public var rivalsWarned: [String] = []

    /// The pair of input sources the hotkey converts between, by input source id.
    /// Empty means "work it out": English and Russian, or the first two installed.
    public var layoutFirst = ""
    public var layoutSecond = ""

    public var snippets: [Snippet] = []

    /// Every field this build does not know, written back untouched.
    public var unknown: [String: JSONValue] = [:]

    public init() {}

    // MARK: - Coding

    private enum CodingKeys: String, CodingKey, CaseIterable {
        case enabled, language, theme, firstRunCompleted
        case bufferIdleTimeoutSeconds, expandWindowSeconds, charByCharTyping
        case lastSeenVersion, verboseLog, smartWordSelection
        case autoCheckUpdates, lastUpdateCheck
        case layoutHotkey, caseHotkey, translateHotkey, voiceHotkey, replaceHotkey, snippetsHotkey
        case translationEnabled, translateFrom, translateTo
        case voiceMaxSeconds, voiceLiveText, voicePushToTalk
        case rivalsWarned, layoutFirst, layoutSecond, snippets
    }

    public init(from decoder: Decoder) throws {
        self.init()
        // Every field is read on its own and falls back to its default. One
        // unreadable value must not cost a person all of their settings.
        if let container = try? decoder.container(keyedBy: CodingKeys.self) {
            enabled = (try? container.decode(Bool.self, forKey: .enabled)) ?? enabled
            language = (try? container.decode(String.self, forKey: .language)) ?? language
            theme = (try? container.decode(String.self, forKey: .theme)) ?? theme
            firstRunCompleted = (try? container.decode(Bool.self, forKey: .firstRunCompleted)) ?? firstRunCompleted
            bufferIdleTimeoutSeconds = (try? container.decode(Int.self, forKey: .bufferIdleTimeoutSeconds)) ?? bufferIdleTimeoutSeconds
            expandWindowSeconds = (try? container.decode(Int.self, forKey: .expandWindowSeconds)) ?? expandWindowSeconds
            charByCharTyping = (try? container.decode(Bool.self, forKey: .charByCharTyping)) ?? charByCharTyping
            lastSeenVersion = (try? container.decode(String.self, forKey: .lastSeenVersion)) ?? lastSeenVersion
            verboseLog = (try? container.decode(Bool.self, forKey: .verboseLog)) ?? verboseLog
            smartWordSelection = (try? container.decode(Bool.self, forKey: .smartWordSelection)) ?? smartWordSelection
            autoCheckUpdates = (try? container.decode(Bool.self, forKey: .autoCheckUpdates)) ?? autoCheckUpdates
            lastUpdateCheck = try? container.decode(Date.self, forKey: .lastUpdateCheck)
            layoutHotkey = (try? container.decode(Hotkey.self, forKey: .layoutHotkey)) ?? layoutHotkey
            caseHotkey = (try? container.decode(Hotkey.self, forKey: .caseHotkey)) ?? caseHotkey
            translateHotkey = (try? container.decode(Hotkey.self, forKey: .translateHotkey)) ?? translateHotkey
            voiceHotkey = (try? container.decode(Hotkey.self, forKey: .voiceHotkey)) ?? voiceHotkey
            replaceHotkey = (try? container.decode(Hotkey.self, forKey: .replaceHotkey)) ?? replaceHotkey
            snippetsHotkey = (try? container.decode(Hotkey.self, forKey: .snippetsHotkey)) ?? snippetsHotkey
            translationEnabled = (try? container.decode(Bool.self, forKey: .translationEnabled)) ?? translationEnabled
            translateFrom = (try? container.decode(String.self, forKey: .translateFrom)) ?? translateFrom
            translateTo = (try? container.decode(String.self, forKey: .translateTo)) ?? translateTo
            voiceMaxSeconds = (try? container.decode(Int.self, forKey: .voiceMaxSeconds)) ?? voiceMaxSeconds
            voiceLiveText = (try? container.decode(Bool.self, forKey: .voiceLiveText)) ?? voiceLiveText
            voicePushToTalk = (try? container.decode(Bool.self, forKey: .voicePushToTalk)) ?? voicePushToTalk
            rivalsWarned = (try? container.decode([String].self, forKey: .rivalsWarned)) ?? rivalsWarned
            layoutFirst = (try? container.decode(String.self, forKey: .layoutFirst)) ?? layoutFirst
            layoutSecond = (try? container.decode(String.self, forKey: .layoutSecond)) ?? layoutSecond
            snippets = (try? container.decode([Snippet].self, forKey: .snippets)) ?? snippets
        }

        // And everything else, kept as it was found.
        if let everything = try? decoder.singleValueContainer().decode([String: JSONValue].self) {
            let known = Set(CodingKeys.allCases.map { $0.rawValue })
            unknown = everything.filter { !known.contains($0.key) }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(enabled, forKey: .enabled)
        try container.encode(language, forKey: .language)
        try container.encode(theme, forKey: .theme)
        try container.encode(firstRunCompleted, forKey: .firstRunCompleted)
        try container.encode(bufferIdleTimeoutSeconds, forKey: .bufferIdleTimeoutSeconds)
        try container.encode(expandWindowSeconds, forKey: .expandWindowSeconds)
        try container.encode(charByCharTyping, forKey: .charByCharTyping)
        try container.encode(lastSeenVersion, forKey: .lastSeenVersion)
        try container.encode(verboseLog, forKey: .verboseLog)
        try container.encode(smartWordSelection, forKey: .smartWordSelection)
        try container.encode(autoCheckUpdates, forKey: .autoCheckUpdates)
        try container.encodeIfPresent(lastUpdateCheck, forKey: .lastUpdateCheck)
        try container.encode(layoutHotkey, forKey: .layoutHotkey)
        try container.encode(caseHotkey, forKey: .caseHotkey)
        try container.encode(translateHotkey, forKey: .translateHotkey)
        try container.encode(voiceHotkey, forKey: .voiceHotkey)
        try container.encode(replaceHotkey, forKey: .replaceHotkey)
        try container.encode(snippetsHotkey, forKey: .snippetsHotkey)
        try container.encode(translationEnabled, forKey: .translationEnabled)
        try container.encode(translateFrom, forKey: .translateFrom)
        try container.encode(translateTo, forKey: .translateTo)
        try container.encode(voiceMaxSeconds, forKey: .voiceMaxSeconds)
        try container.encode(voiceLiveText, forKey: .voiceLiveText)
        try container.encode(voicePushToTalk, forKey: .voicePushToTalk)
        try container.encode(rivalsWarned, forKey: .rivalsWarned)
        try container.encode(layoutFirst, forKey: .layoutFirst)
        try container.encode(layoutSecond, forKey: .layoutSecond)
        try container.encode(snippets, forKey: .snippets)
    }

    // MARK: - Repairing an old or hand-edited file

    /// Repairs settings read from an old file: a shortcut that cannot fire, two
    /// shortcuts on the same chord, a timeout out of any sane range.
    public mutating func sanitize() {
        snippets.removeAll { $0.trigger.isEmpty && $0.text.isEmpty }

        layoutHotkey = AppSettings.fix(layoutHotkey, Hotkey.layoutDefault)
        caseHotkey = AppSettings.fix(caseHotkey, Hotkey.caseDefault)
        translateHotkey = AppSettings.fix(translateHotkey, Hotkey.translateDefault)
        voiceHotkey = AppSettings.fix(voiceHotkey, Hotkey.voiceDefault)
        replaceHotkey = AppSettings.fix(replaceHotkey, Hotkey.replaceDefault)
        snippetsHotkey = AppSettings.fix(snippetsHotkey, Hotkey.snippetsDefault)

        // Two shortcuts on the same chord means the second one is dead: the key
        // handler checks them in order and never reaches the second comparison —
        // "no reaction at all" and not a single sign of why.
        if layoutHotkey.sameCombo(caseHotkey) {
            caseHotkey = Hotkey.caseDefault
            if layoutHotkey.sameCombo(caseHotkey) { layoutHotkey = Hotkey.layoutDefault }
        }
        if translateHotkey.sameCombo(layoutHotkey) || translateHotkey.sameCombo(caseHotkey) {
            translateHotkey = Hotkey.translateDefault
        }
        if voiceHotkey.sameCombo(layoutHotkey) || voiceHotkey.sameCombo(caseHotkey)
            || voiceHotkey.sameCombo(translateHotkey) {
            voiceHotkey = Hotkey.voiceDefault
        }
        if replaceHotkey.sameCombo(layoutHotkey) || replaceHotkey.sameCombo(caseHotkey)
            || replaceHotkey.sameCombo(translateHotkey) || replaceHotkey.sameCombo(voiceHotkey) {
            replaceHotkey = Hotkey.replaceDefault
        }
        if snippetsHotkey.sameCombo(layoutHotkey) || snippetsHotkey.sameCombo(caseHotkey)
            || snippetsHotkey.sameCombo(translateHotkey) || snippetsHotkey.sameCombo(voiceHotkey)
            || snippetsHotkey.sameCombo(replaceHotkey) {
            snippetsHotkey = Hotkey.snippetsDefault
        }

        if bufferIdleTimeoutSeconds < 5 { bufferIdleTimeoutSeconds = 30 }
        if expandWindowSeconds < 1 { expandWindowSeconds = 2 }
        if voiceMaxSeconds < 10 || voiceMaxSeconds > 600 { voiceMaxSeconds = 120 }

        if !["auto", "ru", "en"].contains(language) { language = "auto" }
        if !["auto", "light", "dark"].contains(theme) { theme = "auto" }
        if layoutFirst == layoutSecond && !layoutFirst.isEmpty {
            layoutFirst = ""
            layoutSecond = ""
        }
    }

    private static func fix(_ hotkey: Hotkey, _ fallback: Hotkey) -> Hotkey {
        hotkey.isAssignable ? hotkey : fallback
    }

    // MARK: - Where it lives, and how it is written

    public static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Oops", isDirectory: true)
    }

    public static var fileURL: URL { directory.appendingPathComponent("settings.json") }

    /// Reads the settings. The second half of the answer is a message for the
    /// user when something was wrong with the file — never a silent default.
    ///
    /// An unreadable file is never left in place under the defaults: the next
    /// save would erase it. It is copied aside as
    /// `settings.unreadable-<date>.json`, and the `.bak` is tried instead.
    public static func load(from url: URL = AppSettings.fileURL) -> (settings: AppSettings, error: String?) {
        let manager = FileManager.default
        guard manager.fileExists(atPath: url.path) else {
            return (AppSettings(), nil)
        }

        do {
            var settings = try decode(Data(contentsOf: url))
            settings.sanitize()
            return (settings, nil)
        } catch {
            let rescued = url.deletingLastPathComponent()
                .appendingPathComponent("settings.unreadable-\(stamp()).json")
            try? manager.copyItem(at: url, to: rescued)

            let backup = url.appendingPathExtension("bak")
            if let data = try? Data(contentsOf: backup), var settings = try? decode(data) {
                settings.sanitize()
                return (settings, "settings.err.recovered")
            }
            return (AppSettings(), "settings.err.unreadable")
        }
    }

    private static func decode(_ data: Data) throws -> AppSettings {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(AppSettings.self, from: data)
    }

    /// Writes the settings. Returns a message when it did not work — the caller
    /// must show it.
    ///
    /// The file is written next to the real one and swapped in: a plain write
    /// truncates first, and a program that can be killed mid-write (an
    /// installer, a logout) would leave an empty file. The previous version is
    /// kept as `settings.json.bak`.
    @discardableResult
    public func save(to url: URL = AppSettings.fileURL) -> String? {
        let manager = FileManager.default
        let directory = url.deletingLastPathComponent()
        do {
            try manager.createDirectory(at: directory, withIntermediateDirectories: true)

            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            var object = try JSONSerialization.jsonObject(with: encoder.encode(self)) as? [String: Any] ?? [:]

            // Fields this build does not know go back in exactly as they came.
            if !unknown.isEmpty {
                let extra = try JSONSerialization.jsonObject(with: JSONEncoder().encode(unknown))
                if let extra = extra as? [String: Any] {
                    for (key, value) in extra where object[key] == nil { object[key] = value }
                }
            }

            let data = try JSONSerialization.data(withJSONObject: object,
                                                  options: [.prettyPrinted, .sortedKeys])
            let temporary = url.appendingPathExtension("tmp")
            try data.write(to: temporary, options: .atomic)

            let backup = url.appendingPathExtension("bak")
            if manager.fileExists(atPath: url.path) {
                try? manager.removeItem(at: backup)
                try? manager.copyItem(at: url, to: backup)
            }
            if manager.fileExists(atPath: url.path) {
                _ = try manager.replaceItemAt(url, withItemAt: temporary)
            } else {
                try manager.moveItem(at: temporary, to: url)
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private static func stamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter.string(from: Date())
    }
}
