import Foundation
import ServiceManagement

/// Launching at login — `SMAppService`, the macOS answer to `HKCU\...\Run`.
///
/// **The system is the single source of truth.** There is no copy of the flag in
/// `settings.json` and there must not be one: on Windows a copy of it once wiped
/// the entry the installer had made, and the first user got "the checkbox in the
/// installer does nothing".
enum LoginItem {

    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// Returns an error message when the system refused — a silent failure here
    /// means a person believes the program will come back after a restart and it
    /// does not.
    @discardableResult
    static func set(_ enabled: Bool) -> String? {
        do {
            if enabled {
                // Already registered is not an error: the status can also be
                // "requires approval", and registering again is how it is retried.
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    /// macOS can hold the registration until the user allows it in Login Items.
    static var needsApproval: Bool {
        SMAppService.mainApp.status == .requiresApproval
    }
}
