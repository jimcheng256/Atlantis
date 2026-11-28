"""Verify tab expansion advances using full-width Foundation offsets."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Filter System/RDURLFilter.m"
PROBE = r'''
#import <Foundation/Foundation.h>

static NSString *s_eightSpaces = @"        ";

@interface WideText : NSObject
@end

@implementation WideText {
    NSUInteger _searches;
    NSUInteger _addedLength;
}
- (NSUInteger)length {
    return (1ULL << 32) + 24 + _addedLength;
}
- (NSRange)rangeOfString:(NSString *)needle options:(NSStringCompareOptions)options
                  range:(NSRange)range {
    if (_searches++ == 0) {
        return NSMakeRange((1ULL << 32) + 3, 1);
    }
    printf("resume %lu %lu\n", (unsigned long)range.location, (unsigned long)range.length);
    return NSMakeRange(NSNotFound, 0);
}
- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)replacement {
    _addedLength = replacement.length - range.length;
    printf("replace %lu %lu %lu\n", (unsigned long)range.location,
           (unsigned long)range.length, (unsigned long)replacement.length);
}
@end

static void expand(NSMutableString *finalTweak) {
    LOOP
}

int main(void) {
    @autoreleasepool {
        NSMutableString *ordinary = [NSMutableString stringWithString:@"a\tb\t猫\t"];
        expand(ordinary);
        printf("%s|\n", ordinary.UTF8String);
        WideText *wide = [WideText new];
        expand((NSMutableString *)wide);
        [wide release];
    }
}
'''


class URLTabOffsetTests(unittest.TestCase):
    def test_tab_stops_and_wide_resume_offset(self):
        loop = re.search(
            r"^        \w+(?: int)? position = 0;.*?^        }",
            SOURCE.read_text(),
            re.M | re.S,
        )[0]
        with tempfile.TemporaryDirectory(prefix="atlantis-url-tabs.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(PROBE.replace("LOOP", loop))
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Foundation", str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary], text=True).splitlines()
        self.assertEqual(lines, [
            "a       b       猫       |",
            "replace 4294967299 1 5",
            "resume 4294967304 20",
        ])


if __name__ == "__main__":
    unittest.main()
