import AppKit
@preconcurrency import ApplicationServices
import CoreGraphics

@MainActor
struct PermissionService {
    struct Status: Equatable {
        let accessibility: Bool
        let inputMonitoring: Bool
        let posting: Bool
    }

    func status() -> Status {
        Status(
            accessibility: AXIsProcessTrusted(),
            inputMonitoring: CGPreflightListenEventAccess(),
            posting: CGPreflightPostEventAccess()
        )
    }

    func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        _ = AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    func requestInputMonitoring() {
        _ = CGRequestListenEventAccess()
    }

    func openSystemSettings() {
        // Opening the settings page leaves the decision to grant access to the user.
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }
}
