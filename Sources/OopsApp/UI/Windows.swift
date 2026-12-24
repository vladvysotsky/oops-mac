import AppKit
import Foundation
import OopsCore
import SwiftUI

/// Every window the program can open, kept in one place.
///
/// A menu-bar program has no main window, so each of these is an ordinary
/// `NSWindow` hosting a SwiftUI view. They are remembered by name: opening the
/// settings twice has to bring the same window forward, not stack two of them.
final class Windows {

    enum SettingsTab: String {
        case general, hotkeys, behaviour
    }

    static let shared = Windows()

    private var windows: [String: NSWindow] = [:]

    private init() {}

    // MARK: - The ones with a single instance

    func openSettings(tab: SettingsTab = .general) {
        let view = SettingsView(tab: tab).environmentObject(Controller.shared)
        open("settings", title: L10n.t("settings.title"), size: NSSize(width: 620, height: 560),
             view: AnyView(view))
    }

    func openWelcome() {
        let view = WelcomeView { [weak self] in
            Controller.shared.settings.firstRunCompleted = true
            Controller.shared.save()
            self?.close("welcome")
        }.environmentObject(Controller.shared)
        open("welcome", title: L10n.t("welcome.title"), size: NSSize(width: 620, height: 640),
             view: AnyView(view))
    }

    func openWhatsNew() {
        open("whatsnew", title: L10n.t("whatsnew.title"), size: NSSize(width: 620, height: 520),
             view: AnyView(WhatsNewView()))
    }

    func openSnippets() {
        let view = SnippetsView().environmentObject(Controller.shared)
        open("snippets", title: L10n.t("snippets.title"), size: NSSize(width: 640, height: 520),
             view: AnyView(view))
    }

    func openAbout() {
        open("about", title: L10n.t("menu.about"), size: NSSize(width: 460, height: 280),
             view: AnyView(AboutView()))
    }

    // MARK: - The ones that answer and go away

    /// The snippet list, for snippets whose abbreviation has been forgotten.
    /// The window takes focus, so the application the text belongs to was
    /// remembered before it opened and is brought back before anything is typed.
    func openSnippetPicker(settings: AppSettings, insert: @escaping (String) -> Void) {
        // Expansion is suspended while the list is open, or a trigger typed into
        // the search box would expand there.
        Controller.shared.setRecordingShortcut(true)
        let view = SnippetPickerView(snippets: settings.snippets) { [weak self] text in
            self?.close("picker")
            Controller.shared.setRecordingShortcut(false)
            if let text { insert(text) }
        }
        open("picker", title: L10n.t("snippets.picker.title"), size: NSSize(width: 520, height: 420),
             view: AnyView(view))
    }

    func openReplace(selection: String, apply: @escaping (String) -> Void) {
        Controller.shared.setRecordingShortcut(true)
        let view = ReplaceView(original: selection) { [weak self] replaced in
            self?.close("replace")
            Controller.shared.setRecordingShortcut(false)
            if let replaced { apply(replaced) }
        }
        open("replace", title: L10n.t("replace.title"), size: NSSize(width: 640, height: 580),
             view: AnyView(view))
    }

    // MARK: - Plumbing

    private func open(_ key: String, title: String, size: NSSize, view: AnyView) {
        if let existing = windows[key] {
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                              styleMask: [.titled, .closable, .miniaturizable],
                              backing: .buffered,
                              defer: false)
        window.title = title
        window.contentView = NSHostingView(rootView: view)
        window.isReleasedWhenClosed = false
        window.center()
        window.delegate = WindowCloser.shared

        windows[key] = window
        WindowCloser.shared.register(window) { [weak self] in
            self?.windows.removeValue(forKey: key)
            // Whatever a window suspended, it un-suspends when it goes away:
            // otherwise closing the replace dialog with its red button would
            // leave the hotkeys off for good.
            Controller.shared.setRecordingShortcut(false)
            Controller.shared.setProbing(false)
        }

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func close(_ key: String) {
        windows[key]?.close()
        windows.removeValue(forKey: key)
    }
}

/// One delegate for every window, so each one can report that it closed.
final class WindowCloser: NSObject, NSWindowDelegate {

    static let shared = WindowCloser()

    private var handlers: [ObjectIdentifier: () -> Void] = [:]

    func register(_ window: NSWindow, onClose: @escaping () -> Void) {
        handlers[ObjectIdentifier(window)] = onClose
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        let key = ObjectIdentifier(window)
        handlers[key]?()
        handlers.removeValue(forKey: key)
    }
}
