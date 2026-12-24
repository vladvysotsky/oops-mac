import AppKit
import Foundation
import OopsCore

/// Message windows, with a badge by kind and a separate "what to do" line.
///
/// **Write new messages only through this.** A bare alert cannot offer a hint, a
/// detail to copy, or a way to report the problem — and those are what turn "it
/// does not work" into something that can be acted on.
enum Notice {

    enum Kind {
        case info, warning, error

        var alertStyle: NSAlert.Style {
            switch self {
            case .info: return .informational
            case .warning: return .warning
            case .error: return .critical
            }
        }
    }

    static func info(title: String, body: String, action: (String, () -> Void)? = nil) {
        show(.info, title: title, body: body, action: action)
    }

    static func warn(title: String, body: String, action: (String, () -> Void)? = nil) {
        show(.warning, title: title, body: body, action: action)
    }

    static func error(title: String, body: String, details: String? = nil) {
        show(.error, title: title, body: body, details: details)
    }

    static func show(_ kind: Kind, title: String, body: String,
                     details: String? = nil, action: (String, () -> Void)? = nil) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { show(kind, title: title, body: body, details: details, action: action) }
            return
        }

        let alert = NSAlert()
        alert.alertStyle = kind.alertStyle
        alert.messageText = title
        alert.informativeText = body
        if let action { alert.addButton(withTitle: action.0) }
        alert.addButton(withTitle: L10n.t(action == nil ? "common.close" : "common.notNow"))
        if details != nil { alert.addButton(withTitle: L10n.t("common.copy")) }

        // A program that lives in the menu bar has no window of its own to show
        // this over, and without activation the alert appears behind whatever is
        // in front.
        NSApp.activate(ignoringOtherApps: true)
        let answer = alert.runModal()

        if answer == .alertFirstButtonReturn, let action {
            action.1()
            return
        }
        if let details, answer == .alertThirdButtonReturn
            || (action == nil && answer == .alertSecondButtonReturn) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(details, forType: .string)
        }
    }

    /// The handler for a failure nobody expected. It names what happened rather
    /// than disappearing, because a program that vanishes from the menu bar
    /// without a word is a program that is simply "broken".
    static func crash(_ exception: NSException) {
        let details = ([exception.name.rawValue, exception.reason ?? ""]
            + exception.callStackSymbols.prefix(20)).joined(separator: "\n")
        error(title: L10n.t("crash.title"),
              body: L10n.t("crash.body") + "\n\n" + L10n.t("crash.hint"),
              details: details)
    }
}
