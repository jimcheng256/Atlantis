"""Check the About box credits reader against the bundled RTF."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
PROBE = r'''
#import <AppKit/AppKit.h>

static NSAttributedString *readCredits(NSString *creditFile) {
    return CREDIT_READER;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSString *path = @(argv[1]);
        NSAttributedString *legacy = [[NSAttributedString alloc] initWithPath:path documentAttributes:NULL];
        NSAttributedString *current = readCredits(path);
        NSCAssert(legacy.length > 0, @"Bundled credits contain text");
        NSCAssert([legacy isEqualToAttributedString:current], @"Same text and attributes");
        NSCAssert(!readCredits(@(argv[2])), @"Missing credits return nil");
        [current release];
        [legacy release];
    }
}
'''


class AboutCreditsTests(unittest.TestCase):
    def test_credits_preserve_text_and_attributes(self):
        source = (ROOT / "Misc/AtlantisAboutBox.m").read_text()
        reader = re.search(r"NSAttributedString \*creditString\s*=\s*(\[\[NSAttributedString alloc\].*?\]);", source, re.S)[1]
        with tempfile.TemporaryDirectory(prefix="atlantis-about-credits.") as temp:
            probe = Path(temp) / "probe.m"
            probe.write_text(PROBE.replace("CREDIT_READER", reader))
            binary = probe.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-Wno-deprecated-declarations", "-framework", "AppKit",
                 str(probe), "-o", str(binary)],
                check=True,
            )
            subprocess.run([binary, ROOT / "credits.rtf", Path(temp) / "missing.rtf"], check=True)
