import AppKit
import OopsCore
import SwiftUI

/// The menu behind the icon.
///
/// The first item shows the state as a coloured dot, not a check mark: a check
/// next to "Enabled" reads as "click to enable" rather than answering "is it
/// working".
struct MenuBarContent: View {

    @EnvironmentObject private var controller: Controller

    // SwiftUI builds at most ten views in one block, and this menu holds more —
    // hence the groups. They change nothing about how it looks.
    var body: some View {
        Group {
            Text("\(dot) oops — \(stateText)")

            if !controller.hasAccessibility {
                Button(L10n.t("permission.open")) {
                    Permissions.requestAccessibility()
                    Permissions.openAccessibilitySettings()
                }
            }

            Divider()

            Button(controller.isEnabled ? L10n.t("menu.state.off") : L10n.t("menu.enabled")) {
                controller.setEnabled(!controller.isEnabled)
            }

            if controller.pausedUntil != nil {
                Button(L10n.t("menu.resume")) { controller.resume() }
            } else {
                Menu(L10n.t("menu.pause")) {
                    Button(L10n.t("menu.pause.15")) { controller.pause(minutes: 15) }
                    Button(L10n.t("menu.pause.60")) { controller.pause(minutes: 60) }
                    Button(L10n.t("menu.pause.180")) { controller.pause(minutes: 180) }
                }
            }
        }

        Group {
            Divider()

            Button(L10n.t("menu.snippets")) { Windows.shared.openSnippets() }
            Button(L10n.t("menu.settings")) { Windows.shared.openSettings() }

            Divider()

            if let update = controller.availableUpdate {
                // A background check never opens a window — it turns this item
                // into the answer, which survives a notification nobody saw.
                Button(L10n.t("menu.update.install", update.version)) {
                    NSWorkspace.shared.open(update.pageURL)
                }
            } else {
                Button(L10n.t("menu.update")) { controller.checkForUpdates(announce: true) }
            }
            Button(L10n.t("menu.news")) { Windows.shared.openWhatsNew() }
            Button(L10n.t("menu.feedback")) {
                if let url = URL(string: AppInfo.issuesURL) { NSWorkspace.shared.open(url) }
            }
            Button(L10n.t("menu.about")) { Windows.shared.openAbout() }

            Divider()

            Button(L10n.t("menu.quit")) { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
    }

    private var dot: String {
        if !controller.hasAccessibility { return "🔴" }
        if controller.pausedUntil != nil { return "🟠" }
        return controller.isEnabled ? "🟢" : "⚪️"
    }

    private var stateText: String {
        if !controller.hasAccessibility { return L10n.t("permission.title") }
        if let until = controller.pausedUntil {
            return L10n.t("menu.state.paused", Self.clock.string(from: until))
        }
        return controller.isEnabled ? L10n.t("menu.state.on") : L10n.t("menu.state.off")
    }

    private static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter
    }()
}
