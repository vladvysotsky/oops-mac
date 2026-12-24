import XCTest
@testable import OopsCore

/// A text field made of a string. Everything the platform layer does with
/// `CGEvent` and the Accessibility API happens here in memory, which is the only
/// way the decisions in `Engine` can be checked without a Mac.
final class FakeSurface: TextSurface {
    var screen = ""
    var selection: String?
    var selectionReadable = true
    var switchedTo: KeyboardLayout?
    var notices: [(key: String, arguments: [String])] = []
    /// Stop the next erase or type halfway — the window changed, Esc was pressed.
    var interrupt = false

    func selectedText() -> String? {
        selectionReadable ? (selection ?? "") : nil
    }

    func replaceSelection(with text: String) -> Bool {
        selection = text
        screen = text
        return true
    }

    func erase(_ count: Int) -> Bool {
        if interrupt { return false }
        screen = String(screen.dropLast(count))
        return true
    }

    func type(_ text: String) -> Bool {
        if interrupt { return false }
        screen += text
        return true
    }

    func switchInputSource(to layout: KeyboardLayout) {
        switchedTo = layout
    }

    func notify(_ key: String, _ arguments: [String]) {
        notices.append((key, arguments))
    }
}

final class EngineTests: XCTestCase {

    private var surface = FakeSurface()
    private var engine: Engine!

    override func setUp() {
        super.setUp()
        surface = FakeSurface()
        engine = Engine(surface: surface)
        var settings = AppSettings()
        settings.snippets = [Snippet(trigger: "!ee", text: "name@example.com")]
        engine.apply(settings: settings, pair: LayoutPair.builtIn)
    }

    override func tearDown() {
        LayoutConverter.pair = LayoutPair.builtIn
        LayoutConverter.smartWordSelection = true
        super.tearDown()
    }

    private func type(_ text: String) {
        for character in text { engine.buffer.append(character) }
        surface.screen += text
    }

    func testTypedTextTakesTheScopePathAndRewritesTheScreen() {
        type("ghbdtn rfr ltkf")
        let outcome = engine.fixLayout()

        XCTAssertEqual(outcome, .edited(erased: 4, typed: "дела"))
        XCTAssertEqual(surface.screen, "ghbdtn rfr дела")
        XCTAssertEqual(engine.buffer.snapshot, "ghbdtn rfr дела")
        XCTAssertEqual(surface.switchedTo?.language, "ru")
    }

    func testSelectionIsUsedOnlyWhenTheRibbonIsEmpty() {
        // Text can only be selected with the mouse or Shift+arrows, and both
        // clear the ribbon — so "there is a selection" implies "the ribbon is
        // empty". With a ribbon the selection must not even be read.
        type("vfvf")
        surface.selection = "ghbdtn"
        let outcome = engine.fixLayout()

        XCTAssertEqual(outcome, .edited(erased: 4, typed: "мама"))
        XCTAssertEqual(surface.selection, "ghbdtn")
    }

    func testSelectionIsConvertedLiterallyBecauseThereIsNoSecondPress() {
        // In typed text "password" is protected by the language model. Inside a
        // selection it is not: a refusal there cannot be undone, and the price
        // is accepted.
        surface.selection = "f lkz xtuj password ye;ty"
        let outcome = engine.fixLayout()

        XCTAssertEqual(outcome, .replacedSelection("а для чего зфыыцщкв нужен"))
        XCTAssertEqual(engine.buffer.snapshot, "")
    }

    func testAnOversizedSelectionIsRefusedOutLoud() {
        // Reported: ⌘A on a read-only page, then the hotkey, and thousands of
        // characters typing themselves one by one with no way to stop it.
        surface.selection = String(repeating: "f", count: Engine.maxSelectionLength + 1)
        let outcome = engine.fixLayout()

        XCTAssertEqual(outcome, .refused("selection.tooLong"))
        XCTAssertEqual(surface.notices.first?.key, "selection.tooLong")
        XCTAssertEqual(surface.screen, "")
    }

    func testAnUnreadableSelectionIsSaidOutLoudRatherThanSwallowed() {
        surface.selectionReadable = false
        XCTAssertEqual(engine.fixLayout(), .refused("selection.readFailed"))
    }

    func testNothingTypedAndNothingSelectedIsRefusedWithAReason() {
        surface.selection = ""
        XCTAssertEqual(engine.fixLayout(), .refused("selection.empty"))
    }

    func testCaseHotkeyFollowsTheSameTwoPaths() {
        type("привет мир")
        XCTAssertEqual(engine.switchCase(), .edited(erased: 3, typed: "МИР"))

        engine.resetAll()
        surface.selection = "Привет Мир"
        XCTAssertEqual(engine.switchCase(), .replacedSelection("привет мир"))
    }

    func testAnInterruptedEraseDoesNotTypeOnTopOfTheRemainder() {
        // A caller that chains erase-then-type must check the first result:
        // after an interrupted erase, typing would land on top of what is left.
        type("ghbdtn rfr ltkf")
        surface.interrupt = true
        let outcome = engine.fixLayout()

        XCTAssertEqual(outcome, .nothing)
        XCTAssertEqual(surface.screen, "ghbdtn rfr ltkf")
        XCTAssertEqual(engine.buffer.snapshot, "")
    }

    func testSnippetExpandsOnSpaceByKeysNotByLetters() {
        type("!ee")
        let expansion = engine.snippetOnSpace()
        XCTAssertEqual(expansion?.erase, 3)
        XCTAssertEqual(expansion?.text, "name@example.com ")

        engine.resetAll()
        // The same keys in the Russian layout — "!уу" is the same snippet, and
        // it has to work exactly when the layout is wrong.
        type("!уу")
        XCTAssertEqual(engine.snippetOnSpace()?.text, "name@example.com ")
    }

    func testSnippetDoesNotFireOnAnotherWord() {
        type("hello")
        XCTAssertNil(engine.snippetOnSpace())
    }

    func testExpandingASnippetRewritesTheScreenAndClearsTheRibbon() {
        type("!ee")
        guard let expansion = engine.snippetOnSpace() else { return XCTFail("no expansion") }
        engine.expand(snippet: expansion)

        XCTAssertEqual(surface.screen, "name@example.com ")
        XCTAssertEqual(engine.buffer.snapshot, "")
    }
}
