import AppKit
import OopsCore
import SwiftUI

/// A row that shows a shortcut and lets it be changed.
///
/// The chord is recorded from real key events rather than from what a text field
/// would report, so exactly what the matching code will see is what gets stored —
/// the same modifiers, the same key code. While it records, the program's own
/// hotkeys are off, or pressing ⌃⌘ to record it would fix the layout of
/// something instead.
struct HotkeyField: View {

    let titleKey: String
    let hintKey: String?
    @Binding var hotkey: Hotkey
    let onChange: (Hotkey) -> Void

    @State private var recording = false
    @State private var refusal: String?
    @State private var recorder: ChordRecorder?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.t(titleKey))
                    if let hintKey {
                        Text(L10n.t(hintKey))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Text(recording ? L10n.t("hotkey.recording") : hotkey.display)
                    .font(.system(.body, design: .monospaced))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.15)))
                Button(recording ? L10n.t("common.cancel") : L10n.t("hotkey.change")) {
                    recording ? stop() : start()
                }
            }
            if let refusal {
                Text(L10n.t(refusal))
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .onDisappear { stop() }
    }

    private func start() {
        refusal = nil
        recording = true
        Controller.shared.setRecordingShortcut(true)
        recorder = ChordRecorder { candidate in
            guard let candidate else { return }
            if let key = candidate.refusalKey {
                refusal = key
                return
            }
            hotkey = candidate
            onChange(candidate)
            stop()
        }
    }

    private func stop() {
        recording = false
        recorder = nil
        Controller.shared.setRecordingShortcut(false)
    }
}

/// Listens for one chord while a settings window is key.
///
/// It keeps its own list of held modifiers for the same reason the tap does: the
/// only honest source for "what is held right now" is the event stream itself.
///
/// A chord that ends in a real key is taken on the key. A chord of modifiers only
/// is taken when they are RELEASED — while they are going down there is no
/// telling whether a letter is still coming.
final class ChordRecorder {

    private var monitor: Any?
    private var held: Chord = Chord()

    private struct Chord: Equatable {
        var control = false
        var option = false
        var shift = false
        var command = false

        var isEmpty: Bool { !control && !option && !shift && !command }

        init() {}

        init(_ flags: NSEvent.ModifierFlags) {
            control = flags.contains(.control)
            option = flags.contains(.option)
            shift = flags.contains(.shift)
            command = flags.contains(.command)
        }

        var hotkey: Hotkey {
            Hotkey(control: control, option: option, shift: shift, command: command)
        }
    }

    init(_ finished: @escaping (Hotkey?) -> Void) {
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
            guard let self else { return event }

            switch event.type {
            case .keyDown:
                if event.keyCode == UInt16(KeyCode.escape) {
                    finished(nil)
                    return nil
                }
                var chord = Chord(event.modifierFlags)
                var candidate = chord.hotkey
                candidate.key = Int(event.keyCode)
                chord = Chord()
                self.held = chord
                finished(candidate)
                return nil

            case .flagsChanged:
                let now = Chord(event.modifierFlags)
                if now.isEmpty {
                    let released = self.held
                    self.held = Chord()
                    if !released.isEmpty { finished(released.hotkey) }
                } else {
                    self.held = now
                }
                return nil

            default:
                return event
            }
        }
    }

    deinit {
        if let monitor { NSEvent.removeMonitor(monitor) }
    }
}
