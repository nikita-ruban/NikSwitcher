import AppKit
import Carbon.HIToolbox
import InputCore
import Observation
import OSLog

@MainActor
@Observable
final class AppController {
    private let layouts = LayoutService()
    private let logger = Logger(subsystem: "com.nikitaruban.nikswitcher", category: "Permissions")
    private var lastPermissionStatus: PermissionService.Status?
    private let permissions = PermissionService()
    let input = InputCoordinator()
    var onChange: (() -> Void)?
    var hasKeyboardAccess: Bool { accessibilityGranted && inputMonitoringGranted }
    private var sourceObserver: NSObjectProtocol?
    private var activationObserver: NSObjectProtocol?
    private(set) var sourceCode = "–"
    private(set) var supportsCorrection = false
    private(set) var sourceName = "Unknown layout"
    private(set) var accessibilityGranted = false
    private(set) var inputMonitoringGranted = false
    private(set) var postingGranted = false
    private(set) var conversionResult: String?
    private(set) var installedSources: [LayoutService.Source] = []

    init() {
        if let rawValue = UserDefaults.standard.string(forKey: "correctionShortcut"),
           let shortcut = CorrectionShortcut(rawValue: rawValue) {
            input.setShortcut(shortcut)
        }
        if let rawValue = UserDefaults.standard.string(forKey: "layoutSwitchShortcut"),
           let shortcut = LayoutSwitchShortcut(rawValue: rawValue) {
            input.setLayoutShortcut(shortcut)
        }
        input.setAutomaticEnabled(UserDefaults.standard.bool(forKey: "automaticCorrectionEnabled"))
        refresh()
        sourceObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.input.inputSourceChanged(); self?.refresh() }
        }
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.input.foregroundChanged() }
        }
    }

    func refresh() {
        installedSources = layouts.availableSources()
        let source = layouts.currentSource()
        sourceCode = source?.displayCode ?? "–"
        supportsCorrection = source?.language != nil
        sourceName = source?.name ?? "Unknown layout"
        let status = permissions.status()
        let previouslyGranted = hasKeyboardAccess
        if status != lastPermissionStatus {
            logger.info("Accessibility: \(status.accessibility, privacy: .public), input monitoring: \(status.inputMonitoring, privacy: .public), event posting: \(status.posting, privacy: .public)")
            lastPermissionStatus = status
        }
        accessibilityGranted = status.accessibility
        inputMonitoringGranted = status.inputMonitoring
        postingGranted = status.posting
        if !hasKeyboardAccess, input.isActiveOrStarting { input.stop() }
        if hasKeyboardAccess, !previouslyGranted { input.start() }
        onChange?()
    }

    func openPrivacySettings() { permissions.openSystemSettings() }

    func requestAccessibility() { permissions.requestAccessibility(); refresh() }

    func requestInputMonitoring() { permissions.requestInputMonitoring(); refresh() }

    func selectShortcut(_ shortcut: CorrectionShortcut) {
        UserDefaults.standard.set(shortcut.rawValue, forKey: "correctionShortcut")
        input.setShortcut(shortcut)
        onChange?()
    }

    func selectLayoutShortcut(_ shortcut: LayoutSwitchShortcut) {
        UserDefaults.standard.set(shortcut.rawValue, forKey: "layoutSwitchShortcut")
        input.setLayoutShortcut(shortcut)
        onChange?()
    }

    func toggleAutomatic() {
        let enabled = !input.automaticEnabled
        input.setAutomaticEnabled(enabled)
        UserDefaults.standard.set(input.automaticEnabled, forKey: "automaticCorrectionEnabled")
        onChange?()
    }

    func toggleMonitoring() {
        refresh()
        if input.isActiveOrStarting { input.stop() } else { input.start() }
    }

    /// Intentionally works only with fixed demonstration keys and does not edit another app.
    func checkConversion() {
        let keys = [5, 4, 11, 2, 17, 45].map { PhysicalKey(code: UInt16($0)) }
        guard let en = layouts.source(for: .english), let ru = layouts.source(for: .russian),
              let english = LayoutConverter.convert(keys, using: { layouts.translate($0, in: en) }),
              let russian = LayoutConverter.convert(keys, using: { layouts.translate($0, in: ru) }) else {
            conversionResult = "Add English and Russian input sources in macOS settings."
            return
        }
        conversionResult = "\(english) ↔ \(russian)"
    }
}
