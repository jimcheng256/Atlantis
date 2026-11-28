"""Exercise the production output-buffer and stream-error paths."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Worlds/RDAtlantisWorldInstance.m"
PROBE = r'''
#import <Foundation/Foundation.h>

@interface FakeStream : NSObject
@property NSInteger result;
@property (retain) NSError *streamError;
@end
@implementation FakeStream
- (BOOL)hasSpaceAvailable { return YES; }
- (NSInteger)write:(const uint8_t *)bytes maxLength:(NSUInteger)length {
    printf("write %lu\n", (unsigned long)length);
    return self.result;
}
- (void)dealloc {
    [_streamError release];
    [super dealloc];
}
@end

@interface WideBuffer : NSObject
@end
@implementation WideBuffer
- (NSUInteger)length { return (1ULL << 32) + 4; }
- (const void *)bytes { return "test"; }
@end

@interface Probe : NSObject {
    NSMutableData *_rdOutputBuffer;
    NSStream *_rdInputStream;
    NSOutputStream *_rdOutputStream;
    BOOL _rdNeedsReconnect;
    NSUInteger _disconnects;
}
- (void)run:(NSInteger)result certificate:(BOOL)certificate wide:(BOOL)wide;
@end

@implementation Probe
- (BOOL)isConnected { return _rdInputStream != nil; }
- (void)handleStatusOutput:(NSString *)message {}
- (void)handleDisconnect:(NSString *)reason {
    _disconnects++;
    _rdOutputStream = nil;
    _rdInputStream = nil;
    [_rdOutputBuffer release];
    _rdOutputBuffer = nil;
}

ERROR_HELPER
SEND_METHOD

- (void)deliverError:(NSStream *)stream {
    switch (NSStreamEventErrorOccurred) {
        ERROR_CASE
        default: break;
    }
}

- (void)run:(NSInteger)result certificate:(BOOL)certificate wide:(BOOL)wide {
    FakeStream *stream = [FakeStream new];
    stream.result = result;
    stream.streamError = [NSError errorWithDomain:certificate ? @"NSUnknownErrorDomain" : NSPOSIXErrorDomain
                                            code:certificate ? -9812 : 32 userInfo:nil];
    _rdInputStream = (NSStream *)stream;
    _rdOutputStream = (NSOutputStream *)stream;
    _rdOutputBuffer = wide ? (NSMutableData *)[WideBuffer new] :
        [[NSMutableData alloc] initWithBytes:"test" length:4];

    @try {
        [self sendCurrentBuffer];
    } @catch (NSException *exception) {
        printf("exception %s\n", exception.name.UTF8String);
    }

    NSUInteger length = [_rdOutputBuffer length];
    printf("remaining %lu %.*s disconnects %lu reconnect %d\n",
           (unsigned long)length, (int)MIN(length, 4), length ? (const char *)[_rdOutputBuffer bytes] : "",
           (unsigned long)_disconnects, _rdNeedsReconnect);
    if (result < 0) {
        [self deliverError:(NSStream *)stream];
        printf("after callback %lu %d\n", (unsigned long)_disconnects, _rdNeedsReconnect);
    }
    [_rdOutputBuffer release];
    [stream release];
}
@end

int main(void) {
    @autoreleasepool {
        for (NSNumber *result in @[@4, @2, @0, @-1, @5, @4294967300LL]) {
            Probe *probe = [Probe new];
            [probe run:result.integerValue certificate:NO wide:result.longLongValue > UINT32_MAX];
            [probe release];
        }
        Probe *probe = [Probe new];
        [probe run:-1 certificate:YES wide:NO];
        [probe release];
    }
}
'''


class StreamWriteTests(unittest.TestCase):
    def test_buffer_progress_and_failed_stream_cleanup(self):
        source = SOURCE.read_text()
        send = re.search(r"^- \(void\) sendCurrentBuffer\n\{.*?^}", source, re.M | re.S)[0]
        helper = re.search(r"^- \(void\) handleStreamError:[^;\n]+\n\{.*?^}", source, re.M | re.S)
        error_case = re.search(r"case NSStreamEventErrorOccurred:.*?(?=case NSStreamEventOpenCompleted:)", source, re.S)[0]
        probe = PROBE.replace("ERROR_HELPER", helper[0] if helper else "")
        probe = probe.replace("SEND_METHOD", send).replace("ERROR_CASE", error_case)
        with tempfile.TemporaryDirectory(prefix="atlantis-stream-writes.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(probe)
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Foundation", str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary], text=True).splitlines()
        self.assertEqual(lines, [
            "write 4", "remaining 0  disconnects 0 reconnect 0",
            "write 4", "remaining 2 st disconnects 0 reconnect 0",
            "write 4", "remaining 4 test disconnects 0 reconnect 0",
            "write 4", "remaining 0  disconnects 1 reconnect 1", "after callback 1 1",
            "write 4", "remaining 4 test disconnects 0 reconnect 0",
            "write 4294967300", "remaining 0  disconnects 0 reconnect 0",
            "write 4", "remaining 0  disconnects 1 reconnect 0", "after callback 1 0",
        ])


if __name__ == "__main__":
    unittest.main()
