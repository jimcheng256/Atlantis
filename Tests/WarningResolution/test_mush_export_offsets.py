"""Verify MUSH export can represent native-width run and repeat values."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Misc/MUSHTextEditor.m"
PROBE = r'''
#import <Foundation/Foundation.h>

int main(void) {
    @autoreleasepool {
        OUTER_CURSOR
        NSRange effectiveRange = NSMakeRange((1ULL << 32) + 8, 3);
        ADVANCE
        INNER_CURSOR
        position = effectiveRange.location;
        REPEAT_LENGTH
        runLength = effectiveRange.location;
        SPACE_REPEAT
        printf("%lu %lu %s\n", (unsigned long)pos, (unsigned long)position,
               repeatBlock.UTF8String);
    }
}
'''


class MUSHExportOffsetsTests(unittest.TestCase):
    def test_wide_attributed_offset_and_repeat_count(self):
        source = SOURCE.read_text().split("- (NSString *) editorAsMUSHText\n", 1)[1]
        patterns = {
            "OUTER_CURSOR": r"(?:unsigned int|NSUInteger) pos = 0;",
            "ADVANCE": r"pos = effectiveRange.location \+ effectiveRange.length;",
            "INNER_CURSOR": r"(?:int|NSUInteger) position = 0;",
            "REPEAT_LENGTH": r"(?:int|NSUInteger) runLength = 0;",
            "SPACE_REPEAT": r'NSString \*repeatBlock = \[NSString stringWithFormat:@"\[space\(.*?;',
        }
        probe = PROBE
        for mark, pattern in patterns.items():
            probe = probe.replace(mark, re.search(pattern, source)[0])
        with tempfile.TemporaryDirectory(prefix="atlantis-mush-offsets.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(probe)
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "Foundation", str(path), "-o", str(binary)],
                check=True,
            )
            output = subprocess.check_output([binary], text=True).strip()
        self.assertEqual(output, "4294967307 4294967304 [space(4294967304)]")


if __name__ == "__main__":
    unittest.main()
