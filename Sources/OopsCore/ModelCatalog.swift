import Foundation

/// One file of a model package.
public struct ModelFile: Equatable {
    public let name: String
    public let url: String
    /// SHA-256 of the file **as published**. Empty means "not measured yet", and
    /// the store refuses to install such a file.
    public let sha256: String
    public let size: Int64

    public init(name: String, url: String, sha256: String, size: Int64) {
        self.name = name
        self.url = url
        self.sha256 = sha256
        self.size = size
    }
}

/// A set of files that make up one model.
public struct ModelPackage: Equatable {
    public let id: String
    public let displayName: String
    public let files: [ModelFile]

    public init(id: String, displayName: String, files: [ModelFile]) {
        self.id = id
        self.displayName = displayName
        self.files = files
    }

    public var totalSize: Int64 { files.reduce(0) { $0 + $1.size } }
}

/// Which models the program can fetch, and the rules for fetching them.
///
/// This is the second place where external data reaches the disk, and the rules
/// are the same as for an update: a host from a **closed list** over HTTPS, a
/// mandatory SHA-256 check **before** the file gets its real name, the file name
/// taken from the package description rather than from the server's answer, and a
/// size cap. A model is not executed, but a native library parses it — and a
/// corrupted or substituted file there gives exactly what a substituted binary
/// would.
public enum ModelCatalog {

    /// Speech recognition. Whisper rather than the smaller models that are faster
    /// on Apple Silicon: Whisper is the more reliable of them on Russian, and
    /// Russian is the primary language here.
    public static let voice = ModelPackage(
        id: "whisper-small",
        displayName: "Whisper small",
        files: [
            ModelFile(
                name: "ggml-small.bin",
                url: "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small.bin",
                // MEASURED, NEVER INVENTED. A checksum taken from the same answer
                // as the file vouches for nothing, and one written from memory
                // vouches for less than that. Fill it in with
                // `tools/model-hash.sh <url>`, which downloads the file and
                // prints the line to paste here.
                sha256: "",
                size: 487_601_967
            )
        ]
    )

    /// The hosts a model may come from. Nothing else is accepted, whatever a
    /// redirect says.
    public static let trustedHosts = [
        "huggingface.co",
        "cdn-lfs.huggingface.co",
        "cdn-lfs-us-1.hf.co",
        "github.com",
        "objects.githubusercontent.com"
    ]

    /// Four gigabytes is more than any model here, and a cap stops a server that
    /// answers with an endless stream from filling the disk.
    public static let maximumFileSize: Int64 = 4 * 1024 * 1024 * 1024

    public static func isTrusted(_ string: String) -> Bool {
        guard let url = URL(string: string) else { return false }
        return isTrusted(url)
    }

    public static func isTrusted(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else { return false }
        return trustedHosts.contains(host) || trustedHosts.contains { host.hasSuffix("." + $0) }
    }

    /// Is this package ready to be fetched at all? A file with no measured
    /// checksum is not — and saying so is better than downloading half a
    /// gigabyte that cannot be verified.
    public static func isVerifiable(_ package: ModelPackage) -> Bool {
        !package.files.isEmpty && package.files.allSatisfy {
            $0.sha256.count == 64 && isTrusted($0.url) && $0.size > 0 && $0.size <= maximumFileSize
        }
    }
}
