import AppKit
import ApplicationServices
import Foundation
import OopsCore

/// Reading and replacing the selected text.
///
/// **On macOS the selection is readable properly.** The Accessibility API returns
/// it directly, so the clipboard round-trip the Windows version is forced into is
/// only a fallback here, for applications with poor Accessibility support.
///
/// When the clipboard is used, it is used the same careful way: the previous
/// contents are put back immediately, and what we write is marked so clipboard
/// managers leave it out of their history.
final class SelectionReader {

    private let sender: Sender

    init(sender: Sender) {
        self.sender = sender
    }

    /// The selected text, or nil when it could not be read at all.
    ///
    /// An empty string is a real answer — "there is nothing selected" — and is
    /// not the same as "this application does not say".
    func read() -> String? {
        if let text = readThroughAccessibility() { return text }
        return readThroughClipboard()
    }

    /// Replaces the selection. Through Accessibility when the application
    /// supports it, by typing otherwise — typing replaces a selection because
    /// the selection is what the first character lands on.
    @discardableResult
    func replace(with text: String) -> Bool {
        if setThroughAccessibility(text) { return true }
        sender.waitForModifiersReleased()
        return sender.type(text)
    }

    // MARK: - Accessibility

    private func focusedElement() -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString,
                                            &focused) == .success,
              let value = focused,
              CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        // swiftlint:disable:next force_cast
        return (value as! AXUIElement)
    }

    private func readThroughAccessibility() -> String? {
        guard let element = focusedElement() else { return nil }
        var selected: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString,
                                            &selected) == .success,
              let text = selected as? String
        else { return nil }
        return text
    }

    private func setThroughAccessibility(_ text: String) -> Bool {
        guard let element = focusedElement() else { return false }
        // An element that cannot be written to says so, and then typing is the
        // only way — a read-only field answers the same, which is correct: there
        // is nothing to replace there either.
        var settable: DarwinBoolean = false
        guard AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString,
                                             &settable) == .success, settable.boolValue
        else { return false }
        return AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString,
                                            text as CFString) == .success
    }

    // MARK: - The clipboard fallback

    /// ⌘C, read, put everything back.
    ///
    /// The fact that a copy happened is detected by the pasteboard's change
    /// count, which only grows on a real write: an application that ignores ⌘C
    /// leaves it alone, and then we know the answer is "could not read" rather
    /// than "nothing was selected".
    private func readThroughClipboard() -> String? {
        let pasteboard = NSPasteboard.general
        let before = pasteboard.changeCount
        let saved = snapshot(pasteboard)

        sender.waitForModifiersReleased()
        sender.send(key: 8, command: true)     // ⌘C — "c" on a US keyboard

        var text: String?
        let deadline = Date().addingTimeInterval(0.35)
        while Date() < deadline {
            if pasteboard.changeCount != before {
                text = pasteboard.string(forType: .string)
                break
            }
            usleep(15_000)
        }

        restore(saved, to: pasteboard)
        return text
    }

    private struct SavedItem {
        let contents: [NSPasteboard.PasteboardType: Data]
    }

    private func snapshot(_ pasteboard: NSPasteboard) -> [SavedItem] {
        (pasteboard.pasteboardItems ?? []).map { item in
            var contents: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) { contents[type] = data }
            }
            return SavedItem(contents: contents)
        }
    }

    private func restore(_ items: [SavedItem], to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        guard !items.isEmpty else { return }
        let restored = items.map { saved -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in saved.contents { item.setData(data, forType: type) }
            // Clipboard managers leave an item marked transient out of their
            // history — the Windows version does the same thing with the formats
            // that exclude it from Win+V.
            item.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
            return item
        }
        pasteboard.writeObjects(restored)
    }
}

/// Which application the text belongs to.
///
/// A window of ours takes focus — the replace dialog, the snippet list — so the
/// selection is read BEFORE it opens, and the application the selection lives in
/// is remembered and brought back before anything is typed. Without a pause after
/// that, the first characters go to the still-closing dialog and vanish.
final class FocusKeeper {

    private var application: NSRunningApplication?

    func remember() {
        application = NSWorkspace.shared.frontmostApplication
    }

    /// Brings the remembered application back and waits for it to actually come
    /// forward. Returns false when it is gone.
    @discardableResult
    func restore(timeout: TimeInterval = 1.0) -> Bool {
        guard let application, !application.isTerminated else { return false }
        application.activate(options: [])

        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if NSWorkspace.shared.frontmostApplication?.processIdentifier
                == application.processIdentifier {
                // The window is forward, but the field inside it is not focused
                // on the same turn of the run loop.
                usleep(80_000)
                return true
            }
            usleep(20_000)
        }
        return false
    }
}
