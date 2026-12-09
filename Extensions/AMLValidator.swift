//
//  AMLValidator.swift
//  Atlantis
//
//  Checks AML from scripts before the parser in NSAttributedStringAdditions.m
//  sees it. The rules and their severities are documented in
//  Documentation/Developers/AML.md under "Validation".
//

import Foundation

/// How a validation problem is treated. An error stops the AML from being
/// used; a warning is reported and the AML is used as written.
@objc(RDAMLSeverity)
public enum AMLSeverity: Int, Sendable {
    case warning
    case error
}

/// One validation rule. Each rule's severity is set in `severity`, which is
/// the one place to change when a rule should become stricter or looser.
public enum AMLRule: String, CaseIterable, Sendable {
    /// A `<` with no `>` after it.
    case unterminatedTag = "unterminated-tag"
    /// `<ansi>`, `<ansi_bg>`, `<color>` or `<bg>` with no argument at all,
    /// including closing forms such as `</ansi>`.
    case missingArgument = "missing-argument"
    /// `<ansi>` or `<ansi_bg>` whose argument isn't a whole number.
    case invalidPaletteIndex = "invalid-palette-index"
    /// `<color>` or `<bg>` whose argument is neither `-1` nor a six-digit
    /// hex code, with or without `#`.
    case invalidColorCode = "invalid-color-code"
    /// A tag the parser doesn't recognize. The parser drops it.
    case unknownTag = "unknown-tag"
    /// `<ansi>` or `<ansi_bg>` with a whole number outside -1 to 15. The
    /// parser ignores it.
    case paletteIndexOutOfRange = "palette-index-out-of-range"
    /// `<ansi>`, `<ansi_bg>`, `<color>` or `<bg>` with more than one
    /// argument. The parser uses the first.
    case extraArguments = "extra-arguments"
    /// `<ansi>` or `<ansi_bg>` followed by two spaces, which gives an empty
    /// argument. The parser reads it as palette color 0.
    case emptyArgument = "empty-argument"
    /// `<color -1>` or `<bg -1>` when the last `<ansi>` or `<ansi_bg>` value
    /// isn't a palette color that can be restored.
    case noPaletteColorToRestore = "no-palette-color-to-restore"

    public var severity: AMLSeverity {
        switch self {
        case .unterminatedTag, .missingArgument, .invalidPaletteIndex, .invalidColorCode:
            return .error
        case .unknownTag, .paletteIndexOutOfRange, .extraArguments, .emptyArgument,
             .noPaletteColorToRestore:
            return .warning
        }
    }
}

/// A problem found in one tag.
@objc(RDAMLDiagnostic)
public final class AMLDiagnostic: NSObject, Sendable {
    public let rule: AMLRule
    /// The UTF-16 offset of the tag's `<`, which is also its JavaScript
    /// string index.
    @objc public let offset: Int
    @objc public let detail: String

    init(rule: AMLRule, offset: Int, detail: String) {
        self.rule = rule
        self.offset = offset
        self.detail = detail
    }

    @objc public var ruleName: String { rule.rawValue }
    @objc public var severity: AMLSeverity { rule.severity }
    @objc public var isError: Bool { rule.severity == .error }

    /// The text shown to the user, such as
    /// `AML error at offset 6: <color red> needs -1 or a six-digit hex color such as #FF8000`.
    @objc public var message: String {
        "AML \(isError ? "error" : "warning") at offset \(offset): \(detail)"
    }

    public override var description: String { "\(rule.rawValue)@\(offset): \(detail)" }
}

/// The diagnostics for one AML string, in the order their tags appear.
@objc(RDAMLValidationResult)
public final class AMLValidationResult: NSObject, Sendable {
    @objc public let diagnostics: [AMLDiagnostic]

    init(diagnostics: [AMLDiagnostic]) {
        self.diagnostics = diagnostics
    }

    @objc public var errors: [AMLDiagnostic] { diagnostics.filter(\.isError) }
    @objc public var warnings: [AMLDiagnostic] { diagnostics.filter { !$0.isError } }
    @objc public var isValid: Bool { !diagnostics.contains(where: \.isError) }
    @objc public var firstError: AMLDiagnostic? { diagnostics.first(where: \.isError) }
}

/// Tokenizes AML the way the parser does and reports problems by tag.
///
/// The parser treats everything from a `<` to the next `>` as a tag, takes an
/// optional leading `/` as a closing form, splits the rest on single spaces,
/// and matches the first part case-insensitively. Text outside tags isn't
/// checked. Each tag reports at most one problem: the first that applies, in
/// the order the checks run below.
@objc(RDAMLValidator)
public final class AMLValidator: NSObject {
    /// The palette size the `<ansi>` range checks assume. World palettes have
    /// 16 colors.
    @objc public static let paletteSize = 16

    /// Tags the parser handles.
    static let knownTags: Set<String> = [
        "ansi", "ansi_bg", "color", "bg", "b", "i", "u", "link", "tooltip", "class", "gag",
    ]

    /// `stringAsAML` writes each carriage return as `<BR/>` (#42). The parser
    /// drops it like any unknown tag, but Atlantis produces it itself, so it
    /// isn't reported. Remove this exemption when #42 is fixed.
    static let selfProducedTag = "br/"

    private static let displayLimit = 40

    @objc(validateAML:)
    public static func validate(_ aml: String) -> AMLValidationResult {
        let text = aml as NSString
        let length = text.length
        var diagnostics: [AMLDiagnostic] = []
        var state = PaletteState()
        var pos = 0

        while pos < length {
            let open = text.range(of: "<", options: .literal, range: NSRange(location: pos, length: length - pos))
            if open.location == NSNotFound {
                break
            }

            let close = text.range(of: ">", options: .literal,
                                   range: NSRange(location: open.location, length: length - open.location))
            if close.location == NSNotFound {
                let shown = display(text.substring(from: open.location))
                diagnostics.append(AMLDiagnostic(
                    rule: .unterminatedTag, offset: open.location,
                    detail: "\(shown) has no closing '>'. Write &lt; for a literal '<'."))
                break
            }

            let block = text.substring(with: NSRange(location: open.location + 1,
                                                     length: close.location - open.location - 1))
            if let diagnostic = check(tagBlock: block, at: open.location, state: &state) {
                diagnostics.append(diagnostic)
            }
            pos = close.location + close.length
        }

        return AMLValidationResult(diagnostics: diagnostics)
    }

    /// The last palette indexes set by `<ansi>` and `<ansi_bg>`, tracked the
    /// way the parser tracks them, so `<color -1>` and `<bg -1>` can be checked.
    private struct PaletteState {
        var foreground = -1
        var background = -1
    }

    private static func check(tagBlock: String, at offset: Int, state: inout PaletteState) -> AMLDiagnostic? {
        let shown = display("<" + tagBlock + ">")
        var body = tagBlock
        if body.hasPrefix("/") {
            body.removeFirst()
        }

        let elements = body.components(separatedBy: " ")
        let tag = elements[0].lowercased()
        let argument = elements.count > 1 ? elements[1] : nil

        func diagnostic(_ rule: AMLRule, _ detail: String) -> AMLDiagnostic {
            AMLDiagnostic(rule: rule, offset: offset, detail: detail)
        }

        switch tag {
        case "ansi", "ansi_bg":
            guard let argument else {
                return diagnostic(.missingArgument, "\(shown) needs a palette index from -1 to 15.")
            }
            let value = (argument as NSString).intValue
            if tag == "ansi" {
                state.foreground = Int(value)
            } else {
                state.background = Int(value)
            }
            if argument.isEmpty {
                return diagnostic(.emptyArgument,
                                  "\(shown) has two spaces after the tag name, so its index reads as 0.")
            }
            guard isWholeNumber(argument) else {
                return diagnostic(.invalidPaletteIndex, "\(shown) needs a whole-number palette index from -1 to 15.")
            }
            if elements.count > 2 {
                return diagnostic(.extraArguments, "\(shown) has extra arguments, which are ignored.")
            }
            if value < -1 || Int(value) >= paletteSize {
                return diagnostic(.paletteIndexOutOfRange,
                                  "\(shown) is outside the palette (-1 to 15) and is ignored.")
            }
            return nil

        case "color", "bg":
            guard let argument else {
                return diagnostic(.missingArgument, "\(shown) needs -1 or a six-digit hex color such as #FF8000.")
            }
            guard argument == "-1" || isHexColor(argument) else {
                return diagnostic(.invalidColorCode, "\(shown) needs -1 or a six-digit hex color such as #FF8000.")
            }
            if elements.count > 2 {
                return diagnostic(.extraArguments, "\(shown) has extra arguments, which are ignored.")
            }
            if argument == "-1" {
                if tag == "color", !(0..<paletteSize).contains(state.foreground) {
                    return diagnostic(.noPaletteColorToRestore,
                                      "\(shown) has no palette color to restore, because no <ansi> tag from 0 to 15 came before it.")
                }
                if tag == "bg", state.background != -1, !(0..<paletteSize).contains(state.background) {
                    return diagnostic(.noPaletteColorToRestore,
                                      "\(shown) has no palette color to restore, because the last <ansi_bg> was outside the palette.")
                }
            }
            return nil

        case selfProducedTag:
            // Explicitly accepted without a warning; see selfProducedTag.
            return nil

        default:
            if knownTags.contains(tag) {
                return nil
            }
            return diagnostic(.unknownTag, "\(shown) is not an AML tag and is ignored.")
        }
    }

    private static func isWholeNumber(_ value: String) -> Bool {
        value.range(of: #"^-?[0-9]+$"#, options: .regularExpression) != nil
    }

    private static func isHexColor(_ value: String) -> Bool {
        value.range(of: #"^#?[0-9A-Fa-f]{6}$"#, options: .regularExpression) != nil
    }

    private static func display(_ tag: String) -> String {
        let characters = Array(tag)
        guard characters.count > displayLimit else { return tag }
        return String(characters.prefix(displayLimit)) + "…"
    }
}
