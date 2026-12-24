import AppKit
import Foundation
import OopsCore
import SwiftUI

#if canImport(Translation)
import Translation
#endif

/// Translating the selection in place, entirely on the device.
///
/// The Windows version carries the Bergamot engine and ~45 MB of models only
/// because Windows has no equivalent. macOS 15 has one: Apple's Translation
/// framework, which downloads its language packs itself and runs on the device.
/// Nothing to ship, nothing to check a SHA-256 against, and — the condition
/// under which such a feature can exist in a program that sees everything you
/// type — **the text never goes to the network**.
///
/// On macOS 13 and 14 the feature is visible and says what it needs. Hiding it
/// would mean a person who went looking for it cannot find out why it is absent.
///
/// Translation has **no expanding scope**: it does not preserve length and is not
/// reversible, so a second press would translate the translation.
final class Translator {

    enum Outcome {
        case success(String)
        case failure(String)
    }

    private var host: NSWindow?

    /// Which way to translate: the text decides. Someone who switches layouts ten
    /// times an hour writes in both languages, and asking them for the direction
    /// before every phrase is the worst thing to do.
    static func direction(for text: String, settings: AppSettings) -> (from: String, to: String) {
        var cyrillic = 0
        var latin = 0
        for scalar in text.unicodeScalars {
            if (0x0400...0x04FF).contains(scalar.value) { cyrillic += 1 }
            if (0x0041...0x007A).contains(scalar.value) { latin += 1 }
        }
        let first = settings.translateFrom.isEmpty ? "ru" : settings.translateFrom
        let second = settings.translateTo.isEmpty ? "en" : settings.translateTo
        return cyrillic >= latin ? (first, second) : (second, first)
    }

    func translate(_ text: String, settings: AppSettings,
                   completion: @escaping (Outcome) -> Void) {
        #if canImport(Translation)
        guard #available(macOS 15, *) else {
            completion(.failure(L10n.t("translate.unavailable")))
            return
        }
        let pair = Translator.direction(for: text, settings: settings)
        run(text, from: pair.from, to: pair.to, completion: completion)
        #else
        completion(.failure(L10n.t("translate.unavailable")))
        #endif
    }

    #if canImport(Translation)
    @available(macOS 15, *)
    private func run(_ text: String, from: String, to: String,
                     completion: @escaping (Outcome) -> Void) {
        // The framework hands out a session through a SwiftUI task and nowhere
        // else, so there has to be a view for it to live in. It is one point
        // across, never ordered in, and it goes away with the answer: a window
        // that appeared would take focus from the field being translated.
        let configuration = TranslationSession.Configuration(
            source: Locale.Language(identifier: from),
            target: Locale.Language(identifier: to)
        )

        let window = NSWindow(contentRect: NSRect(x: -1000, y: -1000, width: 1, height: 1),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.alphaValue = 0
        window.ignoresMouseEvents = true

        let finish: (Outcome) -> Void = { [weak self] outcome in
            DispatchQueue.main.async {
                self?.host?.orderOut(nil)
                self?.host = nil
                completion(outcome)
            }
        }

        window.contentView = NSHostingView(rootView: TranslationBridge(
            text: text, configuration: configuration, finish: finish
        ))
        host = window
        window.orderBack(nil)
    }
    #endif
}

#if canImport(Translation)
@available(macOS 15, *)
private struct TranslationBridge: View {
    let text: String
    let configuration: TranslationSession.Configuration
    let finish: (Translator.Outcome) -> Void

    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .translationTask(configuration) { session in
                do {
                    let response = try await session.translate(text)
                    finish(.success(response.targetText))
                } catch {
                    finish(.failure(L10n.t("translate.failed", error.localizedDescription)))
                }
            }
    }
}
#endif
