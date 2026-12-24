import AppKit
import OopsCore
import SwiftUI

/// The program itself: a menu-bar application and nothing else.
///
/// `MenuBarExtra` is the macOS answer to `NotifyIcon`. There is no main window
/// and no Dock icon (`LSUIElement` in the bundle's Info.plist): the program is a
/// pair of shortcuts, and a window would only be in the way.
// The type is deliberately not called `OopsApp`: a type with the same name as
// its module makes every mention of the module inside it ambiguous.
@main
struct MenuBarApp: App {

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @ObservedObject private var controller = Controller.shared

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent().environmentObject(controller)
        } label: {
            // The icon says what state the program is in before the menu is even
            // opened: working, paused, or switched off.
            Image(systemName: icon)
        }
    }

    private var icon: String {
        if controller.isRecording { return "mic.fill" }
        if controller.pausedUntil != nil { return "keyboard.badge.ellipsis" }
        if !controller.isEnabled || !controller.hasAccessibility { return "keyboard.badge.exclamationmark" }
        return "keyboard"
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A failure nobody expected must say what happened rather than taking the
        // program out of the menu bar without a word.
        NSSetUncaughtExceptionHandler { exception in
            Notice.crash(exception)
        }

        // Two copies mean two taps on the same keyboard, and every rewrite
        // happens twice.
        guard SingleInstance.claim() else {
            NSApp.terminate(nil)
            return
        }

        let controller = Controller.shared
        controller.start()

        // The first-run wizard comes before anything else: without an
        // explanation of the model — and without Accessibility — the program
        // appears to do nothing and is taken for broken.
        if !controller.settings.firstRunCompleted {
            Windows.shared.openWelcome()
        } else if !Changelog.since(controller.settings.lastSeenVersion).isEmpty {
            Windows.shared.openWhatsNew()
        }

        // The version is remembered on every start, even when the window was not
        // shown — otherwise it would pop up again and again.
        if controller.settings.lastSeenVersion != AppInfo.version {
            controller.settings.lastSeenVersion = AppInfo.version
            controller.save()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        Controller.shared.shutdown()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // The windows are not the program. Closing the settings must not quit it.
        false
    }
}
