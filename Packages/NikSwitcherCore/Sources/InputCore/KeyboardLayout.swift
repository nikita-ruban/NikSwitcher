import Foundation

public enum KeyboardLanguage: String, CaseIterable, Sendable {
    case english = "EN"
    case russian = "RU"

    public var displayName: String {
        switch self {
        case .english: "English"
        case .russian: "Русский"
        }
    }

    public var alternative: Self {
        self == .english ? .russian : .english
    }
}

public struct KeyModifiers: OptionSet, Sendable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let shift = Self(rawValue: 1 << 0)
    public static let capsLock = Self(rawValue: 1 << 1)
    public static let option = Self(rawValue: 1 << 2)
}

public struct PhysicalKey: Equatable, Sendable {
    public let code: UInt16
    public let modifiers: KeyModifiers

    public init(code: UInt16, modifiers: KeyModifiers = []) {
        self.code = code
        self.modifiers = modifiers
    }
}

/// Conversion operates on physical keys, not a hard-coded character substitution table.
/// The system adapter supplies the translation for each selected keyboard source.
public enum LayoutConverter {
    public static func convert(
        _ keys: [PhysicalKey],
        using translate: (PhysicalKey) -> String?
    ) -> String? {
        guard !keys.isEmpty else { return nil }
        var result = ""
        for key in keys {
            guard let text = translate(key), !text.isEmpty else { return nil }
            result.append(text)
        }
        return result
    }
}
