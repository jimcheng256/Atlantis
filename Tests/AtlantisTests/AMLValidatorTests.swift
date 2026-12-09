import XCTest
@testable import Atlantis

/// Covers each rule in `AMLValidator`, which Documentation/Developers/AML.md
/// lists under "Validation".
final class AMLValidatorTests: XCTestCase {
    private func diagnostics(_ aml: String) -> [AMLDiagnostic] {
        AMLValidator.validate(aml).diagnostics
    }

    private func assertSingle(_ aml: String, _ rule: AMLRule, at offset: Int,
                              file: StaticString = #filePath, line: UInt = #line) {
        let found = diagnostics(aml)
        XCTAssertEqual(found.count, 1, "\(aml): \(found)", file: file, line: line)
        XCTAssertEqual(found.first?.rule, rule, aml, file: file, line: line)
        XCTAssertEqual(found.first?.offset, offset, aml, file: file, line: line)
    }

    private func assertClean(_ aml: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(diagnostics(aml), [], aml, file: file, line: line)
    }

    // MARK: - Severities

    func testRuleSeveritiesMatchTheDocumentedTable() {
        let errors: Set<AMLRule> = [.unterminatedTag, .missingArgument, .invalidPaletteIndex, .invalidColorCode]
        for rule in AMLRule.allCases {
            XCTAssertEqual(rule.severity, errors.contains(rule) ? .error : .warning, rule.rawValue)
        }
        XCTAssertEqual(AMLRule.allCases.count, 9)
    }

    func testWarningsLeaveTheAMLValidAndErrorsDoNot() {
        let warned = AMLValidator.validate("<p>text")
        XCTAssertTrue(warned.isValid)
        XCTAssertEqual(warned.warnings.count, 1)
        XCTAssertNil(warned.firstError)

        let failed = AMLValidator.validate("<p><ansi>text<b")
        XCTAssertFalse(failed.isValid)
        XCTAssertEqual(failed.diagnostics.map(\.rule), [.unknownTag, .missingArgument, .unterminatedTag])
        XCTAssertEqual(failed.errors.map(\.rule), [.missingArgument, .unterminatedTag])
        XCTAssertEqual(failed.warnings.map(\.rule), [.unknownTag])
        XCTAssertEqual(failed.firstError?.rule, .missingArgument)
    }

    func testMessageNamesSeverityOffsetAndTag() {
        let error = AMLValidator.validate("hello <color red>").firstError
        XCTAssertEqual(error?.message,
                       "AML error at offset 6: <color red> needs -1 or a six-digit hex color such as #FF8000.")
        XCTAssertEqual(error?.ruleName, "invalid-color-code")
        XCTAssertEqual(error?.severity, .error)

        let warning = AMLValidator.validate("<blink>").diagnostics.first
        XCTAssertEqual(warning?.message, "AML warning at offset 0: <blink> is not an AML tag and is ignored.")
        XCTAssertFalse(warning?.isError ?? true)
    }

    // MARK: - Valid AML

    func testDocumentedExampleIsClean() {
        assertClean("<class loot><tooltip Picked up at 14:02>"
            + "<ansi 11><b>Loot:</b><ansi -1> 3 gold &amp; a "
            + "<link https://wiki.example/rope><u>rope</u></link>\n")
    }

    func testEveryKnownTagIsAcceptedInEitherCaseAndClosingForm() {
        assertClean("plain text with > and &unknown; entities")
        assertClean("")
        assertClean("<B>x</B><I>x</i><u>x</U><LINK http://a?b=1&c=2>x</link><link>")
        assertClean("<ANSI 1><Ansi_Bg 15><COLOR #a0B1c2><bg 0A0B0C><color ffffff><bg #FFFFFF>")
        assertClean("<tooltip a b c><class x><gag log screen><gag><class><tooltip>")
        assertClean("<ansi -1><ansi_bg -1><ansi 0><ansi_bg 0>")
    }

    func testSelfProducedLineBreakTagIsAcceptedWithoutWarning() {
        assertClean("one<BR/>two<br/>three")
        // Only the exact self-produced form is exempt.
        assertSingle("<br>", .unknownTag, at: 0)
        assertSingle("<BR />", .unknownTag, at: 0)
    }

    // MARK: - Unterminated tags (#20)

    func testUnterminatedTagIsAnErrorAtItsOpeningBracket() {
        assertSingle("hello <b", .unterminatedTag, at: 6)
        assertSingle("<", .unterminatedTag, at: 0)
        assertSingle("a < b", .unterminatedTag, at: 2)
        assertSingle("<b>bold</b> then <i", .unterminatedTag, at: 17)
    }

    func testOnlyTheLastBracketCanBeUnterminated() {
        // As in the parser, a tag runs to the next '>', so an earlier '<'
        // becomes part of a longer tag rather than an unterminated one.
        assertSingle("a < b <i>", .unknownTag, at: 2)
        assertClean("&lt;b&gt; is escaped")
    }

    func testUnterminatedTagMessageIsTruncated() {
        let tail = String(repeating: "x", count: 100)
        let message = AMLValidator.validate("<" + tail).firstError?.message
        XCTAssertEqual(message, "AML error at offset 0: <" + String(repeating: "x", count: 39)
            + "… has no closing '>'. Write &lt; for a literal '<'.")
    }

    // MARK: - Color tag arguments (#40)

    func testColorTagsWithoutAnArgumentAreErrors() {
        for tag in ["ansi", "ansi_bg", "color", "bg"] {
            assertSingle("<\(tag)>", .missingArgument, at: 0)
            assertSingle("x</\(tag)>", .missingArgument, at: 1)
            assertSingle("<\(tag.uppercased())>", .missingArgument, at: 0)
        }
    }

    func testPaletteIndexMustBeAWholeNumber() {
        for argument in ["red", "1.5", "+1", "1a", "0x1", "--1", "-"] {
            assertSingle("<ansi \(argument)>", .invalidPaletteIndex, at: 0)
            assertSingle("<ansi_bg \(argument)>", .invalidPaletteIndex, at: 0)
        }
    }

    func testColorCodeMustBeMinusOneOrSixHexDigits() {
        for argument in ["red", "orange", "#fff", "fff", "#ffffff00", "#gggggg", "##ffffff", "-2", "0", "#"] {
            assertSingle("<color \(argument)>", .invalidColorCode, at: 0)
            assertSingle("<bg \(argument)>", .invalidColorCode, at: 0)
        }
    }

    func testEmptyColorCodeIsAnError() {
        assertSingle("<color  #ff0000>", .invalidColorCode, at: 0)
        assertSingle("<bg  -1>", .invalidColorCode, at: 0)
    }

    // MARK: - Warnings

    func testUnknownTagsWarn() {
        assertSingle("<p>", .unknownTag, at: 0)
        assertSingle("x<>", .unknownTag, at: 1)
        assertSingle("x</>", .unknownTag, at: 1)
        assertSingle("<ansi\t1>", .unknownTag, at: 0)
        assertSingle("<span class=x>", .unknownTag, at: 0)
    }

    func testPaletteIndexOutsideThePaletteWarns() {
        for argument in ["16", "99", "-2", "2147483648"] {
            assertSingle("<ansi \(argument)>", .paletteIndexOutOfRange, at: 0)
            assertSingle("<ansi_bg \(argument)>", .paletteIndexOutOfRange, at: 0)
        }
        assertClean("<ansi 15><ansi_bg 15><ansi -1><ansi 007>")
    }

    func testExtraArgumentsOnColorTagsWarn() {
        assertSingle("<ansi 1 2>", .extraArguments, at: 0)
        assertSingle("<ansi_bg 1 >", .extraArguments, at: 0)
        assertSingle("<color #ff0000 bold>", .extraArguments, at: 0)
        assertSingle("<bg -1 x>", .extraArguments, at: 0)
    }

    func testEmptyPaletteArgumentWarns() {
        assertSingle("<ansi  1>", .emptyArgument, at: 0)
        assertSingle("<ansi_bg >", .emptyArgument, at: 0)
    }

    func testColorRestoreNeedsAPaletteForeground() {
        assertSingle("<color -1>", .noPaletteColorToRestore, at: 0)
        assertSingle("<ansi -1><color -1>", .noPaletteColorToRestore, at: 9)
        XCTAssertEqual(diagnostics("<ansi 16><color -1>").map(\.offset), [0, 9])
        XCTAssertEqual(diagnostics("<ansi 20>x<color -1>").map(\.rule),
                       [.paletteIndexOutOfRange, .noPaletteColorToRestore])
        assertClean("<ansi 3><color #000000><color -1>")
        assertClean("<ansi 0><color -1>")
    }

    func testColorRestoreFollowsTheParsersLastIndexEvenWhenInvalid() {
        // The parser reads "red" as 0, so <color -1> restores color 0.
        XCTAssertEqual(diagnostics("<ansi red><color -1>").map(\.rule), [.invalidPaletteIndex])
        XCTAssertEqual(diagnostics("<ansi  ><color -1>").map(\.rule), [.emptyArgument])
    }

    func testBackgroundRestoreAllowsTheDefaultButNotAnOutOfRangeIndex() {
        assertClean("<bg -1>")
        assertClean("<ansi_bg -1><bg -1>")
        assertClean("<ansi_bg 4><bg -1>")
        XCTAssertEqual(diagnostics("<ansi_bg 16><bg -1>").map(\.rule),
                       [.paletteIndexOutOfRange, .noPaletteColorToRestore])
        XCTAssertEqual(diagnostics("<ansi_bg -3><bg -1>").map(\.rule),
                       [.paletteIndexOutOfRange, .noPaletteColorToRestore])
    }

    // MARK: - Offsets

    func testOffsetsCountUTF16UnitsLikeJavaScript() {
        // U+1F600 is two UTF-16 units, so the tag starts at JavaScript index 3.
        assertSingle("😀 <p>", .unknownTag, at: 3)
        assertSingle("é<b>😀😀<color x>", .invalidColorCode, at: 8)
    }

    func testEachTagReportsInDocumentOrder() {
        let found = diagnostics("<p>a<ansi 99>b<q>c<color>")
        XCTAssertEqual(found.map(\.rule), [.unknownTag, .paletteIndexOutOfRange, .unknownTag, .missingArgument])
        XCTAssertEqual(found.map(\.offset), [0, 4, 14, 18])
    }
}
