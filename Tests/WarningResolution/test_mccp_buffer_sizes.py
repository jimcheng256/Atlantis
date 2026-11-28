"""Exercise MCCP input sizing and holdover consumption at the zlib boundary."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Filter System/RDCompressionFilter.m"
PROBE = r'''
#import <Foundation/Foundation.h>
#include <limits.h>
#include <zlib.h>

static void check(NSUInteger length, uInt unused) {
    NSData *_rdHoldoverBuffer = (NSData *)[[SizedInput alloc] initWithLength:length];
    z_stream stream = {0};
    z_stream *_rdStream = &stream;

    INPUT_SIZE
    OUTPUT_CAPACITY
    INPUT_ASSIGNMENT
    OUTPUT_ASSIGNMENT
    printf("%u %u", stream.avail_in, stream.avail_out);
    stream.avail_in = unused;
    NSRange consumed = CONSUMED_RANGE;
    printf(" %lu\n", (unsigned long)consumed.length);
    [_rdHoldoverBuffer release];
}

int main(void) {
    @autoreleasepool {
        check(0, 0);
        check(4999, 1);
        check(65536, 0);
        check(65537, 2);
        check((1ULL << 32) + 4, 0);
    }
}
'''

SIZED_INPUT = r'''
@interface SizedInput : NSObject
@property (readonly) NSUInteger length;
- (instancetype)initWithLength:(NSUInteger)length;
@end
@implementation SizedInput
- (instancetype)initWithLength:(NSUInteger)length {
    if ((self = [super init])) _length = length;
    return self;
}
@end
'''


class MCCPBufferSizeTests(unittest.TestCase):
    def test_zlib_fields_and_consumed_prefix(self):
        source = SOURCE.read_text()
        declaration = re.search(r"^\s*(?:uInt|unsigned long) compressedLength = .*?;", source, re.M)[0]
        input_assignment = re.search(r"_rdStream->avail_in = [^;]+;", source)[0]
        capacity = re.search(r"^\s*uInt outputCapacity = [^;]+;", source, re.M)
        output = re.search(r"_rdStream->avail_out = [^;]+;", source)[0]
        consumed_range = re.search(r"replaceBytesInRange:(NSMakeRange\([^\)]+\))", source)[1]
        probe = PROBE.replace(
            "#include <zlib.h>", "#include <zlib.h>\n" + SIZED_INPUT,
        ).replace("INPUT_SIZE", declaration).replace(
            "OUTPUT_CAPACITY", capacity[0] if capacity else "",
        ).replace("INPUT_ASSIGNMENT", input_assignment).replace(
            "OUTPUT_ASSIGNMENT", output,
        ).replace("CONSUMED_RANGE", consumed_range)
        with tempfile.TemporaryDirectory(prefix="atlantis-mccp-sizes.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(probe)
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Foundation", str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary], text=True).splitlines()
        self.assertEqual(lines, [
            "0 0 0", "4999 999800 4998", "65536 13107200 65536",
            "65536 13107200 65534", "65536 13107200 65536",
        ])


if __name__ == "__main__":
    unittest.main()
