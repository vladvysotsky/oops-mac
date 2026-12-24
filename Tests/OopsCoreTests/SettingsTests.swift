import XCTest
@testable import OopsCore

final class SettingsTests: XCTestCase {

    private var directory: URL!

    override func setUp() {
        super.setUp()
        directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("oops-settings-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
        super.tearDown()
    }

    private var file: URL { directory.appendingPathComponent("settings.json") }

    func testSavedSettingsComeBack() {
        var settings = AppSettings()
        settings.enabled = false
        settings.language = "en"
        settings.snippets = [Snippet(trigger: "!ee", text: "mail")]
        settings.layoutHotkey = Hotkey(control: true, shift: true, key: Int(KeyCode.space))
        XCTAssertNil(settings.save(to: file))

        let loaded = AppSettings.load(from: file)
        XCTAssertNil(loaded.error)
        XCTAssertFalse(loaded.settings.enabled)
        XCTAssertEqual(loaded.settings.language, "en")
        XCTAssertEqual(loaded.settings.snippets.first?.text, "mail")
        XCTAssertTrue(loaded.settings.layoutHotkey.sameCombo(
            Hotkey(control: true, shift: true, key: Int(KeyCode.space))))
    }

    func testFieldsThisBuildDoesNotKnowAreWrittenBack() {
        // Settings must survive versions that do not know them. One launch of an
        // older build used to drop whatever it did not recognise — that is how
        // snippets made in one version vanished.
        let json = """
        {"enabled":true,"somethingFromTheFuture":{"a":[1,2,3]},"anotherOne":"kept"}
        """
        try! json.write(to: file, atomically: true, encoding: .utf8)

        let loaded = AppSettings.load(from: file).settings
        XCTAssertNil(loaded.save(to: file))

        let text = try! String(contentsOf: file, encoding: .utf8)
        XCTAssertTrue(text.contains("somethingFromTheFuture"), text)
        XCTAssertTrue(text.contains("anotherOne"), text)
    }

    func testAnUnreadableFileIsKeptAsideRatherThanOverwritten() {
        // Under the defaults the next save would erase it, and with it whatever
        // the person had configured.
        try! "this is not json at all".write(to: file, atomically: true, encoding: .utf8)

        let loaded = AppSettings.load(from: file)
        XCTAssertEqual(loaded.error, "settings.err.unreadable")

        let rescued = try! FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasPrefix("settings.unreadable-") }
        XCTAssertEqual(rescued.count, 1, "the damaged file has to be kept")
    }

    func testABackupIsUsedWhenTheFileItselfIsBroken() {
        var good = AppSettings()
        good.language = "en"
        XCTAssertNil(good.save(to: file))
        // The save keeps the previous version as .bak on the next write.
        var newer = good
        newer.language = "ru"
        XCTAssertNil(newer.save(to: file))
        try! "broken".write(to: file, atomically: true, encoding: .utf8)

        let loaded = AppSettings.load(from: file)
        XCTAssertEqual(loaded.error, "settings.err.recovered")
        XCTAssertEqual(loaded.settings.language, "en")
    }

    func testMissingFileIsNotAnError() {
        let loaded = AppSettings.load(from: file)
        XCTAssertNil(loaded.error)
        XCTAssertTrue(loaded.settings.enabled)
    }

    func testSanitizeRepairsShortcutsThatCannotFire() {
        var settings = AppSettings()
        settings.layoutHotkey = Hotkey()                       // nothing at all
        settings.caseHotkey = Hotkey(command: true)            // one modifier alone
        settings.translateHotkey = Hotkey(control: true, key: Int(KeyCode.space))  // ⌃Space
        settings.sanitize()

        XCTAssertTrue(settings.layoutHotkey.sameCombo(Hotkey.layoutDefault))
        XCTAssertTrue(settings.caseHotkey.sameCombo(Hotkey.caseDefault))
        XCTAssertTrue(settings.translateHotkey.sameCombo(Hotkey.translateDefault))
    }

    func testSanitizePullsApartTwoShortcutsOnTheSameChord() {
        // Two actions on one combination means the second one stays silent
        // without a single sign of why.
        var settings = AppSettings()
        settings.caseHotkey = Hotkey.layoutDefault
        settings.sanitize()
        XCTAssertFalse(settings.layoutHotkey.sameCombo(settings.caseHotkey))

        var all = AppSettings()
        all.translateHotkey = Hotkey.layoutDefault
        all.voiceHotkey = Hotkey.layoutDefault
        all.replaceHotkey = Hotkey.layoutDefault
        all.snippetsHotkey = Hotkey.layoutDefault
        all.sanitize()
        let combos = [all.layoutHotkey, all.caseHotkey, all.translateHotkey,
                      all.voiceHotkey, all.replaceHotkey, all.snippetsHotkey]
        for (index, hotkey) in combos.enumerated() {
            for other in combos[(index + 1)...] {
                XCTAssertFalse(hotkey.sameCombo(other), "\(hotkey.display) clashes with \(other.display)")
            }
        }
    }

    func testSanitizeClampsRanges() {
        var settings = AppSettings()
        settings.bufferIdleTimeoutSeconds = 0
        settings.expandWindowSeconds = 0
        settings.voiceMaxSeconds = 9999
        settings.language = "klingon"
        settings.theme = "neon"
        settings.layoutFirst = "same"
        settings.layoutSecond = "same"
        settings.sanitize()

        XCTAssertEqual(settings.bufferIdleTimeoutSeconds, 30)
        XCTAssertEqual(settings.expandWindowSeconds, 2)
        XCTAssertEqual(settings.voiceMaxSeconds, 120)
        XCTAssertEqual(settings.language, "auto")
        XCTAssertEqual(settings.theme, "auto")
        XCTAssertEqual(settings.layoutFirst, "")
        XCTAssertEqual(settings.layoutSecond, "")
    }

    func testThereIsNoAutostartFieldToWipeTheSystemEntry() {
        // The system is the single source of truth for launching at login. A
        // copy of the flag in a settings file once wiped the entry the installer
        // had made.
        var settings = AppSettings()
        settings.enabled = true
        let data = try! JSONEncoder().encode(settings)
        let text = String(data: data, encoding: .utf8) ?? ""
        XCTAssertFalse(text.lowercased().contains("autostart"), text)
        XCTAssertFalse(text.lowercased().contains("launchatlogin"), text)
    }
}

final class HotkeyTests: XCTestCase {

    func testModifierOnlyChordFiresOnTheModifierThatCompletedIt() {
        let hotkey = Hotkey.layoutDefault      // ⌃⌘
        XCTAssertTrue(hotkey.matches(keyCode: KeyCode.command, control: true, option: false,
                                     shift: false, command: true))
        XCTAssertTrue(hotkey.matches(keyCode: KeyCode.rightControl, control: true, option: false,
                                     shift: false, command: true))
        // A letter pressed while the chord is held is not the chord.
        XCTAssertFalse(hotkey.matches(keyCode: 0, control: true, option: false,
                                      shift: false, command: true))
        // An extra modifier makes it a different chord.
        XCTAssertFalse(hotkey.matches(keyCode: KeyCode.command, control: true, option: true,
                                      shift: false, command: true))
    }

    func testKeyChordNeedsExactlyThatKey() {
        let hotkey = Hotkey.snippetsDefault    // ⌃⇧Space
        XCTAssertTrue(hotkey.matches(keyCode: KeyCode.space, control: true, option: false,
                                     shift: true, command: false))
        XCTAssertFalse(hotkey.matches(keyCode: KeyCode.tab, control: true, option: false,
                                      shift: true, command: false))
    }

    func testTheDefaultsDoNotClash() {
        let all = [Hotkey.layoutDefault, Hotkey.caseDefault, Hotkey.translateDefault,
                   Hotkey.voiceDefault, Hotkey.replaceDefault, Hotkey.snippetsDefault]
        for (index, hotkey) in all.enumerated() {
            XCTAssertTrue(hotkey.isAssignable, hotkey.display)
            for other in all[(index + 1)...] {
                XCTAssertFalse(hotkey.sameCombo(other), "\(hotkey.display) clashes with \(other.display)")
            }
        }
    }

    func testCombinationsTheSystemKeepsForItselfAreRefused() {
        // The macOS equivalent of the Windows "Alt+Shift must not be assigned":
        // these never reach the program, and a shortcut that never arrives is
        // indistinguishable from a broken program.
        XCTAssertEqual(Hotkey(control: true, key: Int(KeyCode.space)).refusalKey,
                       "hotkey.err.inputSourceSwitch")
        XCTAssertEqual(Hotkey(command: true, key: Int(KeyCode.space)).refusalKey,
                       "hotkey.err.inputSourceSwitch")
        XCTAssertEqual(Hotkey(control: true, option: true, key: Int(KeyCode.space)).refusalKey,
                       "hotkey.err.inputSourceSwitch")
        XCTAssertEqual(Hotkey(command: true, key: Int(KeyCode.tab)).refusalKey,
                       "hotkey.err.systemShortcut")
        XCTAssertEqual(Hotkey().refusalKey, "hotkey.err.empty")
        XCTAssertEqual(Hotkey(command: true).refusalKey, "hotkey.err.oneModifier")
        // ⌃⇧Space is free, and that is why the snippet list uses it.
        XCTAssertNil(Hotkey(control: true, shift: true, key: Int(KeyCode.space)).refusalKey)
    }

    func testDisplayFollowsTheMacOrder() {
        XCTAssertEqual(Hotkey(control: true, command: true).display, "⌃⌘")
        XCTAssertEqual(Hotkey(control: true, option: true, shift: true, command: true).display, "⌃⌥⇧⌘")
        XCTAssertEqual(Hotkey(control: true, shift: true, key: Int(KeyCode.space)).display, "⌃⇧Space")
    }
}

final class KeyClassifierTests: XCTestCase {

    func testBareModifiersDoNotClearTheRibbon() {
        // Modifier-only hotkeys fire on exactly those presses.
        for key in [KeyCode.command, KeyCode.control, KeyCode.option, KeyCode.shift] {
            XCTAssertEqual(KeyClassifier.effect(keyCode: key, characters: nil,
                                                command: false, control: false, option: false),
                           .ignore)
        }
    }

    func testCommandChordsClearTheRibbon() {
        // ⌘A especially: without a reset the ribbon stays non-empty, the scope
        // path is taken, and the very first Backspace eats the whole selection.
        XCTAssertEqual(KeyClassifier.effect(keyCode: 0, characters: "a",
                                            command: true, control: false, option: false),
                       .reset)
        XCTAssertEqual(KeyClassifier.effect(keyCode: 0, characters: "a",
                                            command: false, control: true, option: false),
                       .reset)
    }

    func testOptionChordsStillTypeCharacters() {
        // On a Mac ⌥ is how half of the punctuation and every accented letter is
        // typed, so an ⌥ chord produces an ordinary character.
        XCTAssertEqual(KeyClassifier.effect(keyCode: 0, characters: "å",
                                            command: false, control: false, option: true),
                       .character)
    }

    func testNavigationAndEditingKeysClearTheRibbon() {
        for key in [KeyCode.returnKey, KeyCode.tab, KeyCode.escape, KeyCode.leftArrow,
                    KeyCode.rightArrow, KeyCode.upArrow, KeyCode.downArrow,
                    KeyCode.forwardDelete, KeyCode.home, KeyCode.end] {
            XCTAssertEqual(KeyClassifier.effect(keyCode: key, characters: nil,
                                                command: false, control: false, option: false),
                           .reset, "key \(key)")
        }
    }

    func testBackspaceTakesOneCharacterOffTheRibbon() {
        XCTAssertEqual(KeyClassifier.effect(keyCode: KeyCode.backspace, characters: nil,
                                            command: false, control: false, option: false),
                       .backspace)
        // ⌘⌫ and ⌥⌫ delete a line or a word — more than the ribbon can follow.
        XCTAssertEqual(KeyClassifier.effect(keyCode: KeyCode.backspace, characters: nil,
                                            command: true, control: false, option: false),
                       .reset)
        XCTAssertEqual(KeyClassifier.effect(keyCode: KeyCode.backspace, characters: nil,
                                            command: false, control: false, option: true),
                       .reset)
    }
}

final class ModelCatalogTests: XCTestCase {

    func testOnlyHTTPSFromTheClosedListIsTrusted() {
        XCTAssertTrue(ModelCatalog.isTrusted("https://huggingface.co/x/y.bin"))
        XCTAssertTrue(ModelCatalog.isTrusted("https://cdn-lfs.huggingface.co/x"))
        // A subdomain of a trusted host is trusted; a host that merely ends in
        // the same letters is not.
        XCTAssertFalse(ModelCatalog.isTrusted("https://huggingface.co.evil.test/x"))
        XCTAssertFalse(ModelCatalog.isTrusted("http://huggingface.co/x"))
        XCTAssertFalse(ModelCatalog.isTrusted("https://example.com/x"))
        XCTAssertFalse(ModelCatalog.isTrusted("file:///etc/passwd"))
        XCTAssertFalse(ModelCatalog.isTrusted("not a url at all"))
    }

    func testAFileWithNoMeasuredChecksumIsNotFetched() {
        // A checksum cannot be invented or taken from the same answer as the
        // file. Until it is measured, the download refuses rather than
        // installing something it cannot verify.
        XCTAssertFalse(ModelCatalog.isVerifiable(ModelCatalog.voice),
                       "the checksum is still empty — measure it before shipping")

        let measured = ModelPackage(id: "x", displayName: "x", files: [
            ModelFile(name: "a.bin",
                      url: "https://huggingface.co/a.bin",
                      sha256: String(repeating: "a", count: 64),
                      size: 10)
        ])
        XCTAssertTrue(ModelCatalog.isVerifiable(measured))
    }
}
