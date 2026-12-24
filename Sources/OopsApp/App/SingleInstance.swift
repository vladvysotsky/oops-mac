import AppKit
import Foundation
import OopsCore

/// Only one copy of the program may run.
///
/// Two copies mean two taps on the same keyboard, and they get in each other's
/// way exactly as a rival switcher does — every rewrite happens twice. macOS
/// does not launch a second copy of the same bundle from the Finder, but it
/// happily runs one from a terminal, which is how it happens during development
/// and after an update that left an old copy behind.
enum SingleInstance {

    /// Returns false when another copy is already running — the caller then quits.
    static func claim() -> Bool {
        guard let identifier = Bundle.main.bundleIdentifier else { return true }
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: identifier)
            .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
        guard let first = others.first else { return true }

        // The copy that is already there is the one that keeps working: bringing
        // it forward is more useful than a message about it.
        first.activate(options: [])
        return false
    }
}

/// The "report a problem" link, with what a report needs already in it.
///
/// On Windows this is a window with a form. Here the same job is done by the
/// issue page with the body pre-filled: the version and the system are the two
/// things a report is useless without and that nobody remembers to include.
///
/// **Nothing about what was typed goes into it.** The program sees everything,
/// and the only thing that makes it usable is that it keeps none of it.
enum Feedback {

    static func open() {
        let system = ProcessInfo.processInfo.operatingSystemVersion
        let body = """
        <!-- Что происходит / What happens: -->


        <!-- Что ожидалось / What was expected: -->


        ---
        oops \(AppInfo.version), macOS \(system.majorVersion).\(system.minorVersion).\(system.patchVersion)
        Доступ к клавиатуре / keyboard access: \(Permissions.hasAccessibility ? "да / yes" : "нет / no")
        """

        var components = URLComponents(string: AppInfo.issuesURL)
        components?.queryItems = [URLQueryItem(name: "body", value: body)]
        guard let url = components?.url, UpdateChecker.isTrusted(url) else { return }
        NSWorkspace.shared.open(url)
    }
}
