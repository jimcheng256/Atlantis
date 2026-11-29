"""Verify decoded receive ranges and remainder handling at Foundation width."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Worlds/RDAtlantisWorldInstance.m"
PROBE = r'''
#import <Foundation/Foundation.h>

@interface WideText : NSObject
@end

@implementation WideText
- (NSUInteger)length {
    return (1ULL << 32) + 8;
}
- (NSRange)rangeOfCharacterFromSet:(NSCharacterSet *)set
                          options:(NSStringCompareOptions)options
                            range:(NSRange)range {
    printf("search %lu %lu\n", (unsigned long)range.location, (unsigned long)range.length);
    if (range.location == 0)
        return NSMakeRange((1ULL << 32) + 3, 1);
    return NSMakeRange(NSNotFound, 0);
}
- (NSString *)substringWithRange:(NSRange)range {
    printf("substring %lu %lu\n", (unsigned long)range.location, (unsigned long)range.length);
    return range.location == 0 ? @"猫" : @"tail";
}
@end

static void split(NSString *tempString) {
    NSData *_rdHoldoverBlock = nil;
    NSStringEncoding _rdInputEncoding = NSUTF8StringEncoding;
    NSCharacterSet *cset = [NSCharacterSet characterSetWithCharactersInString:@"\n"];
    RECEIVE_LOOP
        if (temporaryString)
            printf("line <%s>\n", temporaryString.UTF8String);
    }
    NSString *holdover = [[NSString alloc] initWithData:_rdHoldoverBlock ?: [NSData data]
                                              encoding:_rdInputEncoding];
    printf("holdover <%s>\n", holdover.UTF8String);
    [holdover release];
    [_rdHoldoverBlock release];
}

int main(void) {
    @autoreleasepool {
        split(@"猫\n\n🙂\ntail");
        split(@"complete\n");
        split(@"");
        WideText *wide = [WideText new];
        split((NSString *)wide);
        [wide release];
    }
}
'''


class DecodedLineOffsetTests(unittest.TestCase):
    def test_decoded_ranges_and_holdover(self):
        loop = re.search(
            r"^            (?:unsigned|NSUInteger) curPos = 0;.*?"
            r"(?=^                if \(temporaryString\))",
            SOURCE.read_text(),
            re.M | re.S,
        )[0]
        with tempfile.TemporaryDirectory(prefix="atlantis-decoded-lines.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(PROBE.replace("RECEIVE_LOOP", loop))
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Foundation", str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary], text=True).splitlines()
        self.assertEqual(lines[:7], [
            "line <猫>", "line <>", "line <🙂>", "holdover <tail>",
            "line <complete>", "holdover <>", "holdover <>",
        ])
        self.assertEqual(lines[7:], [
            "search 0 4294967304",
            "substring 0 4294967299",
            "line <猫>",
            "search 4294967300 4",
            "substring 4294967300 4",
            "holdover <tail>",
        ])


if __name__ == "__main__":
    unittest.main()
