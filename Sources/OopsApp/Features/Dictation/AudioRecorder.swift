import AVFoundation
import Foundation

/// Captures the microphone at 16 kHz, mono, as floating-point samples — the only
/// format whisper.cpp accepts.
///
/// **The audio lives in memory only.** The program already sees every keystroke;
/// writing speech to disk on top of that is out of the question. The samples are
/// dropped as soon as the phrase is recognised.
final class AudioRecorder {

    /// Raised when the recording hit its length limit. **Sent outside the lock**:
    /// the subscriber calls `stop()`, which takes the same lock, and inside it
    /// that would deadlock on the audio thread.
    var onLimitReached: (() -> Void)?

    private let engine = AVAudioEngine()
    private let lock = NSLock()
    private var samples: [Float] = []
    private var recording = false
    private var limit = 120 * 16_000

    static let sampleRate: Double = 16_000

    var isRecording: Bool {
        lock.lock(); defer { lock.unlock() }
        return recording
    }

    /// Starts capture. Returns an error message when the microphone could not be
    /// opened — silence here would look exactly like a shortcut that does nothing.
    func start(maximumSeconds: Int) -> String? {
        lock.lock()
        if recording { lock.unlock(); return nil }
        samples.removeAll(keepingCapacity: true)
        limit = maximumSeconds * Int(AudioRecorder.sampleRate)
        recording = true
        lock.unlock()

        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0 else {
            lock.lock(); recording = false; lock.unlock()
            return "no input device"
        }
        guard let target = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                         sampleRate: AudioRecorder.sampleRate,
                                         channels: 1,
                                         interleaved: false),
              let converter = AVAudioConverter(from: inputFormat, to: target)
        else {
            lock.lock(); recording = false; lock.unlock()
            return "unsupported input format"
        }

        input.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { [weak self] buffer, _ in
            self?.append(buffer, converter: converter, target: target)
        }

        do {
            engine.prepare()
            try engine.start()
            return nil
        } catch {
            input.removeTap(onBus: 0)
            lock.lock(); recording = false; lock.unlock()
            return error.localizedDescription
        }
    }

    func stop() {
        lock.lock()
        let wasRecording = recording
        recording = false
        lock.unlock()

        guard wasRecording else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }

    /// Everything recorded so far. Taken while the recording continues, for the
    /// streaming passes.
    func snapshot() -> [Float] {
        lock.lock()
        defer { lock.unlock() }
        return samples
    }

    func discard() {
        lock.lock()
        defer { lock.unlock() }
        samples.removeAll(keepingCapacity: false)
    }

    private func append(_ buffer: AVAudioPCMBuffer, converter: AVAudioConverter,
                        target: AVAudioFormat) {
        let ratio = target.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 1024
        guard let converted = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return }

        var consumed = false
        var error: NSError?
        converter.convert(to: converted, error: &error) { _, status in
            if consumed {
                status.pointee = .noDataNow
                return nil
            }
            consumed = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, let channel = converted.floatChannelData?[0] else { return }

        var hitLimit = false
        lock.lock()
        if recording {
            let count = Int(converted.frameLength)
            samples.append(contentsOf: UnsafeBufferPointer(start: channel, count: count))
            if samples.count >= limit { hitLimit = true }
        }
        lock.unlock()

        // Outside the lock. See the note on `onLimitReached`.
        if hitLimit { onLimitReached?() }
    }
}
