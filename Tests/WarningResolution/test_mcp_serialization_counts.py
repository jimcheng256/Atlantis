"""Check MCP attribute bytes and the width of the quoting count."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "MCP System/MCPMessage.m"
PROBE = r'''
#import <Foundation/Foundation.h>

@interface WideComponents : NSObject
@end
@implementation WideComponents
- (NSUInteger)count { return (1ULL << 32) + 1; }
- (WideComponents *)componentsSeparatedByString:(NSString *)separator { return self; }
@end

static void check(NSString *value) {
    NSMutableString *output = [NSMutableString string];
    SERIALIZE
    NSData *bytes = [output dataUsingEncoding:NSUTF8StringEncoding];
    fwrite(bytes.bytes, 1, bytes.length, stdout);
    puts("|");
}

static void checkWide(void) {
    WideComponents *tempvalue = [[[WideComponents alloc] init] autorelease];
    COUNT_WORDS
    printf("%lu %d\n", (unsigned long)words, words > 1);
}

int main(void) {
    @autoreleasepool {
        for (NSString *value in @[@"plain", @"two words", @"say \"hi\"", @"", @"猫", @" "]) {
            check(value);
        }
        checkWide();
    }
}
'''


class MCPSerializationCountsTests(unittest.TestCase):
    def test_attribute_bytes_and_synthetic_wide_count(self):
        source = SOURCE.read_text()
        serialize = re.search(
            r"NSMutableString \*tempvalue = \[value mutableCopy\];.*?\[tempvalue release\];",
            source, re.S,
        )[0]
        count = re.search(r"(?:int|NSUInteger) words = [^;]+;", serialize)[0]
        probe = PROBE.replace("SERIALIZE", serialize).replace("COUNT_WORDS", count)
        with tempfile.TemporaryDirectory(prefix="atlantis-mcp-serialization.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(probe)
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Foundation", str(path), "-o", str(binary)],
                check=True,
            )
            output = subprocess.check_output([binary])
        self.assertEqual(
            output, ': plain|\n: "two words"|\n: "say \\"hi\\""|\n: |\n: 猫|\n: " "|\n'
            .encode("utf-8") + b"4294967297 1\n",
        )


if __name__ == "__main__":
    unittest.main()
