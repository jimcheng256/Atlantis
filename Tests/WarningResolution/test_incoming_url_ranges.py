"""Verify incoming link ranges, destinations and schemes.

The probe stubs `LSGetApplicationForURL` to report a handler for every
URL, so the old filter's output doesn't depend on installed applications.
"""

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

static void printLinks(Probe *probe, NSString *line) {
    NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:line];
    [probe filterInput:text];
    __block BOOL found = NO;
    [text enumerateAttribute:NSLinkAttributeName inRange:NSMakeRange(0, text.length) options:0
                  usingBlock:^(id link, NSRange range, BOOL *stop) {
        if (!link) return;
        found = YES;
        printf("%lu %lu %s\n", (unsigned long)range.location, (unsigned long)range.length,
               [link absoluteString].UTF8String);
    }];
    if (!found) printf("none\n");
    [text release];
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        Probe *probe = [Probe new];
        if (argc > 1) {
            for (NSString *line in @[@"Visit http://a.example/x.", @"HTTPS://EXAMPLE.ORG",
                                     @"Mail mailto:me@example.org", @"Try www.example.org,",
                                     @"telnet://mud.example:4201", @"telnet:mud.example",
                                     @"file:///etc/hosts", @"myapp://open"]) {
                printLinks(probe, line);
            }
            [probe release];
            return 0;
        }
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


def run_probe(*arguments):
    method = re.search(r"^- \(void\) filterInput:.*?^}", SOURCE.read_text(), re.M | re.S)[0]
    with tempfile.TemporaryDirectory(prefix="atlantis-incoming-url.") as temp:
        path = Path(temp) / "probe.m"
        path.write_text(PROBE.replace("METHOD", method))
        binary = path.with_suffix("")
        subprocess.run(
            ["xcrun", "clang", "-Wno-deprecated-declarations", "-framework", "Cocoa",
             str(path), "-o", str(binary)],
            check=True,
        )
        return subprocess.check_output([binary, *arguments], text=True).splitlines()


class IncomingURLRangeTests(unittest.TestCase):
    def test_link_preserves_last_character(self):
        self.assertEqual(run_probe(), ["4 19 https://example.org"] * 4)

    def test_links_only_web_and_mail_schemes(self):
        self.assertEqual(run_probe("schemes"), [
            "6 18 http://a.example/x",
            "0 19 HTTPS://EXAMPLE.ORG",
            "5 21 mailto:me@example.org",
            "4 15 http://www.example.org",
            "none",
            "none",
            "none",
            "none",
        ])


if __name__ == "__main__":
    unittest.main()
