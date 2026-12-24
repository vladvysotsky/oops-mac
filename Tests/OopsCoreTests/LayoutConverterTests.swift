import XCTest
@testable import OopsCore

final class LayoutConverterTests: XCTestCase {

    override func tearDown() {
        LayoutConverter.pair = LayoutPair.builtIn
        LayoutConverter.smartWordSelection = true
        super.tearDown()
    }

    func testEnglishToRussian() {
        XCTAssertEqual(LayoutConverter.toRussian("vfvf"), "мама")
        XCTAssertEqual(LayoutConverter.toRussian("Z nt,z k.,k."), "Я тебя люблю")
        XCTAssertEqual(LayoutConverter.toRussian("ghbdtn"), "привет")
        XCTAssertEqual(LayoutConverter.toRussian("vfvfxrf"), "мамачка")
        XCTAssertEqual(LayoutConverter.toRussian(""), "")
    }

    func testRussianToEnglish() {
        XCTAssertEqual(LayoutConverter.toEnglish("мама"), "vfvf")
        XCTAssertEqual(LayoutConverter.toEnglish("Я тебя люблю"), "Z nt,z k.,k.")
        XCTAssertEqual(LayoutConverter.toEnglish("привет"), "ghbdtn")
    }

    func testRoundTripIsStable() {
        let latin = "Hello, World!"
        XCTAssertEqual(LayoutConverter.toEnglish(LayoutConverter.toRussian(latin)), latin)

        let cyrillic = "Привет, мир!"
        XCTAssertEqual(LayoutConverter.toRussian(LayoutConverter.toEnglish(cyrillic)), cyrillic)
    }

    func testDirectionFollowsTheMajorityAlphabet() {
        var converted = LayoutConverter.autoConvert("vfvf")
        XCTAssertEqual(converted.direction, .toRussian)
        XCTAssertEqual(converted.result, "мама")

        // RU→EN on a broken word, not on "мама": turning a real Russian word
        // into "vfvf" is pointless, and the language model no longer does it.
        converted = LayoutConverter.autoConvert("црфе")
        XCTAssertEqual(converted.direction, .toEnglish)
        XCTAssertEqual(converted.result, "what")

        // Digits and punctuation get no vote — nothing to decide, nothing to do.
        converted = LayoutConverter.autoConvert("123 !@#")
        XCTAssertEqual(converted.direction, .unchanged)
        XCTAssertEqual(converted.result, "123 !@#")
    }

    func testDirectionIsChosenPerWord() {
        // The first four words were typed in the EN layout when Russian was
        // meant, the last one the other way round. One direction for the whole
        // piece did not fix such text at all.
        let converted = LayoutConverter.autoConvert("Z djn [jxe gjckfnm уьфшд")

        XCTAssertEqual(converted.result, "Я вот хочу послать email")
        // What goes out is the direction of the last word: the caret is at the
        // end, and the system layout has to match what will be typed next.
        XCTAssertEqual(converted.direction, .toEnglish)
    }

    func testRealForeignWordsSurviveTheConversion() {
        // User complaint: "password" turned into "зфыыцщкв". Both words around
        // it are entirely Latin, as it is itself — counting letters cannot tell
        // them apart, only the language can.
        XCTAssertEqual(LayoutConverter.autoConvert("f lkz xtuj password ye;ty").result,
                       "а для чего password нужен")
    }

    func testShortWordInAMangledPhraseIsConvertedWithItsNeighbours() {
        // "rfr" is three letters, too few pairs to earn the full plausibility
        // margin: the neighbours gain about 2.8, it gains 0.35. On its own it
        // stayed untouched and the result was "привет rfr дела" — exactly the
        // mush the language model was brought in to remove.
        XCTAssertEqual(LayoutConverter.autoConvert("ghbdtn rfr ltkf").result, "привет как дела")
    }

    func testNeighboursDoNotDragARealWordIntoTheConversion() {
        // The other side: support from the neighbours drops the margin but not
        // the threshold. A real word goes negative in any surroundings —
        // "password" −6.0, "tot" −1.3, "get" −0.2 — and no neighbour can pull
        // it in.
        XCTAssertEqual(LayoutConverter.autoConvert("ghbdtn tot ltkf").result, "привет tot дела")
        XCTAssertEqual(LayoutConverter.autoConvert("ghbdtn get ltkf").result, "привет get дела")
    }

    func testLiteralModeConvertsEveryWordBecauseASelectionHasNoSecondPress() {
        // User complaint: "я думаю надо предусмотреть такую inere? потомму".
        // A bigram model sees no difference here — "inere" as English 4.6
        // against "штуку" as Russian 6.7 — and a selection has nothing to fix
        // it with: the next press reads the same selection and decides the same.
        let converted = LayoutConverter.autoConvert(
            "z levf. yflj ghtlecvjnhtnm nfre. inere? gjnjvve", literal: true)

        XCTAssertEqual(converted.result, "я думаю надо предусмотреть такую штуку, потомму")
        XCTAssertEqual(converted.direction, .toRussian)
    }

    func testLiteralModeStillPicksTheDirectionPerWord() {
        // Literal does not mean "all one way": mixed text has to survive a
        // selection whole.
        let converted = LayoutConverter.autoConvert("Z djn [jxe gjckfnm уьфшд", literal: true)
        XCTAssertEqual(converted.result, "Я вот хочу послать email")
        XCTAssertEqual(converted.direction, .toEnglish)
    }

    func testLiteralModeGivesUpTheProtectionOfRealWordsWhichIsAKnownPrice() {
        // The price of literal mode, written down so it is not taken for a
        // regression: inside a selection a real word is converted too. In typed
        // text it is still protected — there is a second press there.
        XCTAssertEqual(LayoutConverter.autoConvert("f lkz xtuj password ye;ty", literal: true).result,
                       "а для чего зфыыцщкв нужен")
        XCTAssertEqual(LayoutConverter.autoConvert("f lkz xtuj password ye;ty").result,
                       "а для чего password нужен")
    }

    func testLoneShortWordIsConvertedWhenThereAreNoBystanders() {
        // The first press takes exactly one word into the scope, and there is
        // nobody in it to protect: the person pointed at precisely that word.
        // Otherwise the hotkey on "rfr" would stay silent — three letters do not
        // earn the full margin.
        let converted = LayoutConverter.autoConvert("rfr")
        XCTAssertEqual(converted.result, "как")
        XCTAssertEqual(converted.direction, .toRussian)
    }

    func testLoneRealWordIsLeftAloneEvenWithoutTheMargin() {
        // The margin is dropped but the threshold stays, and everything real is
        // held by it alone: on measurements these run from −0.2 to −6.0.
        for word in ["tot", "get", "password", "email", "Anderson", "photo.jpg"] {
            let converted = LayoutConverter.autoConvert(word)
            XCTAssertEqual(converted.result, word, word)
            XCTAssertEqual(converted.direction, .unchanged, word)
        }
    }

    func testCorrectTextIsLeftAlone() {
        // None of this may be touched: one press would turn it into rubbish,
        // and a second press could not bring it back.
        for input in ["https://example.com", "photo.jpg", "Helsinki", "online", "meeting"] {
            XCTAssertEqual(LayoutConverter.autoConvert(input).result, input, input)
        }
    }

    func testSmartSelectionCanBeTurnedOff() {
        // The way out for when the model got it wrong and the shortcut is silent.
        LayoutConverter.smartWordSelection = false
        XCTAssertEqual(LayoutConverter.autoConvert("password").result, "зфыыцщкв")
        LayoutConverter.smartWordSelection = true
    }

    func testWhitespaceIsPreservedExactly() {
        // Per-word handling has no right to touch the separators: the erase
        // arithmetic rests on them.
        let input = "  vfvf\t\nvfvf  "
        let converted = LayoutConverter.autoConvert(input)
        XCTAssertEqual(converted.result, "  мама\t\nмама  ")
        XCTAssertEqual(converted.result.count, input.count)
    }

    func testWordsWithoutLettersAreLeftAlone() {
        let converted = LayoutConverter.autoConvert("123 vfvf 456")
        XCTAssertEqual(converted.result, "123 мама 456")
        XCTAssertEqual(converted.direction, .toRussian)
    }

    func testShiftSymbolsMapByKeyPosition() {
        let pairs: [(String, String)] = [
            ("@", "\""), ("#", "№"), ("$", ";"), ("^", ":"),
            ("&", "?"), ("|", "/"), ("?", ","), ("~", "Ё"), ("`", "ё")
        ]
        for (english, russian) in pairs {
            XCTAssertEqual(LayoutConverter.toRussian(english), russian, "EN → RU for \(english)")
            XCTAssertEqual(LayoutConverter.toEnglish(russian), english, "RU → EN for \(russian)")
        }
    }

    func testAbbreviationsUnitsAndNumbersSurviveTheScope() {
        let cases: [(String, String)] = [
            // An abbreviation in mid-phrase: the model cannot judge it (real
            // Russian ones gain up to +3.2, English ones in the Russian layout
            // from −2.7 to +6.4), so it is left alone.
            ("ghbdtn УФНС ltkf", "привет УФНС дела"),
            ("ghbdtn PDF ltkf", "привет PDF дела"),
            ("нужен ФЗШ ключ", "нужен ФЗШ ключ"),
            // All capitals is CapsLock, not abbreviations: the ordinary model works.
            ("GHBDTN RFR LTKF", "ПРИВЕТ КАК ДЕЛА"),
            // A unit after a number was typed correctly; a number is no use as
            // a neighbour.
            ("rfr 5 кг ltkf", "как 5 кг дела"),
            ("ghbdtn 100 гб", "привет 100 гб")
        ]
        for (typed, expected) in cases {
            XCTAssertEqual(LayoutConverter.autoConvert(typed).result, expected, typed)
        }
    }

    func testALoneAbbreviationIsConvertedBecauseTheUserPointedAtIt() {
        // The person pointed at exactly this word — convert it, even against the
        // model: it would never have let "ЗВА" → "PDF" through on its own (−2.7).
        let cases: [(String, String)] = [
            ("УФНС", "EAYC"), ("ЗВА", "PDF"), ("ЬФСИЩЩЛ", "MACBOOK")
        ]
        for (typed, expected) in cases {
            XCTAssertEqual(LayoutConverter.autoConvert(typed).result, expected, typed)
        }
    }

    func testDigitsAndTheSeparatorBetweenThemAreNeverConverted() {
        // Positionally "5,5" from the Russian layout is "5?5". The length stays.
        let converted = LayoutConverter.autoConvert("5,5кг")
        XCTAssertEqual(converted.result, "5,5ru")
        XCTAssertEqual(converted.result.count, "5,5кг".count)
    }
}

final class LetterKeyPunctuationTests: XCTestCase {

    func testLetterKeysWithoutLettersAreConvertedWhenPointedAt() {
        // No letters, but letter keys: "[" is "х", "," is "б".
        let cases: [(String, String)] = [
            ("2-[", "2-х"),
            (",", "б"),
            ("[", "х"),
            (".", "ю"),
            // A sign next to a word that converted on its own.
            ("rfr [", "как х"),
            ("gjckt 2-[ ktn", "после 2-х лет")
        ]
        for (input, expected) in cases {
            XCTAssertEqual(LayoutConverter.autoConvertText(input), expected, input)
        }
    }

    func testNumbersAndShiftedSymbolsStayAsTheyAre() {
        // A sign between digits is part of the number; shifted keys would give
        // capitals — those are smileys and signs, not typos.
        for input in ["5,5", "12:30", "3.14", ":)", "<3"] {
            XCTAssertEqual(LayoutConverter.autoConvertText(input), input, input)
        }
    }

    func testShiftedSymbolsFollowAConvertedNeighbour() {
        let cases: [(String, String)] = [
            // A sign that stays a sign on the other layout: Shift+7 is "&" and "?".
            ("xnj nfv c &", "что там с ?"),
            ("ghbdtn &", "привет ?"),
            ("ghbdtn ^ rfr ltkf", "привет : как дела"),
            // A one-letter word next to converted ones is a preposition typed
            // in the wrong layout.
            ("gjikb d rbyj", "пошли в кино")
        ]
        for (input, expected) in cases {
            XCTAssertEqual(LayoutConverter.autoConvertText(input), expected, input)
        }
    }

    func testShiftedSymbolsStayWithoutAConvertedNeighbour() {
        let cases: [(String, String)] = [
            // The neighbours did not convert — this is a real ampersand.
            ("Tom & Jerry", "Tom & Jerry"),
            ("&", "&"),
            // Letters would come out of the signs — a smiley stays a smiley even
            // next to a conversion.
            ("ghbdtn :)", "привет :)")
        ]
        for (input, expected) in cases {
            XCTAssertEqual(LayoutConverter.autoConvertText(input), expected, input)
        }
    }

    func testAPunctuationMarkAmongRealWordsStaysPut() {
        // The neighbours do not convert — so this is an ordinary comma, not "б".
        XCTAssertEqual(LayoutConverter.autoConvertText("привет , как дела"), "привет , как дела")
        XCTAssertEqual(LayoutConverter.autoConvertText("hello , world"), "hello , world")
    }
}
