import Foundation
import RuleEngine
import SessionCore
import SessionJournal
import SessionTypes
import Testing

@Suite struct LogTests {
    private static let everything = LogSettings(
        received: true, typedSends: .on, automaticSends: true, localCommands: true, status: true, written: true)

    /// Adds one entry of every kind.
    private func fill(_ session: inout Session<RuleListEngine>) {
        session.receive("trigger\n")
        session.submit("typed", at: start)
        session.sendAutomatically("automatic", at: start)
        session.submit("/quiet", at: start)
        session.postStatus("message", at: start)
    }

    private func makeFullSession() throws -> Session<RuleListEngine> {
        try makeSession([
            Rule(
                name: "a", conditions: [.matches(.line, Pattern(template: "trigger"))],
                steps: [.write(.template("written"), to: "Main")]),
        ])
    }

    @Test("K3, K4: a log's starting settings, with local echo on and off", arguments: [true, false])
    func startingSettings(echo: Bool) throws {
        var session = try makeFullSession()
        session.localEcho = echo
        fill(&session)
        #expect(Set(session.journal.entries.map(\.kind)) == Set(EntryKind.allCases))
        #expect(session.worldLog.plainText == (echo ? "trigger\ntyped" : "trigger"))
        #expect(session.spawn("Main")?.plainText == "trigger\nwritten\n" + (echo ? "typed\n" : "") + "message")
    }

    @Test("K4, K5: each setting adds or removes only its own kind of entry", arguments: [true, false])
    func independentSettings(echo: Bool) throws {
        let changes: [(WritableKeyPath<LogSettings, Bool>, String)] = [
            (\.received, "trigger"), (\.automaticSends, "automatic"), (\.localCommands, "/quiet"),
            (\.status, "message"), (\.written, "written"),
        ]
        for base in [LogSettings(), Self.everything] {
            var session = try makeFullSession()
            session.localEcho = echo
            func lines(_ settings: LogSettings) -> [String] {
                var copy = session
                copy.openLog("Test", settings: settings)
                fill(&copy)
                return copy.log("Test")!.lines.map(\.text.string)
            }
            let before = lines(base)
            for (setting, text) in changes {
                var changed = base
                changed[keyPath: setting].toggle()
                let after = lines(changed)
                #expect((base[keyPath: setting] ? before : after).filter { $0 != text } == (base[keyPath: setting] ? after : before))
                #expect(before.contains(text) != after.contains(text))
            }
            for (choice, isWritten) in [(TypedSendSetting.on, true), (.off, false), (.followsLocalEcho, echo)] {
                var changed = base
                changed.typedSends = choice
                #expect(lines(changed).contains("typed") == isWritten)
                #expect(lines(changed).filter { $0 != "typed" } == before.filter { $0 != "typed" })
            }
        }
    }

    @Test("K5: a change applies from then on, and to that log only")
    func changingSettings() throws {
        var session = try makeSession()
        session.openLog("Other")
        session.postStatus("1", at: start)
        session.changeLog("Other") { $0.status = true }
        session.postStatus("2", at: start)
        session.receive("a\n")
        session.changeLog("Other") { $0.status = false }
        session.postStatus("3", at: start)
        #expect(session.log("Other")?.plainText == "2\na")
        #expect(session.worldLog.plainText == "a")
        #expect(session.spawn("Main")?.plainText == "1\n2\na\n3")
        #expect(session.journal.entries.count == 4)
    }

    @Test("K5: a new log starts now, or from an earlier position with its own settings")
    func startingPosition() throws {
        var session = try makeSession()
        session.receive("a\nb\n")
        session.postStatus("s", at: start)
        session.openLog("Now")
        session.openLog("All", settings: Self.everything, from: .beginning)
        session.openLog("After", settings: Self.everything, from: .after(LineID(rawValue: 1)))
        #expect(session.log("All")?.plainText == "a\nb\ns")
        session.receive("c\n")
        #expect(session.log("Now")?.plainText == "c")
        #expect(session.log("All")?.plainText == "a\nb\ns\nc")
        #expect(session.log("After")?.plainText == "b\ns\nc")
    }

    @Test("K9: a log writes the received text, or the presented text")
    func textChoice() throws {
        let yellow = Highlight(foreground: .indexed(3))
        var session = try makeSession([
            Rule(
                name: "rewrite", conditions: [.matches(.line, Pattern(template: "{who} pages: {what}"))],
                steps: [.show(.template("{who}: {what}"))]),
            Rule(
                name: "highlight", conditions: [.matches(.line, Pattern(template: "Ann waves"))],
                steps: [.show(.highlighting(.line, Pattern(template: "Ann waves"), capture: nil, yellow))]),
        ])
        session.openLog("Presented", text: .presented)
        session.receive("Bob pages: hi\nAnn waves\nIt rains\n")
        #expect(session.worldLog.lines.map(\.text) == ["Bob pages: hi", "Ann waves", "It rains"])
        let colored = StyledText("Ann waves", style: TextStyle(foreground: .indexed(3)))
        #expect(session.log("Presented")?.lines.map(\.text) == ["Bob: hi", colored, "It rains"])
        #expect(session.log("Presented")?.lines.map(\.id) == session.worldLog.lines.map(\.id))
    }

    @Test("S7, D4: a world log writes every line once, and a spawn's log follows its options")
    func deliveryOptions() throws {
        func on(_ text: String, _ steps: Step...) throws -> Rule {
            Rule(name: text, conditions: [.matches(.line, try Pattern(template: text))], steps: steps)
        }
        let both = ["A", "B"].map { SpawnConfiguration(path: SpawnPath($0), patterns: [try! Pattern(regularExpression: ".")]) }
        var session = try makeSession([
            on("gagged", .gag),
            on("unlogged in A", .setOptions(.spawn("A"), OptionsChange(log: false))),
            on("unlogged", .setOptions(.all, OptionsChange(log: false))),
            on("removed", .removeDestination("A"), .removeDestination("B")),
        ], spawns: both)
        session.openLog("A", of: .spawn("A"))
        session.openLog("B", of: .spawn("B"))
        session.receive("plain\ngagged\nunlogged in A\nunlogged\nremoved\n")
        #expect(session.worldLog.plainText == "plain\ngagged\nunlogged in A\nunlogged\nremoved")
        #expect(session.log("A")?.plainText == "plain\ngagged")
        #expect(session.log("B")?.plainText == "plain\ngagged\nunlogged in A")
        #expect(session.spawn("A")?.plainText == "plain\nunlogged in A\nunlogged")
    }

    /// Input belongs to the main spawn even when it isn't echoed there.
    @Test("K4: the main spawn's own log can include input and commands")
    func spawnLogWithInput() throws {
        var session = try makeFullSession()
        session.localEcho = false
        session.openLog("Main", of: .spawn("Main"), settings: Self.everything)
        session.openLog("Other", of: .spawn("Other"), settings: Self.everything)
        fill(&session)
        #expect(session.log("Main")?.plainText == "trigger\nwritten\ntyped\nautomatic\n/quiet\nmessage")
        #expect(session.log("Other")?.plainText == "")
    }

    @Test("Awkward case 4: a prompt and a split line are logged once")
    func promptsAndSplitLines() throws {
        var session = try makeSession()
        session.receive("It ra")
        session.receive("ins\nhp> ")
        session.receive([.promptMark], at: start)
        #expect(session.worldLog.plainText == "It rains\nhp> ")
    }
}

@Suite struct PrivateInputTests {
    private let secret = "s3cret"

    @Test("K7: private text is never recorded, shown, logged or traced")
    func privateInput() throws {
        var session = try makeSession([
            Rule(name: "a", when: .text([.line, .prompt, .partial]), steps: [.show(.copy(.line))]),
        ])
        session.openLog("All", settings: LogSettings(
            typedSends: .on, automaticSends: true, localCommands: true, status: true, written: true))
        session.receive("Password: ", at: 1)
        session.submit(secret, isPrivate: true, at: at(2))
        session.submit("/login \(secret)", isPrivate: true, at: at(3))
        session.submit("/logs \(secret)", isPrivate: true, at: at(4))
        session.sendAutomatically("connect Bob \(secret)", isPrivate: true, at: at(5))
        session.receive("Welcome.\n", at: 6)

        // The server still gets what was sent.
        #expect(session.sentToServer == [secret, "connect Bob \(secret)"])
        var record = ""
        dump((session.journal, session.spawn("Main"), session.log("All"), session.worldLog, session.traces, session.engineState), to: &record)
        #expect(record.contains("Welcome.") && !record.contains(secret))

        #expect(session.journal.summaries == [
            "received: Password: ", "typedInput: [private]", "typedSend: [private]", "localCommand: [private]",
            "status: [private]", "localCommand: [private]", "status: [private]", "status: [private]",
            "automaticSend: [private]", "received: Welcome.",
        ])
        #expect(session.journal.entries.filter { $0.text == "[private]" }.allSatisfy { $0.isPrivate })
        #expect(session.journal.entries.filter(\.isPrivate).count == 8)
        #expect(session.log("All")?.lines.map(\.time) == [1, 2, 3, 3, 4, 4, 4, 5, 6].map(at))
        #expect(session.log("All")?.lines[1].text == "[private]")
        #expect(session.spawn("Main")?.plainText.hasPrefix("Password: \n[private]\n") == true)
    }

    @Test("K7: private input while disconnected isn't shown either")
    func privateInputWhileDisconnected() throws {
        var session = try makeSession()
        session.disconnect(at: start)
        session.submit(secret, isPrivate: true, at: start)
        #expect(session.journal.summaries == ["typedInput: [private]", "status: Not connected, so nothing was sent."])
    }
}

@Suite struct RebuildTests {
    private func makeBusySession() throws -> Session<RuleListEngine> {
        let chat = SpawnConfiguration(path: "Chat", patterns: [try Pattern(regularExpression: "chats")])
        var session = try makeSession([
            Rule(
                name: "a", conditions: [.matches(.line, Pattern(template: "{who} chats: {what}"))],
                steps: [.show(.template("{who}: {what}")), .addDestination("Copy"), .write(.template("chat!"), to: "Main")]),
            Rule(name: "b", conditions: [.matches(.line, Pattern(template: "secret"))], steps: [.gag]),
            Rule(name: "c", steps: [.show(.copy(.variable("unset")))]),
        ], spawns: [chat])
        session.receive("Bob chats: hi\nsecret\nIt rains.\n")
        session.submit("look", at: start)
        session.localEcho = false
        session.submit("north", at: start)
        session.submit("/logs", at: start)
        session.localEcho = true
        session.receive("Ann chats: yo\n")
        return session
    }

    @Test("A spawn rebuilt from the journal shows what the live one shows")
    func rebuilding() throws {
        let session = try makeBusySession()
        for path in ["Main", "Chat", "Copy"] as [SpawnPath] {
            var rebuilt = SpawnView(path: path)
            rebuilt.update(from: session.journal)
            #expect(rebuilt.lines == session.spawn(path)?.lines)
            #expect(!rebuilt.lines.isEmpty)
        }
        // The echo setting in force at the time decides what is shown.
        #expect(session.spawn("Main")?.plainText.contains("look") == true)
        #expect(session.spawn("Main")?.plainText.contains("north") == false)
    }

    @Test("J7: opening a spawn or log late fills it in, and runs nothing again")
    func openingLate() throws {
        var session = try makeBusySession()
        session.receive("Pass")
        let before = session
        session.closeSpawn("Main")
        #expect(session.spawn("Main") == nil)
        session.openSpawn("Main")
        #expect(session.spawn("Main")?.plainText == before.spawn("Main")?.plainText)
        session.openLog("All", from: .beginning)
        #expect(session.log("All")?.lines == session.worldLog.lines)
        #expect(session.journal.entries == before.journal.entries)
        #expect(session.sentToServer == before.sentToServer && session.traces.count == before.traces.count)
    }

    @Test("J5: a spawn opened with a new path fills in from the journal")
    func reopeningByDelivery() throws {
        var session = try makeBusySession()
        session.closeSpawn("Copy")
        session.receive("Bob chats: again\n")
        #expect(session.spawn("Copy")?.plainText == "Bob: hi\nAnn: yo\nBob: again")
    }
}
