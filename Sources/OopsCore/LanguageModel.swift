import Foundation

/// How much a piece of text looks like a word of one language or the other.
///
/// Needed for exactly one decision: convert a word, or leave it alone. Counting
/// letters is not enough — "xtuj" and "password" are both entirely Latin, and
/// the only way to tell rubbish from a real word is to know the language.
/// Before this existed, "password" became "зфыыцщкв" and no number of presses
/// could bring it back.
///
/// **This is not the dictionary that was removed.** No word list is stored or
/// searched: the tables hold letter-pair frequencies including the word
/// boundaries — 1156 and 784 bytes. "зфыыцщкв" is rejected not because it is
/// absent from a list but because "зз", "сщ" and "шп" hardly occur in Russian;
/// an unfamiliar word or a name — "Anderson", "Helsinki" — passes calmly, as
/// long as it is built from combinations the language normally has.
///
/// The tables were built from open word lists (1.5 M Russian, 370 K English)
/// and quantised into one byte each with a step of 0.1 of the natural
/// logarithm, so the numbers only ever mean something next to each other.
public enum LanguageModel {

    public enum Language {
        case russian
        case english
    }

    // The alphabets carry no "ё": it folds into "е", or half the table sits empty.
    private static let russianLetters = Array("абвгдежзийклмнопрстуфхцчшщъыьэюя")
    private static let englishLetters = Array("abcdefghijklmnopqrstuvwxyz")

    // Indices: 0 — start of word, 1...N — letters, N+1 — end of word.
    private static let russianTableBase64 = "pz47Mj45U001PWw4Qjs1MSk1MTw7RUhPSEZZoJScSF1Vp6doQy5CPjlEOkxHPjI3MWJAODY0VE0/SURIS6enmWA1ODmnQWlZZ14+YWpDp1lDVk8/fUBTX0iGZmlqYFpbUWV6ZmBqpyloXGhXOGxMPJxMQlpFNVdOSFFHf3BjXyxZcTZdkHZORKc+fmNyb0mAgkKnZUdiSjSGP2ZvTI6nimFaoKeSmX+DnF+nPl1JW106XF89p05SV0I5VURLWUV8Z1tWWndeS2J7ZFVcp1ZHOTw8P0ZATzs+NjAvSUAvMzVTU0pTREJQp6ecaT5YL6dEb31uTEFkez+nW3BkTF92aWiKVYKge3+Mp4KcZ4WUp2mnNE9FTkhLV2FDp1lOSURCgU5teEyVoHNlXqdZS2d9a1thp0xMLUdEOlA8Szs6OzQ3Q0c1NjhaTT1DO0xSp6ecbEtGMqeEbnR3YG+QcoWnV2dfT2VyaUBNkG54YWVQaaecoKePfzCnM39ReXpHnGM5oF1Cck4xgz1LRT2CeVh1V6enfX2ZcplJpzZfZmBfNGFeM6BLTGhTNG2PTVhEdnB/Xnx1nEs3g0c9R6c6VG10hDmMbzKgWE9USDhPZEJzN2Z/bmNyZ5lBbX11Ui6nMmxgUUk1YVoynEh3gDEtdGlFPzpaZk5QZ2BxMkx2WkVHp1s3Ljc1PURASjs8NTE3SjozMzRQTElRPUlQp5mnWz1TNqc8ioychjennECnXz+FUjBbMFdRR3B+a15rb6BNYIp7U2enLlNSS08vUVcyoElWSEAtVVlHRDlbVFtSUFuIRFd4V0JUp0FVRlpbQGN4P6czQUhFOz5TRC9GWFNVUFRsX0g9emcvWKc2WT9cWjNpbTWcR09WPzRUNkFVQWllZFNcZmc+PHdbTD+nWUdES0ZHSE9dVkhDR0plREI/QW9hTWJGR1Cnp6dpNlo1p02Dl36PTqePRqeHWGlnSJdTaVxYYaeghX6Op2hyh3h1badIcVFobF5+bUynYktYUEVmUEtZWn52dmlkjXOginGnmTanSIBdg4VDp4BBp119dHdaeIh4fleXlH6ggaenWIqOhpBYp0CQcKePOH+nO6dLYGs/Yo9qeVxQnIKOi3Gnp6BcoKegYKc/hF6ZoDGnpzKnT1FlUWBZc3VTQ45+hYaXp6eVRZRtp2WnRad6p6c3p6c4p6enjmR2p2mnp0qnp6enoKenp4anp6dvp6enp6CnUKenmaenp6CgoKenp6enp6enp6Cnp6enp3BahaenVjdTVkBcVW8+TE45WJdNS0hPb6A/a1VRYKenp6eVbEKnmWViZ2JOg19fjU+SWDxnaZJDUqBjdl1cX1enp6CKTlQ2p5l5ZW9slYd6oHdTU2Fee2NdYl2CZ3eKoHanp6eniZyLhKd1WGtrXmxjY3JsXWNhXnZvWkRIp3ZgaFdkM6enp39phzCnoGBFUlFNUlB2WldPTEqFX1VGRm+CUV9WaUmnp6CnSGEsp6enp6enp6enp6enp6enp6enp6enp6enp6enp6enp6enpw=="
    private static let englishTableBase64 = "mDI1MDU4Ojs4OUhFPDU5OS9NNi41M0JAWVFPmJhgOTY8QEs9T0BeRy46Llw7XTA2LUJGTFBJTzeYPU1cWz1ma2M9YHQ5YWQ/YoBBTlpDZmyIWIBXmDN4SnA4en01OphAQnBhM3JkPVI7Po15kUZxOJg9XWNNNF1SWjVfcUhXTz1jfkJJZkZcWo1NczCYN0c5MD9FRE9EXFY1OS5CPVMpLDZERkpCTVsqmEZxc3NCR3dyP4J+RHFyQXaYSF5RRY1yilOEUZg+Y3RnOmhLSD1+dEFUSENtkT9NYkWGYphLfjWYOF5oZjVgbGg4fG5NVFM4ZH5FVEpIdFyYPnpBmDRDLzg5QD9bWGdJNz0qND9aPy8ySz1mVWo9RphPjYaBUpiNgluEiIqIe1KKmH+Kik+RjZiDmHWYSmBvbj5jdFpEd2dRYVVSZpFcTWBadV+RV4pGmDJWUEovU1RgMHlUNU9SNU96Y0hGQFJegDVwNpg1RGlqNWFzbDZ6dFxGUjk/hGdMaUVsapFIfDuYNU85NzBGMU80WUtNTkU0SVpLODFHTVNpTVkymEZDOz5ISztSQWVNNjYsPjheMTc5NUBETFJVRpg5YmZqNmRtNjt5bT9iWTlGiDhFQ0WCY5FNkUmYeZiYjYSRkY16mJiNkY2IjYiEhoJBjY2YkZh1mC9HQUEuTkdLL2RMSEBEMEZmQTo9QU1Ufj5oNJg8WjxgNFpgOjZtTUU/ST09Ul80LztnT5hIeSeYNFlNYy1VYDcsbW1GVFY0XHk0QUE/a1GDP100mERCQ0ZGU0ppRGxZOD0xUkJyODU8bVt1XGZfVZhCkYOBNpiCkT+YhHqKfUmKmGl3glpyjZhniGaYQ2FtYEZmcE9GhmRXZlNHaY1WVmRojWuYZXlTmFJyV3pScn1jS5iNb3R9VVN9fWlRX4JzgFWRUphLWkpPTWFUYk+Aa0VKSk1FhktGS2JzXmOBYi+YSnl7eUCKgXxKjX1gfH5Me4h/fH1ngXqYW1hgmJiYmJiYmJiYmJiYmJiYmJiYmJiYmJiYmJiYmA=="

    // The value for a pair the table does not hold: digits, punctuation, letters
    // of another alphabet. A word with such characters looks implausible in both
    // languages — which is correct: "ye;ty" with a semicolon in the middle is
    // almost certainly typed in the wrong layout.
    private static let russianFloor = 167
    private static let englishFloor = 152

    private static let russianTable = [UInt8](Data(base64Encoded: russianTableBase64) ?? Data())
    private static let englishTable = [UInt8](Data(base64Encoded: englishTableBase64) ?? Data())

    private static let russianIndex = buildIndex(russianLetters)
    private static let englishIndex = buildIndex(englishLetters)

    private static func buildIndex(_ letters: [Character]) -> [Character: Int] {
        var map = [Character: Int](minimumCapacity: letters.count)
        for (offset, letter) in letters.enumerated() { map[letter] = offset + 1 }
        return map
    }

    /// Is there a table for this language (ISO 639-1)? Russian and English only
    /// so far: for a pair with any other language there is nothing to judge by,
    /// and the converter then converts everything inside the scope, exactly as
    /// it did before the model existed.
    public static func supports(_ iso: String) -> Bool {
        iso == "ru" || iso == "en"
    }

    /// The same as the enum form, by language code. Only for `supports` languages.
    public static func implausibility(_ word: String, iso: String) -> Double {
        implausibility(word, language: iso == "ru" ? .russian : .english)
    }

    /// Average implausibility per letter pair: **lower means more like a word**
    /// of that language. The value is a negative natural logarithm of a
    /// probability, so it can only be compared with another value of the same
    /// kind.
    public static func implausibility(_ word: String, language: Language) -> Double {
        let letters = language == .russian ? russianLetters : englishLetters
        let index = language == .russian ? russianIndex : englishIndex
        let table = language == .russian ? russianTable : englishTable
        let floor = language == .russian ? russianFloor : englishFloor
        let size = letters.count + 2

        var previous = 0            // start of word
        var total = 0.0
        var pairs = 0

        for raw in word {
            // `lowercased()` of one Character is a String, and for a few exotic
            // characters it is more than one grapheme — take the first rather
            // than trapping in `Character(_: String)`.
            var character = raw.lowercased().first ?? raw
            if character == "ё" { character = "е" }
            let current = index[character] ?? -1

            if previous < 0 || current < 0 {
                total += Double(floor)
            } else {
                total += Double(table[previous * size + current])
            }
            pairs += 1
            previous = current
        }

        // End of word.
        total += previous < 0 ? Double(floor) : Double(table[previous * size + (size - 1)])
        pairs += 1

        return total / Double(pairs) / 10.0      // the quantisation step was 0.1
    }
}
