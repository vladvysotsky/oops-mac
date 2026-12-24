import AppKit
import OopsCore
import SwiftUI

/// The snippet editor.
///
/// Expansion is off while this window is open, or typing a trigger into a field
/// here would expand it. The hotkeys stay ON: the layout gets mixed up in these
/// fields like anywhere else, and that is what the program is for.
struct SnippetsView: View {

    @EnvironmentObject private var controller: Controller
    @State private var selection: UUID?
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.t("snippets.title")).font(.title3).bold()
                Text(L10n.t("snippets.hint")).font(.caption).foregroundStyle(.secondary)
            }
            .padding(16)

            Divider()

            if controller.settings.snippets.isEmpty {
                Text(L10n.t("snippets.empty"))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(selection: $selection) {
                    ForEach($controller.settings.snippets) { $snippet in
                        VStack(alignment: .leading, spacing: 4) {
                            TextField(L10n.t("snippets.trigger"), text: $snippet.trigger)
                                .font(.system(.body, design: .monospaced))
                            TextField(L10n.t("snippets.text"), text: $snippet.text, axis: .vertical)
                                .lineLimit(1...4)
                        }
                        .padding(.vertical, 4)
                        .tag(snippet.id)
                    }
                }
            }

            if let problem {
                Text(L10n.t(problem))
                    .font(.caption).foregroundStyle(.red)
                    .padding(.horizontal, 16)
            }

            Divider()

            HStack {
                Button(L10n.t("snippets.add")) {
                    controller.settings.snippets.append(Snippet(trigger: "", text: ""))
                }
                Button(L10n.t("snippets.remove")) {
                    controller.settings.snippets.removeAll { $0.id == selection }
                    selection = nil
                    validateAndSave()
                }
                .disabled(selection == nil)
                Spacer()
                Button(L10n.t("common.save")) { validateAndSave() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(minWidth: 560, minHeight: 440)
        .onAppear { controller.setRecordingShortcut(false) }
        .onDisappear { validateAndSave() }
    }

    /// The editor refuses two triggers on the same keys — otherwise one of them
    /// would simply never fire, with nothing to say why.
    private func validateAndSave() {
        problem = nil
        let pair = LayoutConverter.pair

        for snippet in controller.settings.snippets where !snippet.trigger.isEmpty {
            if !SnippetMatcher.isValidTrigger(snippet.trigger) {
                problem = "snippets.err.whitespace"
                return
            }
        }

        var seen = Set<String>()
        for snippet in controller.settings.snippets where !snippet.trigger.isEmpty {
            let key = SnippetMatcher.key(snippet.trigger, pair: pair)
            if seen.contains(key) {
                problem = "snippets.err.duplicate"
                return
            }
            seen.insert(key)
        }

        controller.save()
    }
}

/// The snippet list on a shortcut, for snippets whose abbreviation has been
/// forgotten. Filter by trigger or by text; Enter inserts.
struct SnippetPickerView: View {

    let snippets: [Snippet]
    let finish: (String?) -> Void

    @State private var query = ""
    @State private var selection: UUID?

    var body: some View {
        VStack(spacing: 0) {
            TextField(L10n.t("snippets.picker.search"), text: $query)
                .textFieldStyle(.roundedBorder)
                .padding(12)
                .onSubmit { insertSelected() }

            Divider()

            if filtered.isEmpty {
                Text(L10n.t("snippets.picker.empty"))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(filtered, id: \.id, selection: $selection) { snippet in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(snippet.trigger).font(.system(.body, design: .monospaced))
                        Text(snippet.text).font(.caption).foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    .tag(snippet.id)
                    .onTapGesture(count: 2) { finish(snippet.text) }
                }
            }

            Divider()

            HStack {
                Button(L10n.t("common.cancel")) { finish(nil) }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(L10n.t("common.ok")) { insertSelected() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(filtered.isEmpty)
            }
            .padding(12)
        }
        .frame(minWidth: 460, minHeight: 360)
    }

    private var filtered: [Snippet] {
        let pair = LayoutConverter.pair
        return snippets.filter { SnippetMatcher.fits($0, query: query, pair: pair) }
    }

    private func insertSelected() {
        let chosen = filtered.first { $0.id == selection } ?? filtered.first
        finish(chosen?.text)
    }
}
