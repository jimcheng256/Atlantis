import Foundation
import LineIntake
import SessionTypes
import Testing

private func at(_ seconds: TimeInterval) -> Date { Date(timeIntervalSinceReferenceDate: seconds) }
private let red = TextStyle(foreground: .indexed(1))

/// Enough of a read to compare: the time depends on how bytes are divided.
private struct Finished: Equatable {
    let text: StyledText
    let ending: Ending
    init(_ text: StyledText, _ ending: Ending = .newline) { (self.text, self.ending) = (text, ending) }
    init(_ finished: FinishedText) { self.init(finished.text, finished.ending) }
}

extension LineAssembler {
    fileprivate mutating func receive(_ text: String, at seconds: TimeInterval = 0) -> [FinishedText] {
        receive(.bytes(Data(text.utf8)), at: at(seconds))
    }
    fileprivate mutating func receive(bytes: [UInt8], at seconds: TimeInterval = 0) -> [FinishedText] {
        receive(.bytes(Data(bytes)), at: at(seconds))
    }
}

@Suite struct FinishingLinesTests {
    @Test("L1: a newline finishes a line, and carriage returns are removed")
    func newlines() {
        var assembler = LineAssembler()
        let lines = assembler.receive("one\r\n\ntw\ro\n")
        #expect(lines.map(Finished.init) == [Finished("one"), Finished(""), Finished("two")])
        #expect(lines.allSatisfy { $0.arrival == at(0) })
    }

    @Test("L2: text without an ending is unfinished")
    func unfinishedText() {
        var assembler = LineAssembler()
        #expect(assembler.receive("HP: 5") == [])
        #expect(assembler.unfinished == "HP: 5")
        #expect(assembler.receive("0\nx").map(Finished.init) == [Finished("HP: 50")])
        #expect(assembler.unfinished == "x")
    }

    @Test("L3: an incomplete character is held back until it's complete")
    func splitCharacter() {
        var assembler = LineAssembler()
        let rocket = Array("🚀".utf8)
        for count in 1...3 {
            _ = assembler.receive(bytes: [rocket[count - 1]])
            #expect(assembler.unfinished.isEmpty)
            #expect(assembler.heldByteCount == count)
        }
        _ = assembler.receive(bytes: [rocket[3]])
        #expect(assembler.unfinished == "🚀")
        #expect(assembler.heldByteCount == 0)
    }

    @Test("L3, L4: an incomplete escape sequence is held back, and its style carries over")
    func splitEscapeSequence() {
        var assembler = LineAssembler()
        for piece in ["a\u{1b}", "[3", "1"] {
            #expect(assembler.receive(piece) == [])
            #expect(assembler.unfinished == "a")
        }
        let lines = assembler.receive("mb\nc") + assembler.receive("d\n\u{1b}[0me\n")
        #expect(lines.map(\.text) == [
            "a" + StyledText("b", style: red), StyledText("cd", style: red), "e",
        ])
    }

    @Test("L4: the SGR codes that set and clear each style")
    func styles() {
        func style(_ codes: String) -> TextStyle? {
            var assembler = LineAssembler()
            _ = assembler.receive("\u{1b}[\(codes)mx")
            return assembler.unfinished.runs.first?.style
        }
        #expect(style("1;3;4;7;9") == TextStyle(
            isBold: true, isItalic: true, isUnderlined: true, isStruckThrough: true, isInverse: true))
        #expect(style("1;3;4;7;9;22;23;24;27;29") == .plain)
        #expect(style("37;44") == TextStyle(foreground: .indexed(7), background: .indexed(4)))
        #expect(style("90;107") == TextStyle(foreground: .indexed(8), background: .indexed(15)))
        #expect(style("31;41;39;49") == .plain)
        #expect(style("38;5;200;48;2;1;2;3;1") == TextStyle(
            foreground: .indexed(200), background: .rgb(1, 2, 3), isBold: true))
        #expect(style("31;") == .plain)
        #expect(style("31;0;1") == TextStyle(isBold: true))
        // Incomplete, out of range or unknown codes change nothing.
        #expect(style("38;5") == .plain)
        #expect(style("38;5;300;1") == TextStyle(isBold: true))
        #expect(style("31;99999999999999999999") == red)
        #expect(style("?31") == .plain)
    }

    @Test("Sequences other than styles are removed")
    func otherSequences() {
        var assembler = LineAssembler()
        let lines = assembler.receive("a\u{1b}[2Jb\u{1b}]0;title\u{7}c\u{1b}]0;title\u{1b}\\d\u{1b}7e\u{1b}(Bf\n")
        #expect(lines.map(\.text) == ["abcdef"])
    }

    @Test("A newline ends a broken sequence, so it can't hide the lines that follow")
    func brokenSequences() {
        var assembler = LineAssembler()
        let lines = assembler.receive("a\u{1b}[31\nb\u{1b}]0;title\nc\u{1b}\nd\n")
        #expect(lines.map(\.text) == ["a", "b", "c", "d"])
        #expect(assembler.receive("\u{1b}[3é\n").map(\.text) == ["é"])
        #expect(assembler.receive("\u{1b}[3\u{1b}[31mx\n").map(\.text) == [StyledText("x", style: red)])
    }

    @Test("L5: lines are the same however the bytes are divided")
    func everyDivision() {
        let bytes = Array("\u{1b}[31mré🚀\r\n\nx\u{1b}[38;5;9my\u{1b}]t\u{1b}\\\n\r\u{1b}[0mz\n".utf8) + [0xE2, 0x82, 0x0A, 0xFF, 0x0A]
        func lines(_ reads: [ArraySlice<UInt8>]) -> [Finished] {
            var assembler = LineAssembler()
            return reads.flatMap { assembler.receive(bytes: Array($0)) }.map(Finished.init)
        }
        let whole = lines([bytes[...]])
        #expect(whole.map(\.text.string) == ["ré🚀", "", "xy", "z", "\u{FFFD}", "\u{FFFD}"])
        for first in bytes.indices {
            for second in first..<bytes.count {
                #expect(lines([bytes[..<first], bytes[first..<second], bytes[second...]]) == whole)
            }
        }
        #expect(lines(bytes.indices.map { bytes[$0...$0] }) == whole)
    }

    @Test("Invalid bytes become the same replacements as Swift's own decoder")
    func invalidBytes() {
        var generator = SystemRandomNumberGenerator()
        // Bytes near the boundaries of valid sequences, to reach every case.
        let choices: [UInt8] = [
            0x41, 0x7F, 0x80, 0x8F, 0x90, 0x9F, 0xA0, 0xBF, 0xC0, 0xC1, 0xC2, 0xDF, 0xE0, 0xE1, 0xEC, 0xED,
            0xEE, 0xEF, 0xF0, 0xF1, 0xF3, 0xF4, 0xF5, 0xFF,
        ]
        for _ in 0..<5000 {
            let bytes = (0..<8).map { _ in choices.randomElement(using: &generator)! }
            var assembler = LineAssembler()
            let lines = bytes.flatMap { assembler.receive(bytes: [$0]) } + assembler.receive("\n")
            #expect(lines.map(\.text) == [StyledText(String(decoding: bytes, as: UTF8.self))], "\(bytes)")
        }
    }

    @Test("L6: disconnecting finishes the text, drops held bytes and starts afresh")
    func disconnecting() {
        var assembler = LineAssembler()
        _ = assembler.receive(.promptMark, at: at(0))
        _ = assembler.receive(bytes: Array("\u{1b}[31mab".utf8) + [0xE2])
        #expect(assembler.receive(.disconnected, at: at(1)).map(Finished.init)
            == [Finished(StyledText("ab", style: red), .disconnected)])
        #expect(assembler.heldByteCount == 0 && !assembler.sawPromptMark && assembler.unfinished.isEmpty)
        #expect(assembler.receive("c\n").map(\.text) == ["c"])
        #expect(assembler.receive(.disconnected, at: at(1)) == [])
    }

    @Test("L8: a line's time is when its first character arrived")
    func times() {
        var assembler = LineAssembler()
        _ = assembler.receive("ab", at: 1)
        #expect(assembler.receive("c\nd", at: 2).map(\.arrival) == [at(1)])
        #expect(assembler.receive("\n\n", at: 3).map(\.arrival) == [at(2), at(3)])
        // The first character was split.
        _ = assembler.receive(bytes: [0xC3], at: 4)
        #expect(assembler.receive(bytes: [0xA9, 0x0A], at: 5).map(\.arrival) == [at(4)])
        // A prompt, and a partial line closed much later.
        _ = assembler.receive("hp>", at: 6)
        #expect(assembler.receive(.promptMark, at: at(7)).map(\.arrival) == [at(6)])
        _ = assembler.receive("name: ", at: 8)
        #expect(assembler.receive(.inputSent, at: at(500)).map(\.arrival) == [at(8)])
        // The newline dropped under P6 doesn't count.
        _ = assembler.receive("\r\n", at: 501)
        #expect(assembler.receive("x\n", at: 502).map(\.arrival) == [at(502)])
    }

    /// Games often send these straight after a newline. Counting them would
    /// give the next line, however late, the time of the one before.
    @Test("L8: a style or carriage return on its own doesn't start a line")
    func timesIgnoreControls() {
        var assembler = LineAssembler()
        _ = assembler.receive("a\n\r\u{1b}[0m", at: 1)
        #expect(assembler.receive("b\n", at: 600).map(\.arrival) == [at(600)])
    }
}

@Suite struct ClosingTests {
    @Test("P1: a mark closes unfinished text as a prompt, and otherwise does nothing")
    func promptMark() {
        var assembler = LineAssembler()
        #expect(assembler.receive(.promptMark, at: at(0)) == [])
        #expect(assembler.sawPromptMark)
        // Nothing was closed, so a newline is a blank line.
        #expect(assembler.receive("\nhp>").map(Finished.init) == [Finished("")])
        #expect(assembler.receive(.promptMark, at: at(0)).map(Finished.init) == [Finished("hp>", .prompt)])
        #expect(assembler.unfinished.isEmpty)
    }

    @Test("P2: input closes unfinished text as it is")
    func inputSent() {
        var assembler = LineAssembler()
        #expect(assembler.receive(.inputSent, at: at(0)) == [])
        _ = assembler.receive("name: ")
        #expect(assembler.receive(.inputSent, at: at(0)).map(Finished.init) == [Finished("name: ", .inputSent)])
        #expect(!assembler.sawPromptMark)
    }

    @Test("P6: one newline after a prompt or input is dropped", arguments: [
        IntakeInput.promptMark, .promptAccepted, .inputSent,
    ])
    func newlineAfterClosing(_ closing: IntakeInput) {
        func lines(_ following: String...) -> [StyledText] {
            var assembler = LineAssembler()
            _ = assembler.receive("> ")
            _ = assembler.receive(closing, at: at(0))
            return following.flatMap { assembler.receive($0) }.map(\.text)
        }
        #expect(lines("\r\nBob\n") == ["Bob"])
        #expect(lines("\r", "\u{1b}[0m", "\n", "Bob\n") == ["Bob"])
        #expect(lines("\n\nBob\n") == ["", "Bob"])
        #expect(lines("Bob\n\n") == ["Bob", ""])
    }

    @Test("L3: a character split by a prompt or input goes to the next line")
    func splitAroundClosing() {
        var assembler = LineAssembler()
        _ = assembler.receive(bytes: Array("> ".utf8) + [0xC3], at: 1)
        #expect(assembler.receive(.inputSent, at: at(2)).map(\.text) == ["> "])
        let lines = assembler.receive(bytes: [0xA9, 0x0A], at: 3)
        #expect(lines.map(\.text) == ["é"] && lines.map(\.arrival) == [at(1)])
    }
}

@Suite struct PatternPromptCheckTests {
    private func check(_ pattern: Pattern, _ text: String, sawMark: Bool = false) -> Pending {
        PatternPromptCheck(pattern).check(
            PromptCandidate(text: StyledText(text), recent: [], sawPromptMark: sawMark))
    }

    @Test("P4: a pattern has to match all of the text, apart from trailing spaces")
    func wholeText() throws {
        let template = try Pattern(template: "{hp}hp {mp}mv>")
        #expect(check(template, "50hp 20mv>") == .closeAsPrompt)
        #expect(check(template, "50hp 20mv>   ") == .closeAsPrompt)
        #expect(check(template, "50hp 20mv> x") == .wait)
        #expect(check(try Pattern(template: "name: "), "name:") == .closeAsPrompt)
        #expect(check(try Pattern(template: "{name}: "), "Bob:") == .closeAsPrompt)
        let expression = try Pattern(regularExpression: #"\d+|\d+hp>"#)
        #expect(check(expression, "50hp> ") == .closeAsPrompt)
        #expect(check(expression, "50hp") == .wait)
        #expect(check(expression, "x 50hp>") == .wait)
    }

    @Test("P5: a pattern isn't used after a mark")
    func afterMark() throws {
        #expect(check(try Pattern(template: ">"), ">", sawMark: true) == .wait)
    }
}
