import AppKit
import Foundation
import OopsCore

/// Dictation: hold the chord, speak, release.
///
/// Push-to-talk rather than the Windows toggle, and the reason Windows cannot do
/// it is specific to Windows — its hotkeys are modifier-only chords, where
/// holding is indistinguishable from auto-repeat. On a Mac modifiers do not
/// repeat, so a hold is one event down and one event up. A toggle stays
/// available as an option for long dictation.
///
/// Recognition is **streaming**: once a second everything recorded since the
/// start of the phrase is run again and the difference is typed. Whisper cannot
/// "continue" — it re-parses the whole chunk every time and may change its mind
/// about what was already said — so what has been typed is compared with the new
/// text by common prefix, and only the diverging tail is erased and retyped.
/// A tick is skipped while the previous pass is still running: a queue of passes
/// would only fall further behind the speech.
final class Dictation {

    private weak var controller: Controller?
    private let sender: Sender
    private let recorder = AudioRecorder()
    private let recognizer = WhisperRecognizer.shared
    private let queue = DispatchQueue(label: "oops.dictation", qos: .userInitiated)

    private var ticker: Timer?
    private var busy = false
    private var typed = ""
    private var active = false

    init(controller: Controller, sender: Sender) {
        self.controller = controller
        self.sender = sender
        recorder.onLimitReached = { [weak self] in
            DispatchQueue.main.async {
                HUD.shared.flash(L10n.t("voice.limit"))
                self?.stop(discard: false)
            }
        }
    }

    // MARK: - The hotkey

    func hotkeyPressed(pushToTalk: Bool) {
        if pushToTalk {
            start()
        } else {
            active ? stop(discard: false) : start()
        }
    }

    func hotkeyReleased(pushToTalk: Bool) {
        guard pushToTalk else { return }
        stop(discard: false)
    }

    // MARK: - Recording

    private func start() {
        guard !active else { return }
        guard let controller else { return }

        if let refusal = recognizer.refusalKey {
            // Said out loud, with what to do about it: a shortcut that does
            // nothing is indistinguishable from a broken program.
            Notice.warn(title: L10n.t("hotkey.voice"), body: L10n.t(refusal),
                        action: (L10n.t("menu.settings"), { Windows.shared.openSettings(tab: .behaviour) }))
            return
        }
        guard Permissions.hasMicrophone else {
            Permissions.requestMicrophone { granted in
                if !granted {
                    Notice.warn(title: L10n.t("hotkey.voice"), body: L10n.t("voice.err.noMicrophone"),
                                action: (L10n.t("permission.open"), { Permissions.openMicrophoneSettings() }))
                }
            }
            return
        }

        typed = ""
        if let error = recorder.start(maximumSeconds: controller.settings.voiceMaxSeconds) {
            Notice.warn(title: L10n.t("hotkey.voice"), body: error)
            return
        }
        active = true
        controller.dictationStateChanged(recording: true, transcript: "")
        HUD.shared.show(L10n.t("voice.listening"))
        Log.write("dictation started")

        if controller.settings.voiceLiveText {
            ticker = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                self?.tick()
            }
        }
    }

    /// Stops and — unless the audio is being thrown away — runs the last pass.
    func stop(discard: Bool) {
        guard active else { return }
        active = false
        ticker?.invalidate()
        ticker = nil
        recorder.stop()

        let samples = recorder.snapshot()
        recorder.discard()
        controller?.dictationStateChanged(recording: false, transcript: "")
        HUD.shared.hide()

        if discard || samples.count < Int(AudioRecorder.sampleRate) / 4 {
            // A quarter of a second is a mis-press, not a phrase.
            Log.write("dictation stopped, nothing to recognise")
            return
        }

        queue.async { [weak self] in
            guard let self else { return }
            do {
                let text = try self.recognizer.transcribe(samples)
                DispatchQueue.main.async { self.apply(text, final: true) }
            } catch {
                DispatchQueue.main.async {
                    Notice.warn(title: L10n.t("hotkey.voice"),
                                body: error.localizedDescription)
                }
            }
        }
    }

    private func tick() {
        guard active, !busy else { return }
        let samples = recorder.snapshot()
        guard samples.count > Int(AudioRecorder.sampleRate) / 2 else { return }
        busy = true

        queue.async { [weak self] in
            guard let self else { return }
            let text = (try? self.recognizer.transcribe(samples)) ?? ""
            DispatchQueue.main.async {
                self.busy = false
                // The recording may have been stopped while this pass ran — then
                // the last word belongs to the final pass, not to this one.
                guard self.active, !text.isEmpty else { return }
                self.apply(text, final: false)
            }
        }
    }

    /// Types the difference between what is on screen and what is now heard.
    private func apply(_ text: String, final: Bool) {
        let cleaned = VoiceText.clean(text)
        controller?.dictationStateChanged(recording: active, transcript: cleaned)
        if active { HUD.shared.show(cleaned.isEmpty ? L10n.t("voice.listening") : cleaned) }

        let diff = VoiceText.diff(typed: typed, new: cleaned)
        guard diff.erase > 0 || !diff.type.isEmpty else { return }

        sender.waitForModifiersReleased()
        if diff.erase > 0 && !sender.backspaces(diff.erase) { return }
        _ = sender.type(diff.type)
        typed = cleaned

        // We typed something the ribbon did not follow: it no longer describes
        // what is on screen.
        controller?.resetRibbon()
        if final { typed = "" }
    }
}
