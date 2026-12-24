import AppKit
import Foundation

/// The small panel at the bottom of the screen: what is being heard while
/// dictating, and the short refusals that must not be silent.
///
/// **The window must never take focus.** By activating it would take away the
/// very field the text is being typed into — which is the whole point of the
/// program. A non-activating panel that cannot become key is the only kind that
/// can show something over somebody else's text field.
final class HUD {

    static let shared = HUD()

    private var panel: NSPanel?
    private var label: NSTextField?
    private var hideTimer: Timer?

    private init() {}

    /// Shows a message and takes it away after a moment.
    func flash(_ message: String, for seconds: TimeInterval = 2.2) {
        show(message)
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            self?.hide()
        }
    }

    /// Shows a message and leaves it there — the live transcript while dictating.
    func show(_ message: String) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { self.show(message) }
            return
        }
        hideTimer?.invalidate()
        hideTimer = nil

        let panel = self.panel ?? makePanel()
        label?.stringValue = message
        resize(panel)
        panel.orderFrontRegardless()
    }

    func hide() {
        hideTimer?.invalidate()
        hideTimer = nil
        panel?.orderOut(nil)
    }

    private func makePanel() -> NSPanel {
        let panel = NonActivatingPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 56),
                                       styleMask: [.borderless, .nonactivatingPanel],
                                       backing: .buffered,
                                       defer: false)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        // Visible over a full-screen application, and it does not drag the space
        // the person is working in out from under them.
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let visual = NSVisualEffectView()
        visual.material = .hudWindow
        visual.blendingMode = .behindWindow
        visual.state = .active
        visual.wantsLayer = true
        visual.layer?.cornerRadius = 12
        visual.layer?.masksToBounds = true

        let text = NSTextField(labelWithString: "")
        text.font = .systemFont(ofSize: 15, weight: .medium)
        text.textColor = .labelColor
        text.alignment = .center
        text.lineBreakMode = .byTruncatingHead
        text.translatesAutoresizingMaskIntoConstraints = false

        visual.addSubview(text)
        NSLayoutConstraint.activate([
            text.leadingAnchor.constraint(equalTo: visual.leadingAnchor, constant: 16),
            text.trailingAnchor.constraint(equalTo: visual.trailingAnchor, constant: -16),
            text.centerYAnchor.constraint(equalTo: visual.centerYAnchor)
        ])

        panel.contentView = visual
        self.panel = panel
        self.label = text
        return panel
    }

    private func resize(_ panel: NSPanel) {
        guard let screen = NSScreen.main else { return }
        let width = min(max(420.0, screen.visibleFrame.width * 0.4), screen.visibleFrame.width - 80)
        let frame = NSRect(x: screen.visibleFrame.midX - width / 2,
                           y: screen.visibleFrame.minY + 90,
                           width: width,
                           height: 56)
        panel.setFrame(frame, display: true)
    }
}

/// Belt and braces: a panel that cannot become key cannot steal the field the
/// text is being typed into.
final class NonActivatingPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
