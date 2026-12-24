import Foundation
import OopsCore

/// Checking for a new version.
///
/// **The program does not install updates itself.** On Windows it downloads the
/// installer and verifies it against the release's SHA-256 before running it,
/// because nothing else would. On macOS the signature and the notarisation are
/// checked by the system itself when a signed package is opened, and an updater
/// that worked around that would be the one place in this program where data
/// from the network turns into executable code. So the check ends with a link.
///
/// The invariant that does hold: the URL is accepted only over HTTPS and only
/// from github.com.
enum UpdateChecker {

    struct Release {
        let version: String
        let pageURL: URL
    }

    enum Failure: Error {
        case network(String)
        case untrusted
    }

    private static let endpoint = URL(string: "https://api.github.com/repos/vladvysotsky/oops-mac/releases/latest")!

    /// Is this a URL we are prepared to send a person to? Anything can be opened
    /// through `NSWorkspace` — a file, a network share — so every URL that comes
    /// from outside is checked before it is used.
    static func isTrusted(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else { return false }
        return host == "github.com" || host.hasSuffix(".github.com") || host.hasSuffix(".githubusercontent.com")
    }

    /// Asks GitHub for the latest release. Returns nil when there is nothing
    /// newer than what is running.
    static func check(_ completion: @escaping (Result<Release?, Failure>) -> Void) {
        var request = URLRequest(url: endpoint)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("oops-mac/\(AppInfo.version)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        URLSession.shared.dataTask(with: request) { data, _, error in
            if let error {
                completion(.failure(.network(error.localizedDescription)))
                return
            }
            guard let data,
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = object["tag_name"] as? String
            else {
                completion(.failure(.network("unexpected answer")))
                return
            }

            let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
            let page = (object["html_url"] as? String).flatMap(URL.init(string:))
                ?? URL(string: AppInfo.releasesURL)!
            guard isTrusted(page) else {
                completion(.failure(.untrusted))
                return
            }

            if Changelog.compare(version, AppInfo.version) > 0 {
                completion(.success(Release(version: version, pageURL: page)))
            } else {
                completion(.success(nil))
            }
        }.resume()
    }

    /// How long to wait between background checks. The program lives in the menu
    /// bar for weeks, so checking once at startup meant a new version went
    /// unnoticed until somebody looked by hand.
    static let interval: TimeInterval = 6 * 60 * 60

    static func isDue(_ settings: AppSettings, now: Date = Date()) -> Bool {
        guard settings.autoCheckUpdates else { return false }
        guard let last = settings.lastUpdateCheck else { return true }
        return now.timeIntervalSince(last) >= interval
    }
}
