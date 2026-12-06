# Connection correctness workplan

This increment fixes bugs in how a world connection sends, receives and
negotiates data. Each one either crashes Atlantis, corrupts what reaches
the server, or exposes a password. They share two files: the
[telnet filter](../Filter%20System/RDTelnetFilter.m) and the
[world instance](../Worlds/RDAtlantisWorldInstance.m), with one fix in the
[compression filter](../Filter%20System/RDCompressionFilter.m). Each bug
can be reproduced against a local fixture server, so every fix is checked
by comparing exact bytes.

## Status as of 2026-12-06

| Batch | Issues | Status |
| --- | --- | --- |
| 0. Fixture server and characterization | | Not started |
| 1. Outgoing IAC escaping | [#23](https://github.com/jimcheng256/Atlantis/issues/23) | Not started |
| 2. Telnet state across reads | [#26](https://github.com/jimcheng256/Atlantis/issues/26) | Not started |
| 3. MCCP teardown | [#27](https://github.com/jimcheng256/Atlantis/issues/27) | Not started |
| 4. HTTP CONNECT request and response | [#29](https://github.com/jimcheng256/Atlantis/issues/29), [#9](https://github.com/jimcheng256/Atlantis/issues/9) | Not started |
| 5. SSL worlds behind an HTTP proxy | [#25](https://github.com/jimcheng256/Atlantis/issues/25) | Not started |
| 6. Login sends bound to their connection | [#37](https://github.com/jimcheng256/Atlantis/issues/37) | Not started |
| 7. `/wait` sends that come due together | [#53](https://github.com/jimcheng256/Atlantis/issues/53) | Not started |

## Scope

In scope are the eight issues above and the small defects found next to
them, such as the read past the buffer in `findCharInBlock`.

Out of scope, and tracked separately:

- Certificate trust for direct TLS connections, including the obsolete
  Mac OS X 10.3 message in `handleStreamError:`
  ([#13](https://github.com/jimcheng256/Atlantis/issues/13)).
- New proxy options and modern transports
  ([#10](https://github.com/jimcheng256/Atlantis/issues/10),
  [#56](https://github.com/jimcheng256/Atlantis/issues/56)).
- Matching negotiated charset names to Foundation encodings, recorded in
  [DiscoveredBugs.md](DiscoveredBugs.md#match-negotiated-charset-names-to-foundation-encodings).
- Partial-line matching in MUD worlds
  ([#62](https://github.com/jimcheng256/Atlantis/issues/62)), which is
  about line assembly rather than the connection.
- World instance lifetime: closed worlds are never deallocated, and their
  output timer is never retained. Batches here must not depend on a world
  being freed after it closes, nor fix that on the side
  ([#66](https://github.com/jimcheng256/Atlantis/issues/66)).

## Batches

Run the batches in order. Batch 0 provides the fixtures that the other
batches need. Batches 1 to 3 are in the filters and can each ship alone.
Batches 4 and 5 both change the proxy path, so 5 follows 4.

### 0. Fixture server and characterization

`LoopbackFixture` in
[ApplicationSmokeTests.swift](../Tests/AtlantisTests/ApplicationSmokeTests.swift)
accepts connections on 127.0.0.1, records what it receives and sends
data on request. Move it into its own file in `Tests/AtlantisTests` and
extend it to:

- send a byte sequence as separate writes, with a short delay between
  them, so the client sees separate reads;
- close one connection and accept the next while recording each
  connection's bytes separately;
- act as an HTTP CONNECT proxy whose response can be split, delayed,
  rejected or followed immediately by world data.

Real TCP reads are not guaranteed to split where the server's writes do.
Tests that need an exact split should also call the filter directly with
one `NSMutableData` per read, as `ANSIColorTests` already does for the
telnet filter. Use the live fixture to show that the path works end to
end, and direct calls for the exhaustive cases.

Add tests that record current behavior where it does not crash, so each
later batch shows its change as an updated assertion. Where current
behavior crashes, as in batches 1 and 4, add the test with the batch
that fixes it.

### 1. Outgoing IAC escaping

`filterOutput:` copies the bytes before each 0xFF with
`lastPtr - ptr`. The operands are reversed, so any 0xFF after the first
byte throws `NSMallocException`. With the subtraction fixed, the loop
would still send one 0xFF for each data byte 0xFF instead of the
`IAC IAC` telnet requires. `findCharInBlock` also reads one byte past
the end of its buffer, which affects both directions.

Fix the copy, double each 0xFF and bound the search to the buffer.
Compare exact output bytes for empty input, input without 0xFF, and a
leading, trailing and repeated 0xFF. Then send `abя` from a Windows-1251
world to the fixture and check that it receives `61 62 FF FF` followed
by the world's line ending.

### 2. Telnet state across reads

`filterInput:` keeps its scan state, current option and subnegotiation
buffer in local variables, so a sequence split across two reads loses
its state. It also returns early when a read contains no 0xFF, which
would skip a read that continues a subnegotiation.

Move the parse state into the filter instance. Reset it in
`worldConnected:`, as the terminal type cycle already is, and in
`worldDisconnected:`. Process every read while a sequence is
incomplete. For `IAC WILL COMPRESS2`, a terminal type request, a NAWS
request and a CHARSET request, split each one at every byte position.
Check that the replies and displayed text match the unsplit sequence
exactly. Repeat a few splits through the live fixture.

Check how compression starts when the read that completes `IAC SB
COMPRESS2 IAC SE` also carries compressed bytes. Those bytes must
reach the decompressor, not the display. If they don't, record it in
DiscoveredBugs.md and ask whether it belongs in this batch or batch 3.

### 3. MCCP teardown

`RDCompressionFilter` calls `inflateEnd` only when the stream ends or
fails. Disconnecting while compression is active goes through
`compress:NO` to `worldWasRefreshed`, and both that path and `dealloc`
free the `z_stream` without calling `inflateEnd`. Each pass also
allocates an unchecked output buffer of 200 times the input, and output
beyond that estimate is left in zlib for a later pass.

Call `inflateEnd` once on every teardown path. Replace the 200×
allocation with a fixed buffer that inflate drains in a loop until it
has no more output. Check exact decompressed bytes for a stream split
across reads and for one that expands well beyond 200 times its input.
Connect and disconnect a compressed fixture session about 50 times and
check that zlib allocations do not grow. The filter's `zalloc` and
`zfree` functions are plain C, so counting allocations in a hosted test
needs a small counter in them for tests. Otherwise use Instruments.

### 4. HTTP CONNECT request and response

The CONNECT request goes through `sendString:`, so it ends with bare LF
plus the world's line ending, runs through the output filters and has
no `Host` header. IPv6 hosts are not bracketed. The response reader
treats each read as the complete response and slices fixed substrings,
which throws when a read ends early in the status line.

Build the request bytes directly and send them with `sendDataRaw:`:
`CONNECT host:port HTTP/1.1`, a `Host` header, CRLF line endings, and
brackets around IPv6 literals. Buffer the response until the blank line
that ends its headers, accept any 2xx status, and pass any bytes after
the headers to `handleData:` as world data. Reject a malformed or non-2xx
response with a message that includes the status line.

Compare the exact request bytes for a host name, an IPv4 address and an
IPv6 literal. Check the response split at each byte position of the
status line and headers, a 200 response followed by world data in the
same read, a 407 and a malformed response. Handle stored proxy type 4
as [decided](#decisions).

### 5. SSL worlds behind an HTTP proxy

Connection setup applies SSL settings only when the proxy is not HTTP.
An SSL world behind an HTTP proxy therefore connects in plaintext, and
automatic login sends its password unencrypted. The status line reports
the actual security level, but nothing stops the connection.

As [decided](#decisions), refuse the connection before sending the
CONNECT request, and tell the user why in the world's status output.
Verify with the proxy fixture that nothing after the refusal reaches
the proxy, and that SSL worlds without a proxy and plaintext worlds
behind one still connect.

### 6. Login sends bound to their connection

`sendLogin` queues MUD and IRE login lines with
`performSelector:withObject:afterDelay:`, up to 1.8 seconds later.
Nothing cancels them on disconnect, so they can reach the next
connection. The delayed `charlogin` event has the same problem.

Don't use `cancelPreviousPerformRequestsWithTarget:` on the world. That
would also cancel unrelated delayed work. Cancel the specific requests
on disconnect, or give each connection a number and drop sends queued
for an earlier one. Use the fixture to drop the first connection within
the delay and accept a second. Check that the second receives exactly
one login and the first receives nothing after it closed.

### 7. `/wait` sends that come due together

`fireTimerEvents` removes due items from `_rdDelayQueue` while
enumerating it. A probe of the same loop ran two of three due items, so
the third ran a tick late. Collect the due items first, then remove them
and run them. Running an item can add a new `/wait`, so new items must
wait for the next tick.

Queue three sends due in the same tick and check that the fixture
receives all three in the order they were queued. As
[decided](#decisions), pending sends still wait for the world to
reconnect. When the world disconnects with sends pending, show a local
status message in the world's spawn saying how many sends will run
after it reconnects. Nothing is sent to the server. Check the message
for one pending send, several, and none, where no message appears.

## Verification

Follow the steps in [Testing Atlantis](Testing.md#before-each-commit).
For each batch:

- Write the focused hosted tests first and confirm that they fail or
  record the old behavior before the fix.
- Build with no Atlantis warnings, then run the focused tests and the
  full hosted suite.
- Where the bug comes from a split read, test every split position by
  calling the filter directly, and at least one split through the live
  fixture.
- Keep fixtures on 127.0.0.1 in disposable profiles. Never connect to a
  real world or proxy.
- Update the issue's entry in [DiscoveredBugs.md](DiscoveredBugs.md) and
  any affected architecture documentation in the same commit.
- Commit each batch, check in, and close its issues only after the batch
  is merged, citing the commit hash.

## Decisions

Decided on 2026-12-06:

- **SSL behind an HTTP proxy (batch 5).** Refuse the connection with an
  explanation. This closes the password leak at once. Starting TLS
  through the CONNECT tunnel is left for the proxy options evaluation in
  [#10](https://github.com/jimcheng256/Atlantis/issues/10), since it also
  needs a check that the stream can start TLS after opening, and
  certificate handling like
  [#13](https://github.com/jimcheng256/Atlantis/issues/13).
- **Stored proxy type 4 (batch 4).** The Network preferences offer types
  0 to 3, but connection setup treats a stored 4 as HTTP, and the
  preferences show no selection for it. Rewrite 4 to 3 when preferences
  load, with a test, so the setting stays HTTP and the preferences show
  it.
- **`/wait` while disconnected (batch 7).** Keep holding pending sends
  until the world reconnects. Show a local status message in the
  world's spawn on disconnect when sends are pending.
