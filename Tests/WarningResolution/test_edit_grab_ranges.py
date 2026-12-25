"""Check Grab and FugueEdit range arithmetic at the native string width."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


SOURCE = Path(__file__).resolve().parents[2] / "Worlds/RDAtlantisWorldInstance.m"
PROBE = r'''
#import <Foundation/Foundation.h>

FUNCTION

int main(void) {
    @autoreleasepool {
        for (NSNumber *width in @[@12, @4294967308ULL]) {
            NSUInteger prefix = width.unsignedIntegerValue;
            for (NSNumber *tail in @[@12, @1, @0]) {
                for (int newline = 0; newline < 2; newline++) {
                    NSRange range = RDGrabbedRange(prefix + tail.unsignedIntegerValue, prefix, newline);
                    printf("%lu %lu\n", (unsigned long)range.location, (unsigned long)range.length);
                }
            }
        }
    }
}
'''


class EditGrabRangeTests(unittest.TestCase):
    def test_range_preserves_payload_rules_and_wide_offsets(self):
        function = re.search(r"^static NSRange RDGrabbedRange\(.*?^}", SOURCE.read_text(), re.M | re.S)[0]
        with tempfile.TemporaryDirectory(prefix="atlantis-edit-grab-range.") as temp:
            path = Path(temp) / "probe.m"
            path.write_text(PROBE.replace("FUNCTION", function))
            binary = path.with_suffix("")
            subprocess.run(["xcrun", "clang", "-framework", "Foundation", str(path), "-o", str(binary)], check=True)
            lines = subprocess.check_output([binary], text=True).splitlines()
        payloads = ["12", "11", "1", "0", "0", "0"]
        self.assertEqual(lines, [f"{prefix} {length}" for prefix in (12, 4294967308) for length in payloads])


if __name__ == "__main__":
    unittest.main()
