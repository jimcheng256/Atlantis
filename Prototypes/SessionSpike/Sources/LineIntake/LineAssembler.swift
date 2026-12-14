import Foundation
import SessionTypes

public enum IntakeInput: Equatable, Sendable {
    case bytes(Data)
    /// A GA or EOR.
    case promptMark
    /// The prompt check accepted the unfinished text.
    case promptAccepted
    /// The user sent something to the server.
    case inputSent
    case disconnected
}

public struct FinishedText: Equatable, Sendable {
    public let text: StyledText
    public let arrival: Date
    public let ending: Ending
}

/// Turns what arrives into finished lines. Works one byte at a time, so the
/// result can't depend on how the bytes were divided into reads.
public struct LineAssembler: Sendable {
    /// Text that has arrived without an ending.
    public private(set) var unfinished = StyledText()
    /// Whether a GA or EOR has arrived on this connection.
    public private(set) var sawPromptMark = false
    /// When the first character of `unfinished` arrived.
    private var arrival: Date?
    private var decoder = TerminalDecoder()
    /// Set after a prompt or input. A newline that follows belongs to it.
    private var dropsNextNewline = false

    public init() {}

    /// Bytes of an incomplete character or escape sequence.
    public var heldByteCount: Int { decoder.heldByteCount }

    public mutating func receive(_ input: IntakeInput, at time: Date) -> [FinishedText] {
        switch input {
        case .bytes(let data):
            return data.flatMap { byte in
                decoder.decode(byte, at: time).compactMap { receive($0) }
            }
        case .promptMark:
            sawPromptMark = true
            return close(.prompt)
        case .promptAccepted:
            return close(.prompt)
        case .inputSent:
            return close(.inputSent)
        case .disconnected:
            let finished = close(.disconnected)
            self = LineAssembler()
            return finished
        }
    }

    private mutating func receive(_ character: TerminalDecoder.Output) -> FinishedText? {
        defer { dropsNextNewline = false }
        guard character.scalar == "\n" else {
            unfinished.append(String(character.scalar), style: character.style)
            arrival = arrival ?? character.arrival
            return nil
        }
        return dropsNextNewline ? nil : finish(.newline, at: arrival ?? character.arrival)
    }

    private mutating func close(_ ending: Ending) -> [FinishedText] {
        guard let arrival else { return [] }
        dropsNextNewline = true
        return [finish(ending, at: arrival)]
    }

    private mutating func finish(_ ending: Ending, at time: Date) -> FinishedText {
        defer {
            unfinished = StyledText()
            arrival = nil
        }
        return FinishedText(text: unfinished, arrival: time, ending: ending)
    }
}
