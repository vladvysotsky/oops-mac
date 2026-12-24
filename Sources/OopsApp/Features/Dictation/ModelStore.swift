import CryptoKit
import Foundation
import OopsCore

/// The store for downloaded models, in
/// `~/Library/Application Support/Oops/models/<package>`.
///
/// The rules are the ones in `ModelCatalog`, carried out here: HTTPS from the
/// closed list, a size cap, the file name taken from the package description
/// rather than from the server, and the SHA-256 checked **before** the file gets
/// its real name — we write to `.part` and rename only after it matches.
///
/// The download resumes: if the server did not answer a range request with 206,
/// the `.part` is thrown away and fetched again, because otherwise the beginning
/// of the file would be appended to the remainder of the old one.
final class ModelStore: NSObject {

    struct Progress {
        let received: Int64
        let total: Int64
        var fraction: Double { total > 0 ? Double(received) / Double(total) : 0 }
    }

    enum Failure: Error, LocalizedError {
        case notVerifiable
        case untrustedURL
        case tooLarge
        case checksumMismatch
        case network(String)

        var errorDescription: String? {
            switch self {
            case .notVerifiable: return "the package has no measured checksum"
            case .untrustedURL: return "the address is not on the trusted list"
            case .tooLarge: return "the file is larger than the cap"
            case .checksumMismatch: return "the checksum does not match"
            case .network(let text): return text
            }
        }
    }

    static let shared = ModelStore()

    private override init() { super.init() }

    static var directory: URL {
        AppSettings.directory.appendingPathComponent("models", isDirectory: true)
    }

    static func directory(for package: ModelPackage) -> URL {
        directory.appendingPathComponent(package.id, isDirectory: true)
    }

    static func path(for package: ModelPackage, file: ModelFile) -> URL {
        // `lastPathComponent` of the package's own name, never of the server's
        // answer: a name that came from outside could step out of the folder.
        directory(for: package).appendingPathComponent((file.name as NSString).lastPathComponent)
    }

    static func isInstalled(_ package: ModelPackage) -> Bool {
        package.files.allSatisfy { FileManager.default.fileExists(atPath: path(for: package, file: $0).path) }
    }

    static func remove(_ package: ModelPackage) {
        try? FileManager.default.removeItem(at: directory(for: package))
    }

    /// Downloads whatever is missing. The completion runs on the main queue.
    func ensure(_ package: ModelPackage,
                progress: @escaping (Progress) -> Void,
                completion: @escaping (Result<Void, Failure>) -> Void) {
        guard ModelCatalog.isVerifiable(package) else {
            completion(.failure(.notVerifiable))
            return
        }
        let missing = package.files.filter {
            !FileManager.default.fileExists(atPath: ModelStore.path(for: package, file: $0).path)
        }
        if missing.isEmpty {
            completion(.success(()))
            return
        }

        DispatchQueue.global(qos: .utility).async {
            do {
                try FileManager.default.createDirectory(at: ModelStore.directory(for: package),
                                                        withIntermediateDirectories: true)
                for file in missing {
                    try self.download(file, of: package, progress: progress)
                }
                DispatchQueue.main.async { completion(.success(())) }
            } catch let failure as Failure {
                DispatchQueue.main.async { completion(.failure(failure)) }
            } catch {
                DispatchQueue.main.async { completion(.failure(.network(error.localizedDescription))) }
            }
        }
    }

    private func download(_ file: ModelFile, of package: ModelPackage,
                          progress: @escaping (Progress) -> Void) throws {
        guard let url = URL(string: file.url), ModelCatalog.isTrusted(url) else {
            throw Failure.untrustedURL
        }
        guard file.size <= ModelCatalog.maximumFileSize else { throw Failure.tooLarge }

        let destination = ModelStore.path(for: package, file: file)
        let part = destination.appendingPathExtension("part")
        let manager = FileManager.default

        var existing: Int64 = 0
        if let attributes = try? manager.attributesOfItem(atPath: part.path),
           let size = attributes[.size] as? Int64 {
            existing = size
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 60
        if existing > 0 { request.setValue("bytes=\(existing)-", forHTTPHeaderField: "Range") }

        let semaphore = DispatchSemaphore(value: 0)
        var thrown: Failure?

        let delegate = DownloadDelegate(
            part: part,
            expected: file.size,
            append: existing > 0,
            onProgress: { received in
                progress(Progress(received: received, total: file.size))
            },
            onFinish: { failure in
                thrown = failure
                semaphore.signal()
            }
        )
        let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
        session.dataTask(with: request).resume()
        semaphore.wait()
        session.invalidateAndCancel()

        if let thrown = thrown { throw thrown }

        // The checksum is checked before the file gets its real name: a native
        // library parses a model, and a substituted one gives exactly what a
        // substituted binary would.
        guard try checksum(of: part) == file.sha256.lowercased() else {
            try? manager.removeItem(at: part)
            throw Failure.checksumMismatch
        }
        try? manager.removeItem(at: destination)
        try manager.moveItem(at: part, to: destination)
    }

    private func checksum(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 4 * 1024 * 1024), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// Writes the body to the `.part` file as it arrives, so half a gigabyte never
/// sits in memory.
private final class DownloadDelegate: NSObject, URLSessionDataDelegate {

    private let part: URL
    private let expected: Int64
    private let append: Bool
    private let onProgress: (Int64) -> Void
    private let onFinish: (ModelStore.Failure?) -> Void

    private var handle: FileHandle?
    private var received: Int64 = 0
    private var failure: ModelStore.Failure?

    init(part: URL, expected: Int64, append: Bool,
         onProgress: @escaping (Int64) -> Void,
         onFinish: @escaping (ModelStore.Failure?) -> Void) {
        self.part = part
        self.expected = expected
        self.append = append
        self.onProgress = onProgress
        self.onFinish = onFinish
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard let http = response as? HTTPURLResponse else {
            failure = .network("no answer")
            completionHandler(.cancel)
            return
        }
        // A redirect may only lead to another trusted host.
        if let url = http.url, !ModelCatalog.isTrusted(url) {
            failure = .untrustedURL
            completionHandler(.cancel)
            return
        }
        // Resuming only works when the server honoured the range. Otherwise the
        // beginning would be appended to the remainder of the old attempt.
        var startFresh = !append
        if append && http.statusCode != 206 { startFresh = true }
        if http.statusCode != 200 && http.statusCode != 206 {
            failure = .network("HTTP \(http.statusCode)")
            completionHandler(.cancel)
            return
        }

        let manager = FileManager.default
        if startFresh {
            try? manager.removeItem(at: part)
            manager.createFile(atPath: part.path, contents: nil)
            received = 0
        } else if !manager.fileExists(atPath: part.path) {
            manager.createFile(atPath: part.path, contents: nil)
        } else if let attributes = try? manager.attributesOfItem(atPath: part.path),
                  let size = attributes[.size] as? Int64 {
            received = size
        }

        handle = try? FileHandle(forWritingTo: part)
        if !startFresh { handle?.seekToEndOfFile() }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        received += Int64(data.count)
        if received > ModelCatalog.maximumFileSize || (expected > 0 && received > expected + 1024) {
            failure = .tooLarge
            dataTask.cancel()
            return
        }
        handle?.write(data)
        onProgress(received)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        try? handle?.close()
        handle = nil
        if let failure = failure {
            onFinish(failure)
        } else if let error {
            onFinish(.network(error.localizedDescription))
        } else {
            onFinish(nil)
        }
    }
}
