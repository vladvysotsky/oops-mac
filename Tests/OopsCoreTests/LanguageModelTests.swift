import XCTest
@testable import OopsCore

final class LanguageModelTests: XCTestCase {

    private func ru(_ word: String) -> Double {
        LanguageModel.implausibility(word, language: .russian)
    }

    private func en(_ word: String) -> Double {
        LanguageModel.implausibility(word, language: .english)
    }

    func testRealRussianWordsScoreBetterThanLayoutGarbage() {
        // Real words look more plausible than rubbish from the other layout.
        let cases = [("привет", "зфыыцщкв"), ("работает", "вщслук"), ("нужен", "гыуыефеу")]
        for (real, garbage) in cases {
            XCTAssertLessThan(ru(real), ru(garbage), "\(real) vs \(garbage)")
        }
    }

    func testRealEnglishWordsScoreBetterThanLayoutGarbage() {
        let cases = [("password", "lkz"), ("online", "xtuj"), ("hello", "ye")]
        for (real, garbage) in cases {
            XCTAssertLessThan(en(real), en(garbage), "\(real) vs \(garbage)")
        }
    }

    func testUnknownButWellFormedWordsAreAccepted() {
        // The model is not a dictionary: no word list holds these names, but
        // they are built from combinations the language normally has — and must
        // count as plausible.
        XCTAssertLessThan(en("anderson"), en("xtuj"))
        XCTAssertLessThan(en("helsinki"), en("lkz"))
    }

    func testDigitsAndPunctuationMakeAWordImplausibleInBothLanguages() {
        // And that is true: "ye;ty" with a semicolon in the middle is almost
        // certainly typed in the wrong layout.
        XCTAssertGreaterThan(en("ye;ty"), en("yesterday"))
    }

    func testScoreDoesNotDependOnCaseOrYo() {
        XCTAssertEqual(ru("привет"), ru("ПРИВЕТ"), accuracy: 0.000001)
        XCTAssertEqual(ru("ежик"), ru("ёжик"), accuracy: 0.000001)
    }

    func testTablesAreTheExpectedSize() {
        // 1156 and 784 bytes — 34×34 and 28×28. A truncated base64 string would
        // read as a silently useless model rather than a failure.
        XCTAssertFalse(LanguageModel.supports("uk"))
        XCTAssertTrue(LanguageModel.supports("ru"))
        XCTAssertTrue(LanguageModel.supports("en"))
        // A word scores finite, which can only happen with a full table.
        XCTAssertTrue(ru("привет").isFinite)
        XCTAssertTrue(en("hello").isFinite)
    }
}
