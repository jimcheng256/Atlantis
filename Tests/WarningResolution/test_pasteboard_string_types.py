"""Check legacy and current pasteboard text interoperability in the user session."""

from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
COPY_SITES = (
    ("Event System/Actions/Action-InputCopy.m", "pasteboard"),
    ("Event System/Actions/Action-OutputCopy.m", "pasteboard"),
    ("Misc/RDMUSHTextView.m", "generalPboard"),
)


def copy_statements():
    cases = []
    for filename, variable in COPY_SITES:
        lines = [
            line.strip().replace(f"[{variable} ", "[board ")
            for line in (ROOT / filename).read_text().splitlines()
            if line.lstrip().startswith(
                tuple(f"[{variable} {selector}:" for selector in ("declareTypes", "setString", "setData"))
            )
        ]
        if len(lines) != (3 if variable == "generalPboard" else 2):
            raise ValueError(f"Unexpected pasteboard write statements in {filename}")
        cases.append("\n".join(lines))
    return cases


class PasteboardStringTypesTests(unittest.TestCase):
    def test_copy_sites_and_legacy_readers(self):
        input_copy, output_copy, mush_copy = copy_statements()
        source = r'''
#import <AppKit/AppKit.h>

static void verifyText(NSPasteboard *board, NSString *expected) {
    for (NSPasteboardType type in @[NSStringPboardType, NSPasteboardTypeString]) {
        NSCAssert([[board stringForType:type] isEqualToString:expected],
                  @"Text read with %@ differs from the original", type);
    }
}

int main(void) {
    @autoreleasepool {
        NSPasteboard *board = [NSPasteboard pasteboardWithUniqueName];
        NSCAssert(board != nil, @"Could not open isolated pasteboard");
        @try {
            NSString *inputContents = @"café 🦊\n第二行\r\n";
            NSString *highlightContents = [inputContents uppercaseString];
            NSAttributedString *string = [[NSAttributedString alloc]
                initWithString:inputContents attributes:@{NSUnderlineStyleAttributeName: @1}];

            for (NSPasteboardType type in @[NSStringPboardType, NSPasteboardTypeString]) {
                [board declareTypes:@[type] owner:nil];
                NSCAssert([board setString:inputContents forType:type], @"Write failed for %@", type);
                verifyText(board, inputContents);
            }

            INPUT_COPY
            verifyText(board, inputContents);
            OUTPUT_COPY
            verifyText(board, highlightContents);
            MUSH_COPY
            verifyText(board, inputContents);
            NSCAssert([board dataForType:@"RDTextType"] == nil, @"The legacy styled type is no longer written");
            NSData *copied = [board dataForType:@"net.riverdark.atlantis.attributed-text"];
            NSKeyedUnarchiver *decoder = [[NSKeyedUnarchiver alloc] initForReadingFromData:copied error:NULL];
            decoder.requiresSecureCoding = NO;
            NSCAssert([[decoder decodeObjectForKey:NSKeyedArchiveRootObjectKey] isEqualToAttributedString:string],
                      @"The archived text or its attributes changed");
            [decoder finishDecoding];
        } @finally {
            [board releaseGlobally];
        }
    }
    return 0;
}
'''
        source = source.replace("INPUT_COPY", input_copy)
        source = source.replace("OUTPUT_COPY", output_copy)
        source = source.replace("MUSH_COPY", mush_copy)
        with tempfile.TemporaryDirectory(prefix="atlantis-pasteboard-") as directory:
            probe = Path(directory) / "probe.m"
            executable = probe.with_suffix("")
            probe.write_text(source)
            subprocess.run(
                ["xcrun", "clang", "-fobjc-arc", "-Wno-deprecated-declarations",
                 "-framework", "AppKit", str(probe), "-o", str(executable)],
                check=True,
            )
            subprocess.run([str(executable)], check=True)
