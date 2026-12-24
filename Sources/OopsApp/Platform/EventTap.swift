import CoreGraphics
import Foundation

/// The keyboard tap: `CGEvent.tapCreate`, the macOS answer to `WH_KEYBOARD_LL`.
///
/// Two things about it decide whether the program works at all.
///
/// **It lives on a thread of its own.** The callback must answer quickly or the
/// system throws the tap away, and the work a hotkey starts — waiting for
/// modifiers to be released, typing a phrase in chunks, reading a selection —
/// takes far longer than that. On Windows this was fixed by moving the hook onto
/// its own thread after "the program stopped working at some point" turned out
/// to be the hook being removed; the same rule holds here, so the callback only
/// decides "swallow or pass" and hands the real work to the main queue.
///
/// **The system disables it on timeout, and says so.** `kCGEventTapDisabledByTimeout`
/// arrives as an event, and the tap comes back with `CGEvent.tapEnable`. On
/// Windows the same failure is silent and has to be discovered by probing. This
/// handler must never be dropped: it is the known cause of "it worked and then
/// stopped".
final class EventTap {

    /// What a callback decides about an event.
    enum Decision {
        /// Let it through untouched.
        case pass
        /// Swallow it: the key completed a chord of ours and must not reach the
        /// application underneath.
        case swallow
    }

    /// Marks our own synthesised events so the tap can tell them from a person's
    /// typing. The macOS equivalent of `LLKHF_INJECTED`, except we set it
    /// ourselves — which is more reliable, because other programs' synthetic
    /// events then still look like input and clear the ribbon, as they should.
    static let selfMarker: Int64 = 0x6F6F7073      // "oops"

    private let handler: (CGEvent, CGEventType) -> Decision
    private let onDisabled: () -> Void

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var thread: Thread?
    private var runLoop: CFRunLoop?
    private let lock = NSLock()

    /// Hotkeys are off while a settings field is recording a shortcut, but the
    /// ribbon keeps following the typing: the layout gets mixed up in those
    /// fields like anywhere else.
    private var suspendedFlag = false

    var isSuspended: Bool {
        get { lock.lock(); defer { lock.unlock() }; return suspendedFlag }
        set { lock.lock(); defer { lock.unlock() }; suspendedFlag = newValue }
    }

    var isInstalled: Bool {
        lock.lock(); defer { lock.unlock() }
        return tap != nil
    }

    init(handler: @escaping (CGEvent, CGEventType) -> Decision,
         onDisabled: @escaping () -> Void) {
        self.handler = handler
        self.onDisabled = onDisabled
    }

    /// Installs the tap on a thread of its own. Returns false when macOS refused
    /// — which in practice means Accessibility permission is not granted.
    @discardableResult
    func install() -> Bool {
        if isInstalled { return true }

        let ready = DispatchSemaphore(value: 0)
        var created = false

        let thread = Thread { [weak self] in
            guard let self else { ready.signal(); return }
            created = self.createTap()
            self.runLoop = CFRunLoopGetCurrent()
            ready.signal()
            // Nothing but input happens on this thread. Everything a hotkey
            // starts is handed to the main queue, so the callback always returns
            // in microseconds and the system has no reason to disable the tap.
            while !Thread.current.isCancelled {
                CFRunLoopRunInMode(.defaultMode, 1.0, false)
            }
        }
        thread.name = "oops.input"
        thread.qualityOfService = .userInteractive
        self.thread = thread
        thread.start()

        ready.wait()
        return created
    }

    private func createTap() -> Bool {
        let mask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)

        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(event) }
            let tap = Unmanaged<EventTap>.fromOpaque(userInfo).takeUnretainedValue()
            return tap.receive(event: event, type: type)
        }

        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)

        lock.lock()
        self.tap = port
        self.source = source
        lock.unlock()
        return true
    }

    private func receive(event: CGEvent, type: CGEventType) -> Unmanaged<CGEvent>? {
        // The one handler that must never be dropped.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            lock.lock()
            let port = tap
            lock.unlock()
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
            onDisabled()
            return Unmanaged.passUnretained(event)
        }

        // Our own synthesised events must not be read as typing, or every
        // rewrite would feed itself back into the ribbon.
        if event.getIntegerValueField(.eventSourceUserData) == EventTap.selfMarker {
            return Unmanaged.passUnretained(event)
        }

        switch handler(event, type) {
        case .pass:
            return Unmanaged.passUnretained(event)
        case .swallow:
            return nil
        }
    }

    /// Asks the system whether the tap is still enabled, and switches it back on
    /// if it is not. Called by the watchdog: a tap can also be disabled while the
    /// program is stopped in a debugger, and then no event arrives to tell us.
    func reviveIfNeeded() -> Bool {
        lock.lock()
        let port = tap
        lock.unlock()
        guard let port else { return false }
        if CGEvent.tapIsEnabled(tap: port) { return false }
        CGEvent.tapEnable(tap: port, enable: true)
        return true
    }

    func uninstall() {
        lock.lock()
        let port = tap
        let source = self.source
        tap = nil
        self.source = nil
        lock.unlock()

        if let port { CGEvent.tapEnable(tap: port, enable: false) }
        if let source, let runLoop {
            CFRunLoopRemoveSource(runLoop, source, .commonModes)
        }
        thread?.cancel()
        thread = nil
        if let runLoop { CFRunLoopWakeUp(runLoop) }
        runLoop = nil
    }
}
