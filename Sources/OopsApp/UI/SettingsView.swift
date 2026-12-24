import AppKit
import OopsCore
import SwiftUI

/// The settings window: three tabs, and the probe where it is needed.
///
/// The probe lives next to the shortcuts: it is wanted exactly when one is
/// silent and is being changed. A silent shortcut is indistinguishable from a
/// broken program — without that little card the cause has to be guessed.
struct SettingsView: View {

    @EnvironmentObject private var controller: Controller
    @State var tab: Windows.SettingsTab
    @State private var downloading = false
    @State private var progress: Double = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                Text(L10n.t("settings.tab.general")).tag(Windows.SettingsTab.general)
                Text(L10n.t("settings.tab.hotkeys")).tag(Windows.SettingsTab.hotkeys)
                Text(L10n.t("settings.tab.behaviour")).tag(Windows.SettingsTab.behaviour)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(16)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch tab {
                    case .general: general
                    case .hotkeys: hotkeys
                    case .behaviour: behaviour
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onChange(of: tab) { _ in controller.setProbing(tab == .hotkeys) }
        .onAppear { controller.setProbing(tab == .hotkeys) }
        .onDisappear { controller.setProbing(false) }
    }

    // MARK: - General

    private var general: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !controller.hasAccessibility {
                card {
                    Text(L10n.t("permission.title")).font(.headline)
                    Text(L10n.t("permission.body"))
                    Text(L10n.t("permission.hint")).foregroundStyle(.secondary)
                    Button(L10n.t("permission.open")) {
                        Permissions.requestAccessibility()
                        Permissions.openAccessibilitySettings()
                    }
                }
            }

            Toggle(L10n.t("settings.launchAtLogin"), isOn: Binding(
                get: { LoginItem.isEnabled },
                set: { wanted in
                    if let error = LoginItem.set(wanted) {
                        Notice.warn(title: L10n.t("settings.launchAtLogin"), body: error)
                    }
                }
            ))
            Text(L10n.t("settings.launchAtLogin.hint"))
                .font(.caption).foregroundStyle(.secondary)

            Picker(L10n.t("settings.language"), selection: binding(\.language)) {
                Text(L10n.t("settings.language.auto")).tag("auto")
                Text("Русский").tag("ru")
                Text("English").tag("en")
            }

            Picker(L10n.t("settings.theme"), selection: binding(\.theme)) {
                Text(L10n.t("settings.theme.auto")).tag("auto")
                Text(L10n.t("settings.theme.light")).tag("light")
                Text(L10n.t("settings.theme.dark")).tag("dark")
            }

            Toggle(L10n.t("settings.autoUpdate"), isOn: binding(\.autoCheckUpdates))

            Toggle(L10n.t("settings.verboseLog"), isOn: binding(\.verboseLog))
            Text(L10n.t("settings.verboseLog.hint"))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: - Shortcuts

    private var hotkeys: some View {
        VStack(alignment: .leading, spacing: 18) {
            HotkeyField(titleKey: "hotkey.layout", hintKey: "hotkey.layout.hint",
                        hotkey: binding(\.layoutHotkey)) { _ in controller.save() }
            HotkeyField(titleKey: "hotkey.case", hintKey: "hotkey.case.hint",
                        hotkey: binding(\.caseHotkey)) { _ in controller.save() }
            HotkeyField(titleKey: "hotkey.translate", hintKey: "hotkey.case.translate.hint",
                        hotkey: binding(\.translateHotkey)) { _ in controller.save() }
            HotkeyField(titleKey: "hotkey.voice", hintKey: "hotkey.voice.hint",
                        hotkey: binding(\.voiceHotkey)) { _ in controller.save() }
            HotkeyField(titleKey: "hotkey.replace", hintKey: nil,
                        hotkey: binding(\.replaceHotkey)) { _ in controller.save() }
            HotkeyField(titleKey: "hotkey.snippets", hintKey: nil,
                        hotkey: binding(\.snippetsHotkey)) { _ in controller.save() }

            card {
                Text(L10n.t("settings.probe")).font(.headline)
                Text(L10n.t("settings.probe.hint"))
                    .font(.caption).foregroundStyle(.secondary)
                Text(controller.probeText.isEmpty ? L10n.t("settings.probe.waiting") : controller.probeText)
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
            }
        }
    }

    // MARK: - Behaviour

    // Split in three because SwiftUI builds at most ten views in one block.
    private var behaviour: some View {
        VStack(alignment: .leading, spacing: 18) {
            layoutPair
            words
            Divider()
            translation
            Divider()
            voice
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 18) {
            Toggle(L10n.t("settings.smartWords"), isOn: binding(\.smartWordSelection))
            Text(L10n.t("settings.smartWords.hint"))
                .font(.caption).foregroundStyle(.secondary)

            Toggle(L10n.t("settings.charByChar"), isOn: binding(\.charByCharTyping))
            Text(L10n.t("settings.charByChar.hint"))
                .font(.caption).foregroundStyle(.secondary)

            Stepper(L10n.t("settings.idleTimeout") + ": "
                    + L10n.t("settings.seconds", controller.settings.bufferIdleTimeoutSeconds),
                    value: binding(\.bufferIdleTimeoutSeconds), in: 5...600, step: 5)
            Text(L10n.t("settings.idleTimeout.hint"))
                .font(.caption).foregroundStyle(.secondary)

            Stepper(L10n.t("settings.expandWindow") + ": "
                    + L10n.t("settings.seconds", controller.settings.expandWindowSeconds),
                    value: binding(\.expandWindowSeconds), in: 1...10)
            Text(L10n.t("settings.expandWindow.hint"))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private var translation: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(L10n.t("settings.translation"), isOn: binding(\.translationEnabled))
            Text(L10n.t("settings.translation.hint"))
                .font(.caption).foregroundStyle(.secondary)
            if #available(macOS 15, *) {
                EmptyView()
            } else {
                // The feature stays visible on 13 and 14 and says what it needs:
                // hiding it would leave somebody looking for it with no answer.
                Text(L10n.t("translate.unavailable"))
                    .font(.caption).foregroundStyle(.orange)
            }
        }
    }

    private var voice: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L10n.t("settings.voice")).font(.headline)
            Toggle(L10n.t("settings.voice.pushToTalk"), isOn: binding(\.voicePushToTalk))
            Text(L10n.t("settings.voice.pushToTalk.hint"))
                .font(.caption).foregroundStyle(.secondary)
            Toggle(L10n.t("settings.voice.liveText"), isOn: binding(\.voiceLiveText))
            Stepper(L10n.t("settings.voice.max") + ": "
                    + L10n.t("settings.seconds", controller.settings.voiceMaxSeconds),
                    value: binding(\.voiceMaxSeconds), in: 10...600, step: 10)
            voiceModel
        }
    }

    /// The model: half a gigabyte, so it is fetched on a click and never behind
    /// anybody's back. The checksum is measured, not invented, so until it is
    /// filled in the store refuses — and says which of the two things is missing
    /// rather than failing like a broken shortcut.
    private var voiceModel: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let refusal = controller.dictationRefusalKey {
                Text(L10n.t(refusal))
                    .font(.caption).foregroundStyle(.orange)
                if refusal == "voice.err.noModel" {
                    HStack(spacing: 10) {
                        Button(L10n.t("voice.model.download", "488 MB")) { downloadModel() }
                            .disabled(downloading)
                        if downloading {
                            Text(L10n.t("voice.model.progress", Int(progress * 100)))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                Text(L10n.t("voice.model.ready"))
                    .font(.caption).foregroundStyle(.secondary)
                Button(L10n.t("voice.model.remove")) {
                    ModelStore.remove(ModelCatalog.voice)
                }
            }
        }
    }

    private func downloadModel() {
        downloading = true
        progress = 0
        ModelStore.shared.ensure(ModelCatalog.voice, progress: { update in
            DispatchQueue.main.async { progress = update.fraction }
        }, completion: { result in
            downloading = false
            if case .failure(let failure) = result {
                Notice.warn(title: L10n.t("settings.voice"),
                            body: failure.errorDescription ?? "\(failure)")
            }
        })
    }

    /// The pair is shown from two installed layouts up. With two there is nothing
    /// to choose, but hiding the rows until a third was added meant the feature
    /// could not be found at all.
    private var layoutPair: some View {
        let layouts = controller.installedLayouts()
        return VStack(alignment: .leading, spacing: 8) {
            Text(L10n.t("settings.layoutPair")).font(.headline)
            if layouts.count < 2 {
                Text(L10n.t("settings.layoutPair.one"))
                    .font(.caption).foregroundStyle(.orange)
            } else {
                Picker("1", selection: binding(\.layoutFirst)) {
                    ForEach(layouts, id: \.id) { layout in
                        Text(layout.displayName).tag(layout.id)
                    }
                }
                Picker("2", selection: binding(\.layoutSecond)) {
                    ForEach(layouts, id: \.id) { layout in
                        Text(layout.displayName).tag(layout.id)
                    }
                }
                if controller.settings.layoutFirst == controller.settings.layoutSecond
                    && !controller.settings.layoutFirst.isEmpty {
                    Text(L10n.t("settings.layoutPair.same"))
                        .font(.caption).foregroundStyle(.red)
                }
            }
            Text(L10n.t("settings.layoutPair.hint"))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: - Plumbing

    /// Every change applies on the spot and is written to the file: a window that
    /// has to be confirmed before a shortcut works is a window that gets closed
    /// with the shortcut still broken.
    private func binding<Value>(_ path: WritableKeyPath<AppSettings, Value>) -> Binding<Value> {
        Binding(
            get: { controller.settings[keyPath: path] },
            set: { value in
                controller.settings[keyPath: path] = value
                controller.save()
            }
        )
    }

    @ViewBuilder
    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) { content() }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.08)))
    }
}
