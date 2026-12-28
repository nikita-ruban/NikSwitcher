import Foundation

/// Independent, modifier-only shortcut for cycling the enabled input sources.
public enum LayoutSwitchShortcut: String, CaseIterable, Sendable {
    case disabled
    case controlShift
    case optionShift

    public func displayName(russian: Bool) -> String {
        switch self {
        case .disabled: russian ? "Выключено" : "Off"
        case .controlShift: "Ctrl + Shift"
        case .optionShift: "Option + Shift"
        }
    }
}

/// Fires on release of both modifiers, provided no other key, modifier or
/// mouse button took part. This leaves ordinary Ctrl-Shift-key shortcuts intact.
public struct ModifierChordRecognizer: Sendable {
    public struct Modifiers: OptionSet, Sendable {
        public let rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }
        public static let control = Self(rawValue: 1 << 0)
        public static let shift = Self(rawValue: 1 << 1)
        public static let option = Self(rawValue: 1 << 2)
        public static let other = Self(rawValue: 1 << 3)
    }

    private let required: Modifiers
    private var armed = false
    private var cancelled = false

    public init(shortcut: LayoutSwitchShortcut) {
        switch shortcut {
        case .disabled: required = []
        case .controlShift: required = [.control, .shift]
        case .optionShift: required = [.option, .shift]
        }
    }

    public mutating func process(modifiers: Modifiers, otherInput: Bool = false) -> Bool {
        guard !required.isEmpty else { return false }
        if otherInput || !modifiers.subtracting(required).isEmpty { cancelled = true }
        if modifiers.isEmpty {
            let matched = armed && !cancelled && !otherInput
            armed = false
            cancelled = false
            return matched
        }
        if modifiers == required, !cancelled { armed = true }
        return false
    }
}
