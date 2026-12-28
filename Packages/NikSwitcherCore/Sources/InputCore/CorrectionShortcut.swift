import Foundation

/// The correction/undo command may be triggered by a gesture or a selected key.
/// Raw values are stable because the user preference is persisted.
public enum CorrectionShortcut: String, CaseIterable, Sendable {
    case doubleShift
    case tab
    case f12
    case f18
    case controlShiftSpace
    case controlShiftF12

    public func displayName(russian: Bool) -> String {
        switch self {
        case .doubleShift: russian ? "Двойной Shift" : "Double Shift"
        case .tab: "Tab"
        case .f12: "F12"
        case .f18: "F18"
        case .controlShiftSpace: "Ctrl + Shift + Space"
        case .controlShiftF12: "Ctrl + Shift + F12"
        }
    }

    public var usesDoubleShift: Bool { self == .doubleShift }
}
