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

All batches merged to `main` in
[#88](https://github.com/jimcheng256/Atlantis/pull/88) (`5b8f5fe`).

| Batch | Issues | Status |
| --- | --- | --- |
| 0. Fixture server and characterization | | Complete |
| 1. Outgoing IAC escaping | [#23](https://github.com/jimcheng256/Atlantis/issues/23) | Complete, `cb340b6` |
| 2. Telnet state across reads | [#26](https://github.com/jimcheng256/Atlantis/issues/26) | Complete, `e5ef547` |
| 3. MCCP teardown | [#27](https://github.com/jimcheng256/Atlantis/issues/27) | Complete, `4784a12` |
| 4. HTTP CONNECT request and response | [#29](https://github.com/jimcheng256/Atlantis/issues/29), [#9](https://github.com/jimcheng256/Atlantis/issues/9) | Complete, `4a71c58` |
| 5. SSL worlds behind an HTTP proxy | [#25](https://github.com/jimcheng256/Atlantis/issues/25) | Complete, `bee2b49` |
| 6. Login sends bound to their connection | [#37](https://github.com/jimcheng256/Atlantis/issues/37) | Complete, `9eb7607` |
| 7. `/wait` sends that come due together | [#53](https://github.com/jimcheng256/Atlantis/issues/53) | Complete, `a06ec69` |

## Scope

In scope are the eight issues above and the small defects found next to
them, such as the read past the buffer in `findCharInBlock`.

Out of scope, and tracked separately:

- Certificate trust for direct TLS connections, including the obsolete
  Mac OS X 10.3 message in `handleStreamError:`
  ([#13](https://github.com/jimcheng256/Atlantis/issues/13)).
- Further proxy handling, new proxy options and modern transports
  ([#10](https://github.com/jimcheng256/Atlantis/issues/10),
  [#56](https://github.com/jimcheng256/Atlantis/issues/56)). #10 tracks
  the gaps left after batch 4: no timeout while waiting for the proxy, a
  generic message when the proxy closes mid-response, and a world that
  counts as connected before the proxy accepts.
- Matching negotiated charset names to Foundation encodings
  ([#77](https://github.com/jimcheng256/Atlantis/issues/77)).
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

[`LoopbackFixture`](../Tests/AtlantisTests/LoopbackFixture.swift) listens
on 127.0.0.1 and records bytes separately for each accepted connection.
Tests can close a connection and accept its replacement, send writes
with a delay between them, or script a CONNECT response with delayed
headers, a rejection, or immediate world data.

TCP can coalesce writes. Use direct calls with one `NSMutableData` per
read for exact split positions and the live fixture for end-to-end checks.

[ConnectionCharacterizationTests](../Tests/AtlantisTests/ConnectionCharacterizationTests.swift)
records the lost reply and
stray option byte after a split telnet negotiation, output and disconnect
behavior for an unfinished MCCP stream, exact legacy CONNECT and
plaintext login bytes, stale IRE login
bytes on a replacement connection, and the order of sends across two
`/wait` ticks. [NetworkPreferencesTests](../Tests/AtlantisTests/NetworkPreferencesTests.swift)
records the stored proxy type 4 behavior. Batch 4 adds the crashing
partial CONNECT response cases alongside its fix.

Verified on 2026-12-06 with Xcode 26.6. The Debug build compiled for
arm64 and x86_64 with no Atlantis compiler warnings. All 12 focused
tests passed. The disposable hosted smoke run on Intel ran 220 tests
with one expected failure and no unexpected failures.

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

Done. `filterOutput:` now copies the bytes before each 0xFF with the
correct length and sends each 0xFF as `IAC IAC`, and `findCharInBlock`
stops at the end of its buffer. `testOutboundIACIsDoubled` covers empty
input, no 0xFF, and leading, trailing, middle and repeated 0xFF bytes;
the cases after the first byte raised `NSMallocException` before the
fix. `testWindows1251CommandSendsEscapedIAC` sends `abя` from a
Windows-1251 world and checks the fixture receives `61 62 FF FF 0D 0A`.
Telnet negotiation replies are unaffected: they use `sendDataRaw:`,
which skips the output filters, and NAWS already doubles 255 bytes.

Verified on 2026-12-06 with Xcode 26.6. The fresh Debug build compiled
for arm64 and x86_64 with no Atlantis compiler warnings. The disposable
hosted smoke run on Intel ran 221 tests with one expected failure and
no unexpected failures.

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
reach the decompressor, not the display. If they don't, record it in a
GitHub issue and ask whether it belongs in this batch or batch 3.

Done. The parse state, subnegotiation option and buffer are now instance
state, reset on connect and disconnect, and a read without 0xFF is still
parsed while a sequence is incomplete.
`testTelnetSequencesSplitAtEveryByteMatchUnsplitInput` splits
`IAC WILL COMPRESS2`, a terminal type request, a NAWS request, a CHARSET
request, an escaped IAC and `IAC WILL SGA IAC GA` at every byte and
compares displayed bytes, replies and negotiated encodings with the
unsplit input. Two adjacent defects would have swallowed text across
reads once state persisted, so they are fixed here too: a command
without an option byte, such as DM or AYT, left the parser waiting for
another command, and `IAC` followed by anything but `IAC` or `SE` inside a
subnegotiation did the same. A malformed subnegotiation is now discarded
and the command after it handled.

Compression start-up already hands the bytes after `IAC SE` to the
compression filter's holdover through `addBytesToCompress:`, so they
reach the decompressor rather than the display. The compression filter
runs before the telnet filter, so those bytes wait for the next read or
its 0.5-second catch-up timer.
`testCompressionStartSplitAtEveryByteHandsTrailingBytesToDecompressor`
checks every split before `SE`, and
`testLiveSplitCompressionStartDecodesTrailingBytes` decodes a banner
whose compressed bytes arrive with the split `IAC SE`.
`testLiveSplitTelnetNegotiationGetsReply` replaces the characterization
of the lost reply and checks the exact replies to a split `WILL SGA` and
a split terminal type request.

Verified on 2026-12-06 with Xcode 26.6. The fresh Debug build compiled
for arm64 and x86_64 with no Atlantis compiler warnings. The new direct
tests failed against the old parser, apart from the reset test, which
guards the new state. The disposable hosted smoke run on Intel ran 225
tests with one expected failure and no unexpected failures.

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

Done. `endStream` calls `inflateEnd` and frees the stream, and every
teardown path goes through it: the stream end, a decode error,
`compress:NO` from a disconnect, and `dealloc`. Inflate now drains a
fixed 16 KiB buffer in a loop, so a read returns all of its output. A
failed `inflateInit` frees the stream, and a decode error no longer
passes the undecodable bytes on to the display.
`RDCompressionFilterLiveZlibAllocations` counts allocations made through
the filter's zlib hooks.

`testCompressionDecodesStreamSplitAtEveryByte` checks the exact output
for every split of a stream followed by plain text.
`testCompressionDrainsOutputBeyondTwoHundredTimesItsInput` decodes
1,050,000 bytes from one read. `testCompressionTeardownEndsTheStream`
turns compression off mid-stream 50 times, and
`testCompressionErrorDisconnectsAndEndsTheStream` checks a decode
error. `testLiveCompressedSessionsEndTheirStreamsOnDisconnect` connects
and disconnects 5 compressed fixture sessions in the full suite, and the
opt-in `testLiveCompressedSessionsSoak` runs 50, in about 28 seconds,
when `Tests/Smoke/run.py` names it with `--test` or runs with
`--include-opt-in`. Each test checks that the allocation count returns
to where it started. Against the old filter, with only the counter added, a read
returned 311,000 of the 1,050,000 bytes, each teardown leaked two
allocations, and a decode error displayed its input.

Verified on 2026-12-06 with Xcode 26.6. The fresh Debug build compiled
for arm64 and x86_64 with no Atlantis compiler warnings. The disposable
hosted smoke run on Intel ran 230 tests with one expected failure and
no unexpected failures.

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

Done. `RDProxyConnectRequest` builds `CONNECT host:port HTTP/1.1` with a
`Host` header, CRLF line endings and bracketed IPv6 literals, and the
world sends it with `sendDataRaw:`. `RDParseProxyResponse` waits for the
blank line that ends the headers, accepting bare LF too, accepts any 2xx
status and rejects a malformed status line or more than 16 KiB of
headers. The world passes the bytes after the headers to `handleData:`
and reports a rejection with its status line. Loading the Network
preferences rewrites a stored proxy type 4 to 3. As with a direct
connection, the automatic login now waits for the first world data
rather than going out with the proxy's 200 response.

`testProxyConnectRequestBytes` compares the exact request for a host
name, an IPv4 address and IPv6 literals.
`testProxyResponseSplitAtEveryByteWaitsForTheEndOfTheHeaders` feeds every
prefix of a CRLF and a bare-LF response followed by world data, and
`testProxyResponseStatuses` covers other 2xx statuses, 3xx and 407
rejections, malformed lines, the partial status lines that threw
`NSRangeException`, and oversized headers.
`testLiveProxyResponseSplitAcrossReadsConnects` sends the status line and
headers in three writes followed by world data, and
`testLiveProxyRejectionShowsItsStatusLine` checks a 407. The request
bytes in `testSSLWorldSendsPlaintextLoginThroughHTTPProxy` and the type 4
assertions in `NetworkPreferencesTests` changed from the recorded old
behavior. The parser and request functions are new, so the
characterization tests from batch 0 serve as the failing baseline.

Verified on 2026-12-06 with Xcode 26.6. The fresh Debug build compiled
for arm64 and x86_64 with no Atlantis compiler warnings. The disposable
hosted smoke run on Intel ran 235 tests with one expected failure and
no unexpected failures.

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

Done. `connect` now refuses an SSL world while the HTTP proxy is
selected, before it opens any connection, and shows a status line
saying why and how to connect: choose no proxy or a SOCKS proxy, or
turn off SSL for the world. SOCKS proxies still apply SSL to the stream.
`testSSLWorldBehindHTTPProxyIsRefused` replaces the characterization of
the plaintext login and checks that the proxy fixture receives no
connection. `testSSLWorldWithoutProxyStartsTLS` checks that an SSL world
without a proxy sends a TLS ClientHello, and
`testLiveProxyResponseSplitAcrossReadsConnects` covers a plaintext world
behind the proxy.

Verified on 2026-12-06 with Xcode 26.6. The fresh Debug build compiled
for arm64 and x86_64 with no Atlantis compiler warnings. The disposable
hosted smoke run on Intel ran 236 tests with one expected failure and
no unexpected failures.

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

Done. The world numbers each connection, incrementing in `connect` and
`handleDisconnect:`. `sendLogin` queues the MUD and IRE login lines and
the `charlogin` event through `queueLoginWork:forKey:afterDelay:`, which
records the current number, and `performLoginWork:` drops any work whose
number is no longer current. Other delayed work on the world is
unaffected. The `charlogin` state is now autoreleased normally instead
of through a delayed `autorelease`.

`testDelayedIRELoginStaysWithItsConnection` replaces the
characterization of the stale login: the first IRE connection closes
after its menu choice, and the second receives exactly one login.
`testDelayedLoginEventStaysWithItsConnection` closes a TinyMU connection
before its `charlogin` event is due and checks that only the second
connection's event fires. Against the old code, run alone through the
smoke runner, the second IRE connection received 49 bytes instead of 35
and the event fired twice.

Verified on 2026-12-06 with Xcode 26.6. The fresh Debug build compiled
for arm64 and x86_64 with no Atlantis compiler warnings. The disposable
hosted smoke run on Intel ran 237 tests with one expected failure and
no unexpected failures.

### 7. `/wait` sends that come due together

`fireTimerEvents` removes due items from `_rdDelayQueue` while
enumerating it. A probe of the same loop ran two of three due items, so
the third ran a tick late. Collect the due items first, then remove them
and run them. Running an item can add a new `/wait`, so new items must
wait for the next tick.

Queue three sends due in the same tick and check that the fixture
receives all three in the order they were queued. As
[decided](#decisions), a disconnect cancels pending sends. Show a local
status message in the world's spawn saying how many were cancelled.
Nothing is sent to the server. Check the message for one pending send,
several, and none, where no message appears. Refuse `/wait` while the
world isn't connected, so nothing queued then runs on the next
connection.

Done. `fireTimerEvents` collects the due items first, then removes and
runs each one. An item queued while they run waits for the next tick,
and an item already cancelled by a disconnect during the pass is
skipped. `handleDisconnect:` empties the queue and reports "Cancelled N
pending /wait command(s) because the world disconnected." `WaitCommand`
refuses with "The world is not connected." when the world isn't
connected, which also covers a world that is still connecting.

`testWaitSendsEveryDueItemInOneTick` replaces the characterization of
the skipped item. `testDisconnectCancelsPendingWaits` disconnects with
two, one and no pending sends, checks each message, and checks that a
later connection receives nothing. `testWaitIsRefusedWhileDisconnected`
checks the refusal and that nothing reaches the next connection.
Against the old code, run alone through the smoke runner, all three
failed: the third item arrived a tick late, the next connection received
24 bytes of cancelled sends with no message, and the refused `/wait`
was sent after connecting.

Verified on 2026-12-06 with Xcode 26.6. The fresh Debug build compiled
for arm64 and x86_64 with no Atlantis compiler warnings. The disposable
hosted smoke run on Intel ran 239 tests with one expected failure and
no unexpected failures.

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
- Update any affected architecture documentation in the same commit.
- Commit each batch locally and check in. Mark it "Complete, not
  merged" in the status table. Don't cite a branch commit's hash outside
  this workplan, because it changes when the branch is rebased or
  squashed.

## Merge and cleanup

When the owner asks to publish the branch, open a pull request into
`main` on `jimcheng256/Atlantis` and give the owner its link. Don't
merge it. Ask the owner to merge it, and wait until they say it has
merged.

After the merge, fetch `main` and make one cleanup pass:

1. Find the commit on `main` for each merged batch. Match by subject,
   since a rebase or squash changes the hash. If the merge squashed
   several batches into one commit, use that commit for each of them.
2. Close each batch's issues with a comment that names the hash on
   `main`.
3. Add a one- or two-line entry to [Fixed bugs](FixedBugs.md) for each
   issue, linking it and naming the same hash.
4. In this workplan, change each merged batch's status to "Complete"
   with its hash on `main`. Replace any branch hash cited elsewhere in
   the repository with the hash on `main`.
5. Check that every hash cited outside the workplan records exists on
   `main`, then commit the cleanup as a `docs` change and ask the owner
   how to publish it.

## Decisions

Decided on 2026-12-06:

- **SSL behind an HTTP proxy (batch 5).** Refuse the connection with an
  explanation. This closes the password leak at once. Starting TLS
  through the CONNECT tunnel is left for the proxy handling work in
  [#10](https://github.com/jimcheng256/Atlantis/issues/10), since it also
  needs a check that the stream can start TLS after opening, and
  certificate handling like
  [#13](https://github.com/jimcheng256/Atlantis/issues/13).
- **Stored proxy type 4 (batch 4).** The Network preferences offer types
  0 to 3, but connection setup treats a stored 4 as HTTP, and the
  preferences show no selection for it. Rewrite 4 to 3 when preferences
  load, with a test, so the setting stays HTTP and the preferences show
  it.
- **`/wait` while disconnected (batch 7).** Cancel pending sends when
  the world disconnects, and show a local status message in the world's
  spawn saying how many were cancelled. Refuse `/wait` while the world
  isn't connected. Atlantis can't tell when a login has finished,
  especially a manual one, so held sends could land in a login prompt or
  between scripted post-login actions. Pausing them and asking the user
  on reconnect was considered and rejected. Users who need work carried
  across a reconnect should script it, for example in JavaScript, and
  reconcile the game state after logging in again.
