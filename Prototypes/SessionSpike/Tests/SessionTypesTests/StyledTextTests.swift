import SessionTypes
import Testing

private let red = TextStyle(foreground: .indexed(1))
private let bold = TextStyle(isBold: true)

@Suite struct StyledTextTests {
    @Test func emptyTextHasNoRuns() {
        #expect(StyledText().isEmpty)
        #expect(StyledText("", style: red).runs.isEmpty)
        #expect(StyledText() == StyledText("", style: red))
        let empty = StyledText()
        #expect(empty[empty.string.startIndex..<empty.string.endIndex] == empty)
        #expect(empty.style(at: empty.string.startIndex) == nil)
    }

    @Test func joiningKeepsStylesAndMergesEqualNeighbours() {
        let text = StyledText("ab", style: red) + StyledText("cd", style: red) + "ef" + StyledText("", style: bold)
        #expect(text.string == "abcdef")
        #expect(text.segments == [.init("abcd", red), .init("ef", .plain)])
        #expect(StyledText() + text == text)
        #expect(text + StyledText() == text)
    }

    @Test func slicesAtEveryPairOfPositionsRejoin() {
        let text = StyledText("a👩‍🚀", style: red) + StyledText("e\u{301}x", style: bold) + "é🇨🇦."
        let indices = Array(text.string.unicodeScalars.indices) + [text.string.endIndex]
        for (n, lower) in indices.enumerated() {
            for upper in indices[n...] {
                let parts = [text[text.string.startIndex..<lower], text[lower..<upper], text[upper..<text.string.endIndex]]
                #expect(parts[0] + parts[1] + parts[2] == text)
                for part in parts {
                    #expect(part.runs.reduce(0) { $0 + $1.length } == part.string.utf8.count)
                }
            }
        }
    }

    @Test func sliceOnAStyleBoundaryTakesOnlyItsOwnStyle() {
        let text = StyledText("ab", style: red) + StyledText("cd", style: bold)
        let middle = text.string.index(text.string.startIndex, offsetBy: 2)
        #expect(text[text.string.startIndex..<middle].segments == [.init("ab", red)])
        #expect(text[middle..<text.string.endIndex].segments == [.init("cd", bold)])
        #expect(text[middle..<middle].isEmpty)
        #expect(text.style(at: middle) == bold)
        #expect(text.style(at: text.string.endIndex) == nil)
    }

    /// A combining mark in another style joins the letter before it, so the
    /// joined text has fewer characters than its parts.
    @Test func styleCanChangeInsideACharacter() {
        let text = StyledText("e", style: red) + StyledText("\u{301}x", style: bold)
        #expect(text.string.count == 2)
        #expect(text.segments == [.init("e", red), .init("\u{301}x", bold)])
        let x = text.string.index(before: text.string.endIndex)
        #expect(text[x..<text.string.endIndex].segments == [.init("x", bold)])
        #expect(text[text.string.startIndex..<x].segments == [.init("e", red), .init("\u{301}", bold)])
    }

    @Test func equalityComparesTheTextAsWritten() {
        // String treats these as equal, but they aren't the same bytes.
        #expect("\u{e9}" == "e\u{301}")
        #expect(StyledText("\u{e9}") != StyledText("e\u{301}"))
        #expect(StyledText("a", style: red) != StyledText("a"))
    }

    @Test func coloringChangesOnlyTheColorsInItsRange() {
        let text = StyledText("ab", style: bold) + StyledText("cd", style: red)
        let s = text.string
        let range = s.index(s.startIndex, offsetBy: 1)..<s.index(s.startIndex, offsetBy: 3)
        let colored = text.coloring(range, Highlight(foreground: .indexed(3)))
        #expect(colored.string == text.string)
        #expect(colored.segments == [
            .init("a", bold),
            .init("b", TextStyle(foreground: .indexed(3), isBold: true)),
            .init("c", TextStyle(foreground: .indexed(3))),
            .init("d", red),
        ])
        #expect(text.coloring(range, Highlight()) == text)

        let onBlue = StyledText("a", style: TextStyle(background: .indexed(4)))
        let all = onBlue.string.startIndex..<onBlue.string.endIndex
        #expect(onBlue.coloring(all, Highlight(foreground: .indexed(3))).runs.first?.style
            == TextStyle(foreground: .indexed(3), background: .indexed(4)))
        #expect(onBlue.coloring(all, Highlight(background: .indexed(2))).runs.first?.style
            == TextStyle(background: .indexed(2)))
    }

    @Test func singleLineReplacesEachLineEndingWithASpace() {
        let text = StyledText("a\r\nb", style: red) + "\nc\rd"
        #expect(text.singleLine.string == "a b c d")
        #expect(text.singleLine.segments == [.init("a b", red), .init(" c d", .plain)])
        let plain = StyledText("a;b", style: red)
        #expect(plain.singleLine == plain)
    }

    @Test func singleLineJoinsALineEndingSplitBetweenStyles() {
        let text = StyledText("a\r", style: red) + StyledText("\nb", style: bold)
        #expect(text.singleLine.string == "a b")
    }
}
