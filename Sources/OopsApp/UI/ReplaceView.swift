import AppKit
import OopsCore
import SwiftUI

/// Find and replace in the selected text — plain and by regular expression, with
/// ready-made rules and building blocks.
///
/// **The preview is computed from the ORIGINAL text**, which makes "apply twice"
/// impossible by construction. The original is read before this window opens,
/// because the window takes focus and a focused window has no selection to read.
struct ReplaceView: View {

    let original: String
    let finish: (String?) -> Void

    @State private var rule = ReplaceRule(find: "", replace: "")
    @State private var result = ReplaceResult(text: "", count: 0, error: nil)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                TextField(L10n.t("replace.find"), text: $rule.find)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                TextField(L10n.t("replace.replace"), text: $rule.replace)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))

                HStack(spacing: 16) {
                    Toggle(L10n.t("replace.regex"), isOn: $rule.regex)
                    Toggle(L10n.t("replace.caseSensitive"), isOn: $rule.caseSensitive)
                    Toggle(L10n.t("replace.wholeWord"), isOn: $rule.wholeWord)
                }
            }
            .padding(16)

            if rule.regex {
                blocks
            }
            recipes

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(L10n.t("replace.preview")).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    if let error = result.error {
                        Text(L10n.t("replace.err.pattern", error))
                            .font(.caption).foregroundStyle(.red)
                            .lineLimit(1)
                    } else {
                        Text(L10n.t("replace.count", result.count))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                ScrollView {
                    Text(preview)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                }
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.secondary.opacity(0.08)))
            }
            .padding(16)

            Divider()

            HStack {
                Button(L10n.t("common.cancel")) { finish(nil) }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(L10n.t("replace.apply")) { finish(result.text) }
                    .keyboardShortcut(.defaultAction)
                    .disabled(result.failed || result.count == 0)
            }
            .padding(16)
        }
        .frame(minWidth: 560, minHeight: 520)
        .onAppear { recompute() }
        .onChange(of: rule) { _ in recompute() }
    }

    private var preview: String {
        result.failed || rule.find.isEmpty ? original : result.text
    }

    /// Ready-made rules: what the dialog is most often opened for. Named by the
    /// task, not by the expression.
    private var recipes: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.t("replace.recipes")).font(.caption).foregroundStyle(.secondary)
            FlowRow(items: TextReplacer.recipes.map { $0.titleKey }) { key in
                Button(L10n.t(key)) {
                    if let recipe = TextReplacer.recipes.first(where: { $0.titleKey == key }) {
                        rule = recipe.rule
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 16)
    }

    /// Building blocks, so nobody has to remember the syntax.
    private var blocks: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L10n.t("replace.blocks")).font(.caption).foregroundStyle(.secondary)
            FlowRow(items: TextReplacer.blocks.map { $0.titleKey }) { key in
                Button(L10n.t(key)) {
                    if let block = TextReplacer.blocks.first(where: { $0.titleKey == key }) {
                        rule.find += block.pattern
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 16)
    }

    private func recompute() {
        guard !rule.find.isEmpty else {
            result = ReplaceResult(text: original, count: 0, error: nil)
            return
        }
        // An invalid expression is the normal state of the field while it is
        // being typed, so this never throws and never clears the preview.
        result = TextReplacer.apply(original, rule: rule)
    }
}

/// A row of small buttons that wraps. `LazyVGrid` would line them up in columns
/// of equal width, and a row of buttons named by their task needs them as wide as
/// their words.
struct FlowRow<Content: View>: View {

    let items: [String]
    @ViewBuilder let content: (String) -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(chunks, id: \.first) { chunk in
                HStack(spacing: 6) {
                    ForEach(chunk, id: \.self) { item in content(item) }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    /// Four to a row: every name here is a few words long, and measuring them
    /// properly would need a layout pass for a decoration.
    private var chunks: [[String]] {
        stride(from: 0, to: items.count, by: 4).map {
            Array(items[$0..<min($0 + 4, items.count)])
        }
    }
}
