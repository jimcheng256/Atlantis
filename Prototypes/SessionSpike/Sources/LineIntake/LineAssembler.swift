import Foundation
import SessionTypes

public enum IntakeInput: Equatable, Sendable {
    case bytes(Data)
}

public struct FinishedText: Equatable, Sendable {
    public let text: StyledText
    public let arrival: Date
    public let ending: Ending
}

/// Turns what arrives into finished lines.
public struct LineAssembler: Sendable {
    public init() {}

    /// Stage 1 handles complete lines only.
    public mutating func receive(_ input: IntakeInput, at time: Date) -> [FinishedText] {
        guard case .bytes(let data) = input else { return [] }
        return data.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false).dropLast().map {
            let text = String(decoding: $0.filter { $0 != UInt8(ascii: "\r") }, as: UTF8.self)
            return FinishedText(text: StyledText(text), arrival: time, ending: .newline)
        }
    }
}
