import XCTest
@testable import OopsCore

final class TextReplacerTests: XCTestCase {

    func testPlainReplacementTakesTheTextLiterally() {
        // Somebody who searches for "конец." means a full stop, not "any character".
        let result = TextReplacer.apply("конец. конецх", rule: ReplaceRule(find: "конец.", replace: "-"))
        XCTAssertEqual(result.text, "- конецх")
        XCTAssertEqual(result.count, 1)
        XCTAssertNil(result.error)
    }

    func testPlainReplacementDoesNotReadDollarsAsGroups() {
        // Somebody searching for "$5" does not mean the fifth group.
        let result = TextReplacer.apply("price 5", rule: ReplaceRule(find: "5", replace: "$5"))
        XCTAssertEqual(result.text, "price $5")
    }

    func testRegexGroupsAreSubstituted() {
        let result = TextReplacer.apply("\"цитата\"", rule: ReplaceRule(
            find: "\"([^\"]*)\"", replace: "«$1»", regex: true))
        XCTAssertEqual(result.text, "«цитата»")
        XCTAssertEqual(result.count, 1)
    }

    func testCaseSensitivityIsOffByDefault() {
        XCTAssertEqual(TextReplacer.apply("Hello hello", rule: ReplaceRule(find: "hello", replace: "x")).count, 2)
        XCTAssertEqual(TextReplacer.apply("Hello hello",
                                         rule: ReplaceRule(find: "hello", replace: "x", caseSensitive: true)).count, 1)
    }

    func testWordBoundariesGoAroundTheWholeExpression() {
        // "\bcat|dog\b" does not mean what the person has in mind.
        let result = TextReplacer.apply("cat dogs catalog", rule: ReplaceRule(
            find: "cat|dog", replace: "x", regex: true, wholeWord: true))
        XCTAssertEqual(result.text, "x dogs catalog")
    }

    func testABrokenExpressionIsReportedRatherThanThrown() {
        // An unclosed bracket is the normal state of the field while it is typed.
        let result = TextReplacer.apply("text", rule: ReplaceRule(find: "(unclosed", replace: "", regex: true))
        XCTAssertTrue(result.failed)
        XCTAssertEqual(result.text, "text")
        XCTAssertNotNil(TextReplacer.validate(ReplaceRule(find: "(unclosed", replace: "", regex: true)))
        XCTAssertNil(TextReplacer.validate(ReplaceRule(find: "(closed)", replace: "", regex: true)))
    }

    func testAnEmptySearchChangesNothing() {
        let result = TextReplacer.apply("text", rule: ReplaceRule(find: "", replace: "x"))
        XCTAssertEqual(result.text, "text")
        XCTAssertEqual(result.count, 0)
    }

    func testRecipesAreValidExpressions() {
        // A recipe with a broken expression would be a dead button.
        for recipe in TextReplacer.recipes {
            XCTAssertNil(TextReplacer.validate(recipe.rule), recipe.titleKey)
        }
    }

    func testTheReadyMadeRulesDoWhatTheirNamesSay() {
        func apply(_ titleKey: String, to text: String) -> String {
            guard let recipe = TextReplacer.recipes.first(where: { $0.titleKey == titleKey }) else {
                return "no such recipe"
            }
            return TextReplacer.apply(text, rule: recipe.rule).text
        }
        XCTAssertEqual(apply("regex.recipe.doubleSpaces", to: "a   b"), "a b")
        XCTAssertEqual(apply("regex.recipe.trimLines", to: "a   \nb"), "a\nb")
        XCTAssertEqual(apply("regex.recipe.htmlTags", to: "<b>bold</b>"), "bold")
        XCTAssertEqual(apply("regex.recipe.dashes", to: "a - b"), "a — b")
    }

    func testARunawayExpressionIsStoppedRatherThanHangingTheProgram() {
        // `(a+)+$` on a long line backtracks for hours. Without a limit the
        // application would hang as a whole — together with the keyboard tap,
        // that is, with input across the whole system.
        //
        // ICU sometimes gives up on such a pattern by itself, with an error
        // rather than a timeout; either way the text must come back untouched
        // and the call must come back at all.
        let input = String(repeating: "a", count: 40) + "!"
        let started = Date()
        let result = TextReplacer.apply(input, rule: ReplaceRule(
            find: "(a+)+$", replace: "x", regex: true))

        XCTAssertEqual(result.text, input)
        XCTAssertEqual(result.count, 0)
        XCTAssertLessThan(Date().timeIntervalSince(started), 3,
                          "the search has to be given up, not waited out")
    }
}
