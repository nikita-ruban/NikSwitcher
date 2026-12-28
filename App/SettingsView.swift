import AppKit
import InputCore
import SwiftUI

/// The settings window shares the same controller and preferences as the menu.
struct SettingsView: View {
    private enum Page: CaseIterable {
        case general, languages, access

        var symbol: String {
            switch self {
            case .general: "gearshape"
            case .languages: "arrow.left.arrow.right"
            case .access: "lock.shield"
            }
        }

        func title(russian: Bool) -> String {
            switch self {
            case .general: russian ? "Основные" : "General"
            case .languages: russian ? "Языки" : "Languages"
            case .access: russian ? "Доступ" : "Access"
            }
        }
    }

    let controller: AppController
    let russian: Bool
    @State private var page: Page = .general
    @Environment(\.colorScheme) private var colorScheme

    private let accent = Color(red: 0.12, green: 0.29, blue: 1)
    private var background: Color {
        colorScheme == .dark ? Color(nsColor: .windowBackgroundColor) : Color(red: 0.976, green: 0.973, blue: 0.965)
    }
    private var sidebarBackground: Color {
        colorScheme == .dark ? Color(nsColor: .underPageBackgroundColor) : Color(red: 0.949, green: 0.945, blue: 0.933)
    }
    private var cardBackground: Color { Color(nsColor: .controlBackgroundColor) }
    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.2" }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(page.title(russian: russian)).font(.system(size: 28, weight: .semibold))
                        Text(subtitle).font(.system(size: 13)).foregroundStyle(.secondary)
                    }
                    switch page {
                    case .general: general
                    case .languages: languages
                    case .access: access
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(28)
            }
            .background(background)
        }
        .frame(minWidth: 760, minHeight: 500)
        .tint(accent)
        .onAppear { controller.refresh() }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 10) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable().interpolation(.high).frame(width: 38, height: 38)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("NikSwitcher").font(.system(size: 15, weight: .semibold))
                    Text(version).font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 8)
            VStack(spacing: 3) {
                ForEach(Page.allCases, id: \.self) { item in
                    Button {
                        page = item
                        controller.refresh()
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: item.symbol).frame(width: 19)
                            Text(item.title(russian: russian))
                            Spacer(minLength: 0)
                        }
                        .font(.system(size: 13, weight: page == item ? .semibold : .regular))
                        .foregroundStyle(page == item ? (colorScheme == .dark ? Color.white : accent) : Color.primary)
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(page == item ? accent.opacity(colorScheme == .dark ? 0.45 : 0.09) : .clear,
                                    in: RoundedRectangle(cornerRadius: 8))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(page == item ? .isSelected : [])
                }
            }
            Spacer()
            VStack(alignment: .leading, spacing: 5) {
                Divider()
                Text(tr("Открытый исходный код", "Open source")).font(.caption.weight(.medium))
                Text(tr("Работает без интернета", "Works entirely offline")).font(.caption2).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
        }
        .padding(14)
        .frame(width: 194)
        .frame(maxHeight: .infinity)
        .background(sidebarBackground)
    }

    private var subtitle: String {
        switch page {
        case .general: tr("Управление поведением NikSwitcher при наборе текста.", "Control how NikSwitcher behaves while you type.")
        case .languages: tr("Системные раскладки и поддержка автоисправления.", "System input sources and automatic correction support.")
        case .access: tr("Разрешения macOS для работы с клавиатурой.", "macOS permissions for keyboard access.")
        }
    }

    private var general: some View {
        VStack(alignment: .leading, spacing: 22) {
            card {
                row(tr("Автоматическое исправление", "Automatic correction"),
                    tr("Распознаёт неверную раскладку и частые опечатки.", "Detects wrong-layout words and common typos.")) {
                    Toggle("", isOn: Binding(get: { controller.input.automaticEnabled }, set: { _ in controller.toggleAutomatic() }))
                        .labelsHidden().toggleStyle(.switch).disabled(!controller.input.automaticAvailable)
                        .accessibilityLabel(tr("Автоматическое исправление", "Automatic correction"))
                }
                Divider()
                row(tr("Мониторинг клавиатуры", "Keyboard monitoring"),
                    controller.hasKeyboardAccess ? tr("Включает обработку клавиш в приложениях.", "Enables keyboard handling across apps.") : tr("Требуются системные разрешения.", "System permissions required.")) {
                    Toggle("", isOn: Binding(get: { controller.input.isActiveOrStarting }, set: { _ in controller.toggleMonitoring() }))
                        .labelsHidden().toggleStyle(.switch).disabled(!controller.hasKeyboardAccess)
                        .accessibilityLabel(tr("Мониторинг клавиатуры", "Keyboard monitoring"))
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(tr("Клавиатура", "Keyboard shortcuts")).font(.system(size: 15, weight: .semibold))
                card {
                    row(tr("Исправить / отменить", "Correct / undo"),
                        controller.input.shortcut == .tab
                            ? tr("Tab исправляет слово после набора. Повтор отменяет; в остальных случаях Tab работает обычно.", "Tab corrects a recently typed word. Repeat to undo; otherwise Tab works normally.")
                            : tr("Исправляет последнее слово. Повтор отменяет.", "Corrects the last word. Repeat to undo.")) {
                        Picker("", selection: Binding(get: { controller.input.shortcut }, set: controller.selectShortcut)) {
                            ForEach(CorrectionShortcut.allCases, id: \.self) { shortcut in
                                Text(shortcut.displayName(russian: russian)).tag(shortcut)
                            }
                        }
                        .labelsHidden().frame(width: 168)
                        .accessibilityLabel(tr("Исправить / отменить", "Correct / undo"))
                    }
                    Divider()
                    row(tr("Смена раскладки", "Switch input source"),
                        tr("Переключает установленные раскладки без изменения текста.", "Cycles installed keyboard layouts without editing text.")) {
                        Picker("", selection: Binding(get: { controller.input.layoutShortcut }, set: controller.selectLayoutShortcut)) {
                            ForEach(LayoutSwitchShortcut.allCases, id: \.self) { shortcut in
                                Text(shortcut.displayName(russian: russian)).tag(shortcut)
                            }
                        }
                        .labelsHidden().frame(width: 168)
                        .accessibilityLabel(tr("Смена раскладки", "Switch input source"))
                    }
                }
            }
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "lock.shield").foregroundStyle(accent).font(.system(size: 17))
                VStack(alignment: .leading, spacing: 5) {
                    Text(tr("Конфиденциальность", "Private by design")).font(.system(size: 13, weight: .semibold))
                    Text(tr("Текст остаётся на Mac. Нет аккаунта и телеметрии.", "Text stays on your Mac. No account or telemetry."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(14).background(accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var languages: some View {
        VStack(alignment: .leading, spacing: 16) {
            card {
                ForEach(Array(controller.installedSources.enumerated()), id: \.element.identifier) { index, source in
                    if index > 0 { Divider() }
                    HStack(spacing: 12) {
                        Text(source.displayCode).font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(accent).frame(width: 43, height: 28)
                            .background(accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 6))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(source.name).font(.system(size: 14, weight: .medium))
                            Text(source.language != nil ? tr("Автоисправление EN / RU", "EN / RU correction") : tr("Только переключение", "Switching only"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if source.name == controller.sourceName {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                .accessibilityLabel(tr("Активная раскладка", "Active input source"))
                        }
                    }.padding(.vertical, 7)
                }
                if controller.installedSources.isEmpty {
                    Text(tr("Нет доступных раскладок", "No available keyboard layouts")).foregroundStyle(.secondary)
                }
            }
            Text(tr("Украинский, чешский и другие установленные языки доступны для ручной смены раскладки. Автоматическое распознавание пока поддерживает английский и русский.", "Ukrainian, Czech and other installed keyboard layouts can be switched manually. Automatic recognition currently supports English and Russian."))
                .font(.system(size: 13)).foregroundStyle(.secondary)
            Button(tr("Настройки клавиатуры macOS…", "macOS Keyboard Settings…")) {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.keyboard") { NSWorkspace.shared.open(url) }
            }
        }
    }

    private var access: some View {
        VStack(alignment: .leading, spacing: 16) {
            card {
                permission(tr("Универсальный доступ", "Accessibility"), controller.accessibilityGranted,
                           tr("Проверка и замена текста в активном поле.", "Verify and replace text in the active field."))
                if !controller.accessibilityGranted {
                    Button(tr("Запросить доступ", "Request access"), action: controller.requestAccessibility)
                }
                Divider()
                permission(tr("Мониторинг ввода", "Input Monitoring"), controller.inputMonitoringGranted,
                           tr("Распознавание физических нажатий клавиш.", "Recognize physical keyboard events."))
                if !controller.inputMonitoringGranted {
                    Button(tr("Запросить доступ", "Request access"), action: controller.requestInputMonitoring)
                }
                Divider()
                permission(tr("Эмуляция ввода", "Event posting"), controller.postingGranted,
                           tr("Дополнительный способ замены текста.", "An additional text replacement method."))
            }
            HStack {
                Button(tr("Открыть системные настройки…", "Open System Settings…"), action: controller.openPrivacySettings)
                Button(tr("Проверить", "Refresh"), action: controller.refresh)
            }
        }
    }

    private func permission(_ title: String, _ granted: Bool, _ detail: String) -> some View {
        row(title, detail) {
            Label(granted ? tr("Разрешено", "Granted") : tr("Нет доступа", "Not granted"),
                  systemImage: granted ? "checkmark.circle.fill" : "exclamationmark.circle")
                .font(.caption).foregroundStyle(granted ? Color.green : Color.secondary)
        }
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12, content: content)
            .padding(15)
            .background(cardBackground, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.09), lineWidth: 1))
    }

    private func row<Control: View>(_ title: String, _ detail: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.system(size: 14, weight: .medium))
                Text(detail).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            control()
        }
        .padding(.vertical, 2)
    }

    private func tr(_ ru: String, _ en: String) -> String { russian ? ru : en }
}
