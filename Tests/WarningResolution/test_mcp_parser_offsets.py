"""Verify native-width MCP namespace and multiline parameter offsets."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Filter System/RDMCPFilter.m"
PROBE = r'''
#import <Foundation/Foundation.h>

@interface SizedText : NSObject
@property NSUInteger length;
@end
@implementation SizedText
@end

static void check(NSUInteger size) {
    SizedText *handlerWalk = [[[SizedText alloc] init] autorelease];
    handlerWalk.length = size;
    SizedText *workString = handlerWalk;

    POSITION
    LONGEST
    MATCH
    position = size - 4;
    MARKER
    MULTILINE
    position++;
    NSRange value = NSMakeRange(lastMarker, position - lastMarker);
    printf("%lu %lu %lu\n", (unsigned long)longestmatch,
           (unsigned long)value.location, (unsigned long)value.length);
}

int main(void) {
    @autoreleasepool {
        check(40);
        check((1ULL << 32) + 40);
    }
}
'''


class MCPParserOffsetsTests(unittest.TestCase):
    def test_namespace_length_and_multiline_range(self):
        source = SOURCE.read_text()
        patterns = {
            "POSITION": r"(?:int|NSUInteger) position = 3;",
            "LONGEST": r"(?:int|NSUInteger) longestmatch = 0;",
            "MATCH": r"if \(\[handlerWalk length\] > longestmatch\)\s*longestmatch = [^;]+;",
            "MARKER": r"(?:int|NSUInteger) lastMarker = [^;]+;",
            "MULTILINE": r"lastMarker = position \+ 1;\s*state = parseValue;\s*position = [^;]+;",
        }
        probe = PROBE
        for key, pattern in patterns.items():
            block = re.search(pattern, source)[0].replace("state = parseValue;", "")
            probe = probe.replace(key, block)
        with tempfile.TemporaryDirectory(prefix="atlantis-mcp-offsets.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(probe)
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Foundation", str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary], text=True).splitlines()
        self.assertEqual(lines, ["40 37 3", "4294967336 4294967333 3"])


if __name__ == "__main__":
    unittest.main()
