"""Verify default HTML log stylesheet names and native-width ranges."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Log System/RDHTMLLog.m"
PROBE = r'''
#import <Foundation/Foundation.h>

static void check(NSString *filename) {
    DEFAULT_NAME
    puts(tempString.UTF8String);
}

static void checkWide(NSUInteger total, NSUInteger suffix) {
    // Check the same arithmetic without constructing a multi-gigabyte string.
    WideString *tempString = [[[WideString alloc] init] autorelease];
    tempString.length = total;
    WideString *extension = [[[WideString alloc] init] autorelease];
    extension.length = suffix;
    RANGE
}

int main(void) {
    @autoreleasepool {
        check(@"/tmp/session.html");
        check(@"/tmp/session");
        check(@"/tmp/会話.log.html");
        check(@"/tmp/.session");
        checkWide((1ULL << 32) + 40, 4);
    }
}
'''
STUB = r'''
@interface WideString : NSObject
@property NSUInteger length;
- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)replacement;
@end
@implementation WideString
- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)replacement {
    printf("%lu %lu\n", (unsigned long)range.location, (unsigned long)range.length);
}
@end
'''


class HTMLStylesheetFilenameTests(unittest.TestCase):
    def test_default_names_and_wide_range(self):
        source = SOURCE.read_text()
        default = re.search(
            r"NSMutableString \*tempString = \[\[\[self filename\] lastPathComponent\].*?"
            r'\[tempString appendString:@"\.css"\];', source, re.S,
        )[0].replace("[self filename]", "filename")
        range_code = re.search(
            r"(?:unsigned|NSUInteger) length = \[tempString length\];\s*"
            r"\[tempString replaceCharactersInRange:[^;]+;", default,
        )[0]
        probe = PROBE.replace("#import <Foundation/Foundation.h>", "#import <Foundation/Foundation.h>\n" + STUB)
        probe = probe.replace("DEFAULT_NAME", default).replace("RANGE", range_code)
        with tempfile.TemporaryDirectory(prefix="atlantis-css-filename.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(probe)
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Foundation", str(path), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary], text=True).splitlines()
        self.assertEqual(lines, [
            "session.css", "session.css", "会話.log.css", ".session.css", "4294967332 4",
        ])


if __name__ == "__main__":
    unittest.main()
