import Foundation
import LineIntake
import RuleEngine
import SessionCore
import SessionJournal
import SessionTypes

/// What a session produced, as plain text. Empty spawns and logs are left out.
public struct ScenarioOutput: Equatable, Sendable {
    public var spawns: [String: [String]] = [:]
    public var logs: [String: [String]] = [:]
    public var sent: [String] = []
    public var notifications: [String] = []
}

/// A session described in a file: its configuration, what happens, and the
/// text it should produce.
public struct Scenario: Sendable {
    enum Action {
        case read([ServerInput])
        case type(String, isPrivate: Bool)
        case send(String, isPrivate: Bool)
        case status(String)
        case timer(String)
        case connect, disconnect
        case localEcho(Bool)
        case conditions(focusedSpawn: SpawnPath?, isAppActive: Bool, idleTime: TimeInterval)
    }

    public var about: String
    public var expected: ScenarioOutput
    private let configuration: SessionConfiguration
    private let engine: RuleListEngine
    private let localEcho: Bool
    private let actions: [(time: Date, action: Action)]

    private static let functions: [String: TextFunction] = [
        "uppercase": { text in
            text.segments.reduce(into: StyledText()) { $0.append($1.string.uppercased(), style: $1.style) }
        },
    ]

    public init(json: Data) throws {
        let root = JSONValue(value: try JSONSerialization.jsonObject(with: json), path: "")
        self = try root.object { try Scenario($0) }
    }

    private init(_ fields: JSONFields) throws {
        about = try fields["about"]?.text() ?? ""
        localEcho = try fields["localEcho"]?.flag() ?? true
        configuration = SessionConfiguration(
            mainSpawn: try fields["mainSpawn"]?.spawn() ?? "Main",
            spawns: try fields["spawns"]?.list().map { try $0.spawnConfiguration() } ?? [],
            promptCheck: try fields["promptCheck"]?.promptCheck(),
            showsUnfinishedText: try fields["showsUnfinishedText"]?.flag() ?? true,
            logs: try fields["logs"]?.dictionary { try $0.log() } ?? ["World": Log()])
        let variables = try fields["variables"]?.dictionary { value in
            value.isNull ? StyledText?.none : StyledText(try value.text())
        }
        engine = try RuleListEngine(
            rules: try fields["rules"]?.list().map { try $0.rule() } ?? [], sessionVariables: variables ?? [:],
            functions: Self.functions)
        var time = 0.0
        actions = try fields["inputs"]?.list().map { input in
            try input.object { fields in
                if let value = fields["at"] {
                    guard try value.number() >= time else { throw value.fail("earlier than the input before it") }
                    time = try value.number()
                }
                return (Date(timeIntervalSinceReferenceDate: time), try Self.action(fields))
            }
        } ?? []
        expected = try fields["expect"]?.object { fields in
            ScenarioOutput(
                spawns: try fields["spawns"]?.dictionary { try $0.texts() } ?? [:],
                logs: try fields["logs"]?.dictionary { try $0.texts() } ?? [:],
                sent: try fields["sent"]?.texts() ?? [],
                notifications: try fields["notifications"]?.texts() ?? [])
        } ?? ScenarioOutput()
    }

    private static func action(_ fields: JSONFields) throws -> Action {
        let (kind, value) = try fields.kind(
            "read", "type", "send", "status", "timer", "connect", "disconnect", "localEcho", "conditions")
        switch kind {
        case "read":
            let parts = try value.list().map { ServerInput.bytes(try $0.bytes()) }
            return .read(try fields["mark"]?.flag() == true ? parts + [.promptMark] : parts)
        case "type": return .type(try value.text(), isPrivate: try fields["private"]?.flag() ?? false)
        case "send": return .send(try value.text(), isPrivate: try fields["private"]?.flag() ?? false)
        case "status": return .status(try value.text())
        case "timer": return .timer(try value.text())
        case "localEcho": return .localEcho(try value.flag())
        case "conditions":
            return try value.object { fields in
                .conditions(
                    focusedSpawn: try fields["focusedSpawn"]?.spawn(),
                    isAppActive: try fields["appIsActive"]?.flag() ?? true,
                    idleTime: try fields["idleTime"]?.number() ?? 0)
            }
        default:
            guard try value.flag() else { throw value.fail("expected true") }
            return kind == "connect" ? .connect : .disconnect
        }
    }

    public func run() throws -> ScenarioResult {
        var session = Session(configuration: configuration, engine: engine)
        session.localEcho = localEcho
        for (time, action) in actions {
            switch action {
            case .read(let read): session.receive(read, at: time)
            case .type(let text, let isPrivate): session.submit(text, isPrivate: isPrivate, at: time)
            case .send(let text, let isPrivate): session.sendAutomatically(text, isPrivate: isPrivate, at: time)
            case .status(let text): session.postStatus(StyledText(text), at: time)
            case .timer(let name): session.raise(.timer(name), at: time)
            case .connect: session.connect(at: time)
            case .disconnect: session.disconnect(at: time)
            case .localEcho(let isOn): session.localEcho = isOn
            case .conditions(let focusedSpawn, let isAppActive, let idleTime):
                session.conditions.focusedSpawn = focusedSpawn
                session.conditions.isAppActive = isAppActive
                session.conditions.idleTime = idleTime
            }
        }
        return ScenarioResult(session: session, expected: expected)
    }
}

extension JSONValue {
    fileprivate func texts() throws -> [String] { try list().map { try $0.text() } }

    /// Text, or bytes in hexadecimal for a character split between reads.
    fileprivate func bytes() throws -> Data {
        if isText { return Data(try text().utf8) }
        return try object { fields in
            let value = try fields.required("bytes")
            return Data(try value.text().split(separator: " ").map { digits in
                guard digits.count == 2, let byte = UInt8(digits, radix: 16) else {
                    throw value.fail("expected bytes such as \"C3 A9\"")
                }
                return byte
            })
        }
    }

    fileprivate func spawnConfiguration() throws -> SpawnConfiguration {
        try object { fields in
            SpawnConfiguration(
                path: try fields.required("path").spawn(),
                patterns: try fields["patterns"]?.list().map { try $0.pattern() } ?? [])
        }
    }

    fileprivate func promptCheck() throws -> any PromptChecking {
        try object { fields in
            let (kind, value) = try fields.kind("pattern", "function")
            if kind == "pattern" { return PatternPromptCheck(try value.pattern()) }
            return try value.choice(["adventure": AdventurePromptCheck()])
        }
    }

    fileprivate func log() throws -> Log {
        try object { fields in
            Log(
                of: try fields["spawn"].map { .spawn(try $0.spawn()) } ?? .world,
                settings: try fields["write"]?.logSettings() ?? LogSettings(),
                text: try fields["text"]?.choice(["received": .received, "presented": .presented]) ?? .received)
        }
    }

    private func logSettings() throws -> LogSettings {
        try object { fields in
            var settings = LogSettings()
            for (key, setting) in [
                ("received", \.received), ("automaticSends", \.automaticSends), ("localCommands", \.localCommands),
                ("status", \.status), ("written", \.written),
            ] as [(String, WritableKeyPath<LogSettings, Bool>)] {
                if let value = fields[key] { settings[keyPath: setting] = try value.flag() }
            }
            if let value = fields["typedSends"] {
                settings.typedSends = try value.choice(
                    ["on": .on, "off": .off, "followsLocalEcho": .followsLocalEcho])
            }
            return settings
        }
    }
}
