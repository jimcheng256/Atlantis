import Foundation

public enum PatternError: Error, Equatable {
    case empty
    case duplicateName(String)
    case invalid(String)
}

public struct PatternMatch: Equatable, Sendable {
    public let range: Range<String.Index>
    /// Named captures that took part in the match.
    public let captures: [String: Range<String.Index>]
}

/// Text split into fixed parts and `{name}` placeholders.
public enum TemplatePart: Hashable, Sendable {
    case fixed(String)
    case placeholder(String)

    public static func parse(_ source: String) -> [TemplatePart] {
        var parts: [TemplatePart] = []
        var rest = source[...]
        var fixed = ""
        while let open = rest.firstIndex(of: "{") {
            fixed += rest[..<open]
            let after = rest[rest.index(after: open)...]
            if let close = after.firstIndex(of: "}"), isName(after[..<close]) {
                if !fixed.isEmpty { parts.append(.fixed(fixed)) }
                fixed = ""
                parts.append(.placeholder(String(after[..<close])))
                rest = after[after.index(after: close)...]
            } else {
                fixed += "{"
                rest = after
            }
        }
        fixed += rest
        if !fixed.isEmpty { parts.append(.fixed(fixed)) }
        return parts
    }

    private static func isName(_ text: Substring) -> Bool {
        guard let first = text.first, first.isLetter || first == "_" else { return false }
        return text.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }
    }
}

/// How much of the text a template has to match.
public enum TemplateExtent: Sendable {
    case whole
    /// Any part. A placeholder then stands for text without spaces, because
    /// nothing else says where it ends.
    case part
}

/// A template such as `{who} pages: {message}`, or a regular expression.
/// Spawn patterns, prompt checks and rules all use this.
public struct Pattern: Sendable {
    public let source: String
    /// Nil for a regular expression.
    public let extent: TemplateExtent?
    public let ignoresCase: Bool
    public let captureNames: [String]
    private let first: NSRegularExpression
    private let whole: NSRegularExpression
    /// The name of each template group, which can hold characters that a
    /// regular expression doesn't allow in a group name.
    private let groupNames: [String]?

    public init(template source: String, extent: TemplateExtent = .whole, ignoresCase: Bool = false) throws {
        let parts = TemplatePart.parse(source)
        guard !parts.isEmpty else { throw PatternError.empty }
        var names: [String] = []
        var expression = ""
        for (index, part) in parts.enumerated() {
            switch part {
            case .fixed(let text):
                expression += NSRegularExpression.escapedPattern(for: text)
            case .placeholder(let name):
                guard !names.contains(name) else { throw PatternError.duplicateName(name) }
                names.append(name)
                switch extent {
                case .whole: expression += "(.+?)"
                case .part: expression += index == parts.count - 1 ? #"(\S+)"# : #"(\S+?)"#
                }
            }
        }
        self.source = source
        self.extent = extent
        self.ignoresCase = ignoresCase
        captureNames = names
        groupNames = names
        let options = NSRegularExpression.Options.dotMatchesLineSeparators
        first = switch extent {
        case .whole: try Self.compile(#"\A(?:"# + expression + #")\z"#, ignoresCase, options)
        case .part: try Self.compile(expression, ignoresCase, options)
        }
        while expression.hasSuffix(" ") { expression.removeLast() }
        whole = try Self.compile(#"\A(?:"# + expression + #") *\z"#, ignoresCase, options)
    }

    /// A regular expression can match any part of the text.
    public init(regularExpression source: String, ignoresCase: Bool = false) throws {
        guard !source.isEmpty else { throw PatternError.empty }
        self.source = source
        extent = nil
        self.ignoresCase = ignoresCase
        groupNames = nil
        first = try Self.compile(source, ignoresCase)
        whole = try Self.compile(#"\A(?:"# + source + #") *\z"#, ignoresCase)
        captureNames = Self.groupNames(in: source)
    }

    private static func groupNames(in expression: String) -> [String] {
        // Removing each escaped character first leaves only real groups.
        expression.replacing(/\\./.dotMatchesNewlines(), with: "")
            .matches(of: /\(\?<([A-Za-z][A-Za-z0-9]*)>/).map { String($0.1) }
    }

    private static func compile(
        _ expression: String, _ ignoresCase: Bool, _ options: NSRegularExpression.Options = []
    ) throws -> NSRegularExpression {
        do {
            return try NSRegularExpression(
                pattern: expression, options: ignoresCase ? options.union(.caseInsensitive) : options)
        } catch {
            throw PatternError.invalid(error.localizedDescription)
        }
    }

    public func firstMatch(in text: String) -> PatternMatch? {
        matches(of: first, in: text).first
    }

    /// Every match that isn't empty, from left to right, without overlaps.
    public func matches(in text: String) -> [PatternMatch] {
        matches(of: first, in: text).filter { !$0.range.isEmpty }
    }

    /// Whether the pattern matches the text from start to end. Spaces at the
    /// end don't count.
    public func matchesAll(of text: String) -> Bool {
        !matches(of: whole, in: text).isEmpty
    }

    private func matches(of expression: NSRegularExpression, in text: String) -> [PatternMatch] {
        expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { result in
            guard let range = Range(result.range, in: text), text.hasCharacterBounds(range) else { return nil }
            var captures: [String: Range<String.Index>] = [:]
            for (index, name) in captureNames.enumerated() {
                let found = groupNames == nil ? result.range(withName: name) : result.range(at: index + 1)
                guard found.location != NSNotFound else { continue }
                guard let capture = Range(found, in: text), text.hasCharacterBounds(capture) else { return nil }
                captures[name] = capture
            }
            return PatternMatch(range: range, captures: captures)
        }
    }
}

extension Pattern: Equatable {
    public static func == (left: Pattern, right: Pattern) -> Bool {
        (left.source, left.extent, left.ignoresCase) == (right.source, right.extent, right.ignoresCase)
    }
}

extension String {
    /// Whether a range starts and ends between characters. A regular
    /// expression can otherwise match the `e` of a decomposed `é`, or one
    /// person in a joined emoji.
    fileprivate func hasCharacterBounds(_ range: Range<Index>) -> Bool {
        Index(range.lowerBound, within: self) != nil && Index(range.upperBound, within: self) != nil
    }
}
