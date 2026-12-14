import RuleEngine
import SessionTypes

extension JSONValue {
    /// Text is a template for the whole line.
    func pattern() throws -> Pattern {
        do {
            if isText { return try Pattern(template: text()) }
            return try object { fields in
                let ignoresCase = try fields["ignoreCase"]?.flag() ?? false
                let (kind, source) = try fields.kind("template", "regex")
                if kind == "regex" { return try Pattern(regularExpression: source.text(), ignoresCase: ignoresCase) }
                let isPart = try fields["part"]?.flag() ?? false
                return try Pattern(template: source.text(), extent: isPart ? .part : .whole, ignoresCase: ignoresCase)
            }
        } catch let error as PatternError {
            throw fail("\(error)")
        }
    }

    func source() throws -> TextSource {
        let name = try text()
        return name == "line" ? .line : .variable(Variable(name))
    }

    func variable() throws -> Variable {
        guard case .variable(let variable) = try source() else {
            throw fail("\"line\" always means the received line, so it can't be a variable")
        }
        return variable
    }

    /// Text is a template.
    func expression() throws -> TextExpression {
        if isText { return .template(TextTemplate(try text())) }
        return try object { fields in
            func input(_ key: String) throws -> TextSource { try fields[key]?.source() ?? .line }
            let (kind, value) = try fields.kind("copy", "replace", "highlight", "call")
            switch kind {
            case "copy":
                return .copy(try value.source())
            case "replace":
                return .replacing(try input("in"), try value.pattern(), with: TextTemplate(try fields.required("with").text()))
            case "highlight":
                let highlight = Highlight(
                    foreground: try fields["foreground"]?.color(), background: try fields["background"]?.color())
                return .highlighting(
                    try input("in"), try value.pattern(), capture: try fields["capture"]?.text(), highlight)
            default:
                return .function(try value.text(), try input("of"))
            }
        }
    }

    private func color() throws -> TextColor {
        guard let index = UInt8(exactly: try number()) else { throw fail("expected a color from 0 to 255") }
        return .indexed(index)
    }

    func spawn() throws -> SpawnPath { SpawnPath(try text()) }

    private func trigger() throws -> Trigger {
        if isList {
            return .text(Set(try list().map { try $0.choice(["line": .line, "prompt": .prompt, "partial": .partial]) }))
        }
        if isText { return .event(try choice(["connected": .connected, "disconnected": .disconnected])) }
        return try object { .event(.timer(try $0.required("timer").text())) }
    }

    private func condition() throws -> Condition {
        try object { fields in
            let (kind, value) = try fields.kind("matches", "isSet", "notSet")
            return switch kind {
            case "matches": .matches(try fields["text"]?.source() ?? .line, try value.pattern())
            case "isSet": .isSet(try value.variable())
            default: .isNotSet(try value.variable())
            }
        }
    }

    private func check() throws -> Guard {
        try object { fields in
            let (kind, value) = try fields.kind("focused", "notFocused", "appIsActive", "idleAtLeast", "connected")
            return switch kind {
            case "focused": .focused(try value.spawn())
            case "notFocused": .notFocused(try value.spawn())
            case "appIsActive": .appIsActive(try value.flag())
            case "idleAtLeast": .idleAtLeast(try value.number())
            default: .connected(try value.flag())
            }
        }
    }

    private func step() throws -> Step {
        try object { fields in
            let (kind, value) = try fields.kind(
                "set", "show", "send", "write", "notify", "addDestination", "removeDestination", "options", "gag")
            switch kind {
            case "set": return .set(try value.variable(), try fields.required("to").expression())
            case "show": return .show(try value.expression())
            case "send": return .send(try value.expression())
            case "write": return .write(try value.expression(), to: try fields.required("to").spawn())
            case "notify": return .notify(try value.expression())
            case "addDestination": return .addDestination(try value.spawn())
            case "removeDestination": return .removeDestination(try value.spawn())
            case "options":
                let change = try value.object { options in
                    OptionsChange(
                        show: try options["show"]?.flag(), log: try options["log"]?.flag(),
                        activity: try options["activity"]?.flag())
                }
                return .setOptions(try fields["for"].map { .spawn(try $0.spawn()) } ?? .all, change)
            default:
                guard try value.flag() else { throw value.fail("expected true") }
                return .gag
            }
        }
    }

    func rule() throws -> Rule {
        try object { fields in
            Rule(
                name: try fields.required("name").text(),
                isEnabled: try fields["enabled"]?.flag() ?? true,
                when: try fields["when"]?.trigger() ?? .text([.line]),
                conditions: try fields["if"]?.list().map { try $0.condition() } ?? [],
                onlyIf: try fields["onlyIf"]?.list().map { try $0.check() } ?? [],
                limit: try fields["atMostEvery"]?.number(),
                steps: try fields["then"]?.list().map { try $0.step() } ?? [])
        }
    }
}
