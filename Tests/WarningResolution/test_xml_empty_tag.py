"""Exercise the legacy parser before document import examines its result."""

from pathlib import Path
import subprocess
import tempfile
import unittest


EXTENSIONS = Path(__file__).resolve().parents[2] / "Extensions"
PROBE = r'''
#include "UKXMLPersistence.h"
#include <stdio.h>

int main(void) {
    CFDictionaryRef parsed = UKCreateDictionaryFromXML(CFSTR("<world><name>Fixture</name></world>"),
                                                        kUKXMLCreateDictionaryDefaultFlags);
    if (!parsed || !CFDictionaryContainsKey(parsed, CFSTR("world")))
        return 1;
    CFRelease(parsed);
    const CFStringRef invalid[] = { CFSTR("<>"), CFSTR("<   >"), NULL };
    for (size_t index = 0; index < sizeof invalid / sizeof invalid[0]; index++) {
        parsed = UKCreateDictionaryFromXML(invalid[index], kUKXMLCreateDictionaryDefaultFlags);
        if (parsed) {
            CFRelease(parsed);
            return 2;
        }
    }
    puts("valid world recognized; invalid inputs rejected");
    return 0;
}
'''


class XMLEmptyTagTests(unittest.TestCase):
    def test_rejects_empty_tags_and_missing_input(self):
        with tempfile.TemporaryDirectory(prefix="atlantis-xml-empty-tag.") as temp:
            source = Path(temp) / "probe.c"
            source.write_text(PROBE)
            binary = source.with_suffix("")
            subprocess.run(
                ["xcrun", "clang", "-I", str(EXTENSIONS), "-framework", "CoreFoundation",
                 str(source), str(EXTENSIONS / "UKXMLPersistence.c"), "-o", str(binary)],
                check=True,
            )
            result = subprocess.run([binary], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, "valid world recognized; invalid inputs rejected\n")


if __name__ == "__main__":
    unittest.main()
