import Foundation
import OopsCore

#if canImport(whisper)
import whisper
#endif

/// Speech recognition with whisper.cpp, on the Mac's own GPU through Metal.
///
/// Like translation, it sends nothing anywhere. The recorded audio exists in
/// memory and only until the phrase has been recognised.
///
/// **The engine is not vendored into this repository and is not a dependency of
/// the package yet.** whisper.cpp ships its own SwiftPM package; adding it means
/// pinning a tag and building a large C++ target, which has to be done on a Mac
/// and verified there. Until that is done the rest of dictation — the hotkey, the
/// recording, the live rewriting of the text — is here and testable, and this
/// type says plainly that the engine is missing rather than failing in some way
/// that reads as a broken shortcut. See README for the two lines that add it.
final class WhisperRecognizer {

    static let shared = WhisperRecognizer()

    private let lock = NSLock()

    private init() {}

    /// Is the engine built into this build at all?
    var isEngineLinked: Bool {
        #if canImport(whisper)
        return true
        #else
        return false
        #endif
    }

    /// Is the model downloaded?
    var isModelInstalled: Bool {
        ModelStore.isInstalled(ModelCatalog.voice)
    }

    var isReady: Bool { isEngineLinked && isModelInstalled }

    /// Why it cannot run, as a localisation key — or nil when it can.
    var refusalKey: String? {
        if !isEngineLinked { return "voice.err.noEngine" }
        if !isModelInstalled { return "voice.err.noModel" }
        return nil
    }

    #if canImport(whisper)
    /// The context is created once and lives until exit: the model weighs half a
    /// gigabyte, and recreating it would cost seconds before every phrase.
    private var context: OpaquePointer?

    private func ensureContext() throws -> OpaquePointer {
        lock.lock()
        defer { lock.unlock() }
        if let context { return context }

        let path = ModelStore.path(for: ModelCatalog.voice, file: ModelCatalog.voice.files[0]).path
        var parameters = whisper_context_default_params()
        // Metal: the whole point of running this locally on a Mac.
        parameters.use_gpu = true
        guard let created = whisper_init_from_file_with_params(path, parameters) else {
            throw Refusal.engine("whisper_init_from_file failed")
        }
        context = created
        return created
    }

    func unload() {
        lock.lock()
        defer { lock.unlock() }
        if let context { whisper_free(context) }
        context = nil
    }

    /// Recognises 16 kHz mono samples. The language is detected automatically:
    /// somebody who switches layouts ten times an hour speaks both languages, and
    /// asking them which one before every phrase is the worst thing to do.
    func transcribe(_ samples: [Float]) throws -> String {
        let context = try ensureContext()
        var parameters = whisper_full_default_params(WHISPER_SAMPLING_GREEDY)
        parameters.print_progress = false
        parameters.print_realtime = false
        parameters.print_special = false
        parameters.translate = false
        parameters.no_timestamps = true
        parameters.single_segment = false
        parameters.language = nil          // auto

        let status = samples.withUnsafeBufferPointer { buffer in
            whisper_full(context, parameters, buffer.baseAddress, Int32(buffer.count))
        }
        guard status == 0 else { throw Refusal.engine("whisper_full returned \(status)") }

        var text = ""
        for index in 0..<whisper_full_n_segments(context) {
            if let segment = whisper_full_get_segment_text(context, index) {
                text += String(cString: segment)
            }
        }
        return VoiceText.clean(text)
    }
    #else
    func unload() {}

    func transcribe(_ samples: [Float]) throws -> String {
        throw Refusal.notLinked
    }
    #endif

    enum Refusal: Error, LocalizedError {
        case notLinked
        case engine(String)

        var errorDescription: String? {
            switch self {
            case .notLinked: return L10n.t("voice.err.noEngine")
            case .engine(let text): return text
            }
        }
    }
}
