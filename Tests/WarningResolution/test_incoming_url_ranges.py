"""Verify incoming link ranges and destinations at string boundaries."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Filter System/RDURLFilter.m"
PROBE = r'''
#import <Cocoa/Cocoa.h>

// Isolate link parsing from the machine's registered URL handlers.
static OSStatus FindHandler(CFURLRef url, LSRolesMask roles,
                            CFURLRef *application, CFURLRef *applicationURL) {
    return noErr;
}
#define LSGetApplicationForURL FindHandler

static NSString *s_eightSpaces = @"        ";
@interface Probe : NSObject
- (void) filterInput:(id)input;
@end
@implementation Probe
METHOD
@end

int main(void) {
    @autoreleasepool {
        Probe *probe = [Probe new];
        for (NSString *suffix in @[@"", @" ", @".", @"\r\n"]) {
            NSString *line = [@"See https://example.org" stringByAppendingString:suffix];
            NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:line];
            [probe filterInput:text];
            NSRange range;
            NSURL *link = [text attribute:NSLinkAttributeName atIndex:4 effectiveRange:&range];
            printf("%lu %lu %s\n", (unsigned long)range.location,
                   (unsigned long)range.length, link.absoluteString.UTF8String);
            [text release];
        }
        [probe release];
    }
}
'''


class IncomingURLRangeTests(unittest.TestCase):
    def test_link_preserves_last_character(self):
        method = re.search(r"^- \(void\) filterInput:.*?^}", SOURCE.read_text(), re.M | re.S)[0]
        with tempfile.TemporaryDirectory(prefix="atlantis-incoming-url.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(PROBE.replace("METHOD", method))
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Cocoa", str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary], text=True).splitlines()
        self.assertEqual(lines, ["4 19 https://example.org"] * 4)


if __name__ == "__main__":
    unittest.main()
