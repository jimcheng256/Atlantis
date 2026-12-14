public enum TextColor: Hashable, Sendable {
    case indexed(UInt8)
    case rgb(UInt8, UInt8, UInt8)
}

public struct TextStyle: Hashable, Sendable {
    public var foreground: TextColor?
    public var background: TextColor?
    public var isBold: Bool
    public var isItalic: Bool
    public var isUnderlined: Bool
    public var isStruckThrough: Bool
    public var isInverse: Bool

    public init(
        foreground: TextColor? = nil, background: TextColor? = nil, isBold: Bool = false,
        isItalic: Bool = false, isUnderlined: Bool = false, isStruckThrough: Bool = false,
        isInverse: Bool = false
    ) {
        self.foreground = foreground
        self.background = background
        self.isBold = isBold
        self.isItalic = isItalic
        self.isUnderlined = isUnderlined
        self.isStruckThrough = isStruckThrough
        self.isInverse = isInverse
    }

    public static let plain = TextStyle()
}

/// The colors a highlight sets. Those left nil stay as they were.
public struct Highlight: Hashable, Sendable {
    public var foreground: TextColor?
    public var background: TextColor?

    public init(foreground: TextColor? = nil, background: TextColor? = nil) {
        self.foreground = foreground
        self.background = background
    }
}

public struct StyleRun: Hashable, Sendable {
    /// Counted in UTF-8 bytes. A count of characters would change when a
    /// combining mark is joined to the letter before it.
    public let length: Int
    public let style: TextStyle
}

public struct StyledSegment: Hashable, Sendable {
    public let string: String
    public let style: TextStyle

    public init(_ string: String, _ style: TextStyle) {
        self.string = string
        self.style = style
    }
}

/// Text with styles. Runs cover the whole string in order, are never empty,
/// and neighbours always differ in style.
public struct StyledText: Sendable {
    public private(set) var string: String
    public private(set) var runs: [StyleRun]

    public init() {
        string = ""
        runs = []
    }

    public init(_ string: String, style: TextStyle = .plain) {
        self.init()
        append(string, style: style)
    }

    public var isEmpty: Bool { string.isEmpty }

    public var segments: [StyledSegment] {
        var result: [StyledSegment] = []
        var start = string.startIndex
        for run in runs {
            let end = string.utf8.index(start, offsetBy: run.length)
            result.append(StyledSegment(String(string[start..<end]), run.style))
            start = end
        }
        return result
    }

    public mutating func append(_ other: String, style: TextStyle = .plain) {
        guard !other.isEmpty else { return }
        string += other
        appendRun(StyleRun(length: other.utf8.count, style: style))
    }

    public mutating func append(_ other: StyledText) {
        string += other.string
        other.runs.forEach { appendRun($0) }
    }

    private mutating func appendRun(_ run: StyleRun) {
        guard run.length > 0 else { return }
        if let last = runs.last, last.style == run.style {
            runs[runs.count - 1] = StyleRun(length: last.length + run.length, style: run.style)
        } else {
            runs.append(run)
        }
    }

    /// The text in a range of `string`, with its styles.
    public subscript(range: Range<String.Index>) -> StyledText {
        let slice = string[range]
        var result = StyledText()
        result.string = String(slice)
        let lower = string[..<slice.startIndex].utf8.count
        let upper = lower + slice.utf8.count
        var start = 0
        for run in runs {
            let end = start + run.length
            let length = min(end, upper) - max(start, lower)
            result.appendRun(StyleRun(length: max(length, 0), style: run.style))
            start = end
        }
        return result
    }

    /// The style of the text that starts at a position, or nil at the end.
    public func style(at index: String.Index) -> TextStyle? {
        self[index..<string.endIndex].runs.first?.style
    }

    public func coloring(_ range: Range<String.Index>, _ highlight: Highlight) -> StyledText {
        var result = self[string.startIndex..<range.lowerBound]
        for run in self[range].segments {
            var style = run.style
            style.foreground = highlight.foreground ?? style.foreground
            style.background = highlight.background ?? style.background
            result.append(run.string, style: style)
        }
        result.append(self[range.upperBound..<string.endIndex])
        return result
    }

    /// The text with each line ending replaced by a space, so that a value
    /// can't become a second line or a second command.
    public var singleLine: StyledText {
        // Scalars, because "\r\n" is one Character.
        guard string.unicodeScalars.contains(where: { $0 == "\n" || $0 == "\r" }) else { return self }
        var result = StyledText()
        var previous: Unicode.Scalar?
        for segment in segments {
            var scalars = String.UnicodeScalarView()
            for scalar in segment.string.unicodeScalars {
                switch scalar {
                case "\n" where previous == "\r": break
                case "\n", "\r": scalars.append(" ")
                default: scalars.append(scalar)
                }
                previous = scalar
            }
            result.append(String(scalars), style: segment.style)
        }
        return result
    }

    public static func + (left: StyledText, right: StyledText) -> StyledText {
        var result = left
        result.append(right)
        return result
    }
}

extension StyledText: Hashable {
    /// Compares the text as written. `String` treats a precomposed letter and
    /// its decomposed form as equal, but their runs have different lengths.
    public static func == (left: StyledText, right: StyledText) -> Bool {
        left.runs == right.runs && left.string.utf8.elementsEqual(right.string.utf8)
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(runs)
        for byte in string.utf8 { hasher.combine(byte) }
    }
}

extension StyledText: ExpressibleByStringLiteral {
    public init(stringLiteral value: String) {
        self.init(value)
    }
}
