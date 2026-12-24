import Foundation

/// The version of the macOS port. The port has its own numbering: it shares no
/// code with the Windows version, and pretending the two are the same version
/// would promise features that are not here.
public enum AppInfo {
    public static let version = "0.1.0"
    public static let repository = "https://github.com/vladvysotsky/oops-mac"
    public static let releasesURL = "https://github.com/vladvysotsky/oops-mac/releases/latest"
    public static let issuesURL = "https://github.com/vladvysotsky/oops-mac/issues/new"
}

/// "What's new": every version from the first, and what appeared in it.
///
/// The program updates quietly, and without this window people learn about a
/// new feature by accident — and a shortcut nobody knows about is no different
/// from one that does not exist. So every item answers "how do I use this",
/// not "what was done". For a fix, "nothing to do, it just works now" IS the
/// answer to "how do I use this".
///
/// **Every release gets a section, fixes included** — `ChangelogTests` fails
/// while the current version has no entry.
public enum Changelog {

    public struct Entry {
        public let version: String
        public let items: [Item]

        public init(version: String, items: [Item]) {
            self.version = version
            self.items = items
        }
    }

    public struct Item {
        public let russian: String
        public let english: String

        public init(russian: String, english: String) {
            self.russian = russian
            self.english = english
        }

        public var text: String { L10n.language == "ru" ? russian : english }
    }

    /// Newest first.
    public static let entries: [Entry] = [
        Entry(version: "0.1.0", items: [
            Item(russian: "Первая сборка для macOS. Сочетание ⌃⌘ правит раскладку только что набранного: первое нажатие — последнее слово, второе — всю фразу.",
                 english: "The first macOS build. ⌃⌘ fixes the layout of what you have just typed: the first press takes the last word, the second takes the whole phrase."),
            Item(russian: "⌥⌘ меняет регистр по той же модели области.",
                 english: "⌥⌘ switches the case by the same scope model."),
            Item(russian: "Если текст выделен, сочетание преобразует всё выделение — границу вы уже задали сами.",
                 english: "If text is selected, the shortcut converts the whole selection — you have already set the boundary yourself."),
            Item(russian: "Настоящие слова не ломаются: «password» остаётся «password», а не превращается в «зфыыцщкв».",
                 english: "Real words are not broken: \"password\" stays \"password\" instead of turning into \"зфыыцщкв\"."),
            Item(russian: "⌃⌥⌘ переводит выделенное на месте, целиком на устройстве (нужна macOS 15).",
                 english: "⌃⌥⌘ translates the selection in place, entirely on the device (macOS 15 required)."),
            Item(russian: "⌃⇧⌘ — голосовой ввод: зажали, сказали, отпустили.",
                 english: "⌃⇧⌘ is dictation: hold, speak, release."),
            Item(russian: "⌥⇧⌘ открывает замену в выделенном — обычную и по регулярному выражению.",
                 english: "⌥⇧⌘ opens replace in the selection — plain and by regular expression."),
            Item(russian: "⌃⇧Space показывает список сниппетов, когда сокращение забылось.",
                 english: "⌃⇧Space shows the snippet list for when the abbreviation is forgotten.")
        ])
    ]

    /// The entry for a version, or nil — which is what the test fails on.
    public static func entry(for version: String) -> Entry? {
        entries.first { $0.version == version }
    }

    /// Everything newer than the version last seen, newest first. Empty on a
    /// fresh install: the first-run wizard does that job.
    public static func since(_ lastSeenVersion: String) -> [Entry] {
        if lastSeenVersion.isEmpty { return [] }
        return entries.filter { compare($0.version, lastSeenVersion) > 0 }
    }

    /// Compares two dotted versions numerically: "0.10.0" is newer than "0.9.0",
    /// which a string comparison gets backwards.
    public static func compare(_ left: String, _ right: String) -> Int {
        let a = left.split(separator: ".").map { Int($0) ?? 0 }
        let b = right.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(a.count, b.count) {
            let x = index < a.count ? a[index] : 0
            let y = index < b.count ? b[index] : 0
            if x != y { return x < y ? -1 : 1 }
        }
        return 0
    }
}
