import Foundation

/// The text side of dictation, kept away from the audio and the engine so it
/// can be tested without either.
public enum VoiceText {

    /// Cleans a transcript of the engine's own markers.
    ///
    /// Whisper marks NON-speech with text in square brackets: on silence it
    /// returns "[BLANK_AUDIO]", on music "[MUSIC]", and all of it used to go
    /// straight into the input field — a person got "[BLANK_AUDIO]" instead of
    /// their phrase. Real speech holds no square brackets, so all of them go.
    ///
    /// Round brackets are treated more carefully: "(laughs)" is a marker, but
    /// "(two)" may well have been said. They are dropped only when the whole
    /// transcript is one such bracket.
    public static func clean(_ raw: String) -> String {
        var text = raw.replacingOccurrences(of: "\\[[^\\]]*\\]", with: " ",
                                            options: .regularExpression)

        // Collapse the whitespace: Whisper's segments arrive with a leading
        // space, they add up to doubles at the joins, and the cut-out markers
        // leave holes.
        text = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if text.range(of: "^\\([^)]*\\)$", options: .regularExpression) != nil { return "" }
        return text
    }

    /// What to erase and what to type so that the text on screen becomes `new`,
    /// given that `typed` is what we have typed so far.
    ///
    /// Recognition is streaming: once a second everything recorded since the
    /// start of the phrase is run again, and Whisper cannot "continue" — it
    /// re-parses the whole chunk and may change its mind about what was already
    /// said. So what has been typed is compared with the new text by common
    /// prefix: the diverging tail is erased and retyped.
    ///
    /// Counted in Characters, like every other erase in this program: one
    /// Backspace removes one grapheme cluster.
    public static func diff(typed: String, new: String) -> (erase: Int, type: String) {
        if typed == new { return (0, "") }

        let old = Array(typed)
        let fresh = Array(new)
        var common = 0
        while common < old.count && common < fresh.count && old[common] == fresh[common] {
            common += 1
        }
        return (old.count - common, String(fresh[common...]))
    }
}
