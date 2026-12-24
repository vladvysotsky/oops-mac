import AppKit
import Foundation
import OopsCore

/// Another keyboard-layout switcher running alongside.
///
/// Two programs that intercept the keyboard get in each other's way silently:
/// shortcuts do not fire, inserted text arrives with gaps. The user then has a
/// program that "works sometimes", with nothing on screen to explain why.
///
/// Some people run two on purpose, so the warning is shown once per program and
/// remembered in the settings.
enum RivalSwitchers {

    struct Rival {
        let name: String
        let bundleIdentifier: String
    }

    /// Recognised by bundle identifier, and by name for the ones that ship under
    /// more than one identifier. Not by the executable's name alone: that is the
    /// part most likely to be generic.
    private static let known: [(name: String, identifiers: [String], nameFragments: [String])] = [
        ("Punto Switcher", ["ru.yandex.desktop.punto-switcher", "ru.yandex.punto"], ["punto"]),
        ("Caramba Switcher", ["com.caramba.switcher", "ru.caramba.switcher"], ["caramba"]),
        ("keyboop", ["com.iffuno.keyboop", "io.keyboop"], ["keyboop"]),
        ("Mahou", ["com.coodfish.mahou"], ["mahou"]),
        ("LangSwitch", [], ["langswitch"])
    ]

    /// What is running right now, apart from us.
    static func running() -> [Rival] {
        let ours = Bundle.main.bundleIdentifier
        var found: [Rival] = []

        for application in NSWorkspace.shared.runningApplications {
            guard application.activationPolicy != .prohibited || application.bundleIdentifier != nil else { continue }
            let identifier = application.bundleIdentifier ?? ""
            if !identifier.isEmpty && identifier == ours { continue }
            let name = (application.localizedName ?? "").lowercased()

            for rival in known {
                let byIdentifier = rival.identifiers.contains { identifier.caseInsensitiveCompare($0) == .orderedSame }
                let byName = rival.nameFragments.contains { name.contains($0) }
                if byIdentifier || byName {
                    found.append(Rival(name: rival.name, bundleIdentifier: identifier))
                    break
                }
            }
        }
        return found
    }

    /// The ones the user has not been told about yet.
    static func unwarned(_ settings: AppSettings) -> [Rival] {
        running().filter { !settings.rivalsWarned.contains($0.name) }
    }
}
