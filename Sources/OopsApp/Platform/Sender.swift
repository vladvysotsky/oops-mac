import AppKit
import CoreGraphics
import Foundation
import OopsCore

/// Typing emulation: `CGEvent` with `keyboardSetUnicodeString`, the macOS answer
/// to `SendInput` with `KEYEVENTF_UNICODE`.
///
/// The result is **never** written to the clipboard. The program sees everything
/// you type; putting the fixed text into the pasteboard on top of that — and into
/// the clipboard history with it — is not something it may do.
final class Sender {

    /// How many characters go out in one event. Large batches get lost in
    /// Electron and React applications; eight at a time rewrites a phrase in tens
    /// of milliseconds and nothing is dropped.
    var chunkSize = 8

    /// The way out for an application that loses even that: one character at a
    /// time, slower but reliable.
    var characterByCharacter = false {
        didSet { chunkSize = characterByCharacter ? 1 : 8 }
    }

    private let source: CGEventSource?

    init() {
        source = CGEventSource(stateID: .combinedSessionState)
        // Marks everything we send, so our own tap can tell our rewrites from a
        // person's typing instead of feeding them back into the ribbon.
        source?.userData = EventTap.selfMarker
    }

    // MARK: - What makes an interrupted rewrite stop

    /// A runaway rewrite must be stoppable.
    ///
    /// Reported on Windows: a person missed the input field, pressed ⌘A on a
    /// read-only page and then the hotkey, and thousands of characters began
    /// typing themselves. The characters went nowhere while that page had focus;
    /// then they clicked into the real field and the rest of the flood landed
    /// there. Nothing could stop it.
    ///
    /// So between chunks we check for the three things that mean the text is no
    /// longer going where it was aimed: the frontmost application changed, Esc
    /// was pressed, or the mouse was clicked. The mouse is compared with its
    /// state at the start, so a button still held from selecting text does not
    /// abort the rewrite instantly.
    private struct Guardrail {
        let application: pid_t
        let mouseDown: Bool

        init() {
            application = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
            mouseDown = CGEventSource.buttonState(.combinedSessionState, button: .left)
        }

        var broken: Bool {
            if NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0 != application { return true }
            if CGEventSource.keyState(.combinedSessionState, key: CGKeyCode(KeyCode.escape)) { return true }
            if CGEventSource.buttonState(.combinedSessionState, button: .left) && !mouseDown { return true }
            return false
        }
    }

    /// Waits for the physical modifiers to be released, up to a moment.
    ///
    /// The chord that started the work is still held when the work begins. Our
    /// events carry their own flags, so a held ⌘ cannot turn a Backspace into
    /// "delete to the start of the line" — but an application that reads the
    /// keyboard state directly still sees the chord, and some of them act on it.
    /// Waiting costs nothing when the chord is already gone, which is the usual
    /// case by the time the main queue picks the work up.
    func waitForModifiersReleased(timeout: TimeInterval = 0.6) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let flags = CGEventSource.flagsState(.combinedSessionState)
            let held: CGEventFlags = [.maskCommand, .maskControl, .maskAlternate, .maskShift]
            if flags.intersection(held).isEmpty { return }
            usleep(10_000)
        }
    }

    // MARK: - Backspace

    /// Removes `count` characters. One Backspace removes one grapheme cluster,
    /// which is why every count in this program is in Characters.
    ///
    /// Returns false when it stopped early — the caller must then not type: text
    /// typed on top of a remainder leaves the field worse than it was found.
    @discardableResult
    func backspaces(_ count: Int) -> Bool {
        guard count > 0 else { return true }
        let guardrail = Guardrail()

        for index in 0..<count {
            if index > 0 && index % chunkSize == 0 && guardrail.broken { return false }
            guard let down = CGEvent(keyboardEventSource: source,
                                     virtualKey: CGKeyCode(KeyCode.backspace), keyDown: true),
                  let up = CGEvent(keyboardEventSource: source,
                                   virtualKey: CGKeyCode(KeyCode.backspace), keyDown: false)
            else { return false }

            // The flags are cleared on EVERY Backspace, not once before the loop:
            // the person may still be holding the chord, and ⌘⌫ deletes to the
            // start of the line while ⌥⌫ deletes a whole word.
            down.flags = []
            up.flags = []
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
        }
        return true
    }

    // MARK: - Text

    /// Types the text as Unicode, in small batches.
    @discardableResult
    func type(_ text: String) -> Bool {
        guard !text.isEmpty else { return true }
        let guardrail = Guardrail()

        var chunk: [Character] = []
        chunk.reserveCapacity(chunkSize)
        var first = true

        for character in text {
            chunk.append(character)
            if chunk.count >= chunkSize {
                if !first && guardrail.broken { return false }
                if !post(String(chunk)) { return false }
                chunk.removeAll(keepingCapacity: true)
                first = false
            }
        }
        if !chunk.isEmpty {
            if !first && guardrail.broken { return false }
            if !post(String(chunk)) { return false }
        }
        return true
    }

    private func post(_ text: String) -> Bool {
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false)
        else { return false }

        var utf16 = Array(text.utf16)
        down.flags = []
        up.flags = []
        down.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: &utf16)
        up.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: &utf16)
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }

    // MARK: - Chords we send ourselves

    /// Sends a chord — ⌘C and ⌘V, which is all the fallback path needs.
    func send(key: UInt16, command: Bool = false) {
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: false)
        else { return }
        let flags: CGEventFlags = command ? [.maskCommand] : []
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
}
