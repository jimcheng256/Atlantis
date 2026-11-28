"""Verify the byte count and error contract of the world stream reader."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Worlds/RDAtlantisWorldInstance.m"
PROBE = r'''
#import <Foundation/Foundation.h>

@interface FakeInput : NSObject
@property NSInteger result;
@end
@implementation FakeInput
- (NSInteger)read:(uint8_t *)buffer maxLength:(NSUInteger)length {
    printf("cap %lu\n", (unsigned long)length);
    if (self.result > 0) {
        for (NSInteger index = 0; index < self.result; index++) {
            buffer[index] = (uint8_t)index;
        }
    }
    return self.result;
}
@end

@interface Probe : NSObject {
    BOOL _rdHttpProxyConnected;
    BOOL _rdDataReceived;
}
- (void)run;
@end
@implementation Probe
- (void)connectionEstablished {}
- (void)disconnectWithMessage:(NSString *)message {
    printf("disconnect %s\n", message.UTF8String);
}
- (void)handleData:(NSData *)data {
    NSMutableData *expected = [NSMutableData dataWithLength:data.length];
    uint8_t *bytes = expected.mutableBytes;
    for (NSUInteger index = 0; index < expected.length; index++) {
        bytes[index] = (uint8_t)index;
    }
    printf("data %lu %d\n", (unsigned long)data.length, [data isEqualToData:expected]);
}
- (void)sendLogin { puts("login"); }
METHOD
- (void)run {
    _rdHttpProxyConnected = YES;
    FakeInput *stream = [FakeInput new];
    for (NSNumber *result in @[@0, @4, @4999, @-1]) {
        stream.result = result.integerValue;
        [self handleBytesOnStream:(NSInputStream *)stream];
    }
    [stream release];
}
@end

int main(void) {
    @autoreleasepool {
        Probe *probe = [Probe new];
        [probe run];
        [probe release];
    }
}
'''


class StreamReadTests(unittest.TestCase):
    def test_read_boundary_and_exact_bytes(self):
        method = re.search(
            r"^- \(void\) handleBytesOnStream:[^;\n]+\n\{.*?^}",
            SOURCE.read_text(), re.M | re.S,
        )[0]
        with tempfile.TemporaryDirectory(prefix="atlantis-stream-reads.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(PROBE.replace("METHOD", method))
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Foundation", str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary], text=True).splitlines()
        self.assertEqual(lines, [
            "cap 4999", "cap 4999", "data 4 1", "login",
            "cap 4999", "data 4999 1", "cap 4999", "disconnect Connection lost.",
        ])


if __name__ == "__main__":
    unittest.main()
