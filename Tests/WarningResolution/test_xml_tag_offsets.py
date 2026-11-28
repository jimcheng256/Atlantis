"""Verify legacy XML tag parsing and the width of slash offsets."""

from pathlib import Path
import re
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "Extensions/UKXMLPersistence.c"
PROBE = r'''
#include <CoreFoundation/CoreFoundation.h>
#include <stdio.h>
#include "UKXMLPersistence.h"

static CFIndex tokenLength(CFStringRef token) {
    return ((CFIndex)1 << 32) + 3;
}

static void checkWideOffset(void) {
    DECLARATION
    printf("%ld\n", (long)slashIndex);
    CFStringRef currToken = CFSTR("");
    ASSIGNMENT
    printf("%ld\n", (long)slashIndex);
}

int main(void) {
    CFDictionaryRef document = UKCreateDictionaryFromXML(
        CFSTR("<world><name>Test &amp; test</name><guest/></world>"), 0);
    CFDictionaryRef world = CFDictionaryGetValue(document, CFSTR("world"));
    CFStringRef name = CFDictionaryGetValue(world, CFSTR("name"));
    CFStringRef guest = CFDictionaryGetValue(world, CFSTR("guest"));
    printf("name %d self-closing %d\n",
           name && CFEqual(name, CFSTR("Test & test")),
           guest && CFEqual(guest, CFSTR("")));
    CFRelease(document);
    checkWideOffset();
}
'''


class XMLTagOffsetTests(unittest.TestCase):
    def test_tag_forms_and_native_width_slash_offset(self):
        source = SOURCE.read_text()
        declaration = re.search(r"(?:int|CFIndex)\s+slashIndex = -1;", source)[0]
        assignment = re.search(r"slashIndex = CFStringGetLength\(currToken\);", source)[0]
        probe = PROBE.replace("DECLARATION", declaration).replace(
            "ASSIGNMENT", assignment.replace("CFStringGetLength", "tokenLength"),
        )
        with tempfile.TemporaryDirectory(prefix="atlantis-xml-offsets.") as temp:
            path = Path(temp) / "probe.c"
            path.write_text(probe)
            binary = path.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-framework", "CoreFoundation",
                 "-I", str(SOURCE.parent), str(path), str(SOURCE), "-o", str(binary)],
                check=True,
            )
            lines = subprocess.check_output([binary], text=True).splitlines()
        self.assertEqual(lines, ["name 1 self-closing 1", "-1", "4294967299"])


if __name__ == "__main__":
    unittest.main()
