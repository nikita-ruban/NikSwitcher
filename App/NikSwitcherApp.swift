import AppKit
import Darwin
import InputCore
import SwiftUI

/// The lock is independent of the app bundle's location, so a Debug build and a
/// copied .app cannot both monitor the keyboard in the same login session.
private final class InstanceLock {
    private let descriptor: Int32

    init?() {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("com.nikitaruban.nikswitcher.lock").path
        let descriptor = open(path, O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, mode_t(0o600))
        guard descriptor >= 0 else { return nil }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            close(descriptor)
            return nil
        }
        self.descriptor = descriptor
    }

    deinit { close(descriptor) }
}

@main
@MainActor
struct NikSwitcherApp {
    static func main() {
        guard let lock = InstanceLock() else { return }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        if let identifier = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: identifier).contains(where: {
               $0.processIdentifier != ownPID && !$0.isTerminated
           }) {
            return
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = StatusMenuController()
        app.delegate = delegate
        withExtendedLifetime((lock, delegate)) { app.run() }
    }
}

@MainActor
private final class StatusMenuController: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let controller = AppController()
    private var statusItem: NSStatusItem?
    private let menu = NSMenu()
    private var permissionTimer: Timer?
    private var settingsWindow: NSWindow?
    private let russian = Locale.preferredLanguages.first?.hasPrefix("ru") == true

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: 46)
        statusItem = item
        if let button = item.button {
            button.image = menuIcon()
            button.imagePosition = .imageLeft
            button.imageScaling = .scaleNone
            button.font = .menuBarFont(ofSize: 12)
            button.setAccessibilityLabel("NikSwitcher")
        }
        menu.autoenablesItems = false
        menu.delegate = self
        item.menu = menu
        controller.onChange = { [weak self] in self?.updateStatusButton() }
        controller.refresh()
        if controller.hasKeyboardAccess { controller.input.start() }
        rebuildMenu()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--settings") { openSettings() }
        let arguments = ProcessInfo.processInfo.arguments
        let scenario: InputCoordinator.ProbeScenario
        if arguments.contains("--short-probe") { scenario = .shortContext }
        else if arguments.contains("--marketing-probe") { scenario = .marketing }
        else if arguments.contains("--brand-probe") { scenario = .brandAlias }
        else { scenario = .standard }
        let automaticProbe = scenario != .standard || arguments.contains("--automatic-probe")
        if automaticProbe || arguments.contains("--integration-probe") {
            Task { @MainActor [weak self] in
                await self?.controller.input.runIntegrationProbe(automatic: automaticProbe, scenario: scenario)
            }
        }
        #endif
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.controller.hasKeyboardAccess else { return }
                self.controller.refresh()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        permissionTimer?.invalidate()
        controller.input.stop()
        if let statusItem { NSStatusBar.system.removeStatusItem(statusItem) }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        controller.refresh()
        rebuildMenu()
    }

    private func menuIcon() -> NSImage? {
        // Render into an explicitly sized native image. SwiftUI MenuBarExtra
        // treated the original SVG's 85×64 intrinsic dimensions as the title image.
        guard let source = NSImage(named: "MenuMark") else { return nil }
        let size = NSSize(width: 15, height: 12)
        let icon = NSImage(size: size, flipped: false) { rect in
            source.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
            return true
        }
        icon.isTemplate = true
        return icon
    }

    private func updateStatusButton() {
        statusItem?.button?.title = controller.sourceCode
        let mode = controller.input.automaticEnabled ? tr("Авто", "Auto") : tr("Ручной режим", "Manual")
        statusItem?.button?.toolTip = "NikSwitcher · \(controller.sourceName) · \(mode)"
    }

    private func rebuildMenu() {
        menu.removeAllItems()
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.2"
        menu.addItem(label("NikSwitcher " + version))
        menu.addItem(label(statusSummary()))
        menu.addItem(label(tr("Раскладка: ", "Layout: ") + controller.sourceCode + " · " + controller.sourceName))
        menu.addItem(.separator())

        let automatic = action(tr("Автоматическое исправление", "Automatic correction"), #selector(toggleAutomatic))
        automatic.state = controller.input.automaticEnabled ? .on : .off
        automatic.isEnabled = controller.input.automaticAvailable
        menu.addItem(automatic)
        if !controller.input.automaticAvailable {
            menu.addItem(label(tr("○ Словари недоступны", "○ Dictionaries unavailable")))
        }

        if controller.hasKeyboardAccess {
            menu.addItem(action(controller.input.isActiveOrStarting
                                  ? tr("Приостановить мониторинг", "Pause monitoring")
                                  : tr("Включить мониторинг", "Enable monitoring"), #selector(toggleMonitoring)))
        } else {
            menu.addItem(action(tr("Настроить разрешения…", "Set up permissions…"), #selector(openPermissions)))
            if !controller.accessibilityGranted {
                menu.addItem(action(tr("Запросить универсальный доступ", "Request Accessibility"), #selector(requestAccessibility)))
            }
            if !controller.inputMonitoringGranted {
                menu.addItem(action(tr("Запросить мониторинг ввода", "Request Input Monitoring"), #selector(requestMonitoring)))
            }
        }
        menu.addItem(.separator())

        let shortcuts = NSMenu()
        shortcuts.autoenablesItems = false
        for shortcut in CorrectionShortcut.allCases {
            let item = action(shortcut.displayName(russian: russian), #selector(chooseShortcut(_:)))
            item.representedObject = shortcut.rawValue
            item.state = shortcut == controller.input.shortcut ? .on : .off
            shortcuts.addItem(item)
        }
        let shortcutItem = NSMenuItem(
            title: tr("Клавиша исправления", "Correction shortcut") + " · " + controller.input.shortcut.displayName(russian: russian),
            action: nil, keyEquivalent: ""
        )
        shortcutItem.submenu = shortcuts
        shortcutItem.isEnabled = true
        menu.addItem(shortcutItem)
        menu.addItem(.separator())

        let settings = action(tr("Настройки…", "Settings…"), #selector(openSettings))
        settings.keyEquivalent = ","
        menu.addItem(settings)

        let diagnostics = NSMenu()
        diagnostics.autoenablesItems = false
        diagnostics.addItem(label(permissionLine(tr("Универсальный доступ", "Accessibility"), controller.accessibilityGranted)))
        diagnostics.addItem(label(permissionLine(tr("Мониторинг ввода", "Input Monitoring"), controller.inputMonitoringGranted)))
        diagnostics.addItem(label(permissionLine(tr("Эмуляция ввода", "Event posting"), controller.postingGranted)))
        diagnostics.addItem(.separator())
        diagnostics.addItem(action(tr("Проверить доступ", "Check permissions"), #selector(refreshPermissions)))
        diagnostics.addItem(action(tr("Проверить EN ↔ RU", "Check EN ↔ RU"), #selector(checkConversion)))
        let diagnosticItem = NSMenuItem(title: tr("Диагностика", "Diagnostics"), action: nil, keyEquivalent: "")
        diagnosticItem.submenu = diagnostics
        menu.addItem(diagnosticItem)
        let quit = action(tr("Выход", "Quit NikSwitcher"), #selector(quit))
        quit.keyEquivalent = "q"
        menu.addItem(quit)
    }

    private func statusSummary() -> String {
        if !controller.hasKeyboardAccess { return tr("● Требуется разрешение", "● Permission required") }
        if !controller.supportsCorrection { return tr("○ Исправление доступно для EN и RU", "○ Correction available for EN and RU") }
        if !controller.input.monitoring {
            if controller.input.status == "Keyboard monitor unavailable" {
                return tr("○ Мониторинг недоступен", "○ Monitor unavailable")
            }
            return controller.input.isActiveOrStarting ? tr("● Запуск…", "● Starting…") : tr("○ Приостановлено", "○ Paused")
        }
        switch controller.input.status {
        case "Corrected · shortcut to undo": return tr("✓ Исправлено · отмена: ", "✓ Corrected · undo: ") + controller.input.shortcut.displayName(russian: russian)
        case "Undone · ready": return tr("✓ Отменено", "✓ Undone")
        case "Layout switched": return tr("✓ Раскладка изменена", "✓ Layout switched")
        case "Protected or unavailable input", "No verified editable field": return tr("○ Поле недоступно для исправления", "○ Field unavailable")
        case "Edit unconfirmed · check the field", "Layout change failed · check the field", "Layout change unconfirmed · check the field":
            return tr("! Проверьте текст", "! Check the text")
        case "Select one supported word": return tr("○ Выделите одно слово", "○ Select one word")
        case "Correction skipped · context changed", "Undo no longer available", "Type a word in a supported text field first":
            return tr("○ Наберите слово для исправления", "○ Type a word to correct")
        default:
            return controller.input.automaticEnabled
                ? tr("● Автоисправление включено", "● Automatic correction on")
                : tr("● Ручной режим", "● Manual mode")
        }
    }

    private func label(_ title: String) -> NSMenuItem {
        action(title, nil)
    }

    private func action(_ title: String, _ selector: Selector?) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        item.target = self
        item.isEnabled = selector != nil
        return item
    }

    private func permissionLine(_ name: String, _ granted: Bool) -> String {
        "\(granted ? "✓" : "○") \(name)"
    }

    private func tr(_ ru: String, _ en: String) -> String { russian ? ru : en }

    @objc private func chooseShortcut(_ item: NSMenuItem) {
        guard let rawValue = item.representedObject as? String,
              let shortcut = CorrectionShortcut(rawValue: rawValue) else { return }
        controller.selectShortcut(shortcut)
        rebuildMenu()
    }

    @objc private func openSettings() {
        controller.refresh()
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(controller: controller, russian: russian)))
            window.title = tr("Настройки NikSwitcher", "NikSwitcher Settings")
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
            window.setContentSize(NSSize(width: 780, height: 530))
            window.contentMinSize = NSSize(width: 760, height: 500)
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApplication.shared.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func toggleAutomatic() { controller.toggleAutomatic(); rebuildMenu() }
    @objc private func toggleMonitoring() { controller.toggleMonitoring(); rebuildMenu() }
    @objc private func openPermissions() { controller.openPrivacySettings() }
    @objc private func requestAccessibility() { controller.requestAccessibility(); rebuildMenu() }
    @objc private func requestMonitoring() { controller.requestInputMonitoring() }
    @objc private func refreshPermissions() { controller.refresh(); rebuildMenu() }
    @objc private func checkConversion() {
        controller.checkConversion()
        let alert = NSAlert()
        alert.messageText = "EN ↔ RU"
        alert.informativeText = controller.conversionResult ?? "–"
        alert.runModal()
    }
    @objc private func quit() { NSApplication.shared.terminate(nil) }
}
