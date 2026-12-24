import Foundation
import OopsCore

/// The detailed log, off by default.
///
/// **Typed text never reaches the log**: keys are written as codes
/// (`key 0x12`), never as characters. The program sees everything you type, and
/// the only thing that makes it usable is that it keeps none of it; the log
/// cannot be an exception.
///
/// The file is capped and the previous one is kept, so a bug report has
/// something to attach without the log growing without end.
enum Log {

    private static let lock = NSLock()
    private static let maximumBytes = 8 * 1024 * 1024
    private static var handle: FileHandle?
    private static var written = 0

    static var isEnabled = false

    static var directory: URL {
        let base = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library")
        return base.appendingPathComponent("Logs/Oops", isDirectory: true)
    }

    static var fileURL: URL { directory.appendingPathComponent("oops.log") }

    static func write(_ message: String) {
        guard isEnabled else { return }
        lock.lock()
        defer { lock.unlock() }

        let line = "\(stamp()) \(message)\n"
        guard let data = line.data(using: .utf8) else { return }

        if handle == nil { open() }
        guard let handle else { return }
        handle.write(data)
        written += data.count
        if written > maximumBytes { rotate() }
    }

    /// A key press, as a code. The only form a key may ever be logged in.
    static func key(_ keyCode: UInt16, modifiers: String, action: String) {
        write("key 0x\(String(keyCode, radix: 16)) \(modifiers) \(action)")
    }

    private static func open() {
        let manager = FileManager.default
        try? manager.createDirectory(at: directory, withIntermediateDirectories: true)
        if !manager.fileExists(atPath: fileURL.path) {
            manager.createFile(atPath: fileURL.path, contents: nil)
        }
        handle = try? FileHandle(forWritingTo: fileURL)
        if let handle {
            written = Int(handle.seekToEndOfFile())
        }
    }

    private static func rotate() {
        handle?.closeFile()
        handle = nil
        written = 0

        let manager = FileManager.default
        // Five files are kept: oops.log, oops.1.log … oops.4.log.
        for index in stride(from: 4, through: 1, by: -1) {
            let older = directory.appendingPathComponent("oops.\(index).log")
            let newer = index == 1 ? fileURL : directory.appendingPathComponent("oops.\(index - 1).log")
            if manager.fileExists(atPath: newer.path) {
                try? manager.removeItem(at: older)
                try? manager.moveItem(at: newer, to: older)
            }
        }
        open()
    }

    private static func stamp() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter.string(from: Date())
    }
}
