import XCTest
@testable import OopsCore

final class KeyboardLayoutsTests: XCTestCase {

    private func layout(_ id: String, _ language: String,
                        _ keys: [(UInt16, Character)] = []) -> KeyboardLayout {
        KeyboardLayout(id: id, language: language, displayName: id,
                       keys: keys.map { (KeyStroke(keyCode: $0.0, shift: false), $0.1) })
    }

    // Small nominal layouts: a "key" is just a number. The Ukrainian one is
    // deliberate — there is no language model for it, and the converter has to
    // work without one.
    private lazy var en = layout("en", "en",
        [(1, "g"), (2, "h"), (3, "b"), (4, "d"), (5, "s"), (6, "n")])
    private lazy var uk = layout("uk", "uk",
        [(1, "п"), (2, "р"), (3, "и"), (4, "в"), (5, "і"), (6, "т")])

    override func tearDown() {
        LayoutConverter.pair = LayoutPair.builtIn
        super.tearDown()
    }

    func testBuiltInPairConvertsExactlyLikeTheHardCodedTable() {
        // The built-in pair is assembled from the same table as
        // toRussian/toEnglish. Were they to drift apart, every converter test
        // would be checking something other than what runs.
        let pair = LayoutPair.builtIn
        for entry in LayoutConverter.pairsLower + LayoutConverter.pairsUpper {
            let en = String(entry.en)
            let ru = String(entry.ru)
            XCTAssertEqual(LayoutConverter.toRussian(en), pair.first.convert(en, to: pair.second), en)
            XCTAssertEqual(LayoutConverter.toEnglish(ru), pair.second.convert(ru, to: pair.first), ru)
        }
    }

    func testConversionKeepsLengthAndLeavesUnknownCharactersAlone() {
        // The whole erase arithmetic rests on the length being preserved.
        let text = "ghbdsn 42 ы!"
        let converted = en.convert(text, to: uk)
        XCTAssertEqual(converted.count, text.count)
        XCTAssertEqual(converted, "привіт 42 ы!")
    }

    func testAnyPairWorksEvenWithoutALanguageModel() {
        // There is no Ukrainian model — nothing to judge "is this a real word"
        // by — so the converter converts, as it converted everything before the
        // model existed. Falling silent here would mean the shortcut does not
        // work at all on such a pair.
        LayoutConverter.pair = LayoutPair(first: en, second: uk)

        let toUk = LayoutConverter.convert("ghbdsn")
        XCTAssertEqual(toUk.result, "привіт")
        XCTAssertTrue(toUk.target === uk)

        let back = LayoutConverter.convert("привіт")
        XCTAssertEqual(back.result, "ghbdsn")
        XCTAssertTrue(back.target === en)

        let digits = LayoutConverter.convert("2024 !!!")
        XCTAssertEqual(digits.result, "2024 !!!")
        XCTAssertNil(digits.target)
    }

    func testDefaultPairIsEnglishAndRussianWhenBothAreInstalled() {
        let sysUk = layout("com.apple.keylayout.Ukrainian", "uk")
        let sysEn = layout("com.apple.keylayout.US", "en")
        let sysRu = layout("com.apple.keylayout.Russian", "ru")

        let pair = LayoutPair.choose(installed: [sysUk, sysEn, sysRu], firstId: "", secondId: "")
        XCTAssertTrue(pair?.first === sysEn)
        XCTAssertTrue(pair?.second === sysRu)
    }

    func testChosenPairWinsOverTheDefault() {
        let sysUk = layout("com.apple.keylayout.Ukrainian", "uk")
        let sysEn = layout("com.apple.keylayout.US", "en")
        let sysRu = layout("com.apple.keylayout.Russian", "ru")

        let pair = LayoutPair.choose(installed: [sysUk, sysEn, sysRu],
                                     firstId: sysUk.id, secondId: sysEn.id)
        XCTAssertTrue(pair?.first === sysUk)
        XCTAssertTrue(pair?.second === sysEn)
    }

    func testBrokenChoiceFallsBackToTheDefault() {
        let sysUk = layout("com.apple.keylayout.Ukrainian", "uk")
        let sysEn = layout("com.apple.keylayout.US", "en")
        let sysRu = layout("com.apple.keylayout.Russian", "ru")
        let installed = [sysUk, sysEn, sysRu]

        // A layout removed from the system after it had been chosen, and the
        // same layout picked twice — nothing to convert between.
        let cases: [(String, String)] = [
            ("com.apple.keylayout.German", "com.apple.keylayout.US"),
            ("com.apple.keylayout.US", "com.apple.keylayout.US")
        ]
        for (first, second) in cases {
            let pair = LayoutPair.choose(installed: installed, firstId: first, secondId: second)
            XCTAssertTrue(pair?.first === sysEn, "\(first)/\(second)")
            XCTAssertTrue(pair?.second === sysRu, "\(first)/\(second)")
        }
    }

    func testWithoutEnglishOrRussianTheFirstTwoAreTaken() {
        let de = layout("com.apple.keylayout.German", "de")
        let fr = layout("com.apple.keylayout.French", "fr")
        let pair = LayoutPair.choose(installed: [de, fr], firstId: nil, secondId: nil)
        XCTAssertTrue(pair?.first === de)
        XCTAssertTrue(pair?.second === fr)
    }

    func testOneLayoutIsNoPair() {
        let sysEn = layout("com.apple.keylayout.US", "en")
        XCTAssertNil(LayoutPair.choose(installed: [sysEn], firstId: nil, secondId: nil))
    }
}
