import AppKit
import ApplicationServices
import AVFoundation
import Foundation

/// Accessibility, and the other permissions macOS asks about.
///
/// Without Accessibility the program **receives no key events at all** and looks
/// broken — which is exactly the failure the first-run wizard exists to prevent.
enum Permissions {

    /// Is the program trusted to see the keyboard?
    static var hasAccessibility: Bool { AXIsProcessTrusted() }

    /// The same, but it also puts up the system's own prompt once. macOS shows
    /// that prompt only to an application that asks, and only once per
    /// installation path, so the wizard asks early and the settings window
    /// offers the panel directly for the times it does not appear.
    @discardableResult
    static func requestAccessibility() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func openAccessibilitySettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    static func openMicrophoneSettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
    }

    static var hasMicrophone: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    static func requestMicrophone(_ completion: @escaping (Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            DispatchQueue.main.async { completion(granted) }
        }
    }

    private static func open(_ string: String) {
        guard let url = URL(string: string) else { return }
        NSWorkspace.shared.open(url)
    }
}
