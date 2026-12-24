import XCTest
@testable import OopsCore

final class L10nTests: XCTestCase {

    func testBothLanguagesHoldTheSameKeys() {
        // A forgotten translation is caught here rather than on screen.
        let russianOnly = L10n.keysRussian.subtracting(L10n.keysEnglish).sorted()
        let englishOnly = L10n.keysEnglish.subtracting(L10n.keysRussian).sorted()
        XCTAssertTrue(russianOnly.isEmpty, "missing in English: \(russianOnly)")
        XCTAssertTrue(englishOnly.isEmpty, "missing in Russian: \(englishOnly)")
    }

    func testPlaceholdersMatchBetweenLanguages() {
        // "{0}" missing on one side means a number or a name that never appears.
        for key in L10n.keysRussian.sorted() {
            let russian = L10n.text(key, in: "ru") ?? ""
            let english = L10n.text(key, in: "en") ?? ""
            for index in 0..<4 {
                let placeholder = "{\(index)}"
                XCTAssertEqual(russian.contains(placeholder), english.contains(placeholder),
                               "\(placeholder) in \(key)")
            }
        }
    }

    func testNoStringIsEmpty() {
        for key in L10n.keysRussian.sorted() {
            XCTAssertFalse((L10n.text(key, in: "ru") ?? "").isEmpty, key)
            XCTAssertFalse((L10n.text(key, in: "en") ?? "").isEmpty, key)
        }
    }

    func testAutoFollowsTheSystemLanguage() {
        L10n.configure(language: "auto", systemLanguage: "ru-RU")
        XCTAssertEqual(L10n.language, "ru")
        L10n.configure(language: "auto", systemLanguage: "en-GB")
        XCTAssertEqual(L10n.language, "en")
        L10n.configure(language: "ru", systemLanguage: "en-GB")
        XCTAssertEqual(L10n.language, "ru")
        L10n.configure(language: "nonsense", systemLanguage: "de-DE")
        XCTAssertEqual(L10n.language, "en")
    }

    func testAnUnknownKeyComesBackAsItself() {
        // Visible on screen, but it does not bring the window down.
        XCTAssertEqual(L10n.t("no.such.key.at.all"), "no.such.key.at.all")
    }

    func testArgumentsAreSubstituted() {
        L10n.configure(language: "en", systemLanguage: "en")
        XCTAssertEqual(L10n.t("replace.count", 3), "Matches: 3")
        XCTAssertEqual(L10n.t("selection.tooLong", 5000, 2000),
                       "The selection is too large: 5000 characters against a limit of 2000. The shortcut fixes a phrase, not a document.")
    }

    func testEveryKeyTheProgramUsesIsThere() {
        // The keys that come out of the core rather than out of the interface:
        // a refusal nobody has a string for reads as a key on screen.
        let keysFromTheCore = [
            "hotkey.err.empty", "hotkey.err.oneModifier", "hotkey.err.inputSourceSwitch",
            "hotkey.err.systemShortcut", "selection.tooLong", "selection.empty",
            "selection.readFailed", "settings.err.recovered", "settings.err.unreadable",
            "replace.err.timeout", "voice.err.noModel", "voice.err.noEngine"
        ]
        for key in keysFromTheCore {
            XCTAssertNotNil(L10n.text(key, in: "ru"), key)
            XCTAssertNotNil(L10n.text(key, in: "en"), key)
        }
        for block in TextReplacer.blocks {
            XCTAssertNotNil(L10n.text(block.titleKey, in: "ru"), block.titleKey)
        }
        for recipe in TextReplacer.recipes {
            XCTAssertNotNil(L10n.text(recipe.titleKey, in: "ru"), recipe.titleKey)
        }
    }
}

final class ChangelogTests: XCTestCase {

    func testTheCurrentVersionHasAnEntry() {
        // Every release gets a section, fixes included. A patch released without
        // one did not even appear in the version list, and nobody learned that
        // the thing they had complained about was fixed.
        XCTAssertNotNil(Changelog.entry(for: AppInfo.version),
                        "version \(AppInfo.version) has no entry in the changelog")
    }

    func testEveryItemIsWrittenInBothLanguages() {
        for entry in Changelog.entries {
            XCTAssertFalse(entry.items.isEmpty, entry.version)
            for item in entry.items {
                XCTAssertFalse(item.russian.isEmpty, entry.version)
                XCTAssertFalse(item.english.isEmpty, entry.version)
            }
        }
    }

    func testVersionsAreComparedNumerically() {
        // A string comparison gets "0.10.0" against "0.9.0" backwards.
        XCTAssertEqual(Changelog.compare("0.10.0", "0.9.0"), 1)
        XCTAssertEqual(Changelog.compare("1.0.0", "1.0.0"), 0)
        XCTAssertEqual(Changelog.compare("1.0", "1.0.1"), -1)
    }

    func testAFreshInstallShowsNoWhatsNewWindow() {
        // The first-run wizard does that job.
        XCTAssertTrue(Changelog.since("").isEmpty)
        XCTAssertFalse(Changelog.since("0.0.1").isEmpty)
    }
}

final class VoiceTextTests: XCTestCase {

    func testEngineMarkersAreStripped() {
        // On silence Whisper returns "[BLANK_AUDIO]", and it used to go straight
        // into the input field instead of the phrase.
        XCTAssertEqual(VoiceText.clean(" [BLANK_AUDIO] "), "")
        XCTAssertEqual(VoiceText.clean("привет [MUSIC] мир"), "привет мир")
        XCTAssertEqual(VoiceText.clean("  двойные   пробелы "), "двойные пробелы")
    }

    func testARoundBracketIsOnlyDroppedWhenItIsTheWholeTranscript() {
        // "(laughs)" is a marker, but "(two)" may well have been said.
        XCTAssertEqual(VoiceText.clean("(смех)"), "")
        XCTAssertEqual(VoiceText.clean("скажи (два) раза"), "скажи (два) раза")
    }

    func testStreamingRetypesOnlyTheDivergingTail() {
        // Whisper re-parses the whole chunk every time and may change its mind
        // about what was already said, so what has been typed is compared with
        // the new text by common prefix.
        XCTAssertEqual(VoiceText.diff(typed: "привет ми", new: "привет мир").erase, 0)
        XCTAssertEqual(VoiceText.diff(typed: "привет ми", new: "привет мир").type, "р")

        let changed = VoiceText.diff(typed: "привет мир", new: "привет мирный")
        XCTAssertEqual(changed.erase, 0)
        XCTAssertEqual(changed.type, "ный")

        let rethought = VoiceText.diff(typed: "привет мир", new: "привет пир")
        XCTAssertEqual(rethought.erase, 3)
        XCTAssertEqual(rethought.type, "пир")

        XCTAssertEqual(VoiceText.diff(typed: "same", new: "same").erase, 0)
        XCTAssertEqual(VoiceText.diff(typed: "same", new: "same").type, "")
    }

    func testTheDiffIsCountedInGraphemeClusters() {
        // One Backspace removes one grapheme cluster.
        let diff = VoiceText.diff(typed: "привет 👨‍👩‍👧", new: "привет")
        XCTAssertEqual(diff.erase, 2)        // the space and the family, one cluster each
        XCTAssertEqual(diff.type, "")
    }
}
