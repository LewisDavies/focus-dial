import ServiceManagement
import Foundation

enum LoginItemManager {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// Registers/unregisters the app as a login item. Only effective when
    /// running from a proper `.app` bundle (see Task 14); a call from
    /// `swift run` may throw, which we log and ignore.
    static func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
        } catch {
            NSLog("LoginItemManager.setEnabled(\(enabled)) failed: \(error)")
        }
    }
}
