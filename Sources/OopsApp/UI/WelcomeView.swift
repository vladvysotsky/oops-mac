import AppKit
import OopsCore
import SwiftUI

/// The first-run wizard.
///
/// Two pages: how the model works, and keyboard access. Without an explanation
/// of the model the program appears to do nothing — it has no window and fixes
/// nothing by itself — and without Accessibility it really does nothing, which is
/// exactly the failure this exists to prevent.
struct WelcomeView: View {

    @EnvironmentObject private var controller: Controller
    @State private var page = 0
    @State private var hasAccess = Permissions.hasAccessibility
    @State private var pollTimer: Timer?

    let finish: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t("welcome.title")).font(.title2).bold()
                Text(L10n.t("welcome.subtitle")).foregroundStyle(.secondary)
            }
            .padding(20)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if page == 0 { howItWorks } else { access }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()

            HStack {
                if page > 0 {
                    Button(L10n.t("common.back")) { page -= 1 }
                }
                Spacer()
                if page == 0 {
                    Button(L10n.t("common.next")) { page = 1 }
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button(L10n.t("common.done")) { finish() }
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(16)
        }
        .frame(minWidth: 560, minHeight: 560)
        .onAppear {
            // The wizard is also where the system prompt is asked for, once.
            Permissions.requestAccessibility()
            pollTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
                hasAccess = Permissions.hasAccessibility
            }
        }
        .onDisappear {
            pollTimer?.invalidate()
            pollTimer = nil
        }
    }

    private var howItWorks: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.t("welcome.section.how")).font(.caption).foregroundStyle(.secondary)
            Text(L10n.t("welcome.how.p1"))
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.t("welcome.example.typed"))
                Text(L10n.t("welcome.example.first"))
                Text(L10n.t("welcome.example.second"))
            }
            .font(.system(.body, design: .monospaced))
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))

            Text(L10n.t("welcome.how.p2"))
            Text(L10n.t("welcome.how.selection"))
            Text(L10n.t("welcome.how.clipboard")).foregroundStyle(.secondary)

            Divider()

            Text(L10n.t("welcome.section.hotkeys")).font(.caption).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 6) {
                shortcut("hotkey.layout", controller.settings.layoutHotkey)
                shortcut("hotkey.case", controller.settings.caseHotkey)
                shortcut("hotkey.translate", controller.settings.translateHotkey)
                shortcut("hotkey.voice", controller.settings.voiceHotkey)
                shortcut("hotkey.replace", controller.settings.replaceHotkey)
                shortcut("hotkey.snippets", controller.settings.snippetsHotkey)
            }
            Text(L10n.t("welcome.hotkeys.subtitle")).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var access: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.t("welcome.section.access")).font(.caption).foregroundStyle(.secondary)
            Text(L10n.t("welcome.access.body"))

            HStack(spacing: 8) {
                Image(systemName: hasAccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(hasAccess ? .green : .orange)
                Text(hasAccess ? L10n.t("welcome.access.granted") : L10n.t("welcome.access.missing"))
            }

            if !hasAccess {
                Button(L10n.t("welcome.access.open")) {
                    Permissions.requestAccessibility()
                    Permissions.openAccessibilitySettings()
                }
                Text(L10n.t("welcome.access.restart")).font(.caption).foregroundStyle(.secondary)
            }

            Divider()

            Text(L10n.t("welcome.section.startup")).font(.caption).foregroundStyle(.secondary)
            Toggle(L10n.t("settings.launchAtLogin"), isOn: Binding(
                get: { LoginItem.isEnabled },
                set: { wanted in
                    if let error = LoginItem.set(wanted) {
                        Notice.warn(title: L10n.t("settings.launchAtLogin"), body: error)
                    }
                }
            ))
            Text(L10n.t("welcome.note.menubar")).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func shortcut(_ key: String, _ hotkey: Hotkey) -> some View {
        HStack {
            Text(L10n.t(key))
            Spacer()
            Text(hotkey.display)
                .font(.system(.body, design: .monospaced))
                .padding(.horizontal, 8).padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.secondary.opacity(0.15)))
        }
    }
}

/// "What's new": every version, and what appeared in it.
struct WhatsNewView: View {

    @State private var selected: String? = Changelog.entries.first?.version

    var body: some View {
        HSplitView {
            List(Changelog.entries, id: \.version, selection: $selected) { entry in
                Text(entry.version).tag(entry.version)
            }
            .frame(minWidth: 120, maxWidth: 160)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(L10n.t("whatsnew.hint")).font(.caption).foregroundStyle(.secondary)
                    ForEach(items, id: \.self) { item in
                        HStack(alignment: .top, spacing: 8) {
                            Text("•")
                            Text(item)
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(minWidth: 560, minHeight: 440)
    }

    private var items: [String] {
        let entry = selected.flatMap { Changelog.entry(for: $0) } ?? Changelog.entries.first
        return entry?.items.map { $0.text } ?? []
    }
}

struct AboutView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("oops").font(.largeTitle).bold()
            Text(L10n.t("about.version", AppInfo.version)).foregroundStyle(.secondary)
            Text(L10n.t("about.body"))
            Link(AppInfo.repository, destination: URL(string: AppInfo.repository)!)
        }
        .padding(24)
        .frame(minWidth: 420, alignment: .leading)
    }
}
