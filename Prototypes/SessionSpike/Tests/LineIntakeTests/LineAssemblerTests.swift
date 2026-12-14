import Foundation
import LineIntake
import SessionTypes
import Testing

private let start = Date(timeIntervalSinceReferenceDate: 0)

@Suite struct LineAssemblerTests {
    @Test("L1: a newline finishes a line, and carriage returns are removed")
    func newlines() {
        var assembler = LineAssembler()
        let lines = assembler.receive(.bytes(Data("one\r\n\ntw\ro\n".utf8)), at: start)
        #expect(lines.map(\.text) == ["one", "", "two"])
        #expect(lines.allSatisfy { $0.ending == .newline && $0.arrival == start })
    }
}
