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

    func testTelnetSequencesSplitAtEveryByteMatchUnsplitInput() throws {
        // #26: commands and subnegotiations can arrive split across reads.
        let sequences: [(name: String, bytes: [UInt8])] = [
            ("WILL COMPRESS2", [255, 251, 86]),
            ("terminal type request", [255, 253, 24, 255, 250, 24, 1, 255, 240]),
            ("NAWS request", [255, 253, 31]),
            ("CHARSET request", [255, 250, 42, 1] + Array(";UTF-8;US-ASCII".utf8) + [255, 240]),
            ("escaped IAC", [97, 255, 255, 98]),
            ("WILL SGA and GA", [255, 251, 3, 255, 249]),
        ]
        for (name, sequence) in sequences {
            let input = Array("before".utf8) + sequence + Array("after".utf8)
            let unsplit = try telnetInput([input])
            for split in 1..<input.count {
                let result = try telnetInput([Array(input[..<split]), Array(input[split...])])
                XCTAssertEqual(result.displayed, unsplit.displayed, "\(name) split at \(split)")
                XCTAssertEqual(result.replies, unsplit.replies, "\(name) split at \(split)")
                XCTAssertEqual(result.charsets, unsplit.charsets, "\(name) split at \(split)")
            }
        }

        // The unsplit results themselves.
        func expect(_ bytes: [UInt8], displayed: [UInt8], replies: [[UInt8]]) throws {
            let result = try telnetInput([Array("before".utf8) + bytes + Array("after".utf8)])
            XCTAssertEqual(result.displayed, Data(Array("before".utf8) + displayed + Array("after".utf8)))
            XCTAssertEqual(result.replies, replies.map { Data($0) })
        }
        try expect(sequences[0].bytes, displayed: [], replies: [
            [255, RDAtlantisDefaults().bool(forKey: "atlantis.network.compress") ? 253 : 254, 86],
        ])
        try expect(sequences[1].bytes, displayed: [], replies: [
            [255, 251, 24], [255, 250, 24, 0] + Array("Atlantis".utf8) + [255, 240],
        ])
        try expect(sequences[2].bytes, displayed: [], replies: [
            [255, 251, 31], [255, 250, 31, 0, 80, 0, 24, 255, 240],
        ])
        try expect(sequences[3].bytes, displayed: [], replies: [
            [255, 250, 42, 2] + Array("UTF-8".utf8) + [255, 240],
        ])
        try expect(sequences[4].bytes, displayed: [97, 255, 98], replies: [])
        try expect(sequences[5].bytes, displayed: Array("\u{1B}[1a\n".utf8), replies: [[255, 253, 3]])
    }

    func testCompressionStartSplitAtEveryByteHandsTrailingBytesToDecompressor() throws {
        // #26: bytes after IAC SE COMPRESS2 must reach the decompressor, not the display.
        let start: [UInt8] = [255, 250, 86, 255, 240]
        let compressed: [UInt8] = [120, 156, 74, 206]
        let input = Array("before".utf8) + start + compressed
        let end = 6 + start.count
        // After IAC SE the compression filter decodes later reads before the telnet filter sees them.
        for split in 1..<end {
            let world = NegotiationWorld()
            let filter = try XCTUnwrap(RDTelnetFilter(world: world))
            var displayed = Data()
            for read in [Array(input[..<split]), Array(input[split...])] {
                let data = NSMutableData(data: Data(read))
                filter.filterInput(data)
                displayed += data as Data
            }
            XCTAssertEqual(displayed, Data("before".utf8), "split at \(split)")
            XCTAssertEqual(world.compressCalls, [true], "split at \(split)")
            XCTAssertEqual(world.bytesToCompress, Data(compressed), "split at \(split)")
        }
    }

    func testTelnetIgnoresUnknownCommandsAndMalformedSubnegotiationEnds() throws {
        // Unknown commands such as AYT and DM take no option byte.
        XCTAssertEqual(try telnetInput([[97, 255, 246, 98], [255, 242, 99]]).displayed, Data("abc".utf8))
        // IAC followed by a command other than SE ends a malformed subnegotiation.
        let malformed = try telnetInput([[255, 250, 24, 1, 255, 251, 3] + Array("text".utf8)])
        XCTAssertEqual(malformed.displayed, Data("text".utf8))
        XCTAssertEqual(malformed.replies, [Data([255, 253, 3])])
    }

    func testTelnetParserResetsWithTheConnection() throws {
        let world = NegotiationWorld()
        let filter = try XCTUnwrap(RDTelnetFilter(world: world))
        let connected = Notification.Name("RDAtlantisConnectionDidConnectNotification")
        let disconnected = Notification.Name("RDAtlantisConnectionDidDisconnectNotification")
        for notification in [disconnected, connected] {
            // An unfinished subnegotiation from the old connection must not swallow new text.
            filter.filterInput(NSMutableData(data: Data([255, 250, 24, 1])))
            NotificationCenter.default.post(name: notification, object: world)
            let data = NSMutableData(data: Data("fresh".utf8))
            filter.filterInput(data)
            XCTAssertEqual(data as Data, Data("fresh".utf8), notification.rawValue)
        }
        XCTAssertEqual(world.replies, [])
    }

    private func telnetInput(_ reads: [[UInt8]]) throws -> (displayed: Data, replies: [Data], charsets: [UInt]) {
        let world = NegotiationWorld()
        let filter = try XCTUnwrap(RDTelnetFilter(world: world))
        var displayed = Data()
        for read in reads {
            let data = NSMutableData(data: Data(read))
            filter.filterInput(data)
            displayed += data as Data
        }
        return (displayed, world.replies, world.negotiatedEncodings)
    }

    func testLiveSplitTelnetNegotiationGetsReply() async throws {
        try requireDisposableProfile()
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture)
        defer { closeWorld(world) }
        let output = try XCTUnwrap(world.mainSpawn()).controller.outputView
        try await connect(world, to: fixture, at: 0)

        // #26: wait until Atlantis processes each fragment before sending the next.
        let fragments: [(Data, String)] = [
            (Data("before split\r\n".utf8) + Data([255, 251]), "before split"),
            (Data([3]) + Data("between splits\r\n".utf8) + Data([255, 250, 24]), "between splits"),
            (Data([1, 255, 240]) + Data("after split\r\n".utf8), "after split"),
        ]
        for (fragment, text) in fragments {
            fixture.send(fragment, to: 0)
            try await waitFor(text) {
                _ = output.commit()
                return output.string.contains(text)
            }
        }
        XCTAssertFalse(output.string.contains("\u{3}between"))
        world.send("marker")
        let expected = Data([255, 253, 3, 255, 250, 24, 0]) + Data("Atlantis".utf8)
            + Data([255, 240]) + Data("marker\r\n".utf8)
        try await waitFor("marker bytes") { fixture.received[0].count >= expected.count }
        XCTAssertEqual(fixture.received[0], expected)
    }

    func testLiveSplitCompressionStartDecodesTrailingBytes() async throws {
        try requireDisposableProfile()
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture)
        defer { closeWorld(world) }
        let output = try XCTUnwrap(world.mainSpawn()).controller.outputView
        try await connect(world, to: fixture, at: 0)

        // #26: IAC SE arrives with the start of the compressed stream, which encodes
        // "compressed banner\r\n" with a sync flush and no end marker.
        let compressed: [UInt8] = [
            120, 156, 74, 206, 207, 45, 40, 74, 45, 46, 78, 77, 81, 72,
            74, 204, 203, 75, 45, 226, 229, 2, 0, 0, 0, 255, 255
        ]
        try await fixture.send([
            Data("plain\r\n".utf8) + Data([255, 250, 86, 255]),
            Data([240] + compressed),
        ], to: 0)
        try await waitFor("decompressed banner") {
            _ = output.commit()
            return output.string.contains("compressed banner")
        }
        XCTAssertTrue(world.isCompressing())
        XCTAssertFalse(output.string.contains("x\u{9C}"))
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

    func testCompressionDecodesStreamSplitAtEveryByte() throws {
        // #27: the decoded bytes and the plain text after the stream end match the input.
        let payload = Array(String(repeating: "compressed banner\r\n", count: 4).utf8)
        let trailer = Array("after end\r\n".utf8)
        let input = zlibStream(payload) + trailer
        let baseline = RDCompressionFilterLiveZlibAllocations()
        for split in 0..<input.count {
            let reads = split == 0 ? [input] : [Array(input[..<split]), Array(input[split...])]
            let (world, filter) = try compressingFilter()
            var output = Data()
            for read in reads {
                let data = NSMutableData(data: Data(read))
                filter.filterInput(data)
                output += data as Data
            }
            XCTAssertEqual(output, Data(payload + trailer), "split at \(split)")
            XCTAssertFalse(world.compressing, "split at \(split)")
            XCTAssertEqual(RDCompressionFilterLiveZlibAllocations(), baseline, "split at \(split)")
        }
    }

    func testCompressionDrainsOutputBeyondTwoHundredTimesItsInput() throws {
        // #27: about 1 MiB from about 1 KiB. The old 200x buffer held back the rest.
        let payload = Array(repeating: Array("expand ".utf8), count: 150_000).flatMap { $0 }
        let stream = zlibStream(payload)
        XCTAssertGreaterThan(payload.count, stream.count * 200)
        let unended = Array(stream.dropLast(4)) // Without the checksum the stream stays open.
        let (world, filter) = try compressingFilter()
        let data = NSMutableData(data: Data(unended))
        filter.filterInput(data)
        XCTAssertEqual(data as Data, Data(payload))
        XCTAssertTrue(world.compressing)
        world.compress(false)
    }

    func testCompressionTeardownEndsTheStream() throws {
        // #27: turning compression off mid-stream, as a disconnect does, must call inflateEnd.
        let stream = zlibStream(Array("compressed banner\r\n".utf8))
        let baseline = RDCompressionFilterLiveZlibAllocations()
        let (world, filter) = try compressingFilter()
        for cycle in 0..<50 {
            world.compress(true)
            XCTAssertGreaterThan(RDCompressionFilterLiveZlibAllocations(), baseline)
            filter.filterInput(NSMutableData(data: Data(stream.prefix(stream.count / 2))))
            world.compress(false)
            XCTAssertEqual(RDCompressionFilterLiveZlibAllocations(), baseline, "cycle \(cycle)")
        }
    }

    func testCompressionErrorDisconnectsAndEndsTheStream() throws {
        let baseline = RDCompressionFilterLiveZlibAllocations()
        let (world, filter) = try compressingFilter()
        let data = NSMutableData(data: Data([0, 0, 0, 0] + Array("not zlib".utf8)))
        filter.filterInput(data)
        XCTAssertEqual(data as Data, Data())
        XCTAssertEqual(world.statuses, ["MCCP decompression error!"])
        XCTAssertEqual(world.disconnects, ["Disconnected due to error in compressed stream."])
        XCTAssertFalse(world.compressing)
        XCTAssertEqual(RDCompressionFilterLiveZlibAllocations(), baseline)
    }

    func testLiveCompressedSessionsEndTheirStreamsOnDisconnect() async throws {
        try await checkCompressedSessions(5)
    }

    func testLiveCompressedSessionsSoak() async throws {
        // Opt-in: Tests/Smoke/run.py skips this unless --only-testing names it.
        // Run it when changing MCCP or the compression filter.
        try await checkCompressedSessions(50)
    }

    private func checkCompressedSessions(_ count: Int) async throws {
        try requireDisposableProfile()
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture)
        defer { closeWorld(world) }
        let output = try XCTUnwrap(world.mainSpawn()).controller.outputView
        let baseline = RDCompressionFilterLiveZlibAllocations()

        // #27: each session ends while inflate still owns an unfinished stream.
        for session in 0..<count {
            try await connect(world, to: fixture, at: session)
            let text = "compressed session <\(session)>\r\n"
            let unended = Array(zlibStream(Array(text.utf8)).dropLast(4))
            fixture.send(Data([255, 250, 86, 255, 240] + unended), to: session)
            try await waitFor("session \(session)") {
                _ = output.commit()
                return output.string.contains("compressed session <\(session)>")
            }
            fixture.close(session)
            try await waitFor("disconnect \(session)") { !world.isConnected() }
            XCTAssertFalse(world.isCompressing())
            XCTAssertEqual(RDCompressionFilterLiveZlibAllocations(), baseline, "session \(session)")
        }
    }

    private func compressingFilter() throws -> (CompressionWorld, RDCompressionFilter) {
        let world = CompressionWorld()
        let filter = try XCTUnwrap(RDCompressionFilter(world: world))
        world.filter = filter
        world.compress(true)
        return (world, filter)
    }

    private func zlibStream(_ bytes: [UInt8]) -> [UInt8] {
        var length = compressBound(uLong(bytes.count))
        var stream = [UInt8](repeating: 0, count: Int(length))
        let status = compress2(&stream, &length, bytes, uLong(bytes.count), Z_BEST_COMPRESSION)
        precondition(status == Z_OK)
        return Array(stream.prefix(Int(length)))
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
    var negotiatedEncodings: [UInt] = []
    var compressCalls: [Bool] = []
    var bytesToCompress = Data()

    override func sendDataRaw(_ data: Data!) {
        replies.append(data)
    }

    override func mainScreenWidth() -> Int32 { 80 }
    override func mainScreenHeight() -> Int32 { 24 }
    override func stringEncoding() -> UInt { String.Encoding.isoLatin1.rawValue }
    override func applyNegotiatedStringEncoding(_ encoding: UInt) { negotiatedEncodings.append(encoding) }
    override func compress(_ compress: Bool) { compressCalls.append(compress) }
    override func addBytes(toCompress dataBytes: Data!) { bytesToCompress += dataBytes }
    override func preference(forKey key: String!) -> Any! {
        // Keepalive 3 is off, so a DO doesn't schedule a NOP timer that retains the filter.
        key == "atlantis.network.keepalive" ? 3 : nil
    }

    override func closeAndRemove() {}
}

private final class CompressionWorld: RDAtlantisWorldInstance {
    var compressing = false
    var statuses: [String] = []
    var disconnects: [String] = []
    weak var filter: RDCompressionFilter?

    override func isCompressing() -> Bool { compressing }
    override func compress(_ compress: Bool) {
        // Like the real world, refresh the filter only when the state changes.
        guard compress != compressing else { return }
        compressing = compress
        filter?.worldWasRefreshed()
    }
    override func isConnected() -> Bool { true }
    override func outputStatus(_ string: String!, toSpawn spawnPath: String!) { statuses.append(string) }
    override func disconnect(withMessage string: String!) { disconnects.append(string) }
    override func closeAndRemove() {}
}

private final class ImmediatelyDueWorld: RDAtlantisWorldInstance {
    override func addQueuedAction(_ action: BaseAction!, withDelay delay: TimeInterval) {
        // Keep command parsing and the queue intact while making the tick deterministic.
        super.addQueuedAction(action, withDelay: 0)
    }
}
