import Carbon.HIToolbox
import Foundation
import InputCore

@MainActor
struct LayoutService {
    struct Source {
        fileprivate let reference: TISInputSource
        let identifier: String
        let name: String
        let language: KeyboardLanguage?

        var displayCode: String {
            if let language { return language.rawValue }
            if identifier == "com.apple.keylayout.Ukrainian-PC" || identifier == "com.apple.keylayout.Ukrainian" {
                return "UK"
            }
            return "–"
        }
    }

    func currentSource() -> Source? {
        guard let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        return describe(current)
    }

    func source(for language: KeyboardLanguage) -> Source? {
        let sources = availableSources().filter { $0.language == language }
        if let current = currentSource(), current.language == language,
           sources.contains(where: { $0.identifier == current.identifier }) {
            return current
        }
        return sources.first
    }

    func source(identifier: String) -> Source? {
        availableSources().first { $0.identifier == identifier }
    }

    func select(_ source: Source) -> Bool {
        TISSelectInputSource(source.reference) == noErr
    }

    func translate(_ key: PhysicalKey, in source: Source) -> String? {
        guard let raw = TISGetInputSourceProperty(source.reference, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue()
        guard let bytes = CFDataGetBytePtr(data) else { return nil }
        let layout = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)

        var modifiers: UInt32 = 0
        if key.modifiers.contains(.shift) { modifiers |= UInt32(shiftKey >> 8) }
        if key.modifiers.contains(.capsLock) { modifiers |= UInt32(alphaLock >> 8) }
        if key.modifiers.contains(.option) { modifiers |= UInt32(optionKey >> 8) }
        var deadKeyState: UInt32 = 0
        var actualLength = 0
        var output = [UniChar](repeating: 0, count: 16)
        let status = output.withUnsafeMutableBufferPointer { buffer in
            UCKeyTranslate(
                layout, key.code, UInt16(kUCKeyActionDown), modifiers,
                UInt32(LMGetKbdType()), 0, &deadKeyState,
                buffer.count, &actualLength, buffer.baseAddress!
            )
        }
        guard status == noErr, deadKeyState == 0, actualLength > 0 else { return nil }
        return String(decoding: output.prefix(Int(actualLength)), as: UTF16.self)
    }

    func convertVisibleWord(_ word: String, from source: Source, to destination: Source) -> String? {
        // The ANSI letter, digit and punctuation rows; exclude navigation,
        // function and keypad keys. Shift covers capital letters.
        let codes: [UInt16] = Array(0...35) + [37, 38, 39, 40, 41, 42, 43, 44, 45, 46, 47, 50]
        let candidates = codes.flatMap { code in
            [PhysicalKey(code: code), PhysicalKey(code: code, modifiers: .shift)]
        }
        return LayoutConverter.convertVisibleWord(word, candidates: candidates,
            source: { translate($0, in: source) },
            destination: { translate($0, in: destination) })
    }

    func selectNextKeyboardLayout() -> Bool {
        let sources = availableSources()
        guard sources.count > 1 else { return false }
        let currentID = currentSource()?.identifier
        let next = sources.firstIndex { $0.identifier == currentID }.map { ($0 + 1) % sources.count } ?? 0
        return select(sources[next])
    }

    func availableSources() -> [Source] {
        guard let list = TISCreateInputSourceList(nil, false)?.takeRetainedValue() as? [TISInputSource] else { return [] }
        return list.compactMap(describe).filter {
            TISGetInputSourceProperty($0.reference, kTISPropertyUnicodeKeyLayoutData) != nil &&
            booleanProperty($0.reference, kTISPropertyInputSourceIsEnabled) &&
            booleanProperty($0.reference, kTISPropertyInputSourceIsSelectCapable)
        }
    }

    private func describe(_ source: TISInputSource) -> Source? {
        guard let identifier = stringProperty(source, kTISPropertyInputSourceID) else { return nil }
        let name = stringProperty(source, kTISPropertyLocalizedName) ?? identifier
        let language: KeyboardLanguage?
        switch identifier {
        case "com.apple.keylayout.US", "com.apple.keylayout.ABC": language = .english
        case "com.apple.keylayout.Russian", "com.apple.keylayout.RussianWin": language = .russian
        default: language = nil
        }
        return Source(reference: source, identifier: identifier, name: name, language: language)
    }

    private func booleanProperty(_ source: TISInputSource, _ key: CFString) -> Bool {
        guard let raw = TISGetInputSourceProperty(source, key) else { return false }
        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(raw).takeUnretainedValue())
    }

    private func stringProperty(_ source: TISInputSource, _ key: CFString) -> String? {
        guard let raw = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
    }
}
