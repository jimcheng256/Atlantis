import AppKit
import XCTest
@testable import Atlantis

@MainActor
final class ConnectionCharacterizationTests: XCTestCase {
    func testOutboundIACIsDoubled() throws {
        // #23: telnet sends a 0xFF data byte as IAC IAC.
        let cases: [(input: [UInt8], expected: [UInt8])] = [
            ([], []),
            ([97, 98, 99], [97, 98, 99]),
            ([255, 97, 98], [255, 255, 97, 98]),
            ([255, 255, 97], [255, 255, 255, 255, 97]),
            // These raised NSMallocException before the copy length was fixed.
            ([97, 98, 255], [97, 98, 255, 255]),
            ([97, 98, 255, 99], [97, 98, 255, 255, 99]),
            ([97, 255, 255, 98, 255], [97, 255, 255, 255, 255, 98, 255, 255]),
            ([255, 255, 255], [255, 255, 255, 255, 255, 255]),
        ]
        for (input, expected) in cases {
            XCTAssertEqual(try filteredOutput(input), Data(expected), "input \(input)")
        }
    }

    func testWindows1251CommandSendsEscapedIAC() async throws {
        try requireDisposableProfile()
        // #23: "я" is 0xFF in Windows-1251.
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture, configure: { preferences in
            preferences.setPreference(String.Encoding.windowsCP1251.rawValue, forKey: "atlantis.encoding", withCharacter: nil)
        })
        defer { closeWorld(world) }
        try await connect(world, to: fixture, at: 0)
        world.send("abя")
        let expected = Data([97, 98, 255, 255, 13, 10])
        try await waitFor("escaped command bytes") { fixture.received[0].count >= expected.count }
        XCTAssertEqual(fixture.received[0], expected)
    }

    private func filteredOutput(_ bytes: [UInt8]) throws -> Data {
        let filter = try XCTUnwrap(RDTelnetFilter(world: NegotiationWorld()))
        let data = NSMutableData(data: Data(bytes))
        filter.filterOutput(data)
        return data as Data
    }

    func testTelnetDropsPartialNegotiationAndDisplaysItsContinuation() throws {
        // #26: the parser forgets that the next byte is an option number.
        let world = NegotiationWorld()
        let filter = try XCTUnwrap(RDTelnetFilter(world: world))
        let request: [UInt8] = [255, 251, 3] // WILL SGA
        let firstRead = NSMutableData(data: Data(request.prefix(2)))
        let secondRead = NSMutableData(data: Data(request.suffix(1)) + Data("world".utf8))
        filter.filterInput(firstRead)
        filter.filterInput(secondRead)
        XCTAssertEqual(firstRead as Data, Data())
        XCTAssertEqual(secondRead as Data, Data([3]) + Data("world".utf8))
        XCTAssertEqual(world.replies, [])

        let wholeRead = NSMutableData(data: Data(request) + Data("world".utf8))
        filter.filterInput(wholeRead)
        XCTAssertEqual(wholeRead as Data, Data("world".utf8))
        XCTAssertEqual(world.replies, [Data([255, 253, 3])])
    }

    func testLiveSplitTelnetNegotiationGetsNoReply() async throws {
        try requireDisposableProfile()
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture)
        defer { closeWorld(world) }
        let output = try XCTUnwrap(world.mainSpawn()).controller.outputView
        try await connect(world, to: fixture, at: 0)

        // #26: wait until Atlantis processes the first fragment before sending the option.
        fixture.send(Data("before split\r\n".utf8) + Data([255, 251]), to: 0)
        try await waitFor("first telnet fragment") {
            _ = output.commit()
            return output.string.contains("before split")
        }
        fixture.send(Data([3]) + Data("after split\r\n".utf8), to: 0)
        try await waitFor("second telnet fragment") {
            _ = output.commit()
            return output.string.contains("after split")
        }
        world.send("marker")
        let marker = Data("marker\r\n".utf8)
        try await waitFor("marker bytes") { fixture.received[0].count >= marker.count }
        XCTAssertEqual(fixture.received[0], marker)
    }

    func testMCCPDecodesSplitStreamAndResetsOnDisconnect() async throws {
        try requireDisposableProfile()
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture)
        defer { closeWorld(world) }
        let output = try XCTUnwrap(world.mainSpawn()).controller.outputView
        try await connect(world, to: fixture, at: 0)

        // A zlib stream with a sync flush and no end marker, encoding "compressed banner\r\n".
        let compressed: [UInt8] = [
            120, 156, 74, 206, 207, 45, 40, 74, 45, 46, 78, 77, 81, 72,
            74, 204, 203, 75, 45, 226, 229, 2, 0, 0, 0, 255, 255
        ]
        fixture.send(Data([255, 250, 86, 255, 240]), to: 0)
        try await waitFor("MCCP activation") { world.isCompressing() }
        try await fixture.send([Data(compressed.prefix(12)), Data(compressed.dropFirst(12))], to: 0)
        try await waitFor("decompressed banner") {
            _ = output.commit()
            return output.string.contains("compressed banner")
        }
        XCTAssertTrue(world.isCompressing())
        // #27: this exercises teardown while inflate still owns an unfinished stream.
        fixture.close(0)
        try await waitFor("remote disconnect") { !world.isConnected() }
        XCTAssertFalse(world.isCompressing())

        try await connect(world, to: fixture, at: 1)
        fixture.send(Data("plaintext after reconnect\r\n".utf8), to: 1)
        try await waitFor("plaintext after reconnect") {
            _ = output.commit()
            return output.string.contains("plaintext after reconnect")
        }
        XCTAssertEqual(fixture.received, [Data(), Data()])
    }

    func testSSLWorldSendsPlaintextLoginThroughHTTPProxy() async throws {
        try requireDisposableProfile()
        // #25: a configured SSL world sends a synthetic password over plaintext.
        let response = Data("HTTP/1.1 200 OK\r\n\r\nworld banner\r\n".utf8)
        let fixture = try LoopbackFixture(proxyResponse: .init(writes: [response], initialDelay: .milliseconds(50)))
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture, configure: { preferences in
            preferences.setPreference(true, forKey: "atlantis.world.ssl", withCharacter: nil)
            preferences.setPreference("fixture-user", forKey: "atlantis.world.character", withCharacter: nil)
            preferences.setPreference("fixture-password", forKey: "atlantis.world.password", withCharacter: nil)
        })
        defer { closeWorld(world) }
        let defaults = RDAtlantisDefaults()
        let proxySettings: [String: Any] = [
            "atlantis.network.proxyType": 3,
            "atlantis.network.proxyHost": "127.0.0.1",
            "atlantis.network.proxyPort": Int(try XCTUnwrap(fixture.listener.port).rawValue)
        ]
        let previous = Dictionary(uniqueKeysWithValues: proxySettings.keys.map { ($0, defaults.object(forKey: $0)) })
        for (key, value) in proxySettings { defaults.set(value, forKey: key) }
        defer {
            for (key, value) in previous {
                if let value { defaults.set(value, forKey: key) }
                else { defaults.removeObject(forKey: key) }
            }
        }

        try await connect(world, to: fixture, at: 0)
        let port = try XCTUnwrap(fixture.listener.port).rawValue
        let expected = Data("CONNECT 127.0.0.1:\(port) HTTP/1.1\n\n\r\nconnect fixture-user fixture-password\r\n".utf8)
        try await waitFor("plaintext CONNECT and login") { fixture.received[0].count >= expected.count }
        XCTAssertEqual(fixture.received[0], expected)
    }

    func testDelayedIRELoginWritesToReplacementConnection() async throws {
        try requireDisposableProfile()
        // #37: the first session's queued character and password reach the second.
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture, configure: { preferences in
            preferences.setPreference("fixture-user", forKey: "atlantis.world.character", withCharacter: nil)
            preferences.setPreference("fixture-password", forKey: "atlantis.world.password", withCharacter: nil)
            preferences.setPreference(AtlantisServerIRE.rawValue, forKey: "atlantis.world.codebase", withCharacter: nil)
        })
        defer { closeWorld(world) }
        try await connect(world, to: fixture, at: 0)
        fixture.send(Data("first login banner\r\n".utf8), to: 0)
        try await waitFor("first IRE menu choice") { fixture.received[0].count >= 3 }
        fixture.close(0)
        try await waitFor("remote disconnect") { !world.isConnected() }

        try await connect(world, to: fixture, at: 1)
        fixture.send(Data("second login banner\r\n".utf8), to: 1)
        let login = "fixture-user\r\nfixture-password\r\n"
        let expected = Data("\(login)1\r\n\(login)".utf8)
        try await waitFor("both sets of queued login bytes") { fixture.received[1].count >= expected.count }
        XCTAssertEqual(fixture.received, [Data("1\r\n".utf8), expected])
    }

    func testWaitSkipsThirdSendUntilNextTick() async throws {
        try requireDisposableProfile()
        // #53: removing items during enumeration leaves the third item for the next tick.
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture, create: { preferences, name in
            ImmediatelyDueWorld(world: preferences, forCharacter: nil, withBasePath: name)
        })
        defer { closeWorld(world) }
        try await connect(world, to: fixture, at: 0)
        let spawn = try XCTUnwrap(world.mainSpawn())
        for command in ["first", "second", "third"] {
            world.processInputString("/wait 1 \(command)", on: spawn)
        }
        world.fireTimerEvents()
        world.send("between ticks")
        world.fireTimerEvents()
        let expected = Data(" first\r\n second\r\nbetween ticks\r\n third\r\n".utf8)
        try await waitFor("both timer ticks") { fixture.received[0].count >= expected.count }
        let actual = fixture.received[0]
        XCTAssertEqual(actual, expected, String(decoding: actual, as: UTF8.self).debugDescription)
    }

    private func requireDisposableProfile() throws {
        try XCTSkipUnless(
            RDAtlantisHasProfile() && ProcessInfo.processInfo.environment["ATLANTIS_SMOKE_PROFILE"] != nil,
            "Run with Tests/Smoke/run.py and a disposable profile"
        )
    }

    private func makeWorld(
        for fixture: LoopbackFixture,
        create: (RDAtlantisWorldPreferences, String) -> RDAtlantisWorldInstance? = { preferences, name in
            RDAtlantisWorldInstance(world: preferences, forCharacter: nil, withBasePath: name)
        },
        configure: (RDAtlantisWorldPreferences) -> Void = { _ in }
    ) async throws -> RDAtlantisWorldInstance {
        try await waitFor("loopback listener") { (fixture.listener.port?.rawValue ?? 0) > 0 }
        let port = try XCTUnwrap(fixture.listener.port)
        let name = "Connection characterization \(UUID())"
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(name, forKey: "atlantis.world.name", withCharacter: nil)
        preferences.setPreference("127.0.0.1", forKey: "atlantis.world.host", withCharacter: nil)
        preferences.setPreference(Int(port.rawValue), forKey: "atlantis.world.port", withCharacter: nil)
        preferences.setPreference(String.Encoding.utf8.rawValue, forKey: "atlantis.encoding", withCharacter: nil)
        preferences.setPreference(true, forKey: "atlantis.text.linefeed", withCharacter: nil)
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        configure(preferences)
        return try XCTUnwrap(create(preferences, name))
    }

    private func closeWorld(_ world: RDAtlantisWorldInstance) {
        world.disconnect()
        // The fixture tests exercise connection state independently of toolbar teardown.
        let window = world.mainSpawn()?.view()?.window
        let toolbar = window?.toolbar
        window?.toolbar = nil
        world.closeAndRemove()
        if window?.isVisible == true {
            window?.toolbar = toolbar
        }
    }

    private func connect(_ world: RDAtlantisWorldInstance, to fixture: LoopbackFixture, at index: Int) async throws {
        world.connect()
        try await waitFor("connection \(index + 1)") {
            fixture.connections.count > index && world.isConnected()
        }
    }

    private func waitFor(_ description: String, condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !condition() {
            guard ContinuousClock.now < deadline else {
                throw ConnectionTimeout(description: "Timed out waiting for \(description)")
            }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    private struct ConnectionTimeout: Error, CustomStringConvertible {
        let description: String
    }
}

private final class NegotiationWorld: RDAtlantisWorldInstance {
    var replies: [Data] = []

    override func sendDataRaw(_ data: Data!) {
        replies.append(data)
    }

    override func closeAndRemove() {}
}

private final class ImmediatelyDueWorld: RDAtlantisWorldInstance {
    override func addQueuedAction(_ action: BaseAction!, withDelay delay: TimeInterval) {
        // Keep command parsing and the queue intact while making the tick deterministic.
        super.addQueuedAction(action, withDelay: 0)
    }
}
