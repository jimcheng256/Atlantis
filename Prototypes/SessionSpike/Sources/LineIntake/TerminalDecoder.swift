import Foundation
import SessionTypes

/// Decodes UTF-8 and SGR styles. Removes carriage returns and other escape
/// sequences.
struct TerminalDecoder: Sendable {
    struct Output {
        let scalar: Unicode.Scalar
        let style: TextStyle
        /// When the first byte of the character arrived.
        let arrival: Date
    }

    private enum State: Equatable {
        case ground
        /// The bytes so far, and how many the character needs.
        case character([UInt8], length: Int)
        case escape
        /// After `ESC (` and similar, which take one more byte.
        case designation
        case control([UInt8])
        /// Text such as a window title, up to BEL or `ESC \`.
        case string(sawEscape: Bool)
    }

    private var state = State.ground
    private var style = TextStyle.plain
    private var heldSince: Date?
    private(set) var heldByteCount = 0

    mutating func decode(_ byte: UInt8, at time: Date) -> [Output] {
        if state == .ground { heldSince = time }
        let output = step(byte, at: time)
        heldByteCount = state == .ground ? 0 : heldByteCount + 1
        return output
    }

    private mutating func step(_ byte: UInt8, at time: Date) -> [Output] {
        switch state {
        case .ground:
            switch byte {
            case 0x1B: state = .escape
            case 0x0D: break
            case ..<0x80: return emit(Unicode.Scalar(byte))
            case 0xC2...0xDF: state = .character([byte], length: 2)
            case 0xE0...0xEF: state = .character([byte], length: 3)
            case 0xF0...0xF4: state = .character([byte], length: 4)
            default: return emit("\u{FFFD}")
            }
            return []
        case .character(let bytes, let length):
            guard Self.canFollow(bytes, byte) else {
                return emit("\u{FFFD}") + restart(byte, at: time)
            }
            guard bytes.count + 1 == length else {
                state = .character(bytes + [byte], length: length)
                return []
            }
            return emit(String(decoding: bytes + [byte], as: UTF8.self).unicodeScalars.first ?? "\u{FFFD}")
        case .escape:
            switch byte {
            case 0x5B: state = .control([])
            case 0x5D, 0x50, 0x58, 0x5E, 0x5F: state = .string(sawEscape: false)
            case 0x20...0x2F: state = .designation
            case 0x30...0x7E: state = .ground
            default: return restart(byte, at: time)
            }
            return []
        case .designation:
            guard (0x20...0x7E).contains(byte) else { return restart(byte, at: time) }
            if byte >= 0x30 { state = .ground }
            return []
        case .control(let parameters):
            switch byte {
            case 0x0D: break
            case 0x20...0x3F: state = .control(parameters + [byte])
            case 0x40...0x7E:
                if byte == UInt8(ascii: "m") { applyStyles(parameters) }
                state = .ground
            default: return restart(byte, at: time)
            }
            return []
        case .string(let sawEscape):
            // A newline ends it, so a broken one can't hide the text after it.
            if byte == 0x0A { return restart(byte, at: time) }
            let isDone = byte == 0x07 || (sawEscape && byte == UInt8(ascii: "\\"))
            state = isDone ? .ground : .string(sawEscape: byte == 0x1B)
            return []
        }
    }

    private mutating func emit(_ scalar: Unicode.Scalar) -> [Output] {
        state = .ground
        return heldSince.map { [Output(scalar: scalar, style: style, arrival: $0)] } ?? []
    }

    /// Gives up on what was held and reads the byte as the start of something
    /// else.
    private mutating func restart(_ byte: UInt8, at time: Date) -> [Output] {
        state = .ground
        heldSince = time
        heldByteCount = 0
        return step(byte, at: time)
    }

    /// Whether a byte can continue a character. The first two bytes rule out
    /// overlong forms, surrogates and values past the end of Unicode.
    private static func canFollow(_ bytes: [UInt8], _ byte: UInt8) -> Bool {
        guard bytes.count == 1 else { return (0x80...0xBF).contains(byte) }
        switch bytes[0] {
        case 0xE0: return (0xA0...0xBF).contains(byte)
        case 0xED: return (0x80...0x9F).contains(byte)
        case 0xF0: return (0x90...0xBF).contains(byte)
        case 0xF4: return (0x80...0x8F).contains(byte)
        default: return (0x80...0xBF).contains(byte)
        }
    }

    private mutating func applyStyles(_ parameters: [UInt8]) {
        let text = String(decoding: parameters, as: UTF8.self)
        guard text.allSatisfy({ $0.isNumber || $0 == ";" || $0 == ":" }) else { return }
        // An empty code is 0. One that doesn't fit in an Int is ignored.
        var codes = text.split(omittingEmptySubsequences: false, whereSeparator: { $0 == ";" || $0 == ":" })
            .map { $0.isEmpty ? 0 : Int($0) ?? -1 }[...]
        while let code = codes.popFirst() {
            switch code {
            case 0: style = .plain
            case 1: style.isBold = true
            case 3: style.isItalic = true
            case 4: style.isUnderlined = true
            case 7: style.isInverse = true
            case 9: style.isStruckThrough = true
            case 22: style.isBold = false
            case 23: style.isItalic = false
            case 24: style.isUnderlined = false
            case 27: style.isInverse = false
            case 29: style.isStruckThrough = false
            case 30...37: style.foreground = .indexed(UInt8(code - 30))
            case 38: style.foreground = Self.color(&codes) ?? style.foreground
            case 39: style.foreground = nil
            case 40...47: style.background = .indexed(UInt8(code - 40))
            case 48: style.background = Self.color(&codes) ?? style.background
            case 49: style.background = nil
            case 90...97: style.foreground = .indexed(UInt8(code - 82))
            case 100...107: style.background = .indexed(UInt8(code - 92))
            default: break
            }
        }
    }

    /// Reads the codes after a 38 or 48.
    private static func color(_ codes: inout ArraySlice<Int>) -> TextColor? {
        let count = switch codes.popFirst() {
        case 5: 1
        case 2: 3
        default: 0
        }
        let values = codes.prefix(count).compactMap { UInt8(exactly: $0) }
        codes = codes.dropFirst(count)
        guard count > 0, values.count == count else { return nil }
        return count == 1 ? .indexed(values[0]) : .rgb(values[0], values[1], values[2])
    }
}
