import Foundation
import os
import ServiceManagement

/// Launch at login. macOS keeps the real state, and people can change it in System Settings →
/// General → Login Items, so Margin always asks instead of storing its own copy (GGS-95).
/// The Settings screen (GGS-125) reads `isEnabled` and calls `setEnabled`.
@MainActor
enum LoginItem {
    private static let didSetDefaultKey = "didSetLaunchAtLoginDefault"
    private static let logger = Logger(subsystem: "studio.ggrainger.margin", category: "LoginItem")

    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// True when macOS is waiting for the person to allow Margin in System Settings.
    static var needsApproval: Bool {
        SMAppService.mainApp.status == .requiresApproval
    }

    static func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    /// Turns launch at login on the first time Margin runs, and never again, so turning it
    /// off sticks. Debug builds skip this: they would register a copy in the build folder. So does
    /// the App Store build: apps there may not start at login until the person asks for it
    /// (App Review Guideline 2.4.5 iii), so it stays off until they turn it on in Settings.
    static func enableOnFirstRun(defaults: UserDefaults = .standard) {
        #if !DEBUG && !APPSTORE
            guard !defaults.bool(forKey: didSetDefaultKey) else { return }
            do {
                try setEnabled(true)
                defaults.set(true, forKey: didSetDefaultKey)
            } catch {
                // Tried again on the next launch.
                logger.error("Couldn't turn on launch at login: \(error.localizedDescription)")
            }
        #endif
    }
}
