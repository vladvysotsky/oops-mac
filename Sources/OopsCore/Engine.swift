import Foundation

/// What the program can do to the text on screen. The platform layer implements
/// it with `CGEvent` and the Accessibility API; the tests implement it with a
/// string, which is how every decision below can be checked without a Mac.
public protocol TextSurface: AnyObject {
    /// The selected text, or nil when it could not be read at all.
    func selectedText() -> String?
    /// Replaces the selection. Returns false when it was interrupted.
    func replaceSelection(with text: String) -> Bool
    /// Backspace, `count` times. Returns false when it stopped early — the
    /// window changed, Esc was pressed, the mouse was clicked.
    func erase(_ count: Int) -> Bool
    /// Types the text. Returns false when it stopped early.
    func type(_ text: String) -> Bool
    /// Switches the system input source to that layout.
    func switchInputSource(to layout: KeyboardLayout)
    /// Says something to the person. The key goes through `L10n`.
    func notify(_ key: String, _ arguments: [String])
}

public extension TextSurface {
    func notify(_ key: String) { notify(key, []) }
}

/// What a hotkey press ended up doing. Returned for the tests and for the log;
/// the work itself is already done by the time it comes back.
public enum Outcome: Equatable {
    /// The scope was rewritten: so many characters erased, this typed.
    case edited(erased: Int, typed: String)
    /// The selection was replaced.
    case replacedSelection(String)
    /// Nothing to do, and nothing to say about it — the scope has nowhere left
    /// to expand, or the text is already right.
    case nothing
    /// Nothing was done, and the person was told why.
    case refused(String)
}

/// The coordinator: it owns the ribbon and the scope, and turns a hotkey press
/// into work on the text.
///
/// Everything here is platform-free on purpose. The keyboard tap, the typing and
/// the reading of the selection cannot be tested off a Mac, so they stay behind
/// `TextSurface`, and the decisions — which path a press takes, what is refused,
/// what the ribbon becomes afterwards — stay here, under test.
public final class Engine {

    /// A selection longer than this is refused.
    ///
    /// Reported on Windows: the user missed an input field by a little, pressed
    /// ⌘A — selecting an entire read-only page — then the layout hotkey, and
    /// thousands of characters began typing themselves one by one. The hotkey
    /// fixes a phrase, not a document, and silence here would be
    /// indistinguishable from a broken program, so the refusal is said out loud.
    public static let maxSelectionLength = 2000

    public let buffer = TypingBuffer()
    public let scope = ScopeEditor()

    private let surface: TextSurface
    private var snippetMatcher = SnippetMatcher.empty

    public init(surface: TextSurface) {
        self.surface = surface
    }

    public func apply(settings: AppSettings, pair: LayoutPair) {
        buffer.idleTimeout = TimeInterval(settings.bufferIdleTimeoutSeconds)
        scope.expandWindow = TimeInterval(settings.expandWindowSeconds)
        LayoutConverter.pair = pair
        LayoutConverter.smartWordSelection = settings.smartWordSelection
        snippetMatcher = SnippetMatcher(snippets: settings.snippets, pair: pair)
    }

    /// The layout hotkey.
    public func fixLayout(now: Date = Date()) -> Outcome {
        step(now: now, layout: true)
    }

    /// The case hotkey.
    public func switchCase(now: Date = Date()) -> Outcome {
        step(now: now, layout: false)
    }

    private func step(now: Date, layout: Bool) -> Outcome {
        let typed = buffer.snapshot
        if !typed.isEmpty {
            let edit = layout
                ? scope.nextLayoutStep(buffer: typed, now: now)
                : scope.nextCaseStep(buffer: typed, now: now)
            if edit.isEmpty { return .nothing }
            return applyEdit(edit)
        }
        return convertSelection(layout: layout)
    }

    /// Rewrites the scope on screen.
    ///
    /// The order is erase, then type: the caret sits at the end of the scope, so
    /// the characters to remove are exactly the ones between it and the start.
    /// An interrupted erase stops everything — typing on top of a remainder
    /// would leave the text worse than it was found.
    private func applyEdit(_ edit: Edit) -> Outcome {
        if edit.eraseCount > 0 && !surface.erase(edit.eraseCount) {
            buffer.clear()
            scope.resetSession()
            return .nothing
        }
        let typed = surface.type(edit.text)
        buffer.reset(to: edit.newBufferContent)
        if let target = edit.switchTo { surface.switchInputSource(to: target) }
        if !typed {
            // The text on screen is no longer what the ribbon says it is.
            buffer.clear()
            scope.resetSession()
        }
        return .edited(erased: edit.eraseCount, typed: edit.text)
    }

    /// The selection path, taken when the ribbon is empty.
    ///
    /// "Buffer first, selection second" is not a compromise but a consequence:
    /// text can only be selected with the mouse or with Shift+arrows, and both
    /// clear the ribbon. So "there is a selection" implies "the ribbon is empty".
    ///
    /// A selection is converted LITERALLY, every word of it, without asking the
    /// language model: the margin that protects real words rests on a refusal
    /// being recoverable, and here it is not — the next press reads the same
    /// selection and reaches the same verdict.
    private func convertSelection(layout: Bool) -> Outcome {
        guard let selection = surface.selectedText() else {
            return .refused("selection.readFailed")
        }
        if selection.isEmpty { return .refused("selection.empty") }
        if selection.count > Engine.maxSelectionLength {
            surface.notify("selection.tooLong",
                           [String(selection.count), String(Engine.maxSelectionLength)])
            return .refused("selection.tooLong")
        }

        var target: KeyboardLayout?
        let converted: String
        if layout {
            let result = LayoutConverter.convert(selection, literal: true)
            converted = result.result
            target = result.target
        } else {
            converted = ScopeEditor.toggleCase(selection)
        }

        if converted == selection { return .nothing }
        _ = surface.replaceSelection(with: converted)
        if let target { surface.switchInputSource(to: target) }
        resetAll()
        return .replacedSelection(converted)
    }

    /// Text that came from somewhere other than the keyboard — a translation, a
    /// dictated phrase — and has already been put on screen. The ribbon no
    /// longer matches what is there.
    public func resetAll() {
        buffer.clear()
        scope.resetSession()
    }

    // MARK: - Snippets

    /// Space was pressed. Returns the expansion when the last word is a snippet:
    /// how many characters to erase, and what to type instead (the Space
    /// included — the platform layer swallows the original one).
    ///
    /// The abbreviation is matched by KEYS, not by letters, so "!ee", "!уу" and
    /// "!EE" are one snippet. Otherwise it would fall silent exactly when the
    /// layout is wrong, which is this program's whole job.
    public func snippetOnSpace() -> (erase: Int, text: String)? {
        if snippetMatcher.isEmpty { return nil }
        let word = SnippetMatcher.lastWord(buffer.snapshot)
        if word.isEmpty { return nil }
        guard let text = snippetMatcher.match(word) else { return nil }
        return (word.count, text + " ")
    }

    /// Carries out an expansion and brings the ribbon back in step with the
    /// screen.
    public func expand(snippet expansion: (erase: Int, text: String)) {
        if expansion.erase > 0 && !surface.erase(expansion.erase) {
            resetAll()
            return
        }
        _ = surface.type(expansion.text)
        resetAll()
    }
}
