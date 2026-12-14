import SessionTypes
import Testing

@Suite struct PatternTests {
    private func captures(_ pattern: Pattern, _ text: String) -> [String: String]? {
        pattern.firstMatch(in: text).map { $0.captures.mapValues { String(text[$0]) } }
    }

    @Test func templateMatchesTheWholeText() throws {
        let pattern = try Pattern(template: "[{time}] {who} pages: {message}")
        #expect(captures(pattern, "[9:14] Bob pages: hi: there") == ["time": "9:14", "who": "Bob", "message": "hi: there"])
        #expect(captures(pattern, "x [9:14] Bob pages: hi") == nil)
        #expect(captures(pattern, "[9:14] Bob pages: ") == nil)
        #expect(try Pattern(template: "{who} waves.").firstMatch(in: "Bob waves. Ann nods.") == nil)
    }

    @Test func templateTextIsLiteral() throws {
        let pattern = try Pattern(template: "a.b* {x} {not a name}")
        #expect(captures(pattern, "a.b* 1 {not a name}") == ["x": "1"])
        #expect(captures(pattern, "aXb* 1 {not a name}") == nil)
    }

    /// A regular expression's dot and dollar sign treat these specially.
    @Test func templateMatchesUnusualLineSeparators() throws {
        let pattern = try Pattern(template: "{who}: {message}")
        #expect(captures(pattern, "Bob: a\u{2028}b\u{85}c")?["message"] == "a\u{2028}b\u{85}c")
        #expect(try Pattern(template: "end").firstMatch(in: "end\n") == nil)
    }

    @Test func regularExpressionSearchesTheText() throws {
        let pattern = try Pattern(regularExpression: #"(?<who>\w+) pages(?<loud>!)?"#)
        #expect(pattern.captureNames == ["who", "loud"])
        #expect(captures(pattern, "x Bob pages: hi") == ["who": "Bob"])
        #expect(try Pattern(regularExpression: "bob", ignoresCase: true).firstMatch(in: "BOB") != nil)
        #expect(try Pattern(regularExpression: "bob").firstMatch(in: "BOB") == nil)
    }

    @Test func escapedParenthesesAreNotGroups() throws {
        #expect(try Pattern(regularExpression: #"\(?<a>"#).captureNames == [])
        #expect(try Pattern(regularExpression: #"\\(?<a>x)"#).captureNames == ["a"])
        #expect(try Pattern(regularExpression: "(?<=x)(?<a>y)").captureNames == ["a"])
    }

    @Test func invalidPatternsAreErrors() {
        #expect(throws: PatternError.self) { try Pattern(regularExpression: "(") }
        #expect(throws: PatternError.duplicateName("a")) { try Pattern(template: "{a} {a}") }
        #expect(throws: PatternError.empty) { try Pattern(template: "") }
        #expect(throws: PatternError.empty) { try Pattern(regularExpression: "") }
    }

    @Test func aMatchNeverSplitsACharacter() throws {
        let e = try Pattern(regularExpression: "e")
        #expect(e.firstMatch(in: "e\u{301}") == nil)
        let text = "e\u{301} e"
        #expect(e.firstMatch(in: text)?.range == text.index(text.startIndex, offsetBy: 2)..<text.endIndex)
        #expect(try Pattern(regularExpression: "👩").firstMatch(in: "👩‍🚀") == nil)
        #expect(try Pattern(template: "{a}e{b}").firstMatch(in: "xe\u{301}") == nil)
    }
}
