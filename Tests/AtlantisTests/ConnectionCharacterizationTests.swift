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

    func testStackedCommandsAreCheckedBeforeAnythingIsSent() async throws {
        try requireDisposableProfile()
        // #18
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture)
        defer { closeWorld(world) }
        let spawn = try XCTUnwrap(world.mainSpawn())
        let output = spawn.controller.outputView
        try await connect(world, to: fixture, at: 0)
        func lines(_ command: String) async throws -> (sent: [String], shown: String) {
            let received = fixture.received[0].count
            _ = output.commit()
            let shown = output.string.count
            world.processInputString(command, on: spawn)
            world.send("end")
            try await waitFor("command bytes") { fixture.received[0].dropFirst(received).suffix(5) == Data("end\r\n".utf8) }
            _ = output.commit()
            let sent = String(decoding: fixture.received[0].dropFirst(received), as: UTF8.self)
            return (Array(sent.components(separatedBy: "\r\n").dropLast(2)), String(output.string.dropFirst(shown)))
        }

        for (command, expected) in [
            ("/sc 1n3e", ["n", "e", "e", "e"]),
            ("/sc 2look0wait1café", ["look", "look", "café"]),
            ("/sc 1look5", ["look"]),  // a count without a command
            ("/sc look", []),          // a command without a count
            ("/sc 100n", Array(repeating: "n", count: 100)),
            ("/sc 99n1e", Array(repeating: "n", count: 99) + ["e"]),
        ] {
            let result = try await lines(command)
            XCTAssertEqual(result.sent, expected, command)
            XCTAssertFalse(result.shown.contains("Nothing was sent"), result.shown)
        }
        for command in ["/sc 101n", "/sc 1look100n", "/sc 1look2147483647score", "/sc 1look99999999999999999999score"] {
            let result = try await lines(command)
            XCTAssertEqual(result.sent, [], command)
            XCTAssertTrue(result.shown.contains("It would send more than 100 lines. Nothing was sent."), result.shown)
            XCTAssertFalse(result.shown.contains("Executing"), result.shown)
        }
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
        // Opt-in: Tests/Smoke/run.py runs this only with --test naming it, or --include-opt-in.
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

    func testSSLWorldBehindHTTPProxyIsRefused() async throws {
        try requireDisposableProfile()
        // #25: the world would otherwise send its password over plaintext.
        let response = Data("HTTP/1.1 200 OK\r\n\r\nworld banner\r\n".utf8)
        let fixture = try LoopbackFixture(proxyResponse: .init(writes: [response]))
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture, configure: { preferences in
            preferences.setPreference(true, forKey: "atlantis.world.ssl", withCharacter: nil)
            preferences.setPreference("fixture-user", forKey: "atlantis.world.character", withCharacter: nil)
            preferences.setPreference("fixture-password", forKey: "atlantis.world.password", withCharacter: nil)
        })
        defer { closeWorld(world) }
        let restoreProxy = try useHTTPProxy(fixture)
        defer { restoreProxy() }
        let output = try XCTUnwrap(world.mainSpawn()).controller.outputView

        // #96: a new attempt clears the previous connection's time.
        world.setValue(Date.distantPast, forKey: "rdConnectedOn")
        world.connect()
        XCTAssertNil(world.connectedSince())
        try await waitFor("refusal") {
            _ = output.commit()
            return output.string.contains("Not connecting: this world uses SSL")
        }
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertFalse(world.isConnected() || world.isConnecting())
        XCTAssertEqual(fixture.connections.count, 0)
        XCTAssertEqual(fixture.received, [])
    }

    func testSSLWorldWithoutProxyStartsTLS() async throws {
        try requireDisposableProfile()
        // #25: the refusal applies only behind an HTTP proxy.
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture, configure: { preferences in
            preferences.setPreference(true, forKey: "atlantis.world.ssl", withCharacter: nil)
        })
        defer { closeWorld(world) }

        world.connect()
        // The fixture doesn't speak TLS, so check for the ClientHello's handshake record header.
        try await waitFor("TLS ClientHello") { fixture.received.first.map { $0.count >= 3 } ?? false }
        XCTAssertEqual(Array(fixture.received[0].prefix(2)), [0x16, 0x03])
    }

    func testProxyConnectRequestBytes() {
        // #29: CRLF line endings, a Host header and bracketed IPv6 literals.
        let cases: [(host: String, authority: String)] = [
            ("mud.example", "mud.example:4201"),
            ("192.0.2.7", "192.0.2.7:4201"),
            ("::1", "[::1]:4201"),
            ("2001:db8::7", "[2001:db8::7]:4201"),
            ("[2001:db8::7]", "[2001:db8::7]:4201"),
        ]
        for (host, authority) in cases {
            XCTAssertEqual(
                RDProxyConnectRequest(host, 4201),
                Data("CONNECT \(authority) HTTP/1.1\r\nHost: \(authority)\r\n\r\n".utf8), host
            )
        }
    }

    func testProxyResponseSplitAtEveryByteWaitsForTheEndOfTheHeaders() {
        // #9: a read can end anywhere in the status line or headers.
        let responses = [
            "HTTP/1.1 200 Connection established\r\nProxy-Agent: fixture\r\n\r\n",
            "HTTP/1.0 200 OK\n\n",
        ]
        for response in responses {
            let headers = Data(response.utf8)
            let input = headers + Data("world data".utf8)
            for end in 0...input.count {
                var headerLength: UInt = 0
                var statusLine: NSString?
                let status = RDParseProxyResponse(input.prefix(end), &headerLength, &statusLine)
                if end < headers.count {
                    XCTAssertEqual(status, .incomplete, "\(response.debugDescription) at \(end)")
                } else {
                    XCTAssertEqual(status, .accepted, "\(response.debugDescription) at \(end)")
                    XCTAssertEqual(headerLength, UInt(headers.count))
                    XCTAssertEqual(statusLine as String?, response.components(separatedBy: .newlines)[0])
                }
            }
        }
    }

    func testProxyResponseStatuses() {
        func parse(_ response: String) -> (RDProxyResponseStatus, String?) {
            var headerLength: UInt = 0
            var statusLine: NSString?
            let status = RDParseProxyResponse(Data(response.utf8), &headerLength, &statusLine)
            return (status, statusLine as String?)
        }
        XCTAssertEqual(parse("HTTP/1.1 204 No Content\r\n\r\n").0, .accepted)
        XCTAssertEqual(parse("HTTP/1.1 200\r\n\r\n").0, .accepted)
        let rejected = parse("HTTP/1.1 407 Proxy Authentication Required\r\nProxy-Authenticate: Basic\r\n\r\n")
        XCTAssertEqual(rejected.0, .rejected)
        XCTAssertEqual(rejected.1, "HTTP/1.1 407 Proxy Authentication Required")
        XCTAssertEqual(parse("HTTP/1.1 302 Found\r\n\r\n").0, .rejected)
        for malformed in ["SSH-2.0-OpenSSH_9.0\r\n\r\n", "HTTP/1.1 2000 OK\r\n\r\n", "HTTP/1.1 20\r\n\r\n", "\r\n\r\n", "\n\n"] {
            XCTAssertEqual(parse(malformed).0, .malformed, malformed.debugDescription)
        }
        // The old reader threw NSRangeException on these partial status lines.
        for partial in ["HTTP/", "HTTP/1.1 2", "HTTP/1.1 200 OK\r\n"] {
            XCTAssertEqual(parse(partial).0, .incomplete, partial.debugDescription)
        }
        XCTAssertEqual(parse("HTTP/1.1 200 OK\r\n" + String(repeating: "X-Padding: 1\r\n", count: 2000)).0, .tooLong)
    }

    func testLiveProxyResponseSplitAcrossReadsConnects() async throws {
        try requireDisposableProfile()
        // #9: the status line and headers arrive in three writes, followed by world data.
        let fixture = try LoopbackFixture(proxyResponse: .init(writes: [
            Data("HTTP/1.".utf8),
            Data("1 200 Connection established\r\nProxy-Agent: fixture\r".utf8),
            Data("\n\r\nworld banner\r\n".utf8),
        ]))
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture)
        defer { closeWorld(world) }
        let restoreProxy = try useHTTPProxy(fixture)
        defer { restoreProxy() }
        let output = try XCTUnwrap(world.mainSpawn()).controller.outputView

        try await connect(world, to: fixture, at: 0)
        try await waitFor("world banner") {
            _ = output.commit()
            return output.string.contains("world banner")
        }
        XCTAssertFalse(output.string.contains("HTTP/1.1"))
        world.send("marker")
        let port = try XCTUnwrap(fixture.listener.port).rawValue
        let expected = Data("CONNECT 127.0.0.1:\(port) HTTP/1.1\r\nHost: 127.0.0.1:\(port)\r\n\r\nmarker\r\n".utf8)
        try await waitFor("CONNECT and marker") { fixture.received[0].count >= expected.count }
        XCTAssertEqual(fixture.received[0], expected)
    }

    func testLiveProxyRejectionShowsItsStatusLine() async throws {
        try requireDisposableProfile()
        let fixture = try LoopbackFixture(proxyResponse: .init(writes: [
            Data("HTTP/1.1 407 Proxy Authentication Required\r\nProxy-Authenticate: Basic\r\n\r\n".utf8),
        ]))
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture)
        defer { closeWorld(world) }
        let restoreProxy = try useHTTPProxy(fixture)
        defer { restoreProxy() }
        let output = try XCTUnwrap(world.mainSpawn()).controller.outputView

        world.connect()
        let message = "Unable to connect through proxy: HTTP/1.1 407 Proxy Authentication Required"
        try await waitFor("proxy rejection") {
            _ = output.commit()
            return output.string.contains(message)
        }
        try await waitFor("disconnect") { !world.isConnected() && !world.isConnecting() }
    }

    // Points connections at the fixture as an HTTP proxy, and returns a closure that restores the settings.
    private func useHTTPProxy(_ fixture: LoopbackFixture) throws -> () -> Void {
        let defaults = RDAtlantisDefaults()
        let proxySettings: [String: Any] = [
            "atlantis.network.proxyType": 3,
            "atlantis.network.proxyHost": "127.0.0.1",
            "atlantis.network.proxyPort": Int(try XCTUnwrap(fixture.listener.port).rawValue)
        ]
        let previous = Dictionary(uniqueKeysWithValues: proxySettings.keys.map { ($0, defaults.object(forKey: $0)) })
        for (key, value) in proxySettings { defaults.set(value, forKey: key) }
        return {
            for (key, value) in previous {
                if let value { defaults.set(value, forKey: key) }
                else { defaults.removeObject(forKey: key) }
            }
        }
    }

    func testDelayedIRELoginStaysWithItsConnection() async throws {
        try requireDisposableProfile()
        // #37: the first session's queued character and password must not reach the second.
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
        let expected = Data("1\r\nfixture-user\r\nfixture-password\r\n".utf8)
        try await waitFor("second login") { fixture.received[1].count >= expected.count }
        // Allow time for anything queued by the first session to arrive.
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(fixture.received, [Data("1\r\n".utf8), expected])
    }

    func testDelayedLoginEventStaysWithItsConnection() async throws {
        try requireDisposableProfile()
        // #37: the charlogin event fires 0.5 seconds after the login is sent.
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        let world = try await makeWorld(
            for: fixture,
            create: { preferences, name in
                LoginEventWorld(world: preferences, forCharacter: nil, withBasePath: name)
            },
            configure: { preferences in
                preferences.setPreference("fixture-user", forKey: "atlantis.world.character", withCharacter: nil)
                preferences.setPreference("fixture-password", forKey: "atlantis.world.password", withCharacter: nil)
            }
        )
        let loginWorld = try XCTUnwrap(world as? LoginEventWorld)
        defer { closeWorld(world) }
        let login = Data("connect fixture-user fixture-password\r\n".utf8)

        try await connect(world, to: fixture, at: 0)
        fixture.send(Data("first banner\r\n".utf8), to: 0)
        try await waitFor("first login") { fixture.received[0].count >= login.count }
        fixture.close(0)
        try await waitFor("remote disconnect") { !world.isConnected() }

        try await connect(world, to: fixture, at: 1)
        fixture.send(Data("second banner\r\n".utf8), to: 1)
        try await waitFor("second login") { fixture.received[1].count >= login.count }
        try await waitFor("second login event") { loginWorld.loginEvents > 0 }
        try await Task.sleep(for: .milliseconds(700))
        XCTAssertEqual(loginWorld.loginEvents, 1)
        XCTAssertEqual(fixture.received, [login, login])
    }

    func testWaitSendsEveryDueItemInOneTick() async throws {
        try requireDisposableProfile()
        // #53: every item due in a tick runs in that tick, in the order it was queued.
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
        let expected = Data(" first\r\n second\r\n third\r\nbetween ticks\r\n".utf8)
        try await waitFor("both timer ticks") { fixture.received[0].count >= expected.count }
        let actual = fixture.received[0]
        XCTAssertEqual(actual, expected, String(decoding: actual, as: UTF8.self).debugDescription)
    }

    func testDisconnectCancelsPendingWaits() async throws {
        try requireDisposableProfile()
        // #53: pending /wait items end with their connection, and the user is told how many.
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture)
        defer { closeWorld(world) }
        let spawn = try XCTUnwrap(world.mainSpawn())
        let output = spawn.controller.outputView
        let cases: [(count: Int, message: String?)] = [
            (2, "Cancelled 2 pending /wait commands because the world disconnected."),
            (1, "Cancelled 1 pending /wait command because the world disconnected."),
            (0, nil),
        ]
        for (index, entry) in cases.enumerated() {
            try await connect(world, to: fixture, at: index)
            for number in 0..<entry.count {
                world.processInputString("/wait 1 stale \(index)-\(number)", on: spawn)
            }
            fixture.close(index)
            try await waitFor("disconnect \(index + 1)") { !world.isConnected() && !world.isConnecting() }
            _ = output.commit()
            if let message = entry.message {
                XCTAssertTrue(output.string.contains(message), output.string)
            }
        }
        _ = output.commit()
        XCTAssertEqual(output.string.components(separatedBy: "Cancelled ").count - 1, 2, output.string)

        try await connect(world, to: fixture, at: cases.count)
        try await Task.sleep(for: .milliseconds(2500))
        XCTAssertEqual(fixture.received.reduce(0) { $0 + $1.count }, 0)
    }

    func testClosingASessionWithManySpawnsClosesAllOfThem() throws {
        try requireDisposableProfile()
        // #123: removing entries while enumerating threw after 16 of them.
        for count in [10, 40] {
            let name = "Many spawns \(UUID())"
            let world = try XCTUnwrap(RDAtlantisWorldInstance(world: temporaryPreferences(name), forCharacter: nil, withBasePath: name))
            for index in 0..<count { _ = world.spawn(forPath: "s\(index)", withPreferences: nil) }
            let spawns = try XCTUnwrap(world.spawnEnumerator()?.allObjects as? [RDAtlantisSpawn])
            XCTAssertEqual(spawns.count, count + 1)
            let window = world.mainSpawn()?.view()?.window
            window?.toolbar = nil
            XCTAssertNoThrow(world.closeAndRemove())
            XCTAssertEqual(world.spawnEnumerator()?.allObjects.count, 0, "\(count) spawns")
            XCTAssertEqual(spawns.filter { RDNestedViewManager().view(byUid: $0.viewUID()) != nil }.count, 0, "\(count) spawns")
            XCTAssertNil(RDPreferenceMainController()?.connectedWorld(name), "\(count) spawns")
        }
    }

    func testClosingEverySessionToleratesManyOfThem() throws {
        try requireDisposableProfile()
        // #123: each session leaves the registry while it's enumerated.
        let controller = try XCTUnwrap(RDPreferenceMainController())
        let names = (0..<20).map { "Many sessions \($0) \(UUID())" }
        for name in names {
            let world = try XCTUnwrap(RDAtlantisWorldInstance(world: temporaryPreferences(name), forCharacter: nil, withBasePath: name))
            world.mainSpawn()?.view()?.window?.toolbar = nil
        }
        XCTAssertEqual(names.filter { controller.connectedWorld($0) != nil }.count, names.count)
        XCTAssertNoThrow(controller.disconnectAllWorlds())
        XCTAssertEqual(names.filter { controller.connectedWorld($0) != nil }, [])
    }

    func testTimerPassToleratesASessionOpeningAnother() throws {
        try requireDisposableProfile()
        // #123: an event run by the timer can open a world. The enumeration
        // threw only when the dictionary grew, as from 3 sessions to 4.
        let controller = try XCTUnwrap(RDPreferenceMainController())
        let world = try XCTUnwrap(SessionOpeningWorld(world: temporaryPreferences("Opener"), forCharacter: nil,
                                                      withBasePath: "Opener \(UUID())"))
        defer { (world.opened + [world]).forEach(closeWorld) }
        for count in 1...12 {
            world.opens = { [unowned self] in
                RDAtlantisWorldInstance(world: temporaryPreferences("Opened"), forCharacter: nil, withBasePath: "Opened \(UUID())")
            }
            XCTAssertNoThrow(controller.perform(NSSelectorFromString("eventsTimerFired:"), with: nil), "\(count) sessions")
            XCTAssertEqual(world.opened.count, count)
        }
    }

    private func temporaryPreferences(_ name: String) -> RDAtlantisWorldPreferences {
        let preferences = RDAtlantisWorldPreferences()
        preferences.setPreference(name, forKey: "atlantis.world.name", withCharacter: nil)
        preferences.setPreference(true, forKey: "atlantis.world.temporary", withCharacter: nil)
        return preferences
    }

    func testUnfinishedTextIsNotJoinedToTheNextConnection() async throws {
        try requireDisposableProfile()
        // #126
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture)
        defer { closeWorld(world) }
        let output = try XCTUnwrap(world.mainSpawn()).controller.outputView
        try await connect(world, to: fixture, at: 0)
        try await fixture.send([Data("first ".utf8), Data("line\r\nOLDPROMPT>".utf8)], to: 0)
        try await waitFor("the unfinished text") { world.value(forKey: "rdHoldoverBlock") != nil }
        fixture.close(0)
        try await waitFor("disconnect") { !world.isConnected() && !world.isConnecting() }

        try await connect(world, to: fixture, at: 1)
        fixture.send(Data("Welcome back\r\n".utf8), to: 1)
        try await waitFor("the next connection's line") { _ = output.commit(); return output.string.contains("Welcome back") }
        let lines = output.string.components(separatedBy: "\n")
        XCTAssertTrue(lines.contains { $0.hasSuffix("first line") }, "a line split between reads is still joined")
        XCTAssertFalse(output.string.contains("OLDPROMPT"), output.string)
    }

    func testTextLeftAfterALineThatDisconnectsIsDropped() throws {
        try requireDisposableProfile()
        // #126: an event can disconnect or reconnect while a read is being handled.
        let world = try XCTUnwrap(DisconnectingWorld(world: temporaryPreferences("Disconnecting"), forCharacter: nil,
                                                     withBasePath: "Disconnecting \(UUID())"))
        defer { closeWorld(world) }
        world.handle(Data("hello\r\nPROMPT>".utf8), after: nil)
        XCTAssertEqual(world.value(forKey: "rdHoldoverBlock") as? Data, Data("PROMPT>".utf8))
        world.handle(Data("\r\nbye\r\nOLDPROMPT>".utf8), after: nil)
        XCTAssertEqual(world.lines, ["hello", "PROMPT>", "bye"])
        XCTAssertNil(world.value(forKey: "rdHoldoverBlock"))
    }

    func testClosingAWorldThatReconnectsLeavesItDisconnected() async throws {
        try requireDisposableProfile()
        // #128: the event's connection outlived the world's window.
        for condition in ["Condition_WorldDisconnected", "Condition_WorldClosed"] {
            let fixture = try LoopbackFixture()
            defer { fixture.stop() }
            let world = try await makeWorld(for: fixture, configure: { preferences in
                let event = WorldEvent()
                event.eventAddCondition((NSClassFromString(condition) as! BaseCondition.Type).init())
                event.eventAddAction((NSClassFromString("Action_WorldReconnect") as! BaseAction.Type).init())
                event.eventSetConditionsAnded(true)
                event.eventSetEnabled(true)
                let events = EventCollection()
                events.addEvent(event)
                preferences.setPreference(events, forKey: "atlantis.events", withCharacter: nil)
            })
            defer {
                world.setValue(NSArray(), forKey: "rdEvents")
                world.disconnect()
            }
            try await connect(world, to: fixture, at: 0)
            if condition == "Condition_WorldDisconnected" {
                // The event still works while the world is open.
                world.disconnect()
                try await waitFor("the event to reconnect") { fixture.connections.count == 2 && world.isConnected() }
            }
            let connections = fixture.connections.count
            world.mainSpawn()?.view()?.window?.toolbar = nil
            world.closeAndRemove()
            XCTAssertFalse(world.isConnecting(), condition)
            try await Task.sleep(for: .milliseconds(300))
            XCTAssertEqual(fixture.connections.count, connections, condition)
        }
    }

    func testQuittingFinishesHTMLLogs() async throws {
        try requireDisposableProfile()
        // #130: logs closed at quit only if a world was still connected.
        let controller = try XCTUnwrap(RDPreferenceMainController())
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        for shutdown in [false, true] {
            let world = try await makeWorld(for: fixture)
            defer { closeWorld(world) }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).html")
            defer { try? FileManager.default.removeItem(at: url) }
            if shutdown { try await connect(world, to: fixture, at: 0) }
            let log = try XCTUnwrap(RDHTMLLog(filename: url.path, forSpawn: nil, inWorld: world, withOptions: ["css": false]))
            XCTAssertTrue(log.openFile())
            world.addLogfile(log)
            // As when the system shuts down.
            if shutdown { controller.markAndDisconnectAll("System shutting down.") }
            try XCTSkipIf(controller.worldsAreConnected(), "a connected world would show the quit alert")
            XCTAssertEqual((controller as NSApplicationDelegate).applicationShouldTerminate?(NSApp), .terminateNow)
            let html = try String(contentsOf: url, encoding: .utf8)
            XCTAssertTrue(html.hasSuffix("</body>\n</html>\n"), "shutdown \(shutdown): \(html.suffix(200))")
            XCTAssertEqual(world.logfiles()?.count, 0)
        }
    }

    func testDisconnectStopsUploads() async throws {
        try requireDisposableProfile()
        // #127: uploads read on while disconnected, and those lines were lost.
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture)
        defer { closeWorld(world) }
        let output = try XCTUnwrap(world.mainSpawn()).controller.outputView
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("upload-\(UUID()).txt")
        defer { try? FileManager.default.removeItem(at: file) }
        try Data((1...200).map { "line \($0)\n-\n" }.joined().utf8).write(to: file)
        func received(_ index: Int) -> String { String(decoding: fixture.received[index], as: UTF8.self) }

        let uploaders: [() -> UploadEngine?] = [
            { TextfileUploader(file: file.path, forWorld: world, atInterval: 0.02, withPrefix: "", suffix: "") },
            { CodeUploader(file: file.path, forWorld: world, atInterval: 0.02, withPrefix: "", suffix: "") },
        ]
        for (round, start) in uploaders.enumerated() {
            let connection = round * 2
            try await connect(world, to: fixture, at: connection)
            weak var upload: UploadEngine?
            autoreleasepool {
                upload = start()
            }
            try await waitFor("the upload to start") { received(connection).contains("line 3") }
            fixture.close(connection)
            try await waitFor("disconnect") { !world.isConnected() && !world.isConnecting() }
            _ = output.commit()
            XCTAssertEqual(output.string.components(separatedBy: "Stopped uploading \(file.path)").count - 1, round + 1, output.string)

            try await connect(world, to: fixture, at: connection + 1)
            try await Task.sleep(for: .milliseconds(300))
            XCTAssertEqual(received(connection + 1), "", "uploader \(round)")
            XCTAssertNil(upload, "uploader \(round) is released")
            world.disconnect()
        }
        _ = output.commit()
        XCTAssertFalse(output.string.contains("Finished uploading"), output.string)
    }

    func testUploadsNeedAConnection() async throws {
        try requireDisposableProfile()
        // #127: the world can disconnect while the upload panel is open.
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture)
        defer { closeWorld(world) }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("upload-\(UUID()).txt")
        defer { try? FileManager.default.removeItem(at: file) }
        try Data("line\n".utf8).write(to: file)
        XCTAssertNil(TextfileUploader(file: file.path, forWorld: world, atInterval: 0.02, withPrefix: "", suffix: ""))
        XCTAssertNil(CodeUploader(file: file.path, forWorld: world, atInterval: 0.02, withPrefix: "", suffix: ""))
    }

    func testWaitIsRefusedWhileDisconnected() async throws {
        try requireDisposableProfile()
        // #53: a /wait typed while disconnected would otherwise run on the next connection.
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture)
        defer { closeWorld(world) }
        let spawn = try XCTUnwrap(world.mainSpawn())
        let output = spawn.controller.outputView

        world.processInputString("/wait 1 too early", on: spawn)
        _ = output.commit()
        XCTAssertTrue(output.string.contains("Cannot execute 'wait': The world is not connected."), output.string)

        try await connect(world, to: fixture, at: 0)
        try await Task.sleep(for: .milliseconds(2500))
        XCTAssertEqual(fixture.received[0], Data())
    }

    func testMCPAuthenticationKeyIsRandomForEachConnection() async throws {
        try requireDisposableProfile()
        // #28: the key used to be the connection time in seconds.
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture)
        defer { closeWorld(world) }

        func negotiatedKey(at index: Int) async throws -> String {
            try await connect(world, to: fixture, at: index)
            fixture.send(Data("#$#mcp version: 2.1 to: 2.1\r\n".utf8), to: index)
            let pattern = #/#\$#mcp .*authentication-key: (\S+)/#
            var key: String?
            try await waitFor("MCP authentication key \(index + 1)") {
                key = (String(data: fixture.received[index], encoding: .utf8)?.firstMatch(of: pattern)).map { String($0.1) }
                return key != nil
            }
            return try XCTUnwrap(key)
        }

        let first = try await negotiatedKey(at: 0)
        XCTAssertEqual(first, world.mcpSessionKey())
        XCTAssertNotNil(first.wholeMatch(of: #/[0-9a-f]{32}/#), first)
        let seconds = Date.timeIntervalSinceReferenceDate
        XCTAssertGreaterThan(abs((Double(first) ?? 0) - seconds), 60, "the key mustn't be the connection time")

        world.disconnect()
        try await waitFor("disconnect") { !world.isConnected() }
        let second = try await negotiatedKey(at: 1)
        XCTAssertNotNil(second.wholeMatch(of: #/[0-9a-f]{32}/#), second)
        XCTAssertNotEqual(first, second, "each connection gets a new key")
    }

    func testLegacyMCPEditNeedsTheWorldSettingAndWarnsOnce() async throws {
        try requireDisposableProfile()
        // #28: "#$# edit" has no session key, so it needs the world's setting.
        let fixture = try LoopbackFixture()
        defer { fixture.stop() }
        let world = try await makeWorld(for: fixture)
        defer { closeWorld(world) }
        try await connect(world, to: fixture, at: 0)
        let preferences = try XCTUnwrap(world.preferences())
        let warning = "Atlantis ignored an MCP 1.0 edit request (#$# edit) from this world."
        func output() -> String {
            let view = world.mainSpawn().controller.outputView
            view.commit()
            return view.string
        }
        func legacyEdit(_ name: String, marker: String) async throws {
            fixture.send(Data("#$# edit name: \(name) upload: @set me\r\nfirst line\r\n.\r\n\(marker)\r\n".utf8), to: 0)
            try await waitFor(marker) { output().contains(marker) }
        }
        func editorWindow(_ name: String) -> NSWindow? {
            NSApp.windows.first { $0.title == name && $0.isVisible }
        }

        // The world's settings are open, with a host being typed (#73).
        let settings = try XCTUnwrap(WorldConfigurationEditor(world: preferences, forCharacter: nil))
        let pages = try XCTUnwrap(settings.value(forKey: "rdConfigPages") as? [WorldConfigurationTab])
        let main = try XCTUnwrap(pages.first { NSStringFromClass(type(of: $0)) == "WorldMainEditor" })
        let host = try XCTUnwrap(main.value(forKey: "rdHostName") as? NSTextField)
        host.stringValue = "draft.example"
        defer { host.stringValue = "127.0.0.1" }
        preferences.setDirty(false)

        let refused = "Refused-\(UUID())"
        try await legacyEdit(refused, marker: "after first")
        XCTAssertEqual(host.stringValue, "draft.example", "server text doesn't discard the draft")
        XCTAssertTrue(preferences.dirty(), "the warning is saved with the world")
        XCTAssertNil(editorWindow(refused))
        XCTAssertEqual(output().components(separatedBy: warning).count - 1, 1, output())
        XCTAssertEqual(preferences.preference(forKey: "atlantis.mcp.legacyEditWarned", withCharacter: nil, fallback: false) as? Bool, true)

        try await legacyEdit("Refused-again-\(UUID())", marker: "after second")
        XCTAssertEqual(output().components(separatedBy: warning).count - 1, 1, "the warning shows once")

        preferences.setPreference(true, forKey: "atlantis.mcp.legacyEdit", withCharacter: nil)
        let allowed = "Allowed-\(UUID())"
        fixture.send(Data("#$# edit name: \(allowed) upload: @set me\r\nfirst line\r\n.\r\n".utf8), to: 0)
        try await waitFor("legacy editor") { editorWindow(allowed) != nil }
        let window = try XCTUnwrap(editorWindow(allowed))
        let text = try XCTUnwrap(window.windowController?.value(forKey: "rdTextEditor") as? NSTextView)
        XCTAssertEqual(text.string, "first line")
        window.windowController?.perform(NSSelectorFromString("cancel:"), with: nil)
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

private final class LoginEventWorld: RDAtlantisWorldInstance {
    var loginEvents = 0

    // Replaces the private -fireEventsForState: to count login events.
    @objc(fireEventsForState:) func recordEvents(for state: AtlantisState) {
        if state.extraData(forKey: "event.statechange") as? String == "charlogin" {
            loginEvents += 1
        }
    }
}

private final class ImmediatelyDueWorld: RDAtlantisWorldInstance {
    override func addQueuedAction(_ action: BaseAction!, withDelay delay: TimeInterval) {
        // Keep command parsing and the queue intact while making the tick deterministic.
        super.addQueuedAction(action, withDelay: 0)
    }
}

private final class SessionOpeningWorld: RDAtlantisWorldInstance {
    var opens: (() -> RDAtlantisWorldInstance?)?
    var opened: [RDAtlantisWorldInstance] = []

    override func netsync() {
        let open = opens
        opens = nil
        open?().map { opened.append($0) }
    }
}

/// Disconnects when it handles a line that says so, as an event can.
private final class DisconnectingWorld: RDAtlantisWorldInstance {
    var lines: [String] = []

    override func handleOutput(_ string: NSAttributedString!) {
        let line = string.string.trimmingCharacters(in: .newlines)
        lines.append(line)
        if line == "bye" { perform(NSSelectorFromString("handleDisconnect:"), with: "Disconnected by an event.") }
    }
}
