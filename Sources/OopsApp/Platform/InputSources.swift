import AppKit
import Carbon
import Foundation
import OopsCore

/// The system's input sources, as layouts the converter can work with.
///
/// `TISSelectInputSource` is the macOS answer to `WM_INPUTLANGCHANGEREQUEST`, and
/// `UCKeyTranslate` is the answer to `ToUnicodeEx`: for every printable key, with
/// and without Shift, it says which character that key produces in that layout.
/// From those answers a `KeyboardLayout` is built, and conversion between any two
/// of them is positional — find the character's key in one, take what the same
/// key gives in the other.
///
/// **Dead keys and ligatures are skipped.** A character that does not map to
/// exactly one character would break the invariant the whole erase arithmetic
/// rests on, so such a key simply has no entry.
final class InputSources {

    private var sourcesById: [String: TISInputSource] = [:]

    /// Everything installed, in the order the system lists it.
    func installed() -> [KeyboardLayout] {
        sourcesById.removeAll()

        let filter = [kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as String]
        guard let list = TISCreateInputSourceList(filter as CFDictionary, false)?
            .takeRetainedValue() as? [TISInputSource] else { return [] }

        var layouts: [KeyboardLayout] = []
        for source in list {
            guard selectable(source), let layout = build(from: source) else { continue }
            sourcesById[layout.id] = source
            layouts.append(layout)
        }
        return layouts
    }

    /// A signature of the installed set, read WITHOUT building any key maps.
    ///
    /// This is checked before every conversion — layouts get added and removed
    /// without the program being restarted — so it must cost a list walk and
    /// nothing more. Building the maps means `UCKeyTranslate` for every key of
    /// every layout, and that has no business on the hotkey path.
    func signature() -> String {
        let filter = [kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as String]
        guard let list = TISCreateInputSourceList(filter as CFDictionary, false)?
            .takeRetainedValue() as? [TISInputSource] else { return "" }
        return list.compactMap { selectable($0) ? string($0, kTISPropertyInputSourceID) : nil }
            .joined(separator: "|")
    }

    /// The input source in use right now.
    func current() -> String? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        return string(source, kTISPropertyInputSourceID)
    }

    /// Switches the system to that layout. Our own switches are marked so the
    /// tracker does not take them for a manual one and clear the ribbon —
    /// without that mark the expansion breaks on the second press.
    func select(_ layout: KeyboardLayout, tracker: LayoutTracker?) {
        guard let source = sourcesById[layout.id] else { return }
        tracker?.noteSelfSwitch()
        TISSelectInputSource(source)
    }

    // MARK: - Building a layout

    private func selectable(_ source: TISInputSource) -> Bool {
        guard let selectable = TISGetInputSourceProperty(source, kTISPropertyInputSourceIsSelectCapable) else {
            return false
        }
        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(selectable).takeUnretainedValue())
    }

    private func build(from source: TISInputSource) -> KeyboardLayout? {
        guard let id = string(source, kTISPropertyInputSourceID),
              let data = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return nil }

        let name = string(source, kTISPropertyLocalizedName) ?? id
        let language = languages(source).first ?? ""

        let layoutData = Unmanaged<CFData>.fromOpaque(data).takeUnretainedValue() as Data
        var keys: [(key: KeyStroke, character: Character)] = []

        layoutData.withUnsafeBytes { raw in
            guard let pointer = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return }
            for keyCode in InputSources.printableKeys {
                for shift in [false, true] {
                    guard let character = translate(keyCode: keyCode, shift: shift, layout: pointer) else {
                        continue
                    }
                    keys.append((KeyStroke(keyCode: keyCode, shift: shift), character))
                }
            }
        }

        guard !keys.isEmpty else { return nil }
        // The language code the system reports can carry a region ("ru-RU"); the
        // language model is chosen by the ISO 639-1 part alone.
        let iso = String(language.split(separator: "-").first ?? "")
        return KeyboardLayout(id: id, language: iso, displayName: name, keys: keys)
    }

    /// One key, one character — or nil when it is a dead key, a ligature or
    /// nothing printable at all.
    private func translate(keyCode: UInt16, shift: Bool,
                           layout: UnsafePointer<UCKeyboardLayout>) -> Character? {
        var deadKeyState: UInt32 = 0
        var length: UniCharCount = 0
        var characters = [UniChar](repeating: 0, count: 8)
        // `kUCKeyActionDisplay` with the no-dead-keys bit is the equivalent of
        // the Windows flag 0x4: probing a key must not leave a dead key pressed
        // for the person typing next.
        let modifiers: UInt32 = shift ? UInt32((shiftKey >> 8) & 0xFF) : 0

        let status = UCKeyTranslate(layout,
                                    keyCode,
                                    UInt16(kUCKeyActionDisplay),
                                    modifiers,
                                    UInt32(LMGetKbdType()),
                                    OptionBits(kUCKeyTranslateNoDeadKeysBit),
                                    &deadKeyState,
                                    UniCharCount(characters.count),
                                    &length,
                                    &characters)

        guard status == noErr, length == 1 else { return nil }
        let text = String(utf16CodeUnits: characters, count: 1)
        guard let character = text.first, !character.isWhitespace,
              !text.unicodeScalars.allSatisfy({ $0.properties.generalCategory == .control })
        else { return nil }
        return character
    }

    private func string(_ source: TISInputSource, _ property: CFString!) -> String? {
        guard let value = TISGetInputSourceProperty(source, property) else { return nil }
        return Unmanaged<CFString>.fromOpaque(value).takeUnretainedValue() as String
    }

    private func languages(_ source: TISInputSource) -> [String] {
        guard let value = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages) else {
            return []
        }
        return Unmanaged<CFArray>.fromOpaque(value).takeUnretainedValue() as? [String] ?? []
    }

    /// The keys worth probing: the main block of a keyboard. The keypad is left
    /// out on purpose — its digits would claim the keys of the real digit row,
    /// and a character has only one key in the map.
    private static let printableKeys: [UInt16] = {
        let keypad: Set<UInt16> = [65, 67, 69, 71, 75, 78, 81, 82, 83, 84, 85, 86, 87, 88, 89, 91, 92]
        return (UInt16(0)...UInt16(50)).filter { !keypad.contains($0) }
    }()
}

/// Notices that the layout was switched by hand — and clears the ribbon, because
/// what follows is typed in another layout and the ribbon would mix the two.
///
/// Our own switches are announced first, or the tracker would take them for
/// manual ones and break the expansion straight after the first press.
final class LayoutTracker {

    private let lock = NSLock()
    private var selfSwitchUntil = Date.distantPast
    private var observer: NSObjectProtocol?

    var onManualSwitch: (() -> Void)?

    func start() {
        observer = DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            if self.wasSelfSwitch() { return }
            self.onManualSwitch?()
        }
    }

    func stop() {
        if let observer {
            DistributedNotificationCenter.default().removeObserver(observer)
        }
        observer = nil
    }

    /// We are about to switch the layout ourselves.
    func noteSelfSwitch() {
        lock.lock()
        defer { lock.unlock() }
        // The notification arrives a moment after the switch, so the mark has to
        // last long enough to cover it and no longer.
        selfSwitchUntil = Date().addingTimeInterval(0.5)
    }

    func reset() {
        lock.lock()
        defer { lock.unlock() }
        selfSwitchUntil = .distantPast
    }

    private func wasSelfSwitch() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if Date() < selfSwitchUntil {
            selfSwitchUntil = .distantPast
            return true
        }
        return false
    }
}
