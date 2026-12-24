import XCTest
@testable import OopsCore

final class SnippetsTests: XCTestCase {

    private let pair = LayoutPair.builtIn

    func testTriggerIsMatchedByKeysRegardlessOfLayoutAndCase() {
        let matcher = SnippetMatcher(snippets: [Snippet(trigger: "!ee", text: "mail")], pair: pair)
        XCTAssertEqual(matcher.match("!ee"), "mail")
        XCTAssertEqual(matcher.match("!уу"), "mail")
        XCTAssertEqual(matcher.match("!EE"), "mail")
        XCTAssertEqual(matcher.match("!УУ"), "mail")
        XCTAssertNil(matcher.match("!ff"))
    }

    func testATriggerWithWhitespaceIsRefused() {
        // Expansion fires on Space, so a two-word abbreviation could never be typed.
        XCTAssertFalse(SnippetMatcher.isValidTrigger("two words"))
        XCTAssertFalse(SnippetMatcher.isValidTrigger(""))
        XCTAssertFalse(SnippetMatcher.isValidTrigger(nil))
        XCTAssertTrue(SnippetMatcher.isValidTrigger("!ee"))
    }

    func testTwoSnippetsOnTheSameKeysKeepTheFirst() {
        // The editor does not allow it, but the file could be written by hand.
        let matcher = SnippetMatcher(snippets: [
            Snippet(trigger: "!ee", text: "first"),
            Snippet(trigger: "!уу", text: "second")
        ], pair: pair)
        XCTAssertEqual(matcher.match("!ee"), "first")
    }

    func testAnEmptyTextIsNotASnippet() {
        let matcher = SnippetMatcher(snippets: [Snippet(trigger: "!ee", text: "")], pair: pair)
        XCTAssertTrue(matcher.isEmpty)
    }

    func testLastWordIsWhatWasTypedAfterTheLastSpace() {
        XCTAssertEqual(SnippetMatcher.lastWord("hello !ee"), "!ee")
        XCTAssertEqual(SnippetMatcher.lastWord("!ee"), "!ee")
        // The ribbon ends in a space: the word is finished, there is nothing to expand.
        XCTAssertEqual(SnippetMatcher.lastWord("hello "), "")
        XCTAssertEqual(SnippetMatcher.lastWord(""), "")
    }

    func testPickerSearchFindsByTextAndByKeys() {
        let snippet = Snippet(trigger: "!ee", text: "name@example.com")
        XCTAssertTrue(SnippetMatcher.fits(snippet, query: "", pair: pair))
        XCTAssertTrue(SnippetMatcher.fits(snippet, query: "EXAMPLE", pair: pair))
        XCTAssertTrue(SnippetMatcher.fits(snippet, query: "!ee", pair: pair))
        // Searching in the wrong layout still finds it — same keys.
        XCTAssertTrue(SnippetMatcher.fits(snippet, query: "!уу", pair: pair))
        XCTAssertFalse(SnippetMatcher.fits(snippet, query: "zzz", pair: pair))
    }
}
