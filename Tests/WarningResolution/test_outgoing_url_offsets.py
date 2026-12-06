"""Verify the outgoing URL scheme scan uses full-width string indexes."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Filter System/RDURLFilter.m"
PROBE = r'''
#import <Foundation/Foundation.h>
#include <ctype.h>

static const NSUInteger wideBase = 1ULL << 32;

@interface WideCommand : NSObject
@end
@implementation WideCommand
- (unichar)characterAtIndex:(NSUInteger)index {
    if (index >= wideBase + 4 && index < wideBase + 8)
        return [@"http" characterAtIndex:index - (wideBase + 4)];
    return ' ';
}
@end

static void printSchemeRange(NSString *searchString, NSRange separator) {
    NSRange foundRanges[1] = {separator};
    int loop = 0;
    @try {
        SCHEME_SCAN
        printf("%lu %lu\n", (unsigned long)foundRanges[0].location,
               (unsigned long)foundRanges[0].length);
    } @catch (NSException *exception) {
        puts(exception.name.UTF8String);
    }
}

static void scanCommand(NSString *command) {
    printSchemeRange(command, [command rangeOfString:@"://"]);
}

int main(void) {
    @autoreleasepool {
        scanCommand(@"say http://example.org");
        scanCommand(@"https://example.org");
        scanCommand(@"猫 http://example.org");
        scanCommand(@"://example.org");
        WideCommand *wide = [WideCommand new];
        printSchemeRange((NSString *)wide, NSMakeRange(wideBase + 8, 3));
        [wide release];
    }
}
'''


class OutgoingURLOffsetTests(unittest.TestCase):
    def test_scheme_ranges_near_zero_and_above_32_bits(self):
        source = SOURCE.read_text().split("- (void) filterInput:", 1)[0]
        scan = re.search(r"^ {20}if \(loop == 0[^\n]*\{.*?^ {20}}", source, re.M | re.S)[0]
        with tempfile.TemporaryDirectory(prefix="atlantis-outgoing-urls.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(PROBE.replace("SCHEME_SCAN", scan))
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Foundation", str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary], text=True).splitlines()
        self.assertEqual(lines, ["4 7", "0 8", "2 7", "0 3", "4294967300 7"])


if __name__ == "__main__":
    unittest.main()
